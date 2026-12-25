// SPDX-License-Identifier: Apache-2.0
/*
 * A window of the flash for Linux, through the flash mailbox of the shared
 * block (esp32s31-hosted-shm.h).  Linux makes an MTD device of it.  The
 * window is the "rootfs" and "data" partitions, which must be adjacent.
 *
 * Linux reads the window through the flash cache, where this file maps it.
 * The cache reads only the first 16 MiB of the flash (ESP-IDF has more as an
 * experiment): Linux reads the rest of the window through the mailbox.
 * It programs and erases through the mailbox.  With flash auto-suspend, the
 * cache stays on during a program or erase, and Linux runs on from PSRAM.
 * Each cache miss to the flash suspends the operation.  After the operation,
 * ESP-IDF invalidates the cache lines of the mapped window, and the two harts
 * share the data cache.
 */

#include <sys/param.h>
#include "sdkconfig.h"
#include "esp_err.h"
#include "esp_flash.h"
#include "esp_log.h"
#include "esp_partition.h"
#include "esp_attr.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "freertos/task.h"
#include "spi_flash_mmap.h"
#include "soc/hp_system_reg.h"
#include "esp32s31-hosted-shm.h"
#include "shm_flash.h"
#include "esp.h"

/* The cache reads the flash with 24-bit addresses. */
#define MAP_END 0x1000000U

/* Without auto-suspend, a program or erase freezes the cache under Linux. */
#if !CONFIG_SPI_FLASH_AUTO_SUSPEND
#error "the flash window needs CONFIG_SPI_FLASH_AUTO_SUSPEND"
#endif

_Static_assert(ESP_SHM_FLASH >= ESP_SHM_TO_FW_CTRL + 0x100,
	       "the mailbox must come after the ring control words");
_Static_assert(ESP_SHM_FLASH_DATA + ESP_SHM_FLASH_DATA_SIZE <= ESP_SHM_TO_FW_DATA,
	       "the mailbox data must not overlap the rings");
_Static_assert(ESP_SHM_FLASH_SECTOR % ESP_SHM_FLASH_DATA_SIZE == 0,
	       "a mailbox transfer must not cross a sector");

int __real_Cache_Invalidate_Addr(uint32_t map, uint32_t addr, uint32_t size);
int __real_Cache_WriteBack_Addr(uint32_t map, uint32_t addr, uint32_t size);

static const char *TAG = "FW_FLASH";
static uint32_t s_base;
static uint32_t s_size;
static bool s_cache_shared;
static SemaphoreHandle_t s_kick;
static void (*s_done)(void);

static volatile uint32_t *flash_word(uint32_t off)
{
	return (volatile uint32_t *)(ESP_SHM_ADDR + ESP_SHM_FLASH + off);
}

static esp_err_t flash_op(uint32_t cmd, uint32_t addr, uint32_t len)
{
	uint8_t *data = (uint8_t *)(ESP_SHM_ADDR + ESP_SHM_FLASH_DATA);

	if (cmd == ESP_SHM_FLASH_READ)
		return esp_flash_read(NULL, data, s_base + addr, len);
	if (cmd == ESP_SHM_FLASH_PROGRAM)
		return esp_flash_write(NULL, data, s_base + addr, len);
	return esp_flash_erase_region(NULL, s_base + addr, len);
}

/* A cache miss behind flash suspends can exceed the bus timeout: a fault. */
static void disable_bus_timeouts(void)
{
	REG_CLR_BIT(HP_SYSTEM_CORE_IBUS_TIMEOUT_CONF_REG, HP_SYSTEM_CORE_IBUS_TIMEOUT_PROTECT_EN);
	REG_CLR_BIT(HP_SYSTEM_CORE_DBUS_TIMEOUT_CONF_REG, HP_SYSTEM_CORE_DBUS_TIMEOUT_PROTECT_EN);
}

/* The ROM cache syncs take the lock (docs/internals.md, "Cache and DMA"). */
#define CACHE_LOCK ((uint32_t *)(ESP_SHM_ADDR + ESP_SHM_CTRL + ESP_SHM_CACHE_LOCK_OFF))

void shm_flash_share_cache(void)
{
	*CACHE_LOCK = 0;
	s_cache_shared = true;
}

static int IRAM_ATTR cache_locked(int (*op)(uint32_t, uint32_t, uint32_t),
				  uint32_t map, uint32_t addr, uint32_t size)
{
	unsigned int irq;
	int ret;

	if (!s_cache_shared)
		return op(map, addr, size);
	irq = portSET_INTERRUPT_MASK_FROM_ISR();
	while (__atomic_exchange_n(CACHE_LOCK, 1, __ATOMIC_ACQUIRE))
		;
	ret = op(map, addr, size);
	__atomic_store_n(CACHE_LOCK, 0, __ATOMIC_RELEASE);
	portCLEAR_INTERRUPT_MASK_FROM_ISR(irq);
	return ret;
}

