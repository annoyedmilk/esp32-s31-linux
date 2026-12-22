// SPDX-License-Identifier: GPL-2.0-only
/*
 * ESP-Hosted transport for the ESP32-S31 when this Linux runs on hart 1 and
 * the ESP-Hosted firmware runs on hart 0 of the same chip.  The frames go
 * through two byte rings in internal SRAM, and the cross-core interrupts are
 * the doorbells.  The frames are the frames of the USB transport, so the
 * driver core sees a USB transport.  esp32s31-hosted-shm.h has the layout.
 */

#include <linux/interrupt.h>
#include <linux/io.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/platform_device.h>
#include <linux/skbuff.h>
#include <linux/workqueue.h>

#include "esp_if.h"
#include "esp_api.h"
#include "esp_transport_backend.h"
#include "esp_transport_tx.h"
#include "esp32s31-hosted-shm.h"
#include "esp_shm_flash.h"

/* Frames that wait for ring space: stop the net queues, wake them, drop. */
#define ESP_SHM_TX_PAUSE	64
#define ESP_SHM_TX_RESUME	16
#define ESP_SHM_TX_QUEUE_MAX	256

/* Doorbell registers: FROM_CPU_1 to the firmware, FROM_CPU_2 to Linux. */
#define ESP_SHM_DOORBELL_TO_FW	0x0
#define ESP_SHM_DOORBELL_TO_HOST	0x4

struct esp_shm_ring {
	u32 ctrl;
	u32 data;
	u32 size;
};

static const struct esp_shm_ring to_host = {
	ESP_SHM_TO_HOST_CTRL, ESP_SHM_TO_HOST_DATA, ESP_SHM_TO_HOST_SIZE
};
static const struct esp_shm_ring to_fw = {
	ESP_SHM_TO_FW_CTRL, ESP_SHM_TO_FW_DATA, ESP_SHM_TO_FW_SIZE
};

struct esp_shm_context {
	struct esp_adapter *adapter;
	struct device *dev;
	void __iomem *shm;
	void __iomem *doorbell;
	int irq;
	struct sk_buff_head tx_queue;
	struct work_struct tx_work;
	spinlock_t tx_lock;		/* running, tx_quiesced, tx_paused, tx_queue */
	struct esp_shm_flash *flash;
	bool running;
	bool tx_quiesced;
	bool tx_paused;
};

static const struct esp_if_ops esp_shm_if_ops;

/* The context of the adapter, if this transport is still bound to it. */
static struct esp_shm_context *esp_shm_context(struct esp_adapter *adapter)
{
	return esp_transport_context(adapter, ESP_IF_TYPE_USB, &esp_shm_if_ops);
}

static u32 shm_read32(struct esp_shm_context *ctx, u32 off)
{
	return ioread32(ctx->shm + off);
}

static void shm_write32(struct esp_shm_context *ctx, u32 off, u32 val)
{
	iowrite32(val, ctx->shm + off);
}

/* memcpy_toio() copies bytes on RV32: use words when src is aligned too. */
static void shm_copy_to(void __iomem *dst, const void *src, u32 len)
{
	const u32 *s = src;

	if (IS_ALIGNED((unsigned long)src, 4))
		for (; len >= 4; len -= 4, dst += 4)
			__raw_writel(*s++, dst);
	memcpy_toio(dst, s, len);
}

static void ring_copy_in(struct esp_shm_context *ctx,
			 const struct esp_shm_ring *r, u32 pos,
			 const void *src, u32 len)
{
	u32 off = pos & (r->size - 1);
	u32 first = min(len, r->size - off);

	shm_copy_to(ctx->shm + r->data + off, src, first);
	shm_copy_to(ctx->shm + r->data, src + first, len - first);
}

/* memcpy_fromio() stores each word as bytes on RV32; both sides are aligned. */
static void shm_copy_from(void *dst, const void __iomem *src, u32 len)
{
	u32 *d = dst;

	for (; len >= 4; len -= 4, src += 4)
		*d++ = __raw_readl(src);
	memcpy_fromio(d, src, len);
}

