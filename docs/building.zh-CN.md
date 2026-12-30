# 从源码构建

[English](building.md) | 简体中文

> 本文译自 [building.md](building.md)。两者不同时，以英文版为准。

你可以在 Mac 或 Linux 电脑上为开发板构建 Linux。如果你想修改内容，请这样做。如果只想
使用 Linux，请直接下载[发布版本](https://github.com/annoyedmilk/esp32-s31-linux/releases)。

## 准备电脑

在 Mac 上：

1. 安装 GNU make 和设备树编译器：`brew install make dtc`
2. 安装 Apple 的 `container` 工具。Buildroot 不能在 macOS 上运行，因此它在一个小型
   Debian 系统（`container/Containerfile`）中运行。
3. 用 `container system start` 启动它，然后运行 `make container-image`。
4. 把 ESP-IDF 安装到 `~/esp/esp-idf`，并安装 `riscv32-esp-elf` 工具链。请使用
   `bootloader/esp-idf.version` 中的提交。

在 Ubuntu 24.04 上，运行 `scripts/ci-setup.sh`。它会安装 ESP-IDF 和所有软件包。在其他
Linux 上，请安装 GNU make、`dtc`、Buildroot 所需的主机软件包，并按上文安装 ESP-IDF。

ESP-IDF 还需要我们的补丁，以及 `bootloader/esptool.version` 中的 esptool 版本。如果缺少
其中一项，`make bootloader` 或 `make check` 会显示要运行的命令。

## 构建和烧录

本例使用 Korvo-1。如果你使用其他开发板，请运行 `make boards`，并使用你的构建名。

1. 获取其他项目的源码，并检查电脑：

   ```sh
   git submodule update --init --recursive
   make check
   ```

2. 构建全部内容：

   ```sh
   make build BOARD=korvo1
   ```

3. 连接开发板并查找端口：

   ```sh
   make ports
   ```

4. 烧录开发板，然后打开终端。请换成你的端口：

   ```sh
   make flash   BOARD=korvo1 FLASH_PORT=/dev/cu.usbserial-XXXX
   make monitor BOARD=korvo1 SERIAL_PORT=/dev/cu.usbserial-XXXX
   ```

5. 如果你的开发板从 microSD 卡或 U 盘启动，还要[写入磁盘](#写入磁盘)。

如果不指定 `BOARD`，则构建 `esp32s31-n16`。

在同类计算机上，同一个提交构建两次，得到的镜像逐字节相同。

要把自己的文件放入 Linux，请保存到 `local-overlay/`。例如，`local-overlay/etc/motd` 在
开发板上是 `/etc/motd`。你的所有构建都会包含这些文件，git 会忽略它们。

| 目标 | 用途 |
| --- | --- |
| `make help` | 显示所有目标 |
| `make boards` | 列出全部构建 |
| `make build` | 构建 `BOARD` 的全部内容：以下两个目标 |
| `make rootfs` | 用 Buildroot 构建 `BOARD` 所用的内核、根文件系统和磁盘镜像 |
| `make firmware` | 构建 `BOARD` 的加载程序、OpenSBI 和设备树 |
| `make flash` | 构建，然后写入 Flash |
| `make monitor` | 复位开发板，等待启动横幅，然后作为终端保持打开。按 `Ctrl-]` 退出。如果 `SERIAL_PORT` 的 RTS 线无法复位开发板，请设置 `RESET_PORT` |
| `make rootfs-clean ROOTFS=...` | 删除一个根文件系统的 Buildroot 输出，用于从头构建 |

构建结果在这里：

| 输出 | 位置 |
| --- | --- |
| 加载程序、OpenSBI 和设备树 | `build/<build>/` |
| 四个根文件系统：`flash`、`sd`、`panel` 和 `usb` | `build/rootfs/` |
| 磁盘镜像 | `build/rootfs/<rootfs>/buildroot/sdcard.img` |
| Linux 主机上的 Buildroot | `build/br/` |

## 写入磁盘

*仅限 Mac。* 在 Linux 上，请用 `dd` 写入 `sdcard.img`。

把 microSD 卡或 U 盘插入 Mac，用 `diskutil list external` 查找它的名称，然后选择下面的一条
命令。这些命令会擦除数据，因此会先询问你。

| 目标 | 用途 |
| --- | --- |
| `make sdwrite SD_DISK=/dev/diskN` | 写入整个磁盘。适用于新的卡或 U 盘 |
| `make sdroot SD_DISK=/dev/diskN` | 只替换 Linux，用于更新。FAT 分区保留 |
| `make sdpart SD_DISK=/dev/diskN` | 使用大容量磁盘的全部空间 |

## 用脚本控制开发板

`scripts/reset-monitor.py` 通过终端在开发板上运行命令，并在第一条失败的命令处停止：

```sh
scripts/reset-monitor.py --port PORT --no-reset --success-pattern "" --cmd COMMAND
```

**如果你使用 Korvo-1：** 每当有程序打开 UART 端口，开发板就会复位。要避免这种情况，请让
一个程序保持端口打开：

1. 运行 `scripts/reset-monitor.py --port PORT --serve 2217`。
2. 在该脚本和 `make monitor` 中，用 `rfc2217://localhost:2217` 作为端口。

此后，开发板只在你要求时复位，脚本还会显示启动所用的时间。烧录开发板之前，请先停止第一条
命令。

## 检查你的修改

这些检查不需要 ESP-IDF。每次推送时，GitHub 也会运行它们。

| 目标 | 用途 |
| --- | --- |
| `make lint` | 检查 shell 脚本、Python 文件、defconfig 片段和工具（需要 `shellcheck` 和 `ruff`） |
| `make kernel-check` | 把内核补丁应用到原始源码树上 |
| `make patch-check` | 把 ESP-Hosted、OpenSBI 和 ESP-IDF 的补丁应用到原始源码树上 |
| `make kernel-compile BOARD=...` | 用 `riscv64-linux-gnu-gcc` 编译内核，只需几分钟（仅限 Linux） |

## 制作发布版本

1. 在 `CHANGELOG.md` 中为该版本添加一节。
2. 创建附注标签，例如 `git tag -a v1.1.0`，并推送它。
3. 等待 GitHub。`.github/workflows/release.yml` 会构建全部内容，并为每个构建生成一个 zip。
4. 在 GitHub 上打开草稿，检查后发布。

带 `-` 的标签（例如 `v1.1.0-rc1`）会立即成为预发布版本，没有草稿。

要在自己的电脑上生成同样的 zip，请先运行 `make build`，再运行
`scripts/package-release.sh zip VERSION BUILD`。zip 位于 `build/release/`，其中有
`flash.bin`、`INSTALL.txt`，磁盘开发板还有 `disk.img.xz`。

## 许可证

构建系统、脚本和根文件系统的文件采用 MIT 许可证，见 `LICENSE`。其他文件在 SPDX 头中说明
各自的许可证：

| 文件 | 许可证 |
| --- | --- |
| `bootloader/` 和 OpenSBI 平台代码 | BSD-2-Clause |
| `bootloader/components/esp_hosted/` | Apache-2.0 |
| `boards/` 和 `linux/` | GPL-2.0；设备树绑定为 GPL-2.0 或 BSD-2-Clause |
| `shared/esp32s31-hosted-shm.h` | GPL-2.0 或 Apache-2.0 |
| `tools/pinctrl/pinctrl.c` | BSD-3-Clause，版权属于 Raspberry Pi Ltd |

补丁采用其所修改软件的许可证。补丁位于 `linux/patches/`、`opensbi/patches/`、
`bootloader/idf-patches/`、`br2-external/patches/` 和 `br2-external/package/*/`。

发布版本的镜像还包含许多其他项目的程序。它们的许可证文本在同一发布版本的
`esp32s31-linux-VERSION-licenses.tar.xz` 中，源码在
`esp32s31-linux-VERSION-sources.tar` 中。