int IRAM_ATTR __wrap_Cache_Invalidate_Addr(uint32_t map, uint32_t addr, uint32_t size)
{
	return cache_locked(__real_Cache_Invalidate_Addr, map, addr, size);
}

int IRAM_ATTR __wrap_Cache_WriteBack_Addr(uint32_t map, uint32_t addr, uint32_t size)
{
	return cache_locked(__real_Cache_WriteBack_Addr, map, addr, size);
}

static bool flash_request_valid(uint32_t cmd, uint32_t addr, uint32_t len)
{
	if (addr >= s_size || len > s_size - addr)
		return false;
	if (cmd == ESP_SHM_FLASH_ERASE)
		return addr % ESP_SHM_FLASH_BLOCK == 0 && len == ESP_SHM_FLASH_BLOCK;
	return (cmd == ESP_SHM_FLASH_PROGRAM || cmd == ESP_SHM_FLASH_READ) &&
	       len <= ESP_SHM_FLASH_DATA_SIZE &&
	       addr % ESP_SHM_FLASH_SECTOR + len <= ESP_SHM_FLASH_SECTOR;
}

/* Returns true when it completed a request, which Linux waits for. */
static bool shm_flash_service(void)
{
	uint32_t cmd = __atomic_load_n(flash_word(ESP_SHM_FLASH_CMD_OFF), __ATOMIC_ACQUIRE);
	uint32_t addr = *flash_word(ESP_SHM_FLASH_ADDR_OFF);
	uint32_t len = *flash_word(ESP_SHM_FLASH_LEN_OFF);
	esp_err_t err;

	if (!cmd)
		return false;

	if (!flash_request_valid(cmd, addr, len))
		err = ESP_ERR_INVALID_ARG;
	else
		err = flash_op(cmd, addr, len);
	if (err != ESP_OK)
		ESP_LOGE(TAG, "command %u at 0x%x: %s", (unsigned)cmd, (unsigned)addr,
			 esp_err_to_name(err));
	*flash_word(ESP_SHM_FLASH_STATUS_OFF) = err;
	__atomic_store_n(flash_word(ESP_SHM_FLASH_CMD_OFF), 0, __ATOMIC_RELEASE);
	return true;
}

/* Its own task: an erase in the receive task would stop all Linux frames. */
static void flash_task(void *arg)
{
	for (;;) {
		xSemaphoreTake(s_kick, portMAX_DELAY);
		if (shm_flash_service())
			s_done();
	}
}

/* The priority of the receive task, so that the two share the CPU. */
static bool flash_task_start(void (*done)(void))
{
	s_done = done;
	s_kick = xSemaphoreCreateBinary();
	if (s_kick && xTaskCreate(flash_task, "shm_flash", TASK_DEFAULT_STACK_SIZE,
				  NULL, TASK_DEFAULT_PRIO, NULL) == pdPASS)
		return true;
	ESP_LOGE(TAG, "no mailbox task: Linux gets no flash window");
	if (s_kick)
		vSemaphoreDelete(s_kick);
	s_kick = NULL;
	return false;
}

void shm_flash_kick(void)
{
	if (s_kick)
		xSemaphoreGive(s_kick);
}

void shm_flash_init(void (*done)(void))
{
	const esp_partition_t *root = esp_partition_find_first(ESP_PARTITION_TYPE_DATA,
							      S31_LINUX_PARTITION_SUBTYPE, "rootfs");
	const esp_partition_t *data = esp_partition_find_first(ESP_PARTITION_TYPE_DATA,
							      S31_LINUX_PARTITION_SUBTYPE, "data");

	const void *map = NULL;
	uint32_t map_size = 0;
	spi_flash_mmap_handle_t handle;

	disable_bus_timeouts();
	s_base = 0;
	s_size = 0;
	if (root && data && data->address == root->address + root->size)
		map_size = MIN(root->size + data->size, MAP_END - root->address);
	if (map_size &&
	    spi_flash_mmap(root->address, map_size,
			   SPI_FLASH_MMAP_DATA, &map, &handle) == ESP_OK) {
		if (flash_task_start(done)) {
			s_base = root->address;
			s_size = root->size + data->size;
		} else {
			spi_flash_munmap(handle);
			map = NULL;
			map_size = 0;
		}
	}
	*flash_word(ESP_SHM_FLASH_MAP_OFF) = (uint32_t)map;
	*flash_word(ESP_SHM_FLASH_MAP_SIZE_OFF) = map_size;
	*flash_word(ESP_SHM_FLASH_SIZE_OFF) = s_size;
}