static void ring_copy_out(struct esp_shm_context *ctx,
			  const struct esp_shm_ring *r, u32 pos,
			  void *dst, u32 len)
{
	u32 off = pos & (r->size - 1);
	u32 first = min(len, r->size - off);

	shm_copy_from(dst, ctx->shm + r->data + off, first);
	shm_copy_from(dst + first, ctx->shm + r->data, len - first);
}

static void esp_shm_ring_firmware(struct esp_shm_context *ctx)
{
	iowrite32(1, ctx->doorbell + ESP_SHM_DOORBELL_TO_FW);
}

/* Ask the firmware for a new boot event, as the USB READY replay does. */
static void esp_shm_request_ready_replay(struct esp_shm_context *ctx)
{
	u32 req = shm_read32(ctx, ESP_SHM_CTRL + ESP_SHM_HOST_REQ_OFF);

	shm_write32(ctx, ESP_SHM_CTRL + ESP_SHM_HOST_REQ_OFF,
		    req | ESP_SHM_REQ_READY_REPLAY);
	esp_shm_ring_firmware(ctx);
}

/* Add one frame.  *kick: the firmware had read all frames and can wait. */
static bool esp_shm_push(struct esp_shm_context *ctx, const struct sk_buff *skb,
			 bool *kick)
{
	u32 head = shm_read32(ctx, to_fw.ctrl + ESP_SHM_HEAD_OFF);
	u32 tail = shm_read32(ctx, to_fw.ctrl + ESP_SHM_TAIL_OFF);
	u32 need = ESP_SHM_RECORD_LEN(skb->len);
	u32 len = skb->len;

	if (need > to_fw.size - (head - tail))
		return false;

	ring_copy_in(ctx, &to_fw, head + 4, skb->data, len);
	ring_copy_in(ctx, &to_fw, head, &len, 4);
	/* The firmware reads head, then the frame. */
	wmb();
	shm_write32(ctx, to_fw.ctrl + ESP_SHM_HEAD_OFF, head + need);
	/* Store head before the load of tail; the firmware does the reverse. */
	mb();
	*kick |= shm_read32(ctx, to_fw.ctrl + ESP_SHM_TAIL_OFF) == head;
	return true;
}

/* Stop or wake the net queues.  Called with tx_lock held. */
static void esp_shm_tx_flow(struct esp_shm_context *ctx, bool pause)
{
	int i;

	if (ctx->tx_paused == pause)
		return;
	ctx->tx_paused = pause;
	for (i = 0; i < ESP_MAX_INTERFACE; i++) {
		if (pause)
			esp_tx_pause(ctx->adapter->priv[i]);
		else
			esp_tx_resume(ctx->adapter->priv[i]);
	}
}

/* Move the queued frames into the ring.  Called with tx_lock held. */
static void esp_shm_tx_flush(struct esp_shm_context *ctx)
{
	struct sk_buff *skb;
	bool kick = false;

	if (!ctx->running || ctx->tx_quiesced)
		return;

	while ((skb = skb_peek(&ctx->tx_queue))) {
		/* Wait flag before the second try: freed space is not missed. */
		if (!esp_shm_push(ctx, skb, &kick)) {
			shm_write32(ctx, to_fw.ctrl + ESP_SHM_WAIT_OFF, 1);
			/* The flag before the second read of the ring index. */
			mb();
			if (!esp_shm_push(ctx, skb, &kick))
				break;
		}
		__skb_unlink(skb, &ctx->tx_queue);
		dev_kfree_skb_any(skb);
	}

	if (skb_queue_len(&ctx->tx_queue) <= ESP_SHM_TX_RESUME)
		esp_shm_tx_flow(ctx, false);
	if (kick)
		esp_shm_ring_firmware(ctx);
}

