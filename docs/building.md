# Build from source

English | [简体中文](building.zh-CN.md)

The build runs on a macOS or a Linux host. It needs:

- GNU make and `dtc`, the device tree compiler (on macOS:
  `brew install make dtc`).
- ESP-IDF at `~/esp/esp-idf`, at the commit in `bootloader/esp-idf.version`,
  with the `riscv32-esp-elf` toolchain, the ESP-Hosted patches and the
  backports (`make bootloader` gives the command).
- esptool at the version in `bootloader/esptool.version`, in the Python
  environment of ESP-IDF (`make check` gives the command).
- On macOS, the Apple `container` CLI. Buildroot does not run on macOS: it
  runs in the Debian image from `container/Containerfile`. Run
  `container system start`, then `make container-image`.
- On Linux, the Buildroot host packages. Buildroot runs directly, with its
  output in `build/br/`. `scripts/ci-setup.sh` installs the packages and
  ESP-IDF on Ubuntu 24.04.

```sh
git submodule update --init --recursive
make check
make ports
make build   BOARD=korvo1
make flash   BOARD=korvo1 FLASH_PORT=/dev/cu.usbserial-XXXX
make monitor BOARD=korvo1 SERIAL_PORT=/dev/cu.usbserial-XXXX
```

- `BOARD` selects the build for each target: `make boards` lists them. The
  default is `esp32s31-n16r16`. The output goes to `build/<build>/`.
- The four root file systems, `flash`, `sd`, `panel` and `usb`, are in
  `build/rootfs/`. `make rootfs` builds the one of `BOARD`, and
  `make firmware` the loader, OpenSBI and the device tree of `BOARD`.
- `make build` builds the loader and OpenSBI on the host, and the kernel,
  the rootfs and the disk images with Buildroot (on macOS in the container).
  The disk image is `build/rootfs/<rootfs>/buildroot/sdcard.img`.
- `make monitor` resets the board, waits for the banner, then stays open as
  a terminal. Push `Ctrl-]` to exit. Set `RESET_PORT` if the RTS line of
  `SERIAL_PORT` cannot reset the board.
- `make sdwrite SD_DISK=/dev/diskN` writes the disk image to a microSD card or
  a stick. `make sdpart` lays out a large disk. `make sdroot` writes only the
  root partition, for an update. These targets erase data and ask first. They
  need macOS: on Linux, write `sdcard.img` with `dd`.
- `make rootfs-clean ROOTFS=...` removes the Buildroot output of a root file
  system, for a build from the start.
- `scripts/reset-monitor.py --port PORT --no-reset --success-pattern ""
  --cmd COMMAND` runs shell commands on the console and stops at the first
  command that fails.
- The Korvo-1 resets each time its UART port opens.
  `scripts/reset-monitor.py --port PORT --serve 2217` keeps the port open;
  then use `rfc2217://localhost:2217` as the port of the script and of
  `make monitor`. The board resets only on an RTS pulse, and the script
  prints the time from the reset to the banner. Stop the server to flash.
- Files in `local-overlay/` go into the root of all builds. git ignores
  them.
- `make lint` checks the shell scripts, the Python files, the defconfig
  fragments and the tools (it needs `shellcheck` and `ruff`).
  `make kernel-check` applies the kernel patches to a pristine tree, and
  `make patch-check` the ESP-Hosted, OpenSBI and ESP-IDF patches. On Linux,
  `make kernel-compile BOARD=...` compiles the kernel with
  `riscv64-linux-gnu-gcc`, in minutes. They need no ESP-IDF, and CI runs
  them for each push.
- `make help` shows the targets.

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
