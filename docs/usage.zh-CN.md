# 使用开发板

[English](usage.md) | 简体中文

> 本文译自 [usage.md](usage.md)。两者不同时，以英文版为准。

本指南从 [README](../README.zh-CN.md) 的快速开始之后讲起：Linux 已经在开发板上运行，
你也已经打开了终端。

- 第一步：[打开终端](#打开终端)、[Wi-Fi](#wi-fi)、[SSH](#ssh)
- [了解你的开发板](#了解你的开发板)：它的功能和引脚
- [程序](#程序)：已安装的软件
- [操作方法](#操作方法)：蓝牙、Thread、MQTT、引脚、I2C、LED、以太网、WireGuard、防火墙、
  网页、开机自启动、LCD、恢复、时间
- [限制](#限制)：哪些功能不能使用，以及需要注意什么

## 打开终端

把电脑连接到下面的端口，然后以 115200 波特率打开终端：

| 开发板 | 端口 |
| --- | --- |
| Function-CoreBoard-1 | USB 转串口的端口，芯片为 CP2102N 或 CH9102X |
| Korvo-1 | UART Type-C 口，USB 转串口芯片为 CP2102N |
| ESP32-S31-WROOM 模组 | UART0：GPIO58（TX）和 GPIO59（RX） |
| FeatherS31[D] | USB-C 口，需先按 USB 按键：粉色 LED 熄灭 |
| Touch-LCD-4.3C | USB-C 口，USB 转串口芯片为 CH343P |
| Waveshare Zero | USB-C 口 |
| WeAct | USB-C 口 USB@FS |

看到 `=== ESP32-S31 Linux / Buildroot ===` 时，你已经以 root 身份登录。

WROOM 模组包括 WROOM-1、-1U、-3 和 -3U。它们可以在任何引出 UART0 的开发板上使用。

**如果你的开发板有 LCD：** 你也可以直接在开发板上操作。连接 USB 键盘，然后在 LCD 上登录。
这会打开一个 `tmux` 桌面，它有[自己的按键](#使用-lcd)。

**如果你的开发板没有 LCD：** 你可以使用 UART0（`ttyS0`）或芯片的原生 USB 口（`ttyGS0`）。
要更改 UART0 的速度，请使用 `stty`，范围是 9767 波特到 5 Mbaud。

## Wi-Fi

### 连接 Wi-Fi 网络

只需连接一次。以后每次重启，开发板都会自动重新加入该网络。

1. 添加你的网络。请换成你的网络名称和密码：

   ```sh
   wpa_passphrase "MyNetwork" "MyPassword" >> /etc/wpa_supplicant.conf
   ```

2. 重启 Wi-Fi：

   ```sh
   /etc/init.d/S40wifi restart
   ```

3. 等待几秒，然后检查连接：

   ```sh
   wpa_cli status
   ```

看到 `wpa_state=COMPLETED` 和 `ip_address` 时，连接就成功了。

**如果你的网络使用 WPA3 或 WPA2/WPA3：** 跳过第 1 步，改为把以下内容加入
`/etc/wpa_supplicant.conf`：

```text
network={
	ssid="MyNetwork"
	psk="MyPassword"
	key_mgmt=WPA-PSK SAE
	ieee80211w=1
}
```

**如果开发板还没有联网，并且 Linux 位于 microSD 卡或 U 盘上：** 你可以在电脑上设置 Wi-Fi。
把卡或 U 盘插入电脑，在它的 FAT 分区上保存一个名为 `wpa_supplicant.conf` 的文件。文件中先写
下面这一行，再写上面的网络内容：

```text
ctrl_interface=/var/run/wpa_supplicant
```

开发板会使用这个文件，而不使用 `/etc/wpa_supplicant.conf`。

以下命令可以帮助你使用 Wi-Fi：

| 命令 | 用途 |
| --- | --- |
| `iw dev wlan0 link` | 显示连接状态 |
| `/usr/share/examples/wifi-scan.sh` | 列出范围内的网络 |
| `/usr/share/examples/wifi-monitor.sh [COUNT]` | 显示 802.11 帧（磁盘开发板） |

### Wi-Fi 有多快？

蓝牙、Thread 和 Wi-Fi 共用一个射频，因此其他功能工作时，Wi-Fi 会变慢。以下是 Korvo-1 上的
典型速度：

| | 发送 | 接收 |
| --- | --- | --- |
| 仅 Wi-Fi | 45 Mbit/s | 36 Mbit/s |
| 蓝牙代理扫描期间 | 17 Mbit/s | 21 Mbit/s |
| Thread 射频接收期间 | 12 Mbit/s | 17 Mbit/s |

### 把开发板用作接入点

其他设备可以直接连接到开发板。此时，开发板会离开原来的 Wi-Fi 网络。

```sh
/usr/share/examples/ap.sh MyBoard MyPassword
```

该命令启动名为 `MyBoard` 的 WPA2 网络。开发板的地址是 192.168.4.1，其他设备获得
192.168.4.100 到 192.168.4.200 的地址。它们只能访问开发板。

- 要让这些设备通过另一个接口访问外部网络，请加上 `--nat eth0`。
- 要查看哪些设备获得了地址，请运行 `dumpleases -f /var/run/udhcpd.wlan0.leases`。
- 要回到原来的 Wi-Fi 网络，请运行 `/etc/init.d/S40wifi restart`。

## SSH

使用 SSH，你可以在电脑上操作开发板，不需要连接线。为了安全，root 只能用密钥登录，不能用密码
登录。

1. 在电脑上显示你的公钥。如果还没有公钥，请先用 `ssh-keygen` 创建。

   ```sh
   cat ~/.ssh/id_ed25519.pub
   ```

2. 在开发板的终端中添加密钥。把 `ssh-ed25519 AAAA...` 换成你的密钥：

   ```sh
   mkdir -p /root/.ssh && chmod 700 /root/.ssh && echo 'ssh-ed25519 AAAA... you@host' >> /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys && sync
   ```

3. 在电脑上登录：

   ```sh
   ssh root@esp32s31.local
   ```

**如果电脑找不到 `esp32s31.local`：** 请使用开发板的地址。在开发板的终端中运行
`ip -4 addr show wlan0` 即可看到地址。如果你使用千兆以太网，请改用 `eth0`。

**如果你写入了新的磁盘镜像，或运行了 `make sdroot`：** 开发板会有新的主机密钥，并且不再有
你的密钥。请重新添加密钥，并在电脑上运行 `ssh-keygen -R esp32s31.local`。

**如果你自行构建镜像：** 把密钥放入 `local-overlay/root/.ssh/authorized_keys`。这样，每个新
镜像都会包含它。

要核对开发板的主机密钥，请在它的终端中运行：

```sh
dropbearkey -y -f /etc/dropbear/dropbear_ed25519_host_key | tail -1
```

## 了解你的开发板

在每种开发板上，你都可以使用：

- **Wi-Fi**（`wlan0`）：加入 WPA2 和 WPA3 个人版网络，或启动 WPA2 接入点。Wi-Fi 企业版
  （PEAP、TTLS、TLS）可用，但未测试。
- **蓝牙**（`hci0`）：使用 BlueZ，把开发板用作 Home Assistant 的蓝牙代理，或通过蓝牙 LE
  设置 Wi-Fi。
- **网络工具：** SSH、使用 `curl` 的 HTTPS、带 NAT 的防火墙（`nft`）和 WireGuard（`wg`）。
  开发板在局域网中的名称是 `esp32s31.local`。
- **引脚：** 用 libgpiod 读取、设置和监视 GPIO 引脚，或像在 Raspberry Pi 上一样使用
  `pinctrl`。
- **崩溃日志：** 崩溃或挂起后，开发板会重启并保存日志。

### 内存

内存取决于你的模组。Linux 把其中一部分压缩后用作交换空间（zram）。

| 模组的 PSRAM | Linux 的内存 | zram 交换空间 |
| --- | --- | --- |
| 16 MB | 10 到 12 MiB | 6 MiB |
| 32 MB | 约多 16 MiB | 16 MiB |

### Linux 在哪里

有些开发板的 Linux 位于 Flash 中。其他开发板从 microSD 卡或 U 盘启动 Linux，本指南称它们为
*磁盘开发板*。磁盘开发板的空间更大，因此有更多程序：

| | 根文件系统在 Flash 中 | 磁盘开发板（microSD 卡或 U 盘） |
| --- | --- | --- |
| 根文件系统 | squashfs，带可写的 UBIFS overlay | ext4 |
| Swap | zram | 先 zram，再用磁盘 p3 上的 64 MiB |
| `hostapd`、`wg-quick`、传统 BlueZ 工具（`hciconfig`、`hcitool`） | 否 | 是 |
| Thread（IEEE 802.15.4）：用于 Matter 的 OpenThread 边界路由器，`ot-ctl`，或作为 Home Assistant 的射频 | 否 | 是 |

磁盘有三个分区：p1 是电脑可以读取的 FAT 分区（在开发板上是 `/mnt/sd` 或 `/mnt/usb`），p2 是
Linux，p3 是交换空间。

### 端口和引脚

| 开发板 | 高速 USB | LED | I2C（`/dev/i2c-N`） | 其他 |
| --- | --- | --- | --- | --- |
| Function-CoreBoard-1 | 主机：根文件系统所在的 U 盘 | RGB：GPIO60 | GPIO51（SDA）、GPIO50（SCL） | 千兆以太网（`eth0`） |
| ESP32-S31-WROOM 模组 | 到电脑的以太网（`usb0`） | 否 | 关闭：GPIO47、GPIO48 | |
| FeatherS31[D] | 到电脑的以太网（`usb0`） | RGB：GPIO45，蓝色：GPIO13 | GPIO7、GPIO6 和 GPIO16、GPIO15 | 电池电量计（`/sys/class/power_supply`） |
| Korvo-1 | 主机：键盘、鼠标、存储设备、以太网适配器 | RGB：GPIO37 | GPIO0、GPIO1 | microSD 卡、LCD、触摸（GT1151） |
| Touch-LCD-4.3C | 主机：键盘、鼠标、存储设备、以太网适配器 | 红色：GPIO55 | GPIO0、GPIO1 | microSD 卡、LCD、触摸（GT911）、RTC |
| Waveshare Zero | 否 | RGB：GPIO60 | 关闭：GPIO0、GPIO1 | |
| WeAct | 到电脑的以太网（`usb0`） | RGB：GPIO42 | 否 | microSD 卡 |

Waveshare Zero 的 USB-C 口只用于终端和烧录工具。它不能用于以太网，因为高速 USB 只引出到两个
测试焊盘。

## 程序

各开发板共用四个 Linux 镜像：`flash` 用于 Linux 位于 Flash 中的开发板，`sd` 用于 WeAct，
`panel` 用于带 LCD 的开发板，`usb` 用于 Function-CoreBoard-1。

| 根文件系统 | 软件包 |
| --- | --- |
| 全部 | BusyBox、Dropbear、带 CA 证书包的 OpenSSL、`wpa_supplicant`（WPA3、EAP、接入点）及 `wpa_cli` 和 `wpa_passphrase`、`iw`、`curl`、`iperf3`、libgpiod 2 工具、BlueZ（`bluetoothd`、`bluetoothctl`）、Lua、带防火墙的 `nft`、SFTP 服务器、`pinctrl`、`ble-ha`、`wg` |
| `flash` 另有 | MTD 工具（`mtdinfo`、`flash_erase`） |
| `sd`、`panel` 和 `usb` 另有 | `mosquitto_pub`、`mosquitto_sub`、`hostapd`、传统 BlueZ 工具（`hciconfig`、`hcitool`）、OpenThread（`ot-daemon`、`ot-ctl`）、`thread-relay`、bash、coreutils、vim、nano、less、file、tree、bc、htop、fastfetch、strace、`gdbserver`、tcpdump、links、MicroPython、tmux、nnn、ncdu、sqlite3、e2fsprogs、dosfstools |
| `usb` 另有 | `ethtool` |
| `panel` 另有 | `gpm`、`irssi`、`evtest` |

要查看可以先试用的命令，请运行 `cat /etc/motd`。`/usr/share/examples` 中有示例脚本。

## 操作方法

### 使用蓝牙

要查看周围的设备，请扫描 10 秒：

```sh
/usr/share/examples/ble-scan.sh 10
```

要进行更多操作，请运行 `bluetoothctl`。然后输入 `scan le` 查找蓝牙 LE 设备，输入 `scan bredr`
查找传统蓝牙设备，或输入 `devices` 查看列表。

### 为 Home Assistant 添加蓝牙

开发板可以用作蓝牙代理，这样 Home Assistant 也能收到开发板附近蓝牙 LE 设备的数据。请把
`HA_ADDRESS` 换成你的 Home Assistant 的地址：

```sh
/usr/share/examples/ha-bluetooth.sh HA_ADDRESS
```

Home Assistant 会把开发板识别为 ESPHome 设备。如果没有找到，请添加 ESPHome 集成，并填写开发板
的地址和端口 6053。代理在每次开机时也会启动。要关闭它，请运行
`/usr/share/examples/ha-bluetooth.sh off`。

- Home Assistant 能收到设备广播的数据，但不能连接这些设备。
- 该连接没有加密。防火墙只接受 `/etc/default/ble-ha` 的 `BT_PROXY_ALLOW` 中的地址。
- 代理运行时，`bluetoothctl` 不能使用。

已用 Home Assistant 2026.12.3 测试。

### 通过蓝牙设置 Wi-Fi

新的开发板没有网络。你可以用支持 Improv Wi-Fi 的应用或网页，通过蓝牙 LE 为它设置网络。如果
开发板在 30 秒内获得地址，就会保留该网络。

只有当开发板没有 Wi-Fi 网络，也没有其他连接时，此功能才会打开。在此期间，范围内的任何人都可以
为开发板设置网络。要关闭此功能，请在 `/etc/default/ble-ha` 中设置 `IMPROV=no`。

### 设置 Thread 网络

*仅限磁盘开发板。*

开发板可以用作 Thread 边界路由器，把 Matter 传感器等 Thread 设备连接到你的网络。

1. 启动边界路由器：

   ```sh
   thread-start
   ```

2. 创建新的 Thread 网络：

   ```sh
   ot-ctl dataset init new
   ot-ctl dataset commit active
   ot-ctl ifconfig up
   ot-ctl thread start
   ```

3. 检查状态：

   ```sh
   ot-ctl state
   ```

看到 `leader` 时，网络就准备好了。

边界路由器使用 Wi-Fi。要使用以太网，请运行 `thread-start eth0`。要停止它，请运行
`thread-start stop`。Thread 设备通过 NAT64（192.168.255.0/24）访问 IPv4 主机。

#### 把设备加入 Thread 网络

新设备需要*数据集*，即 Thread 网络的名称和密钥。请选择适合你的设备的方法：

- **使用手机应用：** 运行 `thread-share`，然后在应用中输入显示的密钥。密钥在 2 分钟内有效。
  如果需要更长时间，请加上 1 到 10 分钟，例如 `thread-share 5`。要提前结束，请运行
  `thread-share stop`。
- **使用 chip-tool：** 在开发板上运行 `ot-ctl dataset active -x` 查看数据集，然后运行
  `chip-tool pairing code-thread 1 hex:DATASET SETUPCODE`。在 Linux 电脑上，还要运行
  `sysctl -w net.ipv6.conf.IFACE.accept_ra_rt_info_max_plen=64`，让电脑能找到 Thread 网络。
- **不使用 Matter：** 运行 `ot-ctl commissioner start`，然后运行
  `ot-ctl commissioner joiner add * PSKD`。

#### 记录 Thread 传感器的数据

`/usr/share/examples/thread-hub.sh` 会创建 Thread 网络，并把 4242 端口上的每条 UDP 消息写入
磁盘 p1 上的文件。要停止它，请按 Ctrl-C。

### 把 Thread 射频交给 Home Assistant

*仅限磁盘开发板。*

Home Assistant 可以通过网络使用开发板的 Thread 射频：

```sh
/usr/share/examples/ha-thread.sh HA_ADDRESS
```

它在每次开机时也会启动。要关闭它，请运行 `/usr/share/examples/ha-thread.sh off`。

- Home Assistant 连接到 TCP 端口 6638。该端口可以完全控制射频，因此防火墙只接受
  `/etc/default/thread` 的 `RELAY_ALLOW` 中的地址。
- 如果你重新加载了防火墙，请先运行 `thread-start stop`，再运行 `thread-start`。

已通过 Wi-Fi，用 Home Assistant 2026.12.3 及其 OpenThread Border Router 集成测试。该集成使用
`otbr-agent` 的 REST API，`otbr-agent` 来自另装了 `socat` 的 OpenThread Docker 镜像。镜像的
设置如下：

```text
OT_RCP_DEVICE=spinel+hdlc+forkpty:///usr/bin/socat?forkpty-arg=-,raw,echo=0&forkpty-arg=tcp:BOARD_ADDRESS:6638
```

Home Assistant OS 的 OpenThread Border Router 应用尚未测试。它需要一个占位设备，并将
`network_device` 设为 `BOARD_ADDRESS:6638`。

### 收发 MQTT 消息

*仅限磁盘开发板。*

1. 打开 `/etc/default/mqtt`，设置代理服务器的地址、用户名和密码。
2. 把运行时间、空闲内存和 Wi-Fi 信号发送到 Home Assistant：

   ```sh
   /usr/share/examples/mqtt-report.sh
   ```

3. 通过 MQTT 设置 LED。脚本运行时，开发板等待主题 `esp32s31/esp32s31/led` 上的消息，例如
   `0 32 0`（红、绿、蓝）：

   ```sh
   /usr/share/examples/mqtt-led.sh
   ```

主题中的第二个 `esp32s31` 是 `MQTT_ID`。如果你有多块开发板，请为每块设置不同的 `MQTT_ID`。

**如果代理服务器使用 TLS：** 设置 `MQTT_PORT=8883`，并把 `MQTT_CAFILE` 设为代理服务器的 CA
文件。只有开发板的时间正确时，TLS 才能工作。

在自己的脚本中，请使用 `mosquitto_pub` 和 `mosquitto_sub`。这些示例已用 Home Assistant
2026.12.3 和 Mosquitto 2 测试。

### 读取和设置引脚（GPIO）

| 命令 | 用途 |
| --- | --- |
| `gpiodetect`、`gpioinfo` | 列出芯片和引脚 |
| `gpioget --numeric -c gpiochip0 PIN` | 读取引脚 |
| `gpioset -t0 -c gpiochip0 PIN=1` | 设置引脚 |
| `gpiomon -p 20ms -c gpiochip0 PIN` | 打印边沿，忽略触点抖动 |
| `/usr/share/examples/gpio.sh PIN [0\|1]` | 读取或设置引脚 |
| `/usr/share/examples/gpio-watch.sh PIN [rising\|falling\|both]` | 打印每个边沿 |
| `/usr/share/examples/button.sh PIN COMMAND` | 每次按下接到 GND 的按键时运行一条命令 |

开发板自身需要的引脚不能使用，Linux 会拒绝。

要查看或更改引脚的功能、上下拉电阻和电平，请使用 `pinctrl`：

| 命令 | 用途 |
| --- | --- |
| `pinctrl get 47` | 显示一个引脚 |
| `pinctrl funcs 8` | 显示引脚的功能 |
| `pinctrl -p get` | Function-CoreBoard-1 上显示 J2 引脚，Korvo-1 和单独模组上显示模组的焊盘；其他开发板没有编号 |
| `pinctrl set 47 op dh` | 设置引脚。它绕过内核驱动直接写寄存器：只用于调试 |
| `pinctrl -h` | 帮助 |

### 使用 I2C 设备

| 命令 | 用途 |
| --- | --- |
| `i2cdetect -l` | 列出总线 |
| `i2cdetect -y 0` | 扫描总线 0 |
| `i2cget -y 0 0x48 0x00` | 读取一个寄存器 |

只扫描你了解的总线，不要向开发板自带的器件写入。

**如果总线是关闭的：** 请在自己的构建中打开它。

1. 在 `boards/<board>.dts` 中，为该总线设置 `status = "okay"`。
2. 运行 `make firmware`，然后烧录开发板。
3. 在两个引脚与 3V3 之间各接一个 4.7 kΩ 电阻。

Function-CoreBoard-1 还有第二条关闭的总线：排针 J2 上的 `&i2c1`，SDA 在第 13 脚，SCL 在第 14
脚。

### 设置 LED

*仅限带 RGB LED 的开发板。*

在你设置之前，LED 保持熄灭。用三个 0 到 255 的数字设置颜色，依次为红、绿、蓝：

```sh
/usr/share/examples/led.sh 0 32 0
```

要依次显示红、绿、蓝，请不带数字运行该脚本。要关闭 LED，请使用 `0 0 0`。

**用 LED 显示状态：** 在 `/etc/default/led` 中设置 `LED_TRIGGER` 和 `LED_COLOR`，然后重启
开发板。

| `LED_TRIGGER` | LED |
| --- | --- |
| `none` | 在你设置之前保持熄灭 |
| `heartbeat` | 像心跳一样闪烁 |
| `timer` | 闪烁 |
| `default-on` | 常亮 |
| `netdev` | 显示 `LED_NETDEV` 的连接和流量 |
| `panic` | Linux 崩溃时变红 |

在自己的程序中，可以通过 `/sys/class/leds/rgb:status` 使用 LED。先把颜色写入
`multi_intensity`，再把 `255` 写入 `brightness`。Korvo-1 上还有一个 MicroPython 示例：
`/usr/share/examples/led.py`。

### 通过 USB 把开发板连接到电脑

*仅限[端口表](#端口和引脚)中带 `usb0` 的开发板。*

一根 USB 线就能在开发板和电脑之间建立网络，不需要 Wi-Fi。

1. 把开发板的高速 USB 口连接到 Linux 或 macOS 电脑。不要使用终端所在的端口。
2. 在电脑上登录：

   ```sh
   ssh root@10.55.0.2
   ```

开发板的地址始终是 `10.55.0.2`，电脑的地址是 10.55.0.1。开发板上需要有[你的密钥](#ssh)。

- FeatherS31 的两个端口共用一个接口。上电后，它是高速 USB 口，粉色 LED 亮起。按下 USB 按键后，
  它变为终端所在的端口。
- 每次启动时，MAC 地址都会改变。
- Windows 没有这种连接（CDC ECM）的驱动。

### 使用 USB 以太网适配器

*仅限带 LCD 的开发板。*

连接适配器即可。它会成为 `eth0`，开发板会自动获得地址。你可以使用 CDC ECM、CDC NCM、ASIX
AX88179、Realtek RTL8152 或 RTL8153 适配器。

### 把开发板的状态发送到服务器

`/usr/share/examples/report.sh URL` 通过 HTTPS 把运行时间和空闲内存发送到你的服务器。

### 设置 WireGuard

1. 创建密钥。脚本会显示开发板的公钥，请把它添加到对端。

   ```sh
   /usr/share/examples/wg-setup.sh
   ```

2. 在 `/etc/wireguard/wg0.conf` 中，设置对端的 `PublicKey`、`Endpoint` 和 `AllowedIPs`。不要
   在这里添加 `Address`、`DNS` 或 `MTU`。
3. 在 `/etc/default/wireguard` 中，设置 `WG=yes` 和 `WG_ADDRESS`。如果要通过 WireGuard 访问更多
   网络，请把它们加入 `WG_ROUTES`。
4. 启动 WireGuard：

   ```sh
   /etc/init.d/S42wireguard restart
   ```

5. 运行 `wg show`。看到 `latest handshake` 时，连接就成功了。

如果其他设备要连接到你的开发板，请为 `wg-setup.sh` 指定端口，例如 `wg-setup.sh 51820`。开发板
的 CPU 会限制速度。

### 在防火墙中打开端口

防火墙会阻止并记录所有到开发板的新连接，以下除外：

| 打开 | 时间 |
| --- | --- |
| ping、mDNS、SSH、DHCP 回复 | 始终 |
| Thread Mesh 流量和边界代理（UDP 49191 和 49192） | 始终，磁盘开发板 |
| DHCP（UDP 67） | 在接入点和到电脑的 USB 口上 |
| `wg0` 的 `ListenPort` | WireGuard 运行时 |
| TCP 6053，面向 `BT_PROXY_ALLOW` | 蓝牙代理运行时 |
| TCP 6638，面向 `RELAY_ALLOW` | Thread 中继运行时 |

要打开一个端口（例如 8080）直到下次重启：

```sh
nft insert rule inet filter input tcp dport 8080 accept
```

要让它一直打开，请在 `/etc/nftables.conf` 中添加规则。

### 用网页设置引脚

1. [打开端口 8080](#在防火墙中打开端口)。
2. 启动网页服务器：

   ```sh
   httpd -p 8080 -h /usr/share/examples/www
   ```

3. 在浏览器中打开 `http://esp32s31.local:8080`。

在磁盘开发板上，你还可以设置 LED。网页没有密码，因此只在你信任的网络中打开该端口。

### 开机时启动程序

把命令保存为 `/root/autostart.sh`。开发板每次开机都会运行这个文件。示例见
`/usr/share/examples/autostart.sh`。

在磁盘开发板上，你也可以把 `autostart.sh` 保存到磁盘的 p1。此时，开发板使用这个文件，而不使用
`/root` 中的文件。要通过网络复制它：

```sh
scp autostart.sh root@esp32s31.local:/mnt/sd/
```

在 Function-CoreBoard-1 上，请使用 `/mnt/usb/`。如果程序没有启动，请查看 `/tmp/autostart.log`。

### 使用 LCD

在 LCD 上登录后，你就进入了 `tmux`。可以使用以下按键：

| 按键 | 用途 |
| --- | --- |
| `Ctrl-b c` | 打开新窗口 |
| `Ctrl-b n` | 切换到下一个窗口 |
| `Ctrl-b %`、`Ctrl-b "` | 分屏 |
| `Ctrl-b d` | 退出登录 |
| `Alt-F2`、`Alt-F1` | 显示内核消息（`tty2`），以及返回 |

要测试触摸屏，请运行 `/usr/share/examples/touch.sh`，然后触摸 LCD。要停止，请按 Ctrl-C。

### 恢复开发板

**如果 Linux 停止响应：** 请等待。内核崩溃 10 秒后，或所有程序挂起 60 秒后，开发板会重启。要关闭
60 秒后的重启，请运行 `/etc/init.d/S15watchdog stop`。

**要查明崩溃的原因：** 请查看磁盘 p1 上 `crash/` 中的日志。如果 Linux 位于 Flash 中，日志在
`/root/crash`。在开发板重启之前，不要按复位键，也不要断电，否则日志会丢失。

**如果开发板几乎没有响应，要重启它：** 请输入以下命令。它们会保存数据、保护磁盘并重启开发板：

```sh
echo s > /proc/sysrq-trigger
echo u > /proc/sysrq-trigger
echo b > /proc/sysrq-trigger
```

**要擦除全部内容并重新开始：** 如果 Linux 位于 Flash 中，请运行以下命令。这会擦除你的所有文件和
设置：

```sh
flash_erase /dev/mtd1 0 0
reboot
```

在磁盘开发板上，请重新写入磁盘镜像。

### 设置时间

连接到网络时，开发板会从互联网获取时间。时钟使用 UTC。

要使用本地时间，请在 `/etc/default/tz` 中设置 `TZ`。以下是中国的示例：

```sh
TZ="CST-8"
```

在磁盘开发板上，你也可以使用城市名称：

```sh
ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime
```

开发板先询问你的网络提供的时间服务器，再询问 `/etc/default/ntp` 中的 `NTP_SERVERS`
（`pool.ntp.org`）。要关闭此功能，请设置 `NTP=no`。只有 Touch-LCD-4.3C 有在开发板断电时仍能
运行的时钟（RTC）。

## 限制

### 启动和电源

- 磁盘开发板需要 microSD 卡或 U 盘才能启动。没有它，Linux 会一直等待。
- 运行 `poweroff` 后，只有复位键能再次启动开发板。
- 请使用功率足够的电源。使用电脑的 USB 口供电时，Korvo-1 有时会在负载下重启。
- 如果无线固件发生致命错误，整块开发板会重启，与断电相同。尚未保存的数据可能会丢失。

### 更新

- 在磁盘开发板上，请始终写入同一发布版本的 `flash.bin` 和磁盘镜像。在带 LCD 的开发板上，内核
  还会从卡中加载自己的一部分。
- 如果 Linux 位于 Flash 中，更新后你的文件会保留。
- 要查看磁盘上 Linux 的版本，请查看 `/etc/os-release` 中的 `IMAGE_VERSION`。要查看 Flash 镜像
  的版本，请在启动日志的开头查找 `App version`。

### Wi-Fi 和蓝牙

- 在 WPA3 网络中，第一次连接可能会失败。开发板会自动重试。
- 用作接入点时，开发板只支持 WPA2。WPA3（SAE）和受保护的管理帧在这里还不能正常工作。
- `hcitool lescan` 不能使用。请使用 `bluetoothctl` 和 `scan le`。

### 面向开发者

- Linux 只使用两个核中的一个。它不使用 FPU，因为 FPU 不支持双精度（只有 F，没有 D），所以程序
  使用软浮点。
- 为了节省内存，内核没有 kallsyms、debugfs、ftrace、perf events、`/proc/config.gz`、core dump
  和 `/dev/mem`。内核 oops 只显示地址，不显示函数名。
- 在带 LCD 的开发板上，你可以加载内核模块，但不能卸载它们。内核只导出其自身模块使用的符号
  （`TRIM_UNUSED_KSYMS`）。需要其他符号的外部模块无法加载。
- 没有音频和摄像头驱动。
