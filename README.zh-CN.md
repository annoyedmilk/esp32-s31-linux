# ESP32-S31 Linux

[English](README.md) | 简体中文

> 本文译自 [README.md](README.md)。两者不同时，以英文版为准。

在乐鑫 ESP32-S31 上运行 Linux 7.3.11。这款微控制器有两个 320 MHz 的 RISC-V 核。
你可以使用 shell、Wi-Fi、蓝牙、SSH 和 USB。

![ESP32-S31-Korvo-1 上的 fastfetch](docs/fastfetch.svg)

## 找到适合你的构建

每种开发板都有自己的构建。请在下表中找到你的开发板：

<!-- boards: "scripts/matrix.sh readme" writes this table -->
| 开发板 | 构建 | Linux 位于 | 登录方式 |
| --- | --- | --- | --- |
| ESP32-S31-Function-CoreBoard-1 | `coreboard1` | U 盘 | UART |
| ESP32-S31-WROOM 模组 | `esp32s31-SIZE` | Flash | UART |
| Unexpected Maker FeatherS31[D] | `feathers31d` | Flash | USB |
| ESP32-S31-Korvo-1 | `korvo1` | microSD 卡 | UART, LCD |
| Waveshare ESP32-S31-Touch-LCD-4.3C | `waveshare-lcd43c` | microSD 卡 | UART, LCD |
| Waveshare ESP32-S31-Zero | `waveshare-zero-SIZE` | Flash | USB |
| WeAct Studio ESP32-S31-A | `weact-s31a` | microSD 卡 | USB |
<!-- boards end -->

SIZE 是模组的存储容量。例如，`n16r16` 表示 16 MB Flash 和 16 MB PSRAM。你也可以使用
`n32r16`、`n16r32`，Zero 还可以使用 `n32r32`。容量更小的模组无法使用。

### 没有开发板也能试用

你可以在浏览器中，用[乐鑫模拟器](https://espressif.github.io/esp-emulator/)运行 Linux：

1. 下载 `esp32s31-emulator` 构建的 zip 并解压。
2. 在模拟器中选择芯片 ESP32-S31，然后载入 `flash.bin`。
3. 等待提示符出现。这可能需要 10 分钟。

模拟器中不能使用蓝牙。

## 快速开始

你需要开发板、USB 线和一台装有 Python 的电脑。有些开发板还需要 microSD 卡或 U 盘。

1. 打开最新的[发布版本](https://github.com/annoyedmilk/esp32-s31-linux/releases)，
   下载名称中带有你的构建名的 zip 并解压。
2. 安装烧录工具：`pip install "esptool==5.7.0"`
3. 连接开发板。zip 中的 `INSTALL.txt` 会告诉你使用哪个端口。
4. 烧录开发板。把 `PORT` 换成你的端口：

   ```sh
   esptool --chip esp32s31 -p PORT -b 921600 write-flash 0x0 flash.bin
   ```

5. 如果 zip 中有 `disk.img.xz`，用 [Etcher](https://etcher.io/) 把它写入 microSD 卡或
   U 盘。这会擦除卡或 U 盘上的数据。然后把它插入开发板。
6. 在同一端口打开终端，波特率为 115200，然后按复位键。

看到 `=== ESP32-S31 Linux / Buildroot ===` 时，Linux 就准备好了，你已经以 root 身份登录。

接下来，[连接 Wi-Fi](docs/usage.zh-CN.md#wi-fi)，并
[用 SSH 登录](docs/usage.zh-CN.md#ssh)。

## 支持的功能

| 开发板 | USB 设备 | 以太网 | 显示屏 | RGB LED | Thread |
| --- | :-: | --- | :-: | :-: | :-: |
| Function-CoreBoard-1 | ✅ | 千兆 | – | ✅ | ✅ |
| ESP32-S31-WROOM 模组 | – | 通过 USB 到电脑 | – | – | – |
| FeatherS31[D] | – | 通过 USB 到电脑 | – | ✅ | – |
| Korvo-1 | ✅ | USB 网卡 | ✅ | ✅ | ✅ |
| Touch-LCD-4.3C | ✅ | USB 网卡 | ✅ | – | ✅ |
| Waveshare Zero | – | – | – | ✅ | – |
| WeAct | – | 通过 USB 到电脑 | – | ✅ | ✅ |

在每种开发板上，你都可以使用 Wi-Fi、蓝牙、SSH、防火墙、WireGuard 和 GPIO 工具，
也可以把开发板用作 Home Assistant 的蓝牙代理。

使用 16 MB PSRAM 时，Linux 有 10 到 12 MiB 内存。

## 了解更多

- [使用开发板](docs/usage.zh-CN.md)：连接网络，使用蓝牙、Thread 和引脚，以及恢复开发板
- [从源码构建](docs/building.zh-CN.md)
- [了解工作原理](docs/internals.md)（英文）：Linux 如何在这款芯片上运行，以及如何添加
  开发板
- [查看更新内容](CHANGELOG.md)（英文）

## 许可证

构建系统和脚本采用 MIT 许可证。内核、引导程序和其他部分有各自的许可证，请参阅
[许可证](docs/building.zh-CN.md#许可证)。
