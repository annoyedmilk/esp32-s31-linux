# 使用说明

[English](usage.md) | 简体中文

> 本文译自 [usage.md](usage.md)。两者不同时，以英文版为准。

完成 [README](../README.zh-CN.md) 中的快速开始之后，如何使用开发板。

- 开始：[终端](#终端)、[Wi-Fi](#wi-fi)、[SSH](#ssh)
- [各开发板](#各开发板)：各自的功能和引脚
- [程序](#程序)
- [功能说明](#功能说明)：蓝牙、Thread、MQTT、GPIO、I2C、LED、以太网、
  WireGuard、防火墙、网页、开机自启动、LCD、恢复、时间
- [限制](#限制)

## 终端

| 开发板 | 端口 |
| --- | --- |
| Function-CoreBoard-1 | USB 转串口的端口，芯片为 CP2102N 或 CH9102X |
| Korvo-1 | UART Type-C 口，USB 转串口芯片为 CP2102N |
| ESP32-S31-WROOM 模组 | UART0：GPIO58（TX）和 GPIO59（RX） |
| FeatherS31[D] | USB-C 口，需先按 USB 按键：粉色 LED 熄灭 |
| Touch-LCD-4.3C | USB-C 口，USB 转串口芯片为 CH343P |
| Waveshare Zero | USB-C 口 |
| WeAct | USB-C 口 USB@FS |

模组包括 WROOM-1、-1U、-3 和 -3U，可在任何引出 UART0 的开发板上使用。
控制台显示 `=== ESP32-S31 Linux / Buildroot ===` 后，即以 root 身份登录。

不带 LCD 的开发板在 UART0（`ttyS0`）和芯片的原生 USB 口，即 USB Serial/JTAG
（`ttyGS0`）上都有控制台。UART0 可用 `stty` 设为 9767 波特至 5 Mbaud。
在带 LCD 的开发板上，面板占用原生 USB 的引脚，LCD 上显示一个控制台：
连接 USB 键盘并在 `tty1` 上登录，会启动一个 `tmux` 桌面。

## Wi-Fi

### 连接

```sh
wpa_passphrase "<ssid>" "<passphrase>" >> /etc/wpa_supplicant.conf
/etc/init.d/S40wifi restart
wpa_cli status
```

配置在重启后保留。对于 WPA3 和 WPA2/WPA3 网络，network 块需要
`key_mgmt=WPA-PSK SAE`、`ieee80211w=1`，并以 `psk="..."` 的形式写入密码。

磁盘开发板也可以从电脑获取网络配置：把 `wpa_supplicant.conf` 放到磁盘 p1
（FAT 分区）上。此时 `S40wifi` 使用该文件，而不使用
`/etc/wpa_supplicant.conf`。

| 命令 | 用途 |
| --- | --- |
| `iw dev wlan0 link` | 显示连接状态 |
| `/usr/share/examples/wifi-scan.sh` | 列出范围内的网络 |
| `/usr/share/examples/wifi-monitor.sh [COUNT]` | 显示 802.11 帧（磁盘开发板） |

Korvo-1 上的大致吞吐量：

| | 发送 | 接收 |
| --- | --- | --- |
| 仅 Wi-Fi | 45 Mbit/s | 36 Mbit/s |
| 蓝牙代理扫描期间 | 17 Mbit/s | 21 Mbit/s |
| Thread 射频接收期间 | 12 Mbit/s | 17 Mbit/s |

### 接入点

```sh
/usr/share/examples/ap.sh SSID PASSPHRASE [--nat eth0]
```

该命令在 192.168.4.1 启动 WPA2 接入点。客户端获得 192.168.4.100 到
192.168.4.200 的地址，只能访问开发板；加 `--nat` 时也能访问另一个接口。
`dumpleases -f /var/run/udhcpd.wlan0.leases` 列出租约。
`/etc/init.d/S40wifi restart` 切回 station 模式。

## SSH

控制台以 root 身份登录。Dropbear 只允许 root 使用密钥通过 SSH 登录。
在开发板的控制台上添加你的公钥（一行）：

```sh
mkdir -p /root/.ssh && chmod 700 /root/.ssh && echo 'ssh-ed25519 AAAA... you@host' >> /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys && sync
```

然后在电脑上运行：

```sh
ssh root@esp32s31.local
```

- 没有 mDNS 时使用地址：在控制台上用 `ip -4 addr show wlan0` 查看
  （Function-CoreBoard-1 接网线时用 `eth0`）。
- 要核对主机密钥，在控制台上运行
  `dropbearkey -y -f /etc/dropbear/dropbear_ed25519_host_key | tail -1`。
- 写入新的磁盘镜像或运行 `make sdroot` 后，开发板会生成新的主机密钥，且没有
  `authorized_keys`。请重新添加密钥，并在电脑上运行
  `ssh-keygen -R <address>`。
- 自行构建时，将密钥放入 `local-overlay/root/.ssh/authorized_keys`。

## 各开发板

所有开发板都有：

- Wi-Fi（`wlan0`）：station 模式支持 WPA2 和 WPA3 个人版，接入点支持 WPA2
  个人版和 DHCP。Wi-Fi 企业版（PEAP、TTLS、TLS）可用，但未测试。
- 蓝牙（`hci0`）：BlueZ、Home Assistant 蓝牙代理（ESPHome API），
  以及通过蓝牙 LE 设置 Wi-Fi（Improv）。
- SSH（Dropbear，仅密钥）、`curl` HTTPS、带 NAT 的防火墙（`nft`）、
  WireGuard（`wg`），以及局域网名称（`esp32s31.local`，mDNS）。
- 带中断和消抖的 GPIO（libgpiod），以及与 Raspberry Pi 相同的 `pinctrl`。
- 内核崩溃或系统挂起后重启，并保留上次启动的崩溃日志（pstore）。

内存取决于模组。16 MB PSRAM 时，Linux 有 10 到 12 MiB 内存和 6 MiB 的 zram
交换空间。32 MB PSRAM 时，内存约多 16 MiB，zram 交换空间为 16 MiB。

根文件系统取决于开发板。“磁盘开发板”是 Linux 位于 microSD 卡或 U 盘上的开发板：

| | 根文件系统在 Flash 中 | 磁盘开发板（microSD 卡或 U 盘） |
| --- | --- | --- |
| 根文件系统 | squashfs，带可写的 UBIFS overlay | ext4 |
| Swap | zram | 先 zram，再用磁盘 p3 上的 64 MiB |
| `hostapd`、`wg-quick`、传统 BlueZ 工具（`hciconfig`、`hcitool`） | 否 | 是 |
| Thread（IEEE 802.15.4）：用于 Matter 的 OpenThread 边界路由器，`ot-ctl`，或作为 Home Assistant 的射频 | 否 | 是 |

Linux 使用的各开发板硬件：

| 开发板 | 高速 USB | LED | I2C（`/dev/i2c-N`） | 其他 |
| --- | --- | --- | --- | --- |
| Function-CoreBoard-1 | 主机：根文件系统所在的 U 盘 | RGB：GPIO60 | GPIO51（SDA）、GPIO50（SCL） | 千兆以太网（`eth0`） |
| ESP32-S31-WROOM 模组 | 到电脑的以太网（`usb0`） | 否 | 关闭：GPIO47、GPIO48 | |
| FeatherS31[D] | 到电脑的以太网（`usb0`） | RGB：GPIO45，蓝色：GPIO13 | GPIO7、GPIO6 和 GPIO16、GPIO15 | 电池电量计（`/sys/class/power_supply`） |
| Korvo-1 | 主机：键盘、鼠标、存储设备、以太网适配器 | RGB：GPIO37 | GPIO0、GPIO1 | microSD 卡、LCD、触摸（GT1151） |
| Touch-LCD-4.3C | 主机：键盘、鼠标、存储设备、以太网适配器 | 红色：GPIO55 | GPIO0、GPIO1 | microSD 卡、LCD、触摸（GT911）、RTC |
| Waveshare Zero | 否 | RGB：GPIO60 | 关闭：GPIO0、GPIO1 | |
| WeAct | 到电脑的以太网（`usb0`） | RGB：GPIO42 | 否 | microSD 卡 |

Zero 的 USB-C 口是芯片的 USB Serial/JTAG，不能用于以太网。
高速 USB 只引出到板上的两个测试焊盘。

## 程序

各开发板共用四个根文件系统：`flash` 用于 Linux 位于 Flash 中的开发板，`sd`
用于 WeAct，`panel` 用于带 LCD 的开发板，`usb` 用于 Function-CoreBoard-1。

| 根文件系统 | 软件包 |
| --- | --- |
| 全部 | BusyBox、Dropbear、带 CA 证书包的 OpenSSL、`wpa_supplicant`（WPA3、EAP、接入点）及 `wpa_cli` 和 `wpa_passphrase`、`iw`、`curl`、`iperf3`、libgpiod 2 工具、BlueZ（`bluetoothd`、`bluetoothctl`）、Lua、带防火墙的 `nft`、SFTP 服务器、`pinctrl`、`ble-ha`、`wg` |
| `flash` 另有 | MTD 工具（`mtdinfo`、`flash_erase`） |
| `sd`、`panel` 和 `usb` 另有 | `mosquitto_pub`、`mosquitto_sub`、`hostapd`、传统 BlueZ 工具（`hciconfig`、`hcitool`）、OpenThread（`ot-daemon`、`ot-ctl`）、`thread-relay`、bash、coreutils、vim、nano、less、file、tree、bc、htop、fastfetch、strace、`gdbserver`、tcpdump、links、MicroPython、tmux、nnn、ncdu、sqlite3、e2fsprogs、dosfstools |
| `usb` 另有 | `ethtool` |
| `panel` 另有 | `gpm`、`irssi`、`evtest` |

`/etc/motd` 列出入门命令。`/usr/share/examples` 中有示例脚本。

## 功能说明

### 蓝牙

运行 `bluetoothctl`，然后 `scan le`、`scan bredr` 或 `devices`。
`/usr/share/examples/ble-scan.sh 10` 扫描 10 秒。

`ble-ha`（`/etc/default/ble-ha`）为 Home Assistant 提供蓝牙 LE。它不能与
`bluetoothd` 同时运行，因此 `ble-ha` 运行时 `bluetoothctl` 不能使用。
它有两个用途：

- **蓝牙代理。** `/usr/share/examples/ha-bluetooth.sh HA_ADDRESS` 启动代理，
  之后每次开机也会启动，通过 TCP 端口 6053 上的 ESPHome API 工作。
  `ha-bluetooth.sh off` 结束代理。该 API 没有加密：防火墙只接受来自
  `BT_PROXY_ALLOW` 中主机的连接。代理只提供广播数据：Home Assistant
  不能通过它连接设备。已用 Home Assistant 2026.12.3 测试。
- **设置 Wi-Fi（Improv Wi-Fi）。** 当开发板没有 Wi-Fi 网络也没有默认路由时，
  范围内的任何设备都可以通过蓝牙 LE 为它设置网络。只有在 30 秒内获得地址时，
  开发板才会保留该网络。`IMPROV=no` 关闭此功能。

### Thread

仅限磁盘开发板。

| 命令 | 用途 |
| --- | --- |
| `thread-start [eth0]` | 在 `wlan0` 或 `eth0` 上启动边界路由器 |
| `thread-start stop` | 将其停止 |
| `ot-ctl state` | 显示状态 |
| `ot-ctl dataset active -x` | 打印数据集 |

组建网络：

```sh
ot-ctl dataset init new
ot-ctl dataset commit active
ot-ctl ifconfig up
ot-ctl thread start
```

Thread 设备通过 NAT64（192.168.255.0/24）访问 IPv4 主机。
`/usr/share/examples/thread-hub.sh` 组建网络，并将 UDP 4242 端口收到的
每个数据报记录到磁盘 p1 上。

把数据集交给设备的方法：

- chip-tool：`chip-tool pairing code-thread 1 hex:DATASET SETUPCODE`。
  在 Linux PC 上，
  `sysctl -w net.ipv6.conf.IFACE.accept_ra_rt_info_max_plen=64` 提供到
  Mesh 网络的路由。
- 手机应用：`thread-share [MINUTES]` 打印一个临时密钥，有效 1 到 10 分钟
  （默认 2 分钟）。`thread-share stop` 结束该密钥。
- 不使用 Matter 的 Thread 设备：`ot-ctl commissioner start`，然后
  `ot-ctl commissioner joiner add * PSKD`。

**作为 Home Assistant 的射频。** `/usr/share/examples/ha-thread.sh HA_ADDRESS`
通过 TCP 端口 6638 将射频交给 Home Assistant（`/etc/default/thread` 中的
`THREAD_MODE=relay` 和 `RELAY_ALLOW`）。`ha-thread.sh off` 结束中继。

- 该端口可以完全控制射频：防火墙只接受来自 `RELAY_ALLOW` 的连接。重新加载
  防火墙后，请运行 `thread-start stop` 和 `thread-start`。
- 已通过 Wi-Fi 测试：使用 OpenThread Docker 镜像（另装 `socat`）中的
  `otbr-agent`，并在 Home Assistant 2026.12.3 中通过 `otbr-agent` 的 REST API
  使用 OpenThread Border Router 集成。镜像的设置：

  ```text
  OT_RCP_DEVICE=spinel+hdlc+forkpty:///usr/bin/socat?forkpty-arg=-,raw,echo=0&forkpty-arg=tcp:BOARD_ADDRESS:6638
  ```

- 尚未测试：Home Assistant OS 的 OpenThread Border Router 应用（一个占位设备，
  并将 `network_device` 设为 `BOARD_ADDRESS:6638`）。

### MQTT

仅限磁盘开发板。`mosquitto_pub` 和 `mosquitto_sub` 收发消息，支持 TLS
（端口 8883；TLS 需要正确的时间）。`/etc/default/mqtt`（权限 600）包含代理
服务器、用户名、密码、客户端 ID 和 CA 文件。

- `/usr/share/examples/mqtt-report.sh` 向 Home Assistant 发送传感器数据。
- `/usr/share/examples/mqtt-led.sh` 根据 `esp32s31/MQTT_ID/led` 上的 `R G B`
  消息设置 LED。

这两个脚本已用 Home Assistant 2026.12.3 和 Mosquitto 2 测试。

### GPIO

| 命令 | 用途 |
| --- | --- |
| `gpiodetect`、`gpioinfo` | 列出芯片和引脚 |
| `gpioget --numeric -c gpiochip0 PIN` | 读取引脚 |
| `gpioset -t0 -c gpiochip0 PIN=1` | 设置引脚 |
| `gpiomon -p 20ms -c gpiochip0 PIN` | 打印边沿，忽略触点抖动 |
| `/usr/share/examples/gpio.sh PIN [0\|1]` | 读取或设置引脚 |
| `/usr/share/examples/gpio-watch.sh PIN [rising\|falling\|both]` | 打印每个边沿 |
| `/usr/share/examples/button.sh PIN COMMAND` | 每次按下接到 GND 的按键时运行一条命令 |

内核拒绝使用保留引脚。

`pinctrl` 显示和设置引脚的功能、上下拉和电平：

| 命令 | 用途 |
| --- | --- |
| `pinctrl get 47` | 显示一个引脚 |
| `pinctrl funcs 8` | 显示引脚的功能 |
| `pinctrl -p get` | Function-CoreBoard-1 上显示 J2 引脚，Korvo-1 和单独模组上显示模组的焊盘；其他开发板没有编号 |
| `pinctrl set 47 op dh` | 设置引脚。它绕过内核驱动直接写寄存器：只用于调试 |
| `pinctrl -h` | 帮助 |

### I2C

| 命令 | 用途 |
| --- | --- |
| `i2cdetect -l` | 列出总线 |
| `i2cdetect -y 0` | 扫描总线 0 |
| `i2cget -y 0 0x48 0x00` | 读取一个寄存器 |

只扫描你了解的总线，不要向开发板自带的器件写入。

要启用关闭的总线，在 `boards/<board>.dts` 中将其设为 `status = "okay"`，运行
`make firmware`，并加 4.7 kΩ 上拉电阻到 3V3。Function-CoreBoard-1 的排针 J2
上也有这样的总线 `&i2c1`（SDA 在第 13 脚，SCL 在第 14 脚）。

### LED

用于带 RGB LED 的开发板。`/usr/share/examples/led.sh R G B`（0 到 255）设置
WS2812：它写入 `/sys/class/leds/rgb:status` 的 `multi_intensity` 和
`brightness`。在 Korvo-1 上，也可用
`micropython /usr/share/examples/led.py R G B`。

要用 LED 显示状态，在 `/etc/default/led` 中设置 `LED_TRIGGER`（`heartbeat`、
`timer`、`default-on`、带 `LED_NETDEV` 的 `netdev`、`panic`）和 `LED_COLOR`。

### 到电脑的以太网

用于硬件表格中带 `usb0` 的开发板。把高速 USB 口（不是控制台所在的口）接到
Linux 或 macOS 电脑。电脑得到地址 10.55.0.1，开发板为 `10.55.0.2`：

```sh
ssh root@10.55.0.2
```

- FeatherS31 只有一个接口：上电后为高速 USB 口（粉色 LED 亮），按下 USB 按键后
  变为控制台。
- 每次启动的 MAC 地址都不同。
- Windows 没有该设备（CDC ECM）的驱动。

### 以太网适配器

用于带 LCD 的开发板。USB 以太网适配器（CDC ECM 或 NCM、ASIX
AX88179、Realtek RTL8152 或 RTL8153）成为 `eth0` 并通过 DHCP 获取地址。
`/usr/share/examples/report.sh URL` 通过 HTTPS 发送运行时间和空闲内存。

### WireGuard

1. `/usr/share/examples/wg-setup.sh [PORT]` 生成密钥对和
   `/etc/wireguard/wg0.conf`（权限 600），并打印公钥。
2. 把对端的公钥、`Endpoint` 和 `AllowedIPs` 写入 `wg0.conf`（`wg setconf`
   的格式：没有 `Address`、`DNS` 或 `MTU`）。
3. 在 `/etc/default/wireguard` 中设置 `WG=yes`、`WG_ADDRESS`、`WG_ROUTES` 和
   `WG_MTU`。
4. 运行 `/etc/init.d/S42wireguard restart`。`wg show` 显示握手。

CPU 限制吞吐量。

### 防火墙

`/etc/nftables.conf` 在启动时加载。防火墙丢弃并记录所有新连接，以下除外：

| 打开 | 时间 |
| --- | --- |
| ping、mDNS、SSH、DHCP 回复 | 始终 |
| Thread Mesh 流量和边界代理（UDP 49191 和 49192） | 始终，磁盘开发板 |
| DHCP（UDP 67） | 在接入点和到电脑的 USB 口上 |
| `wg0` 的 `ListenPort` | WireGuard 运行时 |
| TCP 6053，面向 `BT_PROXY_ALLOW` | 蓝牙代理运行时 |
| TCP 6638，面向 `RELAY_ALLOW` | Thread 中继运行时 |

以下命令打开一个端口，直到下次重启。在该文件中加一行可永久保留。

```sh
nft insert rule inet filter input tcp dport 8080 accept
```

### 网页

打开端口 8080，然后
`httpd -p 8080 -h /usr/share/examples/www` 提供一个可设置引脚的网页，在
磁盘开发板上还可设置 LED。网页没有密码：只在可信的网络中打开该端口。

### 开机自启动

开发板运行磁盘 p1 上的 `autostart.sh`（microSD 卡为
`/mnt/sd`，U 盘为 `/mnt/usb`），或
`/root/autostart.sh`。输出保存在 `/tmp/autostart.log`。
`/usr/share/examples/autostart.sh` 是模板。
`scp file root@<address>:/mnt/sd/` 可将文件复制到 p1。

### LCD

`/usr/share/examples/touch.sh` 打印触摸事件。LCD 上 tmux 的按键：

| 按键 | 用途 |
| --- | --- |
| `Ctrl-b c` | 打开新窗口 |
| `Ctrl-b n` | 切换到下一个窗口 |
| `Ctrl-b %`、`Ctrl-b "` | 分屏 |
| `Ctrl-b d` | 退出登录 |
| `Alt-F2`、`Alt-F1` | 显示内核消息（`tty2`），以及返回 |

### 恢复

- **重启。** 内核崩溃 10 秒后，或用户空间停止 60 秒后，开发板自动重启
  （`/etc/init.d/S15watchdog stop` 将其关闭）。
- **崩溃日志。** 崩溃或看门狗重启后，日志位于磁盘 p1 的 `crash/` 中（根文件系统
  在 Flash 中时为 `/root/crash`）。如果开发板尚未保存日志，复位键和断电会清除它。
- **SysRq** 可通过 `/proc/sysrq-trigger` 使用：`s` 同步，`u` 以只读方式重新
  挂载，`b` 重启。
- **出厂状态**，根文件系统在 Flash 中时：运行 `flash_erase /dev/mtd1 0 0`
  再重启，可将根文件系统恢复为镜像状态。这会擦除你的文件。

### 时间

只有 Touch-LCD-4.3C 有 RTC。`ntpd` 使用 DHCP 提供的 NTP 服务器和
`/etc/default/ntp` 中的 `NTP_SERVERS`（`pool.ntp.org`）；`NTP=no` 将其
关闭。时钟为 UTC。用 `/etc/default/tz` 中的 POSIX 字符串设置本地时区，
例如 `TZ="CST-8"`；在磁盘开发板上也可以用
`ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime`。

## 限制

- 磁盘开发板没有根磁盘时无法启动，内核会一直等待磁盘。
- `/etc/os-release` 中的 `IMAGE_VERSION` 是根文件系统的版本。引导程序在启动日志
  开头以 `App version` 打印 flash 镜像的版本。在磁盘开发板上，二者分别更新：
  flash 镜像和磁盘须来自同一发布版本。在带 LCD 的开发板上，内核还从 microSD 卡加载其
  模块。
- `flash.bin` 和 `make flash` 不写入 `data` 分区，因此根文件系统在 Flash 中时，
  更新后你的文件保留。
- `poweroff` 使芯片进入 Deep-sleep 模式，只有复位键能再次启动它。
- 无线固件发生致命错误时会重启整个芯片，Linux 也随之重启且不执行 sync，与断电
  相同：尚未写入 flash 或磁盘的数据会丢失。
- Linux 以单处理器模式运行。不使用 FPU（只有 F，没有 D），因此用户空间使用
  软浮点。
- 使用 WPA3-SAE 时，第一次连接可能失败，`wpa_supplicant` 会自动重试。
- 接入点请使用 WPA2（`ap.sh`）。接入点上的 WPA3（SAE）和受保护管理帧
  （PMF）暂时还不能正常工作。station 模式不受影响。
- `hcitool lescan` 无法使用。请使用 `bluetoothctl` 和 `scan le`。
- 没有音频和摄像头驱动。
- 内核没有 kallsyms、debugfs、ftrace、perf events、`/proc/config.gz`、
  core dump 和 `/dev/mem`：它们占用 RAM。内核 oops 只显示地址，不显示函数名。
  在带 LCD 的开发板上，模块可以加载但不能卸载（没有 `rmmod`），内核只导出其自身
  模块使用的符号（`TRIM_UNUSED_KSYMS`）：需要其他符号的树外模块无法加载。
- 请使用能提供足够电流的电源。在电脑的 USB 端口上，Korvo-1 在负载下出现过
  一次欠压复位和一次电源毛刺复位。