/* The firmware freed space in the ring. */
static void esp_shm_tx_work(struct work_struct *work)
{
	struct esp_shm_context *ctx =
		container_of(work, struct esp_shm_context, tx_work);

	guard(spinlock_bh)(&ctx->tx_lock);
	esp_shm_tx_flush(ctx);
}

static void esp_shm_tx_purge(struct esp_shm_context *ctx)
{
	guard(spinlock_bh)(&ctx->tx_lock);
	__skb_queue_purge(&ctx->tx_queue);
}

static irqreturn_t esp_shm_irq(int irq, void *data)
{
	struct esp_shm_context *ctx = data;

	iowrite32(0, ctx->doorbell + ESP_SHM_DOORBELL_TO_HOST);
	esp_process_new_packet_intr(ctx->adapter);
	esp_shm_flash_wake(ctx->flash);
	if (!skb_queue_empty(&ctx->tx_queue))
		schedule_work(&ctx->tx_work);
	return IRQ_HANDLED;
}

static struct sk_buff *esp_shm_alloc_skb(u32 len)
{
	struct sk_buff *skb;
	u32 offset;

	/* As the USB transport: keep the headroom and align the data. */
	skb = netdev_alloc_skb(NULL, len + INTERFACE_HEADER_PADDING +
			       SKB_DATA_ADDR_ALIGNMENT);
	if (!skb)
		return NULL;

	skb_reserve(skb, INTERFACE_HEADER_PADDING);
	offset = ((unsigned long)skb->data) & (SKB_DATA_ADDR_ALIGNMENT - 1);
	if (offset)
		skb_reserve(skb, SKB_DATA_ADDR_ALIGNMENT - offset);
	return skb;
}

/* Give the space of the read frames back to the firmware. */
static void esp_shm_rx_done(struct esp_shm_context *ctx, u32 tail)
{
	/* Read the frames before the firmware can write over them. */
	mb();
	shm_write32(ctx, to_host.ctrl + ESP_SHM_TAIL_OFF, tail);
	/* Store tail before the loads of wait and head.  See esp_shm_push(). */
	mb();
	if (shm_read32(ctx, to_host.ctrl + ESP_SHM_WAIT_OFF)) {
		shm_write32(ctx, to_host.ctrl + ESP_SHM_WAIT_OFF, 0);
		esp_shm_ring_firmware(ctx);
	}
}

static struct sk_buff *esp_shm_read(struct esp_adapter *adapter)
{
	struct esp_shm_context *ctx = esp_shm_context(adapter);
	struct sk_buff *skb = NULL;
	u32 head, tail, len;

	if (!ctx || !ctx->running)
		return NULL;

	tail = shm_read32(ctx, to_host.ctrl + ESP_SHM_TAIL_OFF);
	while (!skb) {
		head = shm_read32(ctx, to_host.ctrl + ESP_SHM_HEAD_OFF);
		if (head == tail)
			return NULL;
		/* The firmware wrote the frame before head. */
		rmb();

		ring_copy_out(ctx, &to_host, tail, &len, 4);
		if (len < sizeof(struct esp_payload_header) ||
		    len > to_host.size ||
		    ESP_SHM_RECORD_LEN(len) > head - tail) {
			dev_err_ratelimited(ctx->dev, "bad frame length %u\n", len);
			esp_shm_rx_done(ctx, head);
			esp_schedule_transport_recovery(adapter);
			return NULL;
		}

		/* Without memory, drop the frame: no doorbell comes for it. */
		skb = esp_shm_alloc_skb(len);
		if (skb)
			ring_copy_out(ctx, &to_host, tail + 4, skb_put(skb, len), len);
		tail += ESP_SHM_RECORD_LEN(len);
		esp_shm_rx_done(ctx, tail);
	}
	return skb;
}

