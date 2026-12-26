# Build from source

English | [简体中文](building.zh-CN.md)

## What you need

A macOS or a Linux host with:

- GNU make and `dtc`, the device tree compiler (on macOS:
  `brew install make dtc`).
- ESP-IDF at `~/esp/esp-idf`, at the commit in `bootloader/esp-idf.version`,
  with the `riscv32-esp-elf` toolchain, the ESP-Hosted patches and the
  backports (`make bootloader` gives the command).
- esptool at the version in `bootloader/esptool.version`, in the Python
  environment of ESP-IDF (`make check` gives the command).
- On macOS, the Apple `container` CLI: Buildroot does not run on macOS, but in
  the Debian image from `container/Containerfile`. Run
  `container system start`, then `make container-image`.
- On Linux, the host packages of Buildroot. `scripts/ci-setup.sh` installs
  them and ESP-IDF on Ubuntu 24.04.

## Build and flash

```sh
git submodule update --init --recursive
make check
make ports
make build   BOARD=korvo1
make flash   BOARD=korvo1 FLASH_PORT=/dev/cu.usbserial-XXXX
make monitor BOARD=korvo1 SERIAL_PORT=/dev/cu.usbserial-XXXX
```

`BOARD` selects the build for each target; the default is `esp32s31-n16r16`.
Files in `local-overlay/` go into the root of all builds. git ignores them.

| Target | Use |
| --- | --- |
| `make help` | Show all targets |
| `make boards` | List the builds |
| `make build` | Build all for `BOARD`: the two targets below |
| `make rootfs` | Build the kernel, the root file system and the disk image of `BOARD` with Buildroot |
| `make firmware` | Build the loader, OpenSBI and the device tree of `BOARD` |
| `make flash` | Build, then write to the flash |
| `make monitor` | Reset the board, wait for the banner, and stay open as a terminal. `Ctrl-]` exits. Set `RESET_PORT` if the RTS line of `SERIAL_PORT` cannot reset the board |
| `make rootfs-clean ROOTFS=...` | Remove the Buildroot output of a root file system, for a build from the start |

| Output | Where |
| --- | --- |
| The loader, OpenSBI and the device tree | `build/<build>/` |
| The four root file systems: `flash`, `sd`, `panel` and `usb` | `build/rootfs/` |
| The disk image | `build/rootfs/<rootfs>/buildroot/sdcard.img` |
| Buildroot, on a Linux host | `build/br/` |

## The disk

These targets need macOS. They erase data and ask first. On Linux, write
`sdcard.img` with `dd`.

| Target | Use |
| --- | --- |
| `make sdwrite SD_DISK=/dev/diskN` | Write the disk image to a microSD card or a stick |
| `make sdpart SD_DISK=/dev/diskN` | Lay out a large disk |
| `make sdroot SD_DISK=/dev/diskN` | Write only the root partition, for an update |

## The console from a script

`scripts/reset-monitor.py --port PORT --no-reset --success-pattern "" --cmd COMMAND`
runs shell commands on the console and stops at the first command that fails.

The Korvo-1 resets each time its UART port opens.
`scripts/reset-monitor.py --port PORT --serve 2217` keeps the port open; then
use `rfc2217://localhost:2217` as the port of the script and of
`make monitor`. The board resets only on an RTS pulse, and the script prints
the time from the reset to the banner. Stop the server to flash.

## The checks

They need no ESP-IDF, and CI runs them for each push.

| Target | Use |
| --- | --- |
| `make lint` | Check the shell scripts, the Python files, the defconfig fragments and the tools (needs `shellcheck` and `ruff`) |
| `make kernel-check` | Apply the kernel patches to a pristine tree |
| `make patch-check` | Apply the ESP-Hosted, OpenSBI and ESP-IDF patches to pristine trees |
| `make kernel-compile BOARD=...` | Compile the kernel with `riscv64-linux-gnu-gcc`, in minutes (only on Linux) |

## A release

A tag `v*` starts `.github/workflows/release.yml`. It builds the four root
file systems, then the firmware of each board, and publishes one zip for each
build. `scripts/package-release.sh zip VERSION BUILD` makes the same zip after
`make build`, in `build/release/`: `flash.bin`, `INSTALL.txt` and, for a board
with its root on a disk, `disk.img.xz`.

The tag must be an annotated one (`git tag -a`), and `CHANGELOG.md` needs a
section for the version. A tag with a `-`, as `v1.1.0-rc1`, becomes a
pre-release at once. Any other release waits as a draft.

## Licences

`LICENSE` (MIT) applies to the build system, scripts and rootfs files. Other
files have SPDX headers: `bootloader/` and the OpenSBI platform are
BSD-2-Clause, `bootloader/components/esp_hosted/` is Apache-2.0, `boards/` and
`linux/` are GPL-2.0 (the device tree bindings are GPL-2.0 or BSD-2-Clause),
and `shared/esp32s31-hosted-shm.h` is GPL-2.0 or Apache-2.0.

A patch (`linux/patches/`, `opensbi/patches/`, `bootloader/idf-patches/`,
`br2-external/patches/` and the patches in `br2-external/package/*/`) has
the licence of the software that it changes. `tools/pinctrl/pinctrl.c` is
BSD-3-Clause, with the copyright of Raspberry Pi Ltd. The images of a
release contain the programs of many other projects: their licence texts
are in `esp32s31-linux-VERSION-licenses.tar.xz` and their sources in
`esp32s31-linux-VERSION-sources.tar` of the same release.
