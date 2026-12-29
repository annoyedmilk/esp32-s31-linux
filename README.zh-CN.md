# ESP32-S31 Linux

[English](README.md) | 简体中文

> 本文译自 [README.md](README.md)。两者不同时，以英文版为准。

在乐鑫 ESP32-S31 上运行 Linux 7.3.11。ESP32-S31 是一款微控制器，
有两个 320 MHz 的 RISC-V 核。提供 shell、Wi-Fi、蓝牙、SSH 和 USB。

![ESP32-S31-Korvo-1 上的 fastfetch](docs/fastfetch.svg)

## 开发板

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

SIZE 是模组的存储容量：`n16r16` 表示 16 MB Flash 和 16 MB PSRAM。
另有 `n32r16`、`n16r32`，Zero 还有 `n32r32`。容量更小的模组不能使用。

没有开发板？在[乐鑫模拟器](https://espressif.github.io/esp-emulator/)中选择芯片
ESP32-S31，载入 `esp32s31-emulator` 的 `flash.bin`。启动可能需要 10 分钟，没有蓝牙。

## 快速开始

1. 从最新的[发布版本](https://github.com/annoyedmilk/esp32-s31-linux/releases)
   下载对应构建的 `*-<build>.zip` 并解压，其中有该开发板所需的全部文件。
2. 安装烧录工具：`pip install "esptool==5.7.0"`
3. 连接开发板并烧录（zip 中的 `INSTALL.txt` 说明使用哪个端口）：

   ```sh
   esptool --chip esp32s31 -p PORT -b 921600 write-flash 0x0 flash.bin
   ```

4. 仅当 zip 中有 `disk.img.xz` 时：用 [Etcher](https://etcher.io/) 将其写入
   microSD 卡或 U 盘，然后将磁盘插入开发板。
5. 在同一端口打开终端，波特率 115200，按复位键，即以 root 身份登录。

下一步：[连接 Wi-Fi](docs/usage.zh-CN.md#wi-fi) 和
[SSH](docs/usage.zh-CN.md#ssh)。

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

所有开发板都有 Wi-Fi、蓝牙、SSH、防火墙、WireGuard、GPIO 工具和
Home Assistant 蓝牙代理。内存取决于模组：16 MB PSRAM 时，Linux 有
10 到 12 MiB 内存。没有音频和摄像头驱动。

## 文档

- [使用说明](docs/usage.zh-CN.md)：Wi-Fi、SSH、蓝牙、Thread、MQTT、GPIO、I2C、
  防火墙、恢复、各开发板的引脚和限制
- [从源码构建](docs/building.zh-CN.md)
- [内部原理](docs/internals.md)（英文）：移植的工作原理、如何添加开发板和官方文档
- [更新日志](CHANGELOG.md)（英文）

## 许可证

构建系统和脚本采用 MIT 许可证。内核、引导程序和其他部分有各自的许可证：
见[许可证](docs/building.zh-CN.md#许可证)。