/* Queue a frame for the firmware; the caller frees it on an error. */
static int esp_shm_queue(struct esp_shm_context *ctx, struct sk_buff *skb)
{
	guard(spinlock_bh)(&ctx->tx_lock);
	if (!ctx->running || ctx->tx_quiesced)
		return -ENODEV;
	if (skb_queue_len(&ctx->tx_queue) >= ESP_SHM_TX_QUEUE_MAX)
		return -EBUSY;
	__skb_queue_tail(&ctx->tx_queue, skb);
	esp_shm_tx_flush(ctx);
	if (skb_queue_len(&ctx->tx_queue) >= ESP_SHM_TX_PAUSE)
		esp_shm_tx_flow(ctx, true);
	return 0;
}

static int esp_shm_write(struct esp_adapter *adapter, struct sk_buff *skb)
{
	struct esp_shm_context *ctx = esp_shm_context(adapter);
	int ret = 0;

	if (!skb)
		return -EINVAL;
	if (!ctx)
		ret = -ENODEV;
	else if (skb->len > adapter->tx_aggr_size)
		ret = -EMSGSIZE;
	else if (skb_is_nonlinear(skb) && skb_linearize(skb))
		ret = -ENOMEM;
	if (ret) {
		dev_kfree_skb_any(skb);
		return ret;
	}

	ret = esp_shm_queue(ctx, skb);
	if (ret)
		dev_kfree_skb_any(skb);
	return ret;
}

static void esp_shm_set_tx_quiesced(struct esp_shm_context *ctx, bool quiesced)
{
	guard(spinlock_bh)(&ctx->tx_lock);
	ctx->tx_quiesced = quiesced;
}

/* A "firmware reset" is a new boot event: drop the old session's frames. */
static int esp_shm_quiesce_for_fw_reset(struct esp_adapter *adapter)
{
	struct esp_shm_context *ctx = esp_shm_context(adapter);

	if (!ctx)
		return -ENODEV;
	esp_shm_set_tx_quiesced(ctx, true);
	cancel_work_sync(&ctx->tx_work);
	esp_shm_tx_purge(ctx);
	return 0;
}

static int esp_shm_reinit_after_fw_reset(struct esp_adapter *adapter)
{
	struct esp_shm_context *ctx = esp_shm_context(adapter);

	if (!ctx || !ctx->running)
		return -ENODEV;
	esp_shm_set_tx_quiesced(ctx, false);
	schedule_work(&ctx->tx_work);
	return 0;
}

static int esp_shm_recover_transport(struct esp_adapter *adapter)
{
	struct esp_shm_context *ctx = esp_shm_context(adapter);
	u32 generation = atomic_read(&adapter->fw_recovery_gen);

	if (!ctx || !ctx->running)
		return -ENODEV;
	/*
	 * As on USB, but only the generation check has an effect: the boot
	 * event has no nonce (shm_slave_api.c), so the core admits it.
	 */
	if (!esp_expect_boot_replay(adapter, generation))
		return -EAGAIN;
	esp_shm_request_ready_replay(ctx);
	return 0;
}

/*
 * The firmware cannot restart without Linux: hart 0 and hart 1 share the
 * chip.  A "reset" asks for a new boot event.  It has no boot nonce
 * (shm_slave_api.c), so the core takes it as a new incarnation, also
 * after a reset request.
 */
static int esp_shm_reset_target(struct esp_adapter *adapter, u32 attempt_id)
{
	struct esp_shm_context *ctx = esp_shm_context(adapter);
	unsigned long flags;

	if (!ctx || !READ_ONCE(ctx->running) ||
	    test_bit(ESP_TRANSPORT_REMOVING, &adapter->state_flags) ||
	    test_bit(ESP_DRIVER_UNLOADING, &adapter->state_flags))
		return -ENODEV;
	spin_lock_irqsave(&adapter->fw_recovery_lock, flags);
	if (!esp_reset_attempt_current_locked(adapter, attempt_id)) {
		spin_unlock_irqrestore(&adapter->fw_recovery_lock, flags);
		return -EAGAIN;
	}
	spin_unlock_irqrestore(&adapter->fw_recovery_lock, flags);
	esp_shm_request_ready_replay(ctx);
	esp_complete_reset_attempt(adapter, attempt_id, 0);
	return 0;
}

