# 从源码构建

[English](building.md) | 简体中文

> 本文译自 [building.md](building.md)。两者不同时，以英文版为准。

构建可在 macOS 或 Linux 主机上运行，需要：

- GNU make 和设备树编译器 `dtc`（在 macOS 上：`brew install make dtc`）。
- ESP-IDF，位于 `~/esp/esp-idf`，检出到 `bootloader/esp-idf.version` 中的
  提交，并带有 `riscv32-esp-elf` 工具链、ESP-Hosted 补丁和向后移植补丁
  （`make bootloader` 会给出命令）。
- esptool，版本见 `bootloader/esptool.version`，安装在 ESP-IDF 的 Python
  环境中（`make check` 会给出命令）。
- 在 macOS 上，需要 Apple `container` CLI。Buildroot 无法在 macOS 上运行，
  它在 `container/Containerfile` 构建的 Debian 镜像中运行。请先运行
  `container system start`，再运行 `make container-image`。
- 在 Linux 上，需要 Buildroot 的主机软件包。Buildroot 直接运行，输出位于
  `build/br/`。`scripts/ci-setup.sh` 在 Ubuntu 24.04 上安装这些软件包和
  ESP-IDF。

```sh
git submodule update --init --recursive
make check
make ports
make build   BOARD=korvo1
make flash   BOARD=korvo1 FLASH_PORT=/dev/cu.usbserial-XXXX
make monitor BOARD=korvo1 SERIAL_PORT=/dev/cu.usbserial-XXXX
```

- `BOARD` 选择构建：`make boards` 列出全部，默认为 `esp32s31-n16r16`。输出位于
  `build/<build>/`。
- 四个根文件系统 `flash`、`sd`、`panel` 和 `usb` 位于 `build/rootfs/`。
  `make rootfs` 构建 `BOARD` 所用的根文件系统，`make firmware` 构建加载程序、
  OpenSBI 和设备树。
- `make build` 在主机上构建加载程序和 OpenSBI，用 Buildroot 构建内核、rootfs
  和磁盘镜像（在 macOS 上在容器中运行）。
  磁盘镜像为 `build/rootfs/<rootfs>/buildroot/sdcard.img`。
- `make monitor` 复位开发板，等待启动横幅，然后作为终端保持打开。按 `Ctrl-]`
  退出。如果 `SERIAL_PORT` 的 RTS 线无法复位开发板，请设置 `RESET_PORT`。
- `make sdwrite SD_DISK=/dev/diskN` 将磁盘镜像写入 microSD 卡或 U 盘。`make sdpart`
  为大容量磁盘分区。`make sdroot` 只写入根分区，用于更新。这些目标会擦除数据，
  执行前会先询问。它们需要 macOS：在 Linux 上请用 `dd` 写入 `sdcard.img`。
- `make rootfs-clean ROOTFS=...` 删除一个根文件系统的 Buildroot 输出，用于从头构建。
- `scripts/reset-monitor.py --port PORT --no-reset --success-pattern ""
  --cmd COMMAND` 在控制台上运行 shell 命令，在第一个失败的命令处停止。
- Korvo-1 的 UART 端口每次打开时开发板都会复位。
  `scripts/reset-monitor.py --port PORT --serve 2217` 让端口保持打开；然后把
  `rfc2217://localhost:2217` 用作该脚本和 `make monitor` 的端口。开发板只在
  RTS 脉冲时复位，脚本会打印从复位到启动横幅的时间。烧录前请停止该服务。
- `local-overlay/` 中的文件会放入所有构建的根目录。git 忽略这些文件。
- `make lint` 检查 shell 脚本、Python 文件、defconfig 片段和工具
  （需要 `shellcheck` 和 `ruff`）。`make kernel-check`
  把内核补丁应用到原始源码树上，`make patch-check` 对 ESP-Hosted、OpenSBI 和
  ESP-IDF 的补丁做同样的检查。在 Linux 上，`make kernel-compile BOARD=...` 用
  `riscv64-linux-gnu-gcc` 编译内核，只需几分钟。它们不需要 ESP-IDF，CI 在每次
  推送时运行它们。
- `make help` 显示各目标。

## 许可证

`LICENSE`（MIT）适用于构建系统、脚本和 rootfs 文件。其他文件带有 SPDX 头：
`bootloader/` 和 OpenSBI 平台代码为 BSD-2-Clause，
`bootloader/components/esp_hosted/` 为 Apache-2.0，
`boards/` 和 `linux/` 为 GPL-2.0（设备树绑定为 GPL-2.0 或 BSD-2-Clause），
`shared/esp32s31-hosted-shm.h` 为 GPL-2.0 或 Apache-2.0。

补丁（`linux/patches/`、`opensbi/patches/`、`bootloader/idf-patches/`、
`br2-external/patches/` 以及 `br2-external/package/*/` 中的补丁）采用其所修改
软件的许可证。`tools/pinctrl/pinctrl.c` 为 BSD-3-Clause，版权属于 Raspberry Pi
Ltd。发布的镜像包含许多其他项目的程序：其许可证文本在同一发布版本的
`esp32s31-linux-VERSION-licenses.tar.xz` 中，源码在
`esp32s31-linux-VERSION-sources.tar` 中。
