# Build from source

English | [简体中文](building.zh-CN.md)

You can build Linux for your board on a Mac or on a Linux PC. Do this if you want
to change something. To only use Linux, download a
[release](https://github.com/annoyedmilk/esp32-s31-linux/releases) instead.

## Get your computer ready

On a Mac:

1. Install GNU make and the device tree compiler: `brew install make dtc`
2. Install the `container` tool from Apple. Buildroot doesn't run on macOS, so it
   runs in a small Debian system (`container/Containerfile`).
3. Start it with `container system start`, then run `make container-image`.
4. Install ESP-IDF in `~/esp/esp-idf`, with the `riscv32-esp-elf` toolchain. Use
   the commit in `bootloader/esp-idf.version`.

On Ubuntu 24.04, run `scripts/ci-setup.sh`. It installs ESP-IDF and all packages.
On another Linux, install GNU make, `dtc`, the host packages of Buildroot, and
ESP-IDF as above.

ESP-IDF also needs our patches, and the esptool version in
`bootloader/esptool.version`. If one of them is missing, `make bootloader` or
`make check` shows you the command to run.

## Build and flash

This example is for the Korvo-1. For another board, run `make boards` and use the
name of your build.

1. Get the sources of the other projects, and check your computer:

   ```sh
   git submodule update --init --recursive
   make check
   ```

2. Build everything:

   ```sh
   make build BOARD=korvo1
   ```

3. Connect the board and look for its port:

   ```sh
   make ports
   ```

4. Flash the board, then open its terminal. Replace the port with yours:

   ```sh
   make flash   BOARD=korvo1 FLASH_PORT=/dev/cu.usbserial-XXXX
   make monitor BOARD=korvo1 SERIAL_PORT=/dev/cu.usbserial-XXXX
   ```

5. If your board starts from a microSD card or a USB stick,
   [write the disk](#write-the-disk) too.

If you leave out `BOARD`, you build `esp32s31-n16`.

If you build the same commit twice on the same kind of computer, you get the
same images, byte for byte.

To put your own files into Linux, save them in `local-overlay/`. For example,
`local-overlay/etc/motd` becomes `/etc/motd` on the board. All your builds get
these files, and git ignores them.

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

You find the results here:

| Output | Where |
| --- | --- |
| The loader, OpenSBI and the device tree | `build/<build>/` |
| The four root file systems: `flash`, `sd`, `panel` and `usb` | `build/rootfs/` |
| The disk image | `build/rootfs/<rootfs>/buildroot/sdcard.img` |
| Buildroot, on a Linux host | `build/br/` |

## Write the disk

*Only on a Mac.* On Linux, write `sdcard.img` with `dd`.

Put the microSD card or the USB stick into your Mac, and find its name with
`diskutil list external`. Then choose one of these commands. They erase data, so
they ask you first.

| Target | Use |
| --- | --- |
| `make sdwrite SD_DISK=/dev/diskN` | Write the whole disk. This is right for a new card or stick |
| `make sdroot SD_DISK=/dev/diskN` | Replace only Linux, for an update. The FAT partition stays |
| `make sdpart SD_DISK=/dev/diskN` | Use all the space of a large disk |

## Control the board from a script

`scripts/reset-monitor.py` runs commands on the board through the terminal. It
stops at the first command that fails:

```sh
scripts/reset-monitor.py --port PORT --no-reset --success-pattern "" --cmd COMMAND
```

**If your board is the Korvo-1:** It resets each time a program opens its UART
port. To prevent this, let one program keep the port open:

1. Run `scripts/reset-monitor.py --port PORT --serve 2217`.
2. Use `rfc2217://localhost:2217` as the port, for the script and for
   `make monitor`.

The board now resets only when you ask for it, and the script shows how long the
start takes. Before you flash the board, stop the first command.

## Check your changes

These checks don't need ESP-IDF. GitHub also runs them for each push.

| Target | Use |
| --- | --- |
| `make lint` | Check the shell scripts, the Python files, the defconfig fragments and the tools (needs `shellcheck` and `ruff`) |
| `make kernel-check` | Apply the kernel patches to a pristine tree |
| `make patch-check` | Apply the ESP-Hosted, OpenSBI and ESP-IDF patches to pristine trees |
| `make kernel-compile BOARD=...` | Compile the kernel with `riscv64-linux-gnu-gcc`, in minutes (only on Linux) |

## Make a release

1. Add a section for the version to `CHANGELOG.md`.
2. Make an annotated tag, for example `git tag -a v1.1.0`, and push it.
3. Wait for GitHub. `.github/workflows/release.yml` builds everything and makes
   one zip for each build.
4. Open the draft on GitHub, check it, and publish it.

A tag with a `-`, for example `v1.1.0-rc1`, becomes a pre-release at once,
without a draft.

To make the same zip on your computer, run `make build` and then
`scripts/package-release.sh zip VERSION BUILD`. You find it in `build/release/`.
It has `flash.bin`, `INSTALL.txt` and, for a disk board, `disk.img.xz`.

## Licences

The build system, the scripts and the files for the root file system use the MIT
licence, which is in `LICENSE`. The other files say in their SPDX header which
licence they have:

| Files | Licence |
| --- | --- |
| `bootloader/` and the OpenSBI platform | BSD-2-Clause |
| `bootloader/components/esp_hosted/` | Apache-2.0 |
| `boards/` and `linux/` | GPL-2.0; the device tree bindings are GPL-2.0 or BSD-2-Clause |
| `shared/esp32s31-hosted-shm.h` | GPL-2.0 or Apache-2.0 |
| `tools/pinctrl/pinctrl.c` | BSD-3-Clause, with the copyright of Raspberry Pi Ltd |

A patch has the licence of the software that it changes. The patches are in
`linux/patches/`, `opensbi/patches/`, `bootloader/idf-patches/`,
`br2-external/patches/` and `br2-external/package/*/`.

The images of a release also contain programs of many other projects. You find
their licence texts in `esp32s31-linux-VERSION-licenses.tar.xz` and their sources
in `esp32s31-linux-VERSION-sources.tar` of the same release.