/* An HCI or RCP stream closed: drop its frames that wait for ring space. */
static void esp_shm_flush_if_traffic(struct esp_adapter *adapter, u8 if_type)
{
	struct esp_shm_context *ctx = esp_shm_context(adapter);
	struct sk_buff_head discard;

	if (!ctx)
		return;
	skb_queue_head_init(&discard);
	scoped_guard(spinlock_bh, &ctx->tx_lock) {
		esp_queue_extract_if(&ctx->tx_queue, &discard, if_type, NULL, NULL);
		if (skb_queue_len(&ctx->tx_queue) <= ESP_SHM_TX_RESUME)
			esp_shm_tx_flow(ctx, false);
	}
	/* RCP destructors wake userspace: run them without the lock. */
	skb_queue_purge(&discard);
}

static const struct esp_if_ops esp_shm_if_ops = {
	.name = "esp32s31-shm",
	.chipset_mask = BIT_ULL(ESP_FIRMWARE_CHIP_ESP32S31),
	/* The firmware uses the frames and capabilities of its USB transport. */
	.wlan_cap = ESP_WLAN_USB_SUPPORT,
	/* The BOOT event gives the real size: the space for one frame. */
	.tx_aggregate_max = ESP_USB_TX_AGGR_SIZE_MAX,
	.tx_aggregate_align = ESP_TX_AGGR_SIZE_ALIGN,
	.reset_target = esp_shm_reset_target,
	.read = esp_shm_read,
	.write = esp_shm_write,
	.alloc_skb = esp_shm_alloc_skb,
	.quiesce_for_fw_reset = esp_shm_quiesce_for_fw_reset,
	.reinit_after_fw_reset = esp_shm_reinit_after_fw_reset,
	.recover_transport = esp_shm_recover_transport,
	.flush_if_traffic = esp_shm_flush_if_traffic,
};

/* Stop the datapath: no frame goes to or comes from the rings after this. */
static void esp_shm_quiesce(struct esp_shm_context *ctx)
{
	scoped_guard(spinlock_bh, &ctx->tx_lock) {
		ctx->tx_quiesced = true;
		ctx->running = false;
	}
	cancel_work_sync(&ctx->tx_work);
	esp_shm_tx_purge(ctx);
}

/* Probe rollback and remove: the same order as the USB transport. */
static void esp_shm_release(struct esp_shm_context *ctx)
{
	struct esp_adapter *adapter = ctx->adapter;
	bool published = adapter && READ_ONCE(adapter->if_context) == ctx;

	if (published) {
		esp_mark_transport_removing(adapter);
		esp_stop_adapter_control_work(adapter);
	}
	/* The handler uses the adapter and the mailbox: free the IRQ first. */
	if (ctx->irq > 0)
		devm_free_irq(ctx->dev, ctx->irq, ctx);
	esp_shm_flash_remove(ctx->flash);
	ctx->flash = NULL;
	esp_shm_quiesce(ctx);
	if (published) {
		esp_drain_adapter_work(adapter);
		esp_remove_card(adapter, false);
	}
	esp_free_binding_adapter(adapter);
	ctx->adapter = NULL;
}

