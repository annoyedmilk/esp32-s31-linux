# ESP32-S31 internals

This document explains how Linux runs on the ESP32-S31, and why the port looks
the way it does. It's for developers who know the RISC-V Linux kernel and want
to understand this SoC.

The technical reference manual has no chapters yet for the parts that a kernel
needs first. So most of the facts here come from JTAG measurements on the
ESP32-S31-Korvo-1, and all of them are from chip revision v0.0.

- Unless the text says otherwise, the numbers are for 16 MB of flash and 16 MB
  of PSRAM.
- A version after a number, such as (v1.0.0), is the release that it was
  measured with.
- "The module" is an ESP32-S31-WROOM module alone, without a board.

- The boards: [the builds](#the-builds), [add a board](#add-a-board),
  [official documents](#official-documents)
- The start: [the SoC](#the-soc-from-the-view-of-linux),
  [boot chain and memory](#boot-chain),
  [why Linux uses only hart 1](#why-linux-uses-only-hart-1)
- The CPU: [interrupts](#interrupts-the-clic),
  [cache and DMA](#cache-and-dma),
  [the instruction cache](#the-instruction-cache),
  [page blocks](#page-blocks), [the FPU](#the-fpu),
  [the Zc extensions](#the-zc-extensions), [protection](#protection)
- The devices: [radios](#radios), [USB](#usb),
  [the flash root](#the-flash-root-without-a-card)
- For reference: [silicon traps](#silicon-traps),
  [how the numbers are measured](#how-the-numbers-are-measured),
  [where to start reading](#where-to-start-reading)

## The builds

Each board is one file, `boards/<board>.dts`. It holds the device tree of the
board, and the settings of the build in a comment at the top.
`boards/esp32s31.dts` explains the settings.

Each variant of a board is a build with its own zip. `scripts/matrix.sh` makes
the list of builds for the Makefile, the scripts and the workflows.
`scripts/matrix.sh check` finds errors in the settings.

The boards share four root file systems, each with its own kernel: `flash`,
`sd`, `panel` and `usb` (`rootfs/*.conf`). Boards with the same root file system
differ only in the loader, OpenSBI and the device tree.

**The device tree** isn't in the kernel. `scripts/build-dtb.sh` compiles it with
the memory sizes and the command line from the settings. It's in the `opensbi`
partition at +0x30000. The loader copies it to `0x50E70000` and gives the
address to OpenSBI in `a1`, and OpenSBI passes it to the kernel.

**The defconfigs** come from `scripts/mkdefconfigs.sh`. It merges
`defconfig/common.fragment`, the fragment of the root (`flashroot.fragment` or
`diskroot.fragment`) and the fragment of the root file system. Put each setting
in one fragment only: the merge fails when it's in two. git ignores the
defconfigs.

**The packages** of each root file system are in
[usage.md](usage.md#programs). `common.fragment` is the base. It keeps the
network, security and Bluetooth stack the same on all boards. The disk boards
have a lot of space, but the flash has only 8 MiB for the root.

**The kernels** start from `linux.config`, which is the config of `panel`. The
other three add `linux-headless.fragment` and then their own fragment. They
differ like this:

| Root file system | Kernel |
| --- | --- |
| `flash` | The flash window as MTD, squashfs and UBIFS, USB as a device; no card |
| `sd` | The card, USB as a device |
| `panel` | The LCD, touch, the card, USB as a host with keyboards and Ethernet adapters, the RTC; the only kernel with modules |
| `usb` | The USB stick, Gigabit Ethernet; no card |

## Add a board

To add a board, you write one file. CI then builds the new board, and you don't
have to change the workflows.

1. Copy the file of a similar board in `boards/`, and change its settings and
   its device tree. The build gets the name of the file. If the board has more
   than one variant (`VARIANTS`), the variant comes after the name.
2. Run `scripts/matrix.sh check` to check the settings.
3. Run `scripts/matrix.sh readme` to write the table in the two READMEs.
4. Run `make build BOARD=<build>` and `make flash BOARD=<build>`.

You have to do more only if your board has hardware that no other board has yet:

- **If it has a new chip:** Add the driver to the kernel fragment of the root
  file system (`br2-external/board/esp32s31/linux-*.fragment`).
- **If it has an RGB panel with other data pins, or with another size than
  800x480:** Change `bootloader/main/display.c`, `panel.dtsi` and the memory
  map.

## Official documents

These documents describe the chip and the boards. The reference manual is still
a pre-release. Where it has no chapter yet, use the register headers of ESP-IDF.

| Document | What it has for this port |
| --- | --- |
| [Technical reference manual](https://documentation.espressif.com/esp32-s31_technical_reference_manual_en.pdf), pre-release v0.2 | The memory map, UART, I2C, RMT, USB Serial/JTAG, LCD_CAM, GDMA, timers and watchdogs. Not there yet: the CPU, the interrupt matrix, reset and clock, the GPIO matrix, permission control, USB OTG, Ethernet and SD/MMC |
| [Chip datasheet](https://documentation.espressif.com/esp32-s31_datasheet_en.pdf), [errata](https://documentation.espressif.com/esp-chip-errata/en/latest/esp32s31/index.html) | The caches, the pins; the errata of v0.0 (v0.5 of the document lists eight). Only RMT-897 concerns this port, and the LED driver avoids it |
| Module datasheets: [WROOM-1](https://documentation.espressif.com/esp32-s31-wroom-1_wroom-1u_datasheet_en.pdf), [WROOM-3](https://documentation.espressif.com/esp32-s31-wroom-3_wroom-3u_datasheet_en.pdf) | The memory sizes and the pads |
| [Hardware design guidelines](https://documentation.espressif.com/esp-hardware-design-guidelines/en/latest/esp32s31/index.html) | The strapping pins, the flash, the supplies |
| ESP-IDF, `components/soc/esp32s31/register/soc/` | The registers and fields of all blocks, including those that the manual doesn't have yet |

You find the schematics and the pins of the boards here:

| Board | Source |
| --- | --- |
| Korvo-1, Function-CoreBoard-1 | User guides of Espressif: [Korvo-1](https://documentation.espressif.com/esp-dev-kits/en/latest/esp32s31/esp32-s31-korvo-1/index.html), [Function-CoreBoard-1](https://documentation.espressif.com/esp-dev-kits/en/latest/esp32s31/esp32-s31-function-coreboard-1/index.html) |
| Waveshare ESP32-S31-Zero | [waveshareteam/ESP32-S31-Zero](https://github.com/waveshareteam/ESP32-S31-Zero) |
| Waveshare ESP32-S31-Touch-LCD-4.3C | [waveshareteam/ESP32-S31-Touch-LCD-4.3C](https://github.com/waveshareteam/ESP32-S31-Touch-LCD-4.3C) |
| Unexpected Maker FeatherS31[D] | [UnexpectedMaker/um-series-d](https://github.com/UnexpectedMaker/um-series-d) (schematic revision P3) |
| WeAct Studio ESP32-S31-A | [WeActStudio/WeActStudio.ESP32S31-A](https://github.com/WeActStudio/WeActStudio.ESP32S31-A) |

## The SoC from the view of Linux

This table shows what the kernel finds on the chip. Three things differ from
what you may expect of a RISC-V SoC: the interrupt controller, the cache
maintenance and the FPU.

| Item | Value |
| --- | --- |
| Harts | 2 × RV32 at 320 MHz: `rv32imafc` + Zba/Zbb/Zbs, Zc*, vendor extensions. The kernel is compiled with Zba/Zbb/Zbs (`patches/0018`). |
| Privilege modes | M, S, U. Sv32 MMU. |
| FPU | F only, no D. Linux supports an FPU only with D, so the FPU stays off. Floating point still works, only slower, because the userspace does it in software (soft-float). See "The FPU". |
| I-cache | 32 KiB for each hart, 2-way, 64-byte lines: 256 sets, address bits 13:6 select the set. See "The instruction cache". |
| D-cache | 64 KiB for the two harts, 2-way, 64-byte lines |
| Cache maintenance | No Zicbom. A cache controller with a "sync engine" (MMIO). |
| Interrupts | CLIC only. The standard `sie`/`sip` CSRs don't exist. |
| Internal SRAM | 512 KiB at `0x2F000000`. The harts access it without the I-cache and the D-cache. |
| PSRAM | 16 or 32 MiB octal, cached. The loader maps it at `0x50000000` with the MMU of the PSRAM controller. Linux uses it as RAM. An uncached alias is at `0xC0000000`. |
| Flash | 16 or 32 MB NOR. The MMU of the flash controller maps the first 16 MB; the mailbox reads the rest (`shm_flash.c`). |

## Boot chain

The chip starts on hart 0 with ESP-IDF code. Hart 0 loads everything into PSRAM,
starts the radios and then releases hart 1, which runs OpenSBI and Linux.

```text
ROM -> ESP-IDF 2nd stage -> loader (hart 0) -> OpenSBI (hart 1, M) -> Linux (hart 1, S)
```

1. The ESP-IDF second-stage bootloader starts the loader application
   (`bootloader/main/`) on hart 0.
2. The loader starts PSRAM. It copies OpenSBI 1.9 (`fw_jump`), the device tree
   and the kernel `Image` from the flash to PSRAM. It checks the size and the
   CRC32 of the kernel with a manifest at the end of the kernel partition.
   It also finds the size of the PSRAM.
3. If the board has a panel, the loader starts the LCD (`display.c`). It also
   starts Wi-Fi, Bluetooth and the IEEE 802.15.4 RCP (radio co-processor, the
   radio side of Thread).
4. The loader writes the D-cache back, sets the PMA of hart 1 for PSRAM and
   releases hart 1 at the OpenSBI entry. Then it locks hart 0 out of PSRAM
   and the DMA pool with PMP.
5. Hart 0 stays in the loader, which is now the ESP-Hosted radio firmware.
6. OpenSBI writes the size of the PSRAM to the device tree. It sets up the CLIC,
   the timer, PMP, APM (the access permission control of the bus) and the SBI
   extensions. Then it jumps to the kernel in S-mode.
7. The kernel takes its command line from the device tree. The command line also
   names the root (`rootfs/*.conf`):
   - on a card, `/dev/mmcblk0p2` (ext4)
   - on a USB stick, p2 of the stick with the disk signature `0x45533331`
   - in the flash, the squashfs with a UBIFS overlay

### Memory map

These are the fixed addresses that Linux, OpenSBI and the firmware on hart 0
share. If you change one of them, change it in every place: the loader
(`main.c`, `display.c`) and OpenSBI (`platform.c`) keep their own copies of
these numbers, and the device trees must agree with them.

| Address | Size | Use |
| --- | --- | --- |
| `0x2F040000` | 56 KiB | Coherent DMA pool for Linux (`shared-dma-pool`) |
| `0x2F04E000` | 8 KiB | Trap code of Linux (`CONFIG_RISCV_TRAP_SRAM`), see "The instruction cache" |
| `0x2F050000` | 52 KiB | Shared block: requests, flash mailbox, ESP-Hosted rings |
| `0x2F079000` | 4 KiB | LCD DMA descriptor ring (boards with a panel) |
| `0x50000000` | 14 MiB 480 KiB | Linux RAM, from the kernel image |
| `0x50E70000` | 32 KiB | The device tree at boot, in the Linux RAM above |
| `0x50E78000` | 32 KiB | Crash log (pstore, reserved, no-map); Linux writes it at `0xC0E78000` |
| `0x50E80000` | 256 KiB | Heap of the radio firmware on hart 0 (reserved, no-map), see "Internal SRAM" |
| `0x50EC0000` | 252 KiB | Linux RAM |
| `0x50EFF000` | 4 KiB | Guard page below OpenSBI (reserved, no-map, see Protection) |
| `0x50F00000` | 192 KiB | OpenSBI (reserved, no-map): 128 KiB code, 64 KiB data, heap and stack |
| `0x50F30000` | 64 KiB | Linux RAM |
| `0x50F40000` | 768 KiB | LCD frame buffer (boards with a panel: reserved, no-map, uncached; other boards: Linux RAM) |
| `0x51000000` | 16 MiB | Linux RAM, only with 32 MB of PSRAM |

### Where the PSRAM goes

Of the 16 MiB of PSRAM, Linux reports 10716 KiB as MemTotal on the Korvo-1. This
table shows where the rest goes. It was measured at v0.10.0, idle, with Wi-Fi
connected. The numbers come from `/proc/iomem`, `/proc/meminfo` and the boot
log, because the kernel has no debugfs and so no `memblock/reserved`.

| Part | KiB | Owner and use |
| --- | --- | --- |
| Kernel image after boot | 4219 | code 3401, rodata 542, data 184, bss 87; the 188 KiB of init code are freed |
| Early kernel allocations | 229 | `struct page` for each page, the device tree, per-CPU data, the first page; the rest of 16 MiB |
| Heap of the firmware on hart 0 | 256 | no-map; the loader reports 254 KiB of it free at idle |
| Guard page below OpenSBI | 4 | no-map, the APM trap (see Protection) |
| OpenSBI | 192 | no-map: 128 KiB code (120.6 KiB used), 64 KiB data (52 KiB used, of it a heap of 36 KiB with 10 KiB used) |
| Frame buffer | 768 | no-map, uncached; 800 × 480 × 2 = 750 KiB used |
| MemTotal | 10716 | Linux |

Since v0.11.0, the crash log takes 32 KiB more (see "The crash log").

Boards without a panel use the frame buffer area as RAM, and their kernel image
has a different size. They have up to about 11.6 MiB.

No board has CMA. The coherent DMA pool, the trap code and the ESP-Hosted rings
are in the internal SRAM, not in the PSRAM.

This is how Linux uses its MemTotal at idle, after
`echo 3 > /proc/sys/vm/drop_caches`:

| Part | KiB |
| --- | --- |
| Free | 2364 |
| Page cache | 2316 |
| Slab | 2020 |
| Process memory | 1124 |
| Kernel stacks | 408 |
| Page tables | 332 |

### zram

Linux swaps to compressed RAM (zram). These are the settings that the port uses,
and the reasons for them.

- **zsmalloc uses zspages of at most 4 pages** (`CONFIG_ZSMALLOC_CHAIN_SIZE`, 8
  by default). zsmalloc keeps a partly filled page set for each of its size
  classes. With few objects, most of these sets are almost empty, and
  compaction doesn't change that. With the default, zram took 2813 KiB of RAM
  for 3187 KiB of swapped pages that compress to 1116 KiB. One run each:

  | | 8 pages | 4 pages |
  | --- | --- | --- |
  | RAM of zram, at idle | 2813 KiB for 3187 KiB | 1552 KiB for 2830 KiB |
  | MemAvailable, at idle | 2344 KiB | 3288 KiB |
  | RAM of zram, with 2 MB of file data | 3838 KiB for 5890 KiB | 2642 KiB for 5538 KiB |

- **zram compresses with lz4, not zstd.** The zstd backend adds 229 KiB to the
  Image of the Korvo-1, and Linux never gets that RAM back.
- **`vm.page-cluster` stays at 3** (8 pages of swap readahead). With 0, a load
  that read more pages than fit in RAM, in order, took about 25 % longer on
  the module and 50 % longer on the Korvo-1. In a random order, it was the same
  (v1.0.0).

### The crash log

After a crash, you can read the last kernel messages: ramoops keeps them in
PSRAM over the restart, and `S11pstore` copies them to a file at the next boot.

- **A software reset keeps the PSRAM.** A pattern written through the uncached
  alias was still there after `reboot`. The pstore records were still there
  after a panic reboot, and after a reboot of the soft watchdog. Nothing in the
  boot chain tests or clears the PSRAM (`CONFIG_SPIRAM_MEMTEST` is off).
- **A power-on reset clears it** (`rst:0x1`). The reset button and the RTS line
  of the console bridge cause such a reset. The words came back with bits lost.
- **The records are uncached.** The reset of OpenSBI (`LP_SYS_SW_RST`) doesn't
  write the D-cache back, so a record in a dirty line would be lost. The
  device tree reserves `0x50E78000` (32 KiB, no-map) and gives ramoops the
  uncached alias `0xC0E78000`.
- **There are two records of 16 KiB:** the console record and one panic record.
  With 8 KiB, the header and the 8 KiB log didn't fit, and the last line was
  cut.
- **`S11pstore` copies the records only after a crash.** Each software reboot
  keeps the console record. So the script copies only if there's a panic
  record, or if the console record ends with the reboot of the soft watchdog.
  The records go to `crash/` on p1 of the disk, or to `/root/crash/` if the root
  is in the flash. Then the script removes them.
- **After a hang of user space, you don't get the full log.** The console record
  has the warnings and `softdog: Initiating system reboot`. The rest is missing
  because after the boot, the consoles take only warnings (`S99banner.sh`).
  `softdog.soft_panic=1` would turn a hang into a panic, with a full panic
  record and the red LED, but 10 s later. The boards keep 0.

### Internal SRAM

Linux and the radio firmware share the 512 KiB of HP SRAM
(`0x2F000000`-`0x2F080000`), and the firmware needs most of it. This table was
measured on the Korvo-1 with Wi-Fi, Bluetooth and the IEEE 802.15.4 RCP, at
v0.9.0. The numbers change with the firmware.

| Use | Size |
| --- | --- |
| Loader and ESP-Hosted firmware, static (`.text`, `.data`, `.bss`) | 178 KiB |
| Linux: DMA pool, trap code and shared block (`0x2F040000`-`0x2F05D000`) | 116 KiB |
| LCD descriptor ring and reserved blocks | 8 KiB |
| ESP-IDF heap in HP SRAM | 210 KiB |

- **The loader** is built with `-Os`, and without the light-sleep code of
  Wi-Fi in IRAM. Without the RCP, its static part is 156 KiB.
- **The heap** also has 32 KiB of LP SRAM, and 256 KiB of PSRAM at
  `0x50E80000`. The loader adds the PSRAM with the capabilities of `esp_psram`,
  so it's neither DMA memory nor internal memory. An allocation goes there when
  the internal heap is full, or when it asks for `MALLOC_CAP_SPIRAM`.
- **Bluetooth** takes the most of the controllers: 42 KiB of code in SRAM and
  61 KiB of heap (v0.4.0).
- **The RCP** takes 49 KiB of the internal heap. With it, 70 KiB are free when
  hart 1 starts. Without it, 117 KiB are free.
- **The free heap** was 35.9 KiB at its minimum. This was during iperf3 with a
  BLE scan and a BR/EDR inquiry, and with 32 dynamic Wi-Fi buffers in each
  direction (v0.4.0).

## Why Linux uses only hart 1

Linux runs on one hart because the radios need the other one.

The Wi-Fi, Bluetooth and 802.15.4 radios need the ESP-IDF libraries. These
libraries are binary, run in M-mode and use FreeRTOS. So hart 0 keeps a small
ESP-IDF application, the ESP-Hosted firmware, which owns the radios. Linux talks
to it through shared SRAM (see "Radios"). The price is a uniprocessor Linux.

## Interrupts: the CLIC

The hart has only a CLIC (Core-Local Interrupt Controller). There is no PLIC,
and the S-mode interrupt CSRs (`sie`, `sip`) are illegal instructions. This
section covers the CLIC registers, the driver and the traps.

The Interrupt Matrix connects the SoC interrupt sources to the 32 external CLIC
inputs (IDs 16 to 47). Each hart sees its own CLIC registers at the same
address. The registers of the other hart are at `+0x10000`.

| Window | Address |
| --- | --- |
| M-mode configuration (`cliccfg`) | `0x10800000` |
| M-mode per-input registers (IP, IE, ATTR, CTL: 4 bytes per ID) | `0x10801000` |
| S-mode configuration | `0x10A00000` |
| S-mode per-input registers | `0x10A01000` |

The driver is `drivers/irqchip/irq-esp32s31-clic.c`. Interrupt specifiers have
three cells: `<CLIC ID, matrix source, type>`. The driver writes the Interrupt
Matrix route itself.

### What to watch out for in the CLIC

These traps cost the most time:

- **S-mode sees an input only after M-mode gives it away.** The MODE field of
  `clicintattr` must be S. Otherwise the S-mode window reads 0 and ignores
  writes, with no fault. OpenSBI gives inputs 16 to 47 to S-mode.
- **`cliccfg` is per hart, so write the full value.** The Linux hart doesn't
  run the ESP-IDF start code. The measured layout is `mnlbits` [3:0],
  `nmbits` [5:4], `snlbits` [19:16], `unlbits` [27:24]. The ESP-IDF header
  `clic_reg.h` shows an older layout. OpenSBI writes `0x23`. This means:
  - three machine level bits
  - `nmbits` = 2, so the MODE field selects M, S or U
  - no supervisor level bits, so all S-mode inputs have level 255
- **`sret` restores the interrupt level from `scause.spil`, but only when
  `scause` bit 31 is set.** With an exception-type `scause`, the level stays
  where it is.
- **`mret` from S-mode doesn't trap on this revision.** It changes only the
  machine level and leaves `sintstatus.SIL` high, which masks all S-mode
  interrupts.
- **Lower the level before the scheduler runs.** Only `sret` lowers the level.
  If a handler schedules another task while its level is still high, that task
  runs with interrupts masked. So the stock `handle_exception` (with the hunks
  of `linux/patches/0001`) does an `sret` to itself before `do_irq()`, with
  `spil` = 0. All handlers then run at the base level.
- **`scause` holds SPP and SPIE.** In CLIC mode, these bits of `scause` are
  aliases of the same bits in `sstatus`, so a write of `scause` changes them.
  If you write 0, `sret` returns in user mode.
- **Exceptions come to the same vector.** In CLIC mode, `stvec` catches
  exceptions and interrupts, so `handle_exception` is 64-byte aligned. It
  masks the CLIC bits out of `scause` before the usual exception handlers.

### GPIO interrupts

Linux and hart 0 share the GPIO block, so each side needs its own interrupt
lines. The block has four (matrix sources 61 to 64, `GPIO_INTR0` to
`GPIO_INTR3`), and each line covers all 62 pins.

Linux uses line 2 for GPIO0-31 (CLIC 39) and line 3 for GPIO32-61 (CLIC 40). A
bank without users then gives no interrupts, and lines 0 and 1 stay for hart 0.
ESP-IDF uses only line 0 today.

These are the registers:

- `GPIO_PINn` has the type of the pin (bits 9:7: rising, falling, both, low,
  high) and an enable bit for each line (bits 13 to 16).
- Each line has a status register for GPIO0-31 (`GPIO_INT_n`, `0xa4` + 4n) and
  one for GPIO32-61 (`0xb4` + 4n). They show the `STATUS` bits of the pins that
  enable that line.
- A write to `STATUS_W1TC` clears a pin.

The enable bits come from a test on the Korvo-1: bit 13 + n sets `GPIO_INT_n`,
and bit 17 sets nothing. `gpio_struct.h` of ESP-IDF agrees. In `gpio_ll.h`,
`GPIO_LL_INTR2_ENA` (`BIT(3)`) and `GPIO_LL_INTR3_ENA` (`BIT(4)`) are wrong for
this chip.

The driver (`pinctrl-esp32s31.c`) puts an irqchip on the gpio_chip, with one
chained handler for each bank. Edges use `handle_edge_irq`, and levels use
`handle_level_irq`. A held level fires again only after the handler returns, at
the rate of the consumer.

Debounce is the software debounce of gpiolib. The chip has glitch filters (8
channels in `GPIO_EXT`), but their window is at most 64 clocks of the IO MUX
(1.6 µs at 40 MHz). That's too short for a contact.

### Timer and IPI

The timer and the self-interrupt both need help on this chip: OpenSBI passes the
timer on to Linux, and the irqchip driver makes a software interrupt.

**The timer interrupt.** The machine timer is CLINT-like at `0x10000000`
(`mtime` at `+0xBFF8`, `mtimecmp` at `+0x4000`). A match is CLIC input 7
(M-mode). OpenSBI takes it and sets input 5, which is the S-mode timer ID.
`MIP.STIP` and `MIP.SSIP` aren't writable, so OpenSBI uses platform hooks for
them (`opensbi/patches/0005`, `0006`).

**The clock.** The `time` CSR is in the hardware. A read from user mode takes
approximately 2 CPU cycles and doesn't trap. `mtime` has the same rate when the
hart is idle and when it's busy: -17 ppm and +10 ppm against a host clock, with
a resolution of approximately 30 ppm. It also counts in WFI when
`CPU_WAIT_MODE_FORCE_ON` (`0x20586118`, bit 0) is cleared.

**The self-interrupt.** Even a uniprocessor kernel needs one, for `irq_work`.
Without it, the work waits for the next tick. With `NO_HZ_IDLE`, the kernel can
then deadlock when the only task that can run waits for the work. Tiny SRCU
does this when it replaces the boot console. CLIC input 1 accepts IP writes but
doesn't arbitrate on this revision. So the driver uses external input 16 as a
software interrupt (`patches/0003`).

## Cache and DMA

This is the part that differs most from other RISC-V SoCs. No bus master is
coherent: SD, USB, LCD and the GDMA don't snoop the D-cache. There is also no
Zicbom, so Linux maintains the caches through a cache controller.

### How the port handles DMA

- **Coherent allocations come from SRAM.** The CPU accesses SRAM without
  the D-cache. The 56 KiB `shared-dma-pool` at `0x2F040000` is the default
  for `dma_alloc_coherent()`.
- **Streaming DMA uses the sync engine** through
  `riscv_noncoherent_register_cache_ops()`. `setup_arch()` turns on
  non-coherent DMA early (`patches/0004`), because slab gets its alignment
  from `dma_get_cache_alignment()` before the initcalls. The SBI call is most
  of the cost of a sync: an empty call takes 1.9 µs, and the write-back of one
  frame takes 3.3 µs (v1.0.0). A sync in S-mode can save at most the 1.9 µs,
  and it would need the double write-back and the lock of the firmware (see
  below).
- **The frame buffer is uncached.** PSRAM is write-back. The LCD DMA reads the
  frame buffer from PSRAM with no cache maintenance, so OpenSBI makes that range
  uncached with two PMA entries. Write-through for all of PSRAM (bit 26 of the
  PMA cfg) also gives a correct picture, but then Linux is 2 to 10 times
  slower.

### The sync engine

The cache controller has a sync engine. It writes back or invalidates an address
range, one operation at a time, through global registers. OpenSBI programs it
for Linux. Linux asks through a vendor SBI extension (`0x09000612`, functions 1
to 4: invalidate, write back, write back and invalidate, I-cache sync). See
`drivers/cache/esp32s31-cache.c`.

- **Two masters that use it at the same time corrupt each other.** The firmware
  on hart 0 also uses it, through the ROM, when ESP-IDF invalidates the flash
  window after a program or erase for Linux. So OpenSBI and the firmware take a
  lock word in the shared block for each operation (`ESP_SHM_CACHE_LOCK_OFF`).
  The firmware wraps the two ROM functions with `--wrap`. The lock covers only
  the short engine operation, never the program or erase.
- **A write-back can lose part of the range.** This fault isn't in the errata
  document of Espressif. OpenSBI runs each write-back twice, as the ESP-IDF ROM
  patch does. A test of 360 write-backs didn't show the loss, but ESP-IDF marks
  the second one as necessary for this chip.

### New code and the I-cache

The I-cache refills from PSRAM, not from the D-cache, and `fence.i` doesn't
invalidate it. This matters each time that new code appears (module load,
`exec`, JIT):

- The new code can be in a dirty D-cache line.
- The I-cache keeps the old line until other code replaces it.

A measurement from user space shows the effect: a write, a flush with `fence.i`
and a call of the same address gave the old code in 292 of 300 runs.

So `local_flush_icache_all()` asks OpenSBI to write the D-cache back and to
invalidate the I-cache of the hart (`patches/0007`, vendor SBI function 4). For
a new user code page, `flush_icache_pte()` gives only the range of the folio
(same patch). A test that changes the code in a file page, maps it again and
calls it gets the new code. Without a new mapping, there is no sync, and the
test gets the old code.

### Uncached memory

Sv32 has no cacheability bits, so Linux can't make a usual mapping uncached. The
hardware has two other ways:

- **The cache-bypass alias of PSRAM** is at `0xC0000000` (the address plus
  `0x70000000`). It needs no PMA entry and works from S-mode. The port uses it
  only for the records of ramoops (see "The crash log").
- **Bit 27 of a PMA cfg** makes a range uncached at its usual address. The PMA
  entry with the lowest index has priority. The port uses this for the frame
  buffer.

An uncached word read takes approximately 120 CPU cycles, and a write
approximately 50.

Follow two rules when you use uncached memory:

- **Use a `fence` between the two addresses of a word.** A load through one
  address sees a store through the other address only after a `fence`.
- **Take a range out of the cache before you make it uncached.** Otherwise the
  write-back of an old dirty line overwrites newer uncached data. The loader
  writes back and invalidates the full cache before the handoff.

### Drivers that needed a change for this

- **SD (`dw_mmc`).** The PIO FIFO port doesn't work on this silicon. The driver
  must use the internal DMA (IDMAC). Its descriptor ring comes from the coherent
  DMA pool in internal SRAM, so the stock driver works.
- **USB (DWC2).** Buffer DMA works through the sync engine. Descriptor DMA stays
  off. The reset FIFO sizes are larger than the 896-word FIFO RAM, so the driver
  sets smaller ones (`patches/0002`). The DWC2 register window must include the
  FIFO windows at `0x1000 × (channel + 1)`.

## The instruction cache

The I-cache has only two ways, so the place of the hot code in memory decides
how fast the kernel runs. This section explains the effect, how to measure it,
and what the port does about it.

Each hart has a private I-cache of 32 KiB: 2 ways of 16 KiB, 64-byte lines, thus
256 sets. Address bits 13:6 select the set. These sources agree on the size:

- the datasheet (section 4.1.3.4)
- `MAX_L1_ICACHE_SIZE` in the ROM header `rom/cache.h`
- the reset value of `L1_ICACHE_CACHESIZE_CONF` (32K)
- a measurement on hart 1

The ESP-IDF option `CONFIG_CACHE_L1_ICACHE_SIZE` gives 16 KiB, which is wrong
for this chip.

### Three lines in one set

If a path runs three lines each time and all three have the same set, they evict
each other each time. A refill from PSRAM takes approximately 450 ns.

A syscall uses approximately 24 lines in 5 places of the kernel (`arch/`,
`kernel/`, `lib/`, the noinstr text and the entry code). A small change
elsewhere in the kernel moves these places against each other. In one build,
`handle_exception+0x80`, `task_active_pid_ns` and the out-of-line
`arch_exit_to_user_mode_prepare` had set 15. A `getpid()` then took 2.6 µs
instead of 1.2 µs, with 3.2 line fills for each call instead of 0.08.

**To measure it:** The cache controller counts hits, misses and fills for each
bus. S-mode can read the counters. OpenSBI or JTAG can sample them without a
change to the kernel image (the kernel has no `/dev/mem`).

- `0x2C000180`: enable and clear
- `0x2C000194` and up: IBUS1, the I-cache of hart 1
- `0x2C0001D8` and up: DBUS1

### The trap code in SRAM

Code in internal SRAM uses no line of the I-cache, because the harts fetch SRAM
without it. That's as fast as a cache hit: a block of 61 instructions takes
229 ns from PSRAM (a hit) and from SRAM. A fetch loop of hart 1 in SRAM didn't
slow the Wi-Fi of hart 0 (iperf3 RX 35.0 against 34.6 Mbit/s with the same loop
in PSRAM).

So the port runs the trap code from SRAM (`CONFIG_RISCV_TRAP_SRAM`,
`patches/0016`), and the trap path doesn't depend on the layout of the kernel.
It works like this:

1. The linker puts the entry, irqentry, noinstr and cpuidle text (3.1 KiB) at
   the virtual address `0xFFC00000` (the last PGD entry). In the image, this
   text is loaded before `.text`.
2. `setup_vm()` copies it to `0x2F04E000` with the MMU off, and maps it in
   `early_pg_dir`.
3. `setup_vm_final()` maps it in `swapper_pg_dir` and frees the load pages.

With all other code at the same address, a pipe round trip between two processes
took 136 µs, against 174 µs with the trap code in PSRAM. Kallsyms doesn't cover
this range.

**Room for more:** 4.9 KiB of the 8 KiB are free. A test put the user copy, the
checksum (`do_csum`, `csum_partial`, `csum_tcpudp_nofold`) and the word copies
of the transport there (666 bytes). `memcpy` and `memset` can't go there,
because `setup_vm()` uses them before the copy. With the hot text, iperf3 and
the pipe round trip didn't change (v1.0.0).

### The hot text

The rest of the kernel stays in PSRAM, so the port links the hottest functions
next to each other (`CONFIG_RISCV_HOT_TEXT`, `patches/0021` and `0022`). First
in `.text` are the kernel functions of the pipe round trip. Then come the plain
`.text` of the assembly files (the user copy, `memcpy`) and the scheduler text.
This is 38 KiB, of which approximately 3 KiB run in each round trip.

**Why it's needed:** Linux 7.3.4 made the pipe round trip between two processes
18 to 25 % slower with no change on its path. A jump over N bytes in a cold
function of `mm/` gave 139 to 167 µs for the same code: the layout decided.

**What it gives:** On the module alone, the round trip went from about 170 to
about 85 µs, and the jump in `mm/` no longer moves it. A spread of about 20 %
from one boot to the next stays. It doesn't come from the kernel text or from
the pages of the program.

**How the list was made:** The list is
`linux/arch/riscv/kernel/hot-text.lds.h`. The function profiler of a test build
gave the traced functions. `objdump` gave the inline and notrace callees that
the profiler doesn't see. After `ld -r`, the out-of-line copies of a static
inline function from all files share one section. Such a section isn't in the
list when it's larger than 256 bytes.

**After each kernel update, make the list again.** An update can rename a
function, and then its line matches nothing.

## Page blocks

The kernel sorts free memory by page blocks. The default block is too large for
16 MiB of RAM, so the port uses order 3 (32 KiB, `PAGE_ALLOC_COSTLY_ORDER`).
With it, the disk read went from 9 to 19 MB/s.

Without huge pages, the page block order is `PAGE_BLOCK_MAX_ORDER`, 10 by
default. These are 4 MiB blocks, and 16 MiB has only 4 of them. Page cache, slab
and stacks then share 2 or 3 blocks. Each migrate-type fallback counts the free
pages of a whole block, which is 1024 `struct page`. During a disk read, this
took 45% of the CPU time.

## The FPU

The FPU stays off, because almost no program here would use it. It has F (single
precision) but not D (double precision).

A kernel patch can save the F registers and let user programs use F. A
single-precision benchmark then ran 37 times faster. But the userspace does
almost no single-precision math. A scan of all programs and libraries of the
rootfs found calls to the soft-float helpers for single precision only in
`libgcc_s` itself, and 36 in `libstdc++`. Lua, MicroPython and libm use double
precision, which F doesn't help.

## The Zc extensions

The Zc extensions make code smaller, but the port doesn't use Zcb, Zcmp and
Zcmt. The datasheet gives them to the HP cores. ESP-IDF at the pinned commit
doesn't use them on this chip. On the ESP32-C5, C61, H4 and P4, it works around
two faults of `cm.push` and `cm.popret`.

Tests on hart 1 gave these results:

- **Zcb** gives the right results, also for `c.lhu` and `c.sh` at an odd
  address.
- **Zcmp:** `cm.push` writes the registers in the order of the specification.
  `sstatus.SIE` stayed clear after `cm.push` and `cm.pop` with interrupts off
  (10^6 of 10^6, in a kernel module).
- **Zcmt** needs its `jvt` CSR for each process, which Linux doesn't switch.

A test kernel with `_zcb_zcmp` was 9 % smaller and gave the module about 300 KiB
more MemAvailable (v1.0.0). iperf3 RX was about 5 % lower on the module, but not
on the Korvo-1. The kernel and the user space need a soak test with it, because
each function changes.

## Protection

The protection keeps OpenSBI and the firmware safe from mistakes of Linux and
from DMA. It doesn't stop a hostile kernel: root on Linux owns the chip. S-mode
can still program these, and the PMP entries that are left can't close all of
them:

- the cache (`0x2C000000`)
- the flash controllers with the MMU (`0x20500000`, `0x20501000`)
- the PSRAM controller (`0x20502000`)

Two kinds of hardware do the work. PMP checks the harts, and APM checks the
accesses on the bus.

### PMP

- **On hart 1,** OpenSBI gives its memory (`0x50F00000`, 192 KiB) no S/U access.
- **On hart 0,** ESP-IDF runs in M-mode, where only a locked PMP entry applies.
  After the loader starts hart 1, it locks hart 0 out of these areas
  (`protect_linux_memory()`, PMP entries 10 to 15, no access):
  - the address window of the PSRAM (64 MiB) except the heap of the firmware at `0x50E80000`, with two TOR ranges
  - the uncached PSRAM alias, with a NAPOT entry
  - the SRAM window of Linux with the DMA pool, with a NAPOT entry

  The lock stays until the next reset. Hart 0 can still write the rest of SRAM
  and all peripherals.
- **PMP entries must not overlap on this CPU,** even for a short time.

### APM

`HP_APM` checks the accesses of the bus masters, also DMA to PSRAM. M-mode is
TEE (trusted) mode, and the DMA masters are REE (normal) mode. OpenSBI gives its
memory to TEE mode only and locks the regions. `CPU_APM` checks only CPU
accesses, and `HP_MEM_APM` covers only SRAM.

- **You don't get a bus error.** A blocked access returns 0, and the APM records
  it.
- **The APM also protects the uncached alias** of the OpenSBI memory
  (`0xC0F00000`), which PMP doesn't cover. There, an S-mode read also returns 0
  and a write is lost.
- **The APM doesn't check a read that hits the D-cache.** It sees only bus
  accesses, so PMP must protect the cached addresses.
- **The word below an APM region belongs to the region.** `HP_APM` puts the last
  word below the start of a region into that region. This has two results:
  - `0x50EFFFFC` is TEE only. A DMA write to it is lost, and an S-mode cache
    line fill gets wrong data for it. The device tree reserves the page
    `0x50EFF000` as no-map, so Linux never uses it.
  - `0x50F2FFFC` is in region 2, and DMA can write it. So OpenSBI must end 4
    bytes below `0x50F30000`. `esp32s31_early_init()` checks this.
- **`TEE_SUPERVISOR_PRIV_SEL`** (`0x20504200`) is 0 after the boot, and S-mode
  runs with 0. When it's set for a hart, the S-mode accesses of that hart use
  the M-mode (TEE) path, and this APM protection is gone.
- **The APM registers themselves** (`0x20504000`) are M-mode only, through an
  OpenSBI domain region.

## Radios

The radios are ESP-Hosted (`external/esp-hosted-linux`): firmware on hart 0 and
a driver on Linux. ESP-Hosted has no transport for a host on the same chip, so
the two sides use the frames of the USB transport in shared SRAM. The layout is
in `shared/esp32s31-hosted-shm.h`, which the loader and the driver include.

**On hart 0,** the loader includes the ESP-Hosted firmware
(`bootloader/components/esp_hosted/`), which runs the 802.11 MAC. ESP-Hosted
supplies its own ESP32-S31 Wi-Fi libraries with the full-MAC hooks
(`esp/esp_driver/lib/esp32s31`). The component links these in place of the
libraries of ESP-IDF.

**On Linux,** the ESP-Hosted host driver `esp32_shm` is built into the kernel.
It's a cfg80211 full-MAC driver. `wpa_supplicant` and `hostapd` run the
authentication and the key handshakes.

A Buildroot linux extension (`br2-external/linux/`) copies the driver from the
submodule into `drivers/net/wireless/espressif/esp_hosted`, next to the
shared-memory transport
(`linux/drivers/net/wireless/espressif/esp_hosted/esp_shm.c`). A host patch adds
this transport to the transport table of the driver
(`br2-external/package/esp-hosted-linux/0007-*`). The transport binds one
adapter when the platform device of the device tree probes.

### The transport

Linux and the firmware exchange frames through two rings in SRAM and wake each
other with interrupts.

- **The rings.** Two byte rings start at `0x2F050000`: 16 KiB to the firmware
  and 32 KiB to Linux. Each record is a 32-bit length and one ESP-Hosted frame.
  Each ring has one producer and one consumer, so it needs no lock. The harts
  access SRAM without the D-cache.
- **The doorbells** are two cross-core interrupts. Linux sets `FROM_CPU_1`, and
  the firmware sets `FROM_CPU_2`. You can't use `FROM_CPU_0`: the ESP-IDF
  cross-core handler on hart 0 clears it.
- **When a producer rings.** It rings only when the consumer has read all
  frames, because only then can the consumer wait. Each side stores its index,
  then does a full fence, then loads the index of the other side. So one of the
  two sides always sees the other, and no frame waits for a doorbell that
  doesn't come. At full load, Linux gets one interrupt for approximately 5
  frames.
- **Requests to the firmware** go through a request word in the control block:
  a new boot event from Linux, and poweroff from OpenSBI. At poweroff, the
  firmware stops Wi-Fi and puts the chip into deep sleep without a wake-up
  source.

**TX.** Linux writes a frame into the ring in `ndo_start_xmit`, and uses a
worker only when the ring is full. When 64 frames wait, it stops the net queue.
The host driver pads the payload header (offset 12 to 15 bytes) so that the
header starts aligned in the headroom
(`br2-external/package/esp-hosted-linux/0004-*`). Before, it copied each TX
frame into a new skb, which took 15% of the CPU time.

**RX.** The RX work gives the frames of one pass, up to 64, to
`netif_receive_skb_list()` in one BH-disabled section (`0006-*`). Before,
`netif_rx()` from the work ran the NET_RX softirq once for each frame. This
change took iperf3 TCP RX from 30 to 37 Mbit/s. A pass has approximately 39
frames at full load.

**GRO isn't used.** GRO through `gro_cells` gave no gain while the frames came
one at a time. With the batch, it gave about 2 Mbit/s more RX on the module
alone and less idle time (v1.0.0). Since 1.0.6.0.42, ESP-Hosted has such a GRO
batch for SPI, and the patch uses it without `gro_cells`. That version also
takes `WQ_HIGHPRI` from the RX queue. `0001-*` keeps it, because all these
numbers are with it.

At full iperf3 TCP load, Linux has almost no idle time: the copy from SRAM, the
RX worker and the network stack use the hart. [usage.md](usage.md#wi-fi) has the
throughput.

### A restart of the firmware

A restart of the firmware also restarts Linux, so the transport must avoid it.

- **A reset only asks for a new boot event.** The host driver can ask for a
  firmware reset (`reset_target`) or a transport recovery. Over USB, a reset
  restarts the firmware. Here the transport only asks the firmware for its boot
  event again, and the new boot event completes the reset. The firmware keeps
  its Wi-Fi state.
- **Fatal errors still restart the chip.** The fatal error paths of the firmware
  call `esp_restart()`, which restarts the full chip.
- **The boot event has no nonce.** Since ESP-Hosted 1.0.6.0.36, the boot event
  of the USB transport has a boot nonce. After a reset request, the host refuses
  a boot event with the nonce of the firmware that it reset. Here the same
  firmware answers the reset. So the shared-memory transport sends its boot
  event without a nonce, as older firmware does, and the host takes each boot
  event as a new start.
- **A stop of Wi-Fi no longer causes a reset.** When Wi-Fi stops, the firmware
  drops the events that are still in its event loop. The host waited 5 s for
  such a disconnect event and then asked for a firmware restart. Since
  ESP-Hosted 1.0.6.0.43 (`51c5cb6`), the host driver ends that wait when Wi-Fi
  stops.

### Bluetooth and Thread

Bluetooth, Thread and Wi-Fi share hart 0 and the RF, so what one of them does
changes the speed of the others.

- **The start.** The loader starts Bluetooth and the IEEE 802.15.4 RCP before
  hart 1, like Wi-Fi, because a radio start can access the flash. Linux then
  asks for the same services (`esp32_shm.radio_service=bt+154`), which changes
  nothing.
- **Bluetooth.** The controller reports "BR/EDR Not Supported" in its LMP
  features, although it has BR/EDR. A host patch clears the bit (`0003-*`).
- **The Bluetooth proxy** of `ble-ha` scans actively, 30 ms of each 320 ms. A
  passive scan didn't help Wi-Fi (about 17/21 Mbit/s TX/RX on the Korvo-1 with
  either scan, v1.0.0). The scan window costs the throughput, not the scan
  requests.
- **The Thread radio** is the OpenThread RCP of ESP-Hosted. Linux gets its
  Spinel stream (the protocol between the host and the RCP) at `/dev/esp_rcp0`.
  A host patch keeps the firmware when the stream closes (`0005-*`).
- **The Thread host** is `ot-daemon` of OpenThread, on the disk boards
  (`br2-external/package/openthread/`). `wpan0` is its TUN interface. The daemon
  is a border router, without otbr-agent, avahi or D-Bus. It has:
  - the SRP and DNS-SD servers, and the SRP advertising proxy
  - the mDNS responder of the OpenThread core on the backbone
  - the border agent (UDP port 49191, from `openthread-project-config.h`) and
    the commissioner
  - NAT64 and the upstream DNS

  The binary is 1.8 MB. Its peak resident memory (VmHWM) was 1.4 MiB as the
  leader of a network on the Korvo-1.
- **Wi-Fi and 802.15.4 share the RF.** The coexistence scheme of ESP-IDF leaves
  Wi-Fi 13 Mbit/s. Without the scheme, Wi-Fi stops while the 802.15.4 radio
  receives. So the loader turns the scheme off, and
  `bootloader/main/radio_coex.c` turns it on while the radio receives: the
  linker wraps the receive, sleep and disable calls of the OpenThread radio
  port. iperf3 TX/RX on the Korvo-1 gave 45/36 Mbit/s with Thread stopped or
  `wpan0` down, and 12/17 as a Thread leader, also with a BLE scan.

### The Wi-Fi libraries, WPA3

The Wi-Fi libraries of ESP-Hosted need a patched ESP-IDF. With them, WPA3 has
two known problems: the first connection after a reset, and the access point.

**The ESP-IDF patches.** The ESP-Hosted Wi-Fi libraries need `rom.patch` of
ESP-Hosted in ESP-IDF. Without it, the ROM handles the received EAPOL frames,
and the 4-way handshake fails. `scripts/patch-esp-idf.sh` applies it as a local
commit, with the fixes from newer ESP-IDF in `bootloader/idf-patches`. These
backports are only fixes that don't need newer Wi-Fi or Bluetooth libraries. The
others wait until ESP-Hosted moves to a newer ESP-IDF.

**The first WPA3 connection after a reset.** With WPA3-SAE and protected
management frames, it can fail. The second try connects. This is what happened
with ESP-Hosted 1.0.6.0.30:

1. The access point doesn't answer the first SAE commit.
2. After approximately 4 s, the closed Wi-Fi library on hart 0 stops
   (`auth timeout`).
3. The host driver drops the `DISCONNECT_EVENT` of the failed try, because its
   sequence number matches no pending command.
4. So its MLME timeout asks for a new boot event approximately 5 s after the auth
   request.
5. The connection then comes approximately 6 s later.

After `reboot`, the first try connects, because `wpa_supplicant` sends a
deauthentication. So the access point probably keeps the protected association
of the board until its SA Query fails. With 1.0.6.0.30 on the Korvo-1, 3 of 20
resets connected at the first try, and 10 of 10 reboots and 20 of 20 reconnects
did.

ESP-Hosted 1.0.6.0.30 (`341353f`) also keeps an SAE Confirm of the access point
that arrives before the Confirm of the host. Before, the firmware dropped it,
and the attempt ended with an authentication timeout. This doesn't remove the
failure above.

**The access point** works with WPA2. WPA3 (SAE) and protected management frames
on the access point don't work correctly yet. ESP-Hosted 1.0.6.0.23 (`5dfbbc8`)
fixes a part: the SoftAP encrypts its robust management frames, and the firmware
gets the MFP flag of each station.

### Monitor mode

In monitor mode, you see the raw 802.11 frames of a channel. You can't inject
frames.

`iw phy phy0 interface add mon0 type monitor` makes a second netdev with
radiotap headers. `iw dev wlan0 set type monitor` fails.

The ESP-Hosted host driver registers the monitor type when the firmware reports
`ESP_WLAN_MONITOR_SUPPORT` (`esp_cfg80211.c`), and the firmware does so on this
chip. The firmware turns on the promiscuous mode of ESP-IDF with a fixed filter
(management, control and data frames). It sends each frame with its metadata as
an ESP-Hosted packet of the monitor type. The host builds the radiotap header
(flags with FCS, channel, signal) and gives each frame to `netif_rx()`.

- **A test on the Korvo-1 with the station connected:** `tcpdump -i mon0` showed
  beacons, data, ACK, RTS and CTS frames of the channel of the station. 188
  frames reached the filter in 15 s, and the kernel dropped 36. The station
  stayed connected.
- **The channel.** While the station or the access point uses the radio, the
  monitor channel is the channel of that link. The firmware refuses scans on
  other channels while `mon0` is up.
- **No rate.** The S31 metadata (`esp_wifi_rxctrl_t`, the HE layout) has no MCS
  or bandwidth field, so the radiotap header has no rate.
- **The path.** A frame goes through the 32 KiB ring to Linux like a data frame
  (about 20 frames of 1.6 KiB fit). On hart 0, it goes through the same queue of
  100 slots as the station data, from the internal heap. The frame rate of a
  busy channel, the drops of the firmware and the ring fill are not measured.
- **With Bluetooth or Thread.** The coexistence table of ESP-IDF marks the
  sniffer with Bluetooth LE as unstable and with a Thread router as not
  supported.

## USB

The S31 has two USB controllers, each with its own PHY. No PHY is shared.

- **The USB Serial/JTAG controller** has a full-speed PHY on GPIO33/34. Some
  boards use it as a console.
- **The DWC2 OTG controller** has a high-speed UTMI PHY on dedicated pads and no
  full-speed PHY (`soc_caps.h`: no FSLS PHY, one UTMI PHY; `usb_dwc_periph.c`).
  It supports host and device mode (`GHWCFG2.OTGMODE` = 2, dedicated TX FIFOs, 7
  IN endpoints). ESP-IDF lists its TinyUSB device examples, NCM included, for
  the S31. The board decides which mode it uses.

### The console on the USB Serial/JTAG

The boards with `usb` in `CONSOLE` (`boards/*.dts`) have a console there. The
first word of `CONSOLE` is `/dev/console`. Three parts use this console:

- the firmware on hart 0, as its second console
- OpenSBI, with a copy of its output
- Linux, as `ttyGS0` with a login
  (`linux/drivers/tty/serial/esp32s31_usb_serial.c`)

The controller doesn't tell whether a terminal is open. So the driver drops its
output while nobody reads it, and a board on a charger doesn't stop.

The boards with a panel have no such console, because the LCD uses GPIO33/34.

### The high-speed port as a host

On the Function-CoreBoard-1 and the Korvo-1, the only DWC2 connector is a Type-A
port with a TPS2051C switch that drives VBUS. It's for the root stick, or for
the USB devices. The host port of the Touch-LCD-4.3C has its 5 V directly from
the supply. The PHY driver sets the pull-downs of a host and has no VBUS
override.

### The high-speed port as a device

Some boards can't supply 5 V to a USB device. The ports of the WeAct board and
the FeatherS31 only take 5 V, and the module alone has only the pads. There, the
DWC2 is a device (`usb-gadget.dtsi`): an Ethernet device for a PC with `g_ether`
(CDC ECM), as `usb0`. `S41usb-gadget` gives it an address and starts a DHCP
server for the PC. The kernel has only one role, so it has no USB host stack
(`linux-gadget.fragment`).

- **On the FeatherS31,** a switch connects the USB-C port to one of the two
  controllers. The button (GPIO40 to GND) toggles it, and the pink LED is on for
  the high-speed port.
- **On the Zero,** this port is only on two test pads.

The device mode needed these changes:

- **The role.** In peripheral mode, dwc2 gates the clock after its probe. When
  the gadget starts and the clock is on again, the core has lost its forced
  device mode, and the PC never sees the device. Patch 0024 sets the mode again.
- **The PHY.** The pull-downs of the data lines are for a host only
  (`esp,device-mode`).
- **The FIFOs** use 800 of the 896 words. The core has no descriptor DMA, and
  the gadget copies with the CPU (patch 0002).

## The flash root without a card

The boards of the `flash` root file system have no disk, so their root is in the
SPI flash. Linux has no driver for the SPI flash, and it must not have one: hart
0 runs its code from the same flash, through the cache.

So hart 0 maps the flash for Linux and writes it for Linux, through a mailbox in
the shared block (`ESP_SHM_FLASH`). Linux sees a standard MTD device.

### Access to the flash

- **The window.** The firmware gives Linux the `rootfs` and `data` partitions of
  its partition table, and nothing else. The two must be adjacent.
  `flashroot.dtsi` describes the same layout as `fixed-partitions` under the
  `flash` node.
- **Reads don't need hart 0.** At start, the firmware maps the window in the
  flash cache (`spi_flash_mmap`) and writes the address to the mailbox. Linux
  maps it write-back and reads it with `memcpy`, at 15.5 MB/s. A read through
  the mailbox gave 3.9 MB/s, because it needed two cross-core interrupts and a
  stall for each 2 KiB.
- **With 32 MB of flash,** Linux reads the rest of `data` through the mailbox,
  because the cache maps only the first 16 MB of the flash.
- **Programs and erases go through the mailbox.** A program is at most 2 KiB, in
  one 4 KiB sector. An erase is one 64 KiB block. Each one works like this:
  1. Linux writes the address, the length, the data and then the command, and
     rings.
  2. The driver (`esp_shm_flash.c`) sleeps until the firmware rings back.
  3. The firmware (`shm_flash.c`) does the operation, writes the status, clears
     the command and rings back.

### How Linux runs on during a write

- **The cache stays on.** Without flash auto-suspend, a program or erase of
  ESP-IDF freezes the cache of the two harts, and Linux runs from PSRAM through
  that cache. With `CONFIG_SPI_FLASH_AUTO_SUSPEND`, the cache stays on, and each
  cache miss to the flash suspends the operation. Linux runs on, and the
  firmware erases a 64 KiB block in one operation.
- **The bus timeouts are off.** A cache miss of hart 1 to PSRAM can wait behind
  the suspends longer than the core bus timeout
  (`HP_SYSTEM_CORE_IBUS/DBUS_TIMEOUT_CONF`, 65535 cycles at most). The bus then
  gives an error, and Linux gets an access fault on a correct address
  (`CORE1_DBUS_TIMEOUT` in `HP_SYSTEM_CORE_TIMEOUT_INT_RAW`, seen with JTAG). So
  the firmware turns both timeouts off before it starts hart 1.
- **Linux reads the new data.** After a program or erase, ESP-IDF invalidates
  the cache lines of each mapped page that it changed, and the two harts share
  the data cache. The driver holds its lock in reads too, so that a read doesn't
  see half of a program.

### The file systems

- **The root** is a squashfs on `mtdblock0` (`rootfs`, 8 MiB). UBIFS on `mtd1`
  (`data`, 1.9 MiB, or 17.9 MiB with 32 MB of flash) lies over it as an
  overlayfs (`/sbin/overlay-init`, as in OpenWrt). UBI attaches an erased
  partition and formats it.
- **The upper layer is UBIFS and not jffs2,** because jffs2 has no
  `RENAME_WHITEOUT`. Without it, overlayfs can't make a directory where a lower
  directory was deleted (`EINVAL`).
- **The squashfs is zstd** at the highest level that Buildroot gives
  (`BR2_TARGET_ROOTFS_SQUASHFS_EXTREME_COMP`), with 32 KiB blocks. gzip doesn't
  fit with BlueZ. xz is smaller, but the kernel decompresses it more slowly on
  this core. Smaller blocks decompress less data for each page fault.
- **The MTD device shows 64 KiB erase blocks,** although the flash erases 4 KiB
  sectors. UBIFS needs a logical erase block of at least 15 KiB, and UBI takes
  128 bytes of each block for its headers.

## Silicon traps

This is the short list of what can surprise you on this chip. If something fails
in a way that you can't explain, look here first.

| Trap | Effect |
| --- | --- |
| `mret` from S-mode doesn't trap | It changes M-mode state from S-mode. |
| CLIC input not given to S-mode | The S-mode window reads 0, and writes are lost, with no fault. |
| `sret` without the full `scause` | `SIL` stays high, so all S-mode interrupts are masked. |
| SD PIO FIFO | Doesn't work. Use IDMAC. |
| Cache write-back erratum | A single write-back can lose data. Run it twice. |
| `fence.i` | Doesn't invalidate the I-cache. Use the sync engine. |
| Sync engine range | It doesn't round the size up to a line. Align address and size. |
| `HP_APM` region start | The last word below a region belongs to the region. Keep the page below it out of use. |
| `cliccfg` layout | Not the layout in the ESP-IDF header. See "Interrupts: the CLIC". |
| PMP entries overlap | Fault, even for a short time during an update. |
| PMA entries overlap | No fault. The entry with the lowest index is used. |
| RMT without wrap mode | A false "memory empty" can end a transmission early, without an error (RMT-897). Turn on `RMT_MEM_TX_WRAP_EN`. |
| FPU `EXT_ILL` | Can't identify FLW/FSW. |
| GPIO33/34 | LCD data pins and also the USB Serial/JTAG pins. |
| Flash program or erase | Freezes the cache of the two harts. Use auto-suspend. |
| Core bus timeout | Fires behind flash suspends: access fault on PSRAM. Turn it off. |
| DMA burst to PSRAM | More than 16 beats gives an MSPI error that stops hart 0. The GMAC uses PBL 16 without the x8. |
| I-cache 2-way | Three hot lines in one set miss each time. A kernel change can make syscalls 2 times slower. |
| ESP-IDF I-cache size | `CONFIG_CACHE_L1_ICACHE_SIZE` says 16 KiB. The hardware has 32 KiB. |
| TRNG after the 2nd stage | ESP-IDF v6.1 stops it. The loader starts it again for `esp_random()` and the Linux hwrng. Its noise source doesn't use the RF. |
| USB Serial/JTAG without a host | `TX_FREE` stays clear, and the console slows to approximately 130 B/s. OpenSBI stops the copy after one timeout. |
| ROM stack of hart 1 | The ROM start code of hart 1 uses 1 KiB below `0x2F07E600`. ESP-IDF gives this area to its heap, so the loader reserves it. |
| UART registers | The block is the one of the ESP32-C6 generation, not the ESP32-S3 one. The `_SYNC` registers are shadow registers: a write takes effect after a write of `REG_UPDATE`. |

## How the numbers are measured

If the text doesn't say otherwise, the numbers in this file, usage.md and the
changelog come from three boots or runs of each build on the Korvo-1. To compare your build with them, measure it
in the same way.

- **iperf3:** Run `iperf3 -c HOST -t 30` (TX) and add `-R` (RX), to a Mac on
  Wi-Fi. Use the same access point, channel and distance each time. Take the
  value of the receiver line.
- **Pipe round trip:** Use one static binary for all builds. It measures 10000
  rounds of one byte between two processes, after 1000 rounds.
- **SD read:** Run `echo 3 > /proc/sys/vm/drop_caches`, then
  `dd if=/dev/mmcblk0 of=/dev/null bs=1M count=64 iflag=direct`.
- **MemAvailable at idle:** Wait 60 s after the banner, run
  `echo 3 > /proc/sys/vm/drop_caches`, then read it.
- **Boot time:** Measure from the reset pulse to the line
  `ESP32-S31 Linux / Buildroot`, on a port that stays open
  (`scripts/reset-monitor.py --serve`, then a client without `--no-reset`).

On the module alone, the boot time changes with the state of the UBIFS overlay.
A reset leaves the overlay without an unmount, and the next mount replays its
journal. This takes 0.1 to 0.6 s, and more after many writes and resets.

## Where to start reading

This table shows the first file to open for each topic.

| To understand | Read |
| --- | --- |
| The handoff | `bootloader/main/main.c` |
| M-mode setup | `opensbi/platform/esp32s31/platform.c` |
| Interrupt entry | `handle_exception` in `arch/riscv/kernel/entry.S`, `linux/patches/0001` |
| Interrupt controller | `linux/drivers/irqchip/irq-esp32s31-clic.c` |
| DMA coherency | `linux/drivers/cache/esp32s31-cache.c`, `linux/patches/0004` |
| Wi-Fi transport | `shared/esp32s31-hosted-shm.h` |
| Bluetooth for Home Assistant | `tools/ble-ha/` (the proxy, Improv, an ATT server on the HCI user channel) |
| The flash root | `bootloader/components/esp_hosted/shm_flash.c`, `linux/drivers/net/wireless/espressif/esp_hosted/esp_shm_flash.c` |
| The boards | `boards/*.dts`, `rootfs/*.conf`, `scripts/matrix.sh`, `br2-external/board/esp32s31/defconfig/*.fragment` (each build merges them into `br2-external/configs/*_defconfig`) |
| Pins and GPIO | `linux/drivers/pinctrl/pinctrl-esp32s31.c` (also `/dev/esp32s31-gpiomem` and the GPIO interrupts) |
| The pinctrl tool | `tools/pinctrl/esp32s31.c` (the registers of a pin), `tools/pinctrl/pinctrl.c` (the command line) |
| Clocks and resets | `linux/drivers/clk/clk-esp32s31.c` |
| The consoles | `linux/drivers/tty/serial/esp32_uart.c` (the UART), `linux/drivers/tty/serial/esp32s31_usb_serial.c` (the native USB) |
| Ethernet to a PC | `linux/arch/riscv/boot/dts/espressif/usb-gadget.dtsi`, `br2-external/board/esp32s31/linux-gadget.fragment`, `br2-external/board/esp32s31/rootfs-overlay-gadget/etc/init.d/S41usb-gadget` |
| Kernel memory | `br2-external/board/esp32s31/linux.config`, `linux/patches/0019`, `0020` |
| The firewall | `br2-external/board/esp32s31/rootfs-overlay/etc/nftables.conf` |
| The time | `br2-external/board/esp32s31/rootfs-overlay/usr/share/udhcpc/default.script.d/ntp`, `etc/init.d/S01clock.sh` |
| WireGuard | `br2-external/board/esp32s31/rootfs-overlay/etc/init.d/S42wireguard`, `/etc/default/wireguard` |
| Crash logs | the `ramoops` node of `esp32s31.dtsi`, `rootfs-overlay/etc/init.d/S11pstore`; see "The crash log" |
| Thread | `br2-external/board/esp32s31/rootfs-overlay-diskroot/usr/sbin/thread-start`, `bootloader/main/radio_coex.c`, `tools/thread-relay/` (the RCP for Home Assistant) |
| Device tree | `linux/arch/riscv/boot/dts/espressif/esp32s31.dtsi` |