static int esp_shm_probe(struct platform_device *pdev)
{
	struct device *dev = &pdev->dev;
	struct esp_adapter *adapter;
	struct esp_shm_context *ctx;
	int irq, ret;

	ctx = devm_kzalloc(dev, sizeof(*ctx), GFP_KERNEL);
	if (!ctx)
		return -ENOMEM;

	ctx->shm = devm_platform_ioremap_resource_byname(pdev, "shm");
	if (IS_ERR(ctx->shm))
		return PTR_ERR(ctx->shm);
	ctx->doorbell = devm_platform_ioremap_resource_byname(pdev, "doorbell");
	if (IS_ERR(ctx->doorbell))
		return PTR_ERR(ctx->doorbell);
	irq = platform_get_irq(pdev, 0);
	if (irq < 0)
		return irq;

	if (shm_read32(ctx, ESP_SHM_CTRL + ESP_SHM_MAGIC_OFF) != ESP_SHM_MAGIC ||
	    shm_read32(ctx, ESP_SHM_CTRL + ESP_SHM_VERSION_OFF) != ESP_SHM_VERSION) {
		dev_err(dev, "no ESP-Hosted firmware with shared-memory transport\n");
		return -ENODEV;
	}

	ctx->dev = dev;
	skb_queue_head_init(&ctx->tx_queue);
	spin_lock_init(&ctx->tx_lock);
	INIT_WORK(&ctx->tx_work, esp_shm_tx_work);

	/* The wire protocol is the one of USB; one chip, so no serial number. */
	adapter = esp_alloc_binding_adapter(ESP_IF_TYPE_USB, dev_name(dev), NULL);
	if (!adapter)
		return -ENOMEM;
	ctx->adapter = adapter;
	if (adapter->if_context) {
		ret = -EBUSY;
		goto fail;
	}

	/* Enabled after the transport is published. */
	ret = devm_request_irq(dev, irq, esp_shm_irq, IRQF_NO_AUTOEN,
			       dev_name(dev), ctx);
	if (ret)
		goto fail;
	ctx->irq = irq;

	esp_publish_transport(adapter, ESP_IF_TYPE_USB, &esp_shm_if_ops, ctx);
	adapter->dev = dev;
	ret = esp_register_device_identity(adapter);
	if (ret) {
		dev_err(dev, "cannot publish the Hosted sysfs identity: %d\n", ret);
		goto fail;
	}
	clear_bit(ESP_TRANSPORT_REMOVING, &adapter->state_flags);
	clear_bit(ESP_CLEANUP_IN_PROGRESS, &adapter->state_flags);
	atomic_set(&adapter->state, ESP_CONTEXT_RX_READY);
	scoped_guard(spinlock_bh, &ctx->tx_lock)
		ctx->running = true;
	platform_set_drvdata(pdev, ctx);
	enable_irq(irq);

	/* The boot event is in the ring; else the watchdog asks for one. */
	esp_process_new_packet_intr(adapter);
	ctx->flash = esp_shm_flash_probe(dev, ctx->shm, ctx->doorbell);
	esp_arm_fw_recovery_work(adapter, ESP_FW_RECOVERY_WATCHDOG_MS, false);
	dev_info(dev, "ESP32-S31 shared-memory transport bound\n");
	esp_binding_probe_complete(adapter);
	return 0;

fail:
	platform_set_drvdata(pdev, NULL);
	esp_shm_release(ctx);
	return ret;
}

static void esp_shm_remove(struct platform_device *pdev)
{
	struct esp_shm_context *ctx = platform_get_drvdata(pdev);

	platform_set_drvdata(pdev, NULL);
	if (!ctx)
		return;
	esp_prepare_adapter_for_remove(ctx->adapter);
	esp_shm_release(ctx);
}

static const struct of_device_id esp_shm_of_match[] = {
	{ .compatible = "esp,esp32s31-hosted-shm" },
	{ }
};
MODULE_DEVICE_TABLE(of, esp_shm_of_match);

static struct platform_driver esp_shm_driver = {
	.probe = esp_shm_probe,
	.remove = esp_shm_remove,
	.driver = {
		.name = "esp32s31-hosted-shm",
		.of_match_table = esp_shm_of_match,
		/* The root and Wi-Fi use it: an unbind would free the flash under UBI. */
		.suppress_bind_attrs = true,
	},
};

int esp_shm_init_interface_layer(u32 speed)
{
	(void)speed;
	return platform_driver_register(&esp_shm_driver);
}

void esp_shm_deinit_interface_layer(void)
{
	platform_driver_unregister(&esp_shm_driver);
}
