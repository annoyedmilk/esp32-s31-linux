# Usage

English | [简体中文](usage.zh-CN.md)

How to use the board after the quick start in the [README](../README.md).

## The terminal

| Board | Port |
| --- | --- |
| Function-CoreBoard-1 | The USB-to-UART port, with a CP2102N or CH9102X USB bridge |
| Korvo-1 | The UART Type-C port, with a CP2102N USB bridge |
| ESP32-S31-WROOM modules | UART0: GPIO58 (TX) and GPIO59 (RX) |
| FeatherS31[D] | The USB-C port, after a push of the USB button: the pink LED goes off |
| Touch-LCD-4.3C | The USB-C port, with a CH343P USB bridge |
| Waveshare Zero | The USB-C port |
| WeAct | The USB-C port USB@FS |

The modules are the WROOM-1, -1U, -3 and -3U, on any board with UART0. When
the console shows `=== ESP32-S31 Linux / Buildroot ===`, you are root.

The boards without an LCD have a console on UART0 (`ttyS0`) and on the native
USB port of the chip, the USB Serial/JTAG (`ttyGS0`). UART0 runs from 9767
baud to 5 Mbaud with `stty`. On the boards with an LCD, the panel uses the
pins of the native USB. Their LCD shows a console: connect a USB keyboard and
log in on `tty1`, which starts a `tmux` desktop.

## Wi-Fi

```sh
wpa_passphrase "<ssid>" "<passphrase>" >> /etc/wpa_supplicant.conf
/etc/init.d/S40wifi restart
wpa_cli status
```

For WPA3 and WPA2/WPA3 networks, the network block needs
`key_mgmt=WPA-PSK SAE`, `ieee80211w=1` and the passphrase as `psk="..."`.
The configuration stays after a reboot. When p1 of the disk (the FAT
partition) has a `wpa_supplicant.conf`, `S40wifi` uses that file and not
`/etc/wpa_supplicant.conf`, so a board without a console can get its
network from a computer.

`iw dev wlan0 link` shows the connection.
`/usr/share/examples/wifi-scan.sh` lists the networks in range, and on
the disk boards `/usr/share/examples/wifi-monitor.sh [COUNT]` shows the
802.11 frames. On the Korvo-1, Wi-Fi gives about 45 Mbit/s TX and
36 Mbit/s RX. While the Bluetooth proxy scans, it gives about 17/21
Mbit/s TX/RX, and while the Thread radio receives, about 12/17.

`/usr/share/examples/ap.sh SSID PASSPHRASE [--nat eth0]` starts a WPA2
access point at 192.168.4.1. The clients get 192.168.4.100 to
192.168.4.200 and reach only the board, or with `--nat` also the other
interface. `dumpleases -f /var/run/udhcpd.wlan0.leases` lists them.
`/etc/init.d/S40wifi restart` goes back to the station.

## SSH

The consoles log in as root. Dropbear takes root over SSH only with a key.
On the console of the board, add your public key (one line):

```sh
mkdir -p /root/.ssh && chmod 700 /root/.ssh && echo 'ssh-ed25519 AAAA... you@host' >> /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys && sync
```

Read the address with `ip -4 addr show wlan0` (`eth0` on the
Function-CoreBoard-1 with a cable), then `ssh root@<address>`, or use
`ssh root@esp32s31.local` (mDNS). To check the host key, run
`dropbearkey -y -f /etc/dropbear/dropbear_ed25519_host_key |
tail -1` on the console. A new disk image or `make sdroot` gives the board a
new host key and no `authorized_keys`; then run `ssh-keygen -R <address>`
on your computer. For your own builds, put the key into
`local-overlay/root/.ssh/authorized_keys`.

## The boards

All boards have:

- Wi-Fi (`wlan0`): a station with WPA2 and WPA3 Personal, and an access point
  with WPA2 Personal and DHCP. Wi-Fi Enterprise (PEAP, TTLS, TLS) is
  available, but not tested.
- Bluetooth (`hci0`) with BlueZ, a Bluetooth proxy for Home Assistant (ESPHome
  API), and Wi-Fi setup over Bluetooth LE (Improv).
- SSH (Dropbear, key only), HTTPS with `curl`, a firewall with NAT (`nft`),
  WireGuard (`wg`), and a name on the LAN (`esp32s31.local`, mDNS).
- GPIO with interrupts and debounce (libgpiod), and `pinctrl` as on the
  Raspberry Pi.
- A reboot after a kernel panic or a hang, with the crash log of the last
  boot (pstore).

The RAM depends on the module. With 16 MB of PSRAM, Linux has 10 to 12 MiB and
a zram swap of 6 MiB. With 32 MB of PSRAM, it has about 16 MiB more, and a
zram swap of 16 MiB.

The root depends on the board. The "disk boards" are those with Linux on a
microSD card or a USB stick:

| | Root in the flash | Disk boards (microSD card or USB stick) |
| --- | --- | --- |
| Root | squashfs, with a writable UBIFS overlay | ext4 |
| Swap | zram | zram, then 64 MiB on p3 of the disk |
| `hostapd`, `wg-quick`, the classic BlueZ tools (`hciconfig`, `hcitool`) | no | yes |
| Thread (IEEE 802.15.4): OpenThread border router for Matter, `ot-ctl`, or the radio of Home Assistant | no | yes |

The hardware of each board that Linux uses:

| Board | High-speed USB | LED | I2C (`/dev/i2c-N`) | Also |
| --- | --- | --- | --- | --- |
| Function-CoreBoard-1 | Host: the root stick | RGB on GPIO60 | GPIO51 (SDA), GPIO50 (SCL) | Gigabit Ethernet (`eth0`) |
| ESP32-S31-WROOM modules | Ethernet to a PC (`usb0`) | no | off: GPIO47, GPIO48 | |
| FeatherS31[D] | Ethernet to a PC (`usb0`) | RGB on GPIO45, blue on GPIO13 | GPIO7, GPIO6 and GPIO16, GPIO15 | Battery gauge (`/sys/class/power_supply`) |
| Korvo-1 | Host: keyboard, mouse, storage, Ethernet adapter | RGB on GPIO37 | GPIO0, GPIO1 | microSD card, LCD, touch (GT1151) |
| Touch-LCD-4.3C | Host: keyboard, mouse, storage, Ethernet adapter | Red on GPIO55 | GPIO0, GPIO1 | microSD card, LCD, touch (GT911), RTC |
| Waveshare Zero | no | RGB on GPIO60 | off: GPIO0, GPIO1 | |
| WeAct | Ethernet to a PC (`usb0`) | RGB on GPIO42 | no | microSD card |

The USB-C port of the Zero is the USB Serial/JTAG of the chip, which cannot do
Ethernet. The high-speed USB is only on two test pads of the board.

## The programs

The boards share four root file systems. The names are those of the disk images.

| Root file system | Packages |
| --- | --- |
| All | BusyBox, Dropbear, OpenSSL with the CA bundle, `wpa_supplicant` (WPA3, EAP, access point) with `wpa_cli` and `wpa_passphrase`, `iw`, `curl`, `iperf3`, the libgpiod 2 tools, BlueZ (`bluetoothd`, `bluetoothctl`), Lua, `nft` with a firewall, an SFTP server, `pinctrl`, `ble-ha`, `wg` |
| `flash` also | The MTD tools (`mtdinfo`, `flash_erase`) |
| `disk-sd`, `disk-panel` and `disk-usb` also | `mosquitto_pub`, `mosquitto_sub`, `hostapd`, the classic BlueZ tools (`hciconfig`, `hcitool`), OpenThread (`ot-daemon`, `ot-ctl`), `thread-relay`, bash, coreutils, vim, nano, less, file, tree, bc, htop, fastfetch, strace, `gdbserver`, tcpdump, links, MicroPython, tmux, nnn, ncdu, sqlite3, e2fsprogs, dosfstools |
| `disk-usb` also | `ethtool` |
| `disk-panel` also | `gpm`, `irssi`, `evtest` |

`/etc/motd` lists the first commands. `/usr/share/examples` has example
scripts.

## How to

### Bluetooth

`bluetoothctl`, then `scan le`, `scan bredr`, `devices`.
`/usr/share/examples/ble-scan.sh 10` scans for 10 seconds. `ble-ha`
(`/etc/default/ble-ha`) gives Bluetooth LE to Home Assistant. While it
runs, `bluetoothctl` does not work. It does not start while
`bluetoothd` runs.
- `/usr/share/examples/ha-bluetooth.sh HA_ADDRESS` makes the board a
  Bluetooth proxy with the ESPHome API on TCP port 6053, also at each
  boot. The API has no encryption: the firewall accepts the port only
  from the hosts in `BT_PROXY_ALLOW`. `ha-bluetooth.sh off` ends it.
  The proxy gives only the advertisements: Home Assistant cannot connect
  to a device through it. Tested with Home Assistant 2026.12.3.
- While the board has no network (no Wi-Fi network and no default
  route, for example over Ethernet), any device in range can give the
  board a network with Improv Wi-Fi over Bluetooth LE. The board
  keeps it only when it gets an address in 30 seconds. `IMPROV=no`
  turns this off.

### Thread

On the disk boards only. `thread-start [eth0]`
starts a border router on `wlan0` or `eth0`; `thread-start stop` ends
it. `ot-ctl dataset init new`, `ot-ctl dataset commit active`,
`ot-ctl ifconfig up` and `ot-ctl thread start` form a network.
`ot-ctl state` shows it, and `ot-ctl dataset active -x` prints the
dataset. Thread devices reach IPv4 hosts through NAT64
(192.168.255.0/24). To give the dataset to a device:
- chip-tool: `chip-tool pairing code-thread 1 hex:DATASET SETUPCODE`.
  On a Linux PC,
  `sysctl -w net.ipv6.conf.IFACE.accept_ra_rt_info_max_plen=64` gives
  the route to the mesh.
- A phone app: `thread-share [MINUTES]` prints an ephemeral key, valid
  for 1 to 10 minutes (default 2). `thread-share stop` ends it.
- Thread devices without Matter: `ot-ctl commissioner start`, then
  `ot-ctl commissioner joiner add * PSKD`.

`/usr/share/examples/thread-hub.sh` forms a network and logs each UDP
datagram on port 4242 to p1 of the disk.
`/usr/share/examples/ha-thread.sh HA_ADDRESS` gives the radio to Home
Assistant on TCP port 6638 (`THREAD_MODE=relay` and `RELAY_ALLOW` in
`/etc/default/thread`). The port gives full control of the radio: the
firewall accepts it only from `RELAY_ALLOW`. After a reload of the
firewall, run `thread-start stop` and `thread-start`.
`ha-thread.sh off` ends the relay. Tested over Wi-Fi with `otbr-agent`
of the OpenThread Docker image with `socat` added, with
`OT_RCP_DEVICE=spinel+hdlc+forkpty:///usr/bin/socat?forkpty-arg=-,raw,echo=0&forkpty-arg=tcp:BOARD_ADDRESS:6638`,
and the OpenThread Border Router integration of Home Assistant
2026.12.3 at the REST API of `otbr-agent`. The OpenThread Border Router
app of Home Assistant OS (a dummy device, and `network_device` set to
`BOARD_ADDRESS:6638`) is not tested.

### MQTT

On the disk boards only. `mosquitto_pub` and `mosquitto_sub` send and receive
messages, also with TLS (port 8883; TLS needs the right time).
`/etc/default/mqtt` (mode 600) has the broker, the user, the password, the
client ID and the CA file. `/usr/share/examples/mqtt-report.sh` sends
sensors to Home Assistant, and `/usr/share/examples/mqtt-led.sh` sets the
LED from `R G B` messages on `esp32s31/MQTT_ID/led`. Both are tested with
Home Assistant 2026.12.3 and Mosquitto 2.

### GPIO

`gpiodetect`, `gpioinfo`, `gpioget --numeric -c gpiochip0 PIN`,
`gpioset -t0 -c gpiochip0 PIN=1`, `/usr/share/examples/gpio.sh PIN [0|1]`.
The kernel refuses the reserved pins. `pinctrl get 47`, `pinctrl -p get`
(the J2 pins on the Function-CoreBoard-1, the pads of the module on the
Korvo-1 and on the module alone; no numbers for the other boards),
`pinctrl funcs 8` and `pinctrl set 47 op dh` show and set the function,
the pull and the level. `set` writes the registers past the kernel driver:
use it only to debug. `pinctrl -h` tells more.
`/usr/share/examples/gpio-watch.sh PIN [rising|falling|both]` prints each
edge. `/usr/share/examples/button.sh PIN COMMAND` runs a command at each
press of a button to GND. `gpiomon -p 20ms` ignores bounces.

### I2C

`i2cdetect -l` lists the buses, `i2cdetect -y 0` scans bus 0,
`i2cget -y 0 0x48 0x00` reads a register. Scan only a bus that you know, and
do not write to the devices of the board. To turn on a bus that is off, set
`status = "okay"` for it in `boards/<board>.dts`, run `make firmware`, and
add 4.7 kOhm pull-ups to 3V3. The Function-CoreBoard-1 also has such a bus,
`&i2c1`, on header J2 (SDA on pin 13, SCL on pin 14).

### LED

On a board with an RGB LED. `/usr/share/examples/led.sh R G B` (0 to 255) sets
the WS2812: it writes `multi_intensity` and `brightness` of
`/sys/class/leds/rgb:status`. On the Korvo-1, also `micropython
/usr/share/examples/led.py R G B` does the same. `LED_TRIGGER` (`heartbeat`,
`timer`, `default-on`, `netdev` with `LED_NETDEV`, `panic`) and `LED_COLOR` in
`/etc/default/led` make it show a state.

### Ethernet to a PC

On the boards with `usb0` in the hardware table. Connect the high-speed USB
port, not the port of the console, to a PC with Linux or macOS. The PC gets
the address 10.55.0.1, and the board is `10.55.0.2`: `ssh root@10.55.0.2`.
The FeatherS31 has one connector for both: it is the high-speed port after
power-up (the pink LED is on), until you push the USB button. The MAC
address is a new one at each boot. Windows has no driver for this device
(CDC ECM).

### Ethernet adapter

On the boards with an LCD. A USB adapter (CDC ECM or
NCM, ASIX AX88179, Realtek RTL8152 or RTL8153) becomes `eth0` with DHCP.
`/usr/share/examples/report.sh URL` sends the uptime and the free
memory with HTTPS.

### WireGuard

`/usr/share/examples/wg-setup.sh [PORT]` makes a key
pair and `/etc/wireguard/wg0.conf` (mode 600), and prints the public
key. Add the public key, the `Endpoint` and the `AllowedIPs` of the
peer to `wg0.conf` (the format of `wg setconf`: no `Address`, `DNS` or
`MTU`). Set `WG=yes`, `WG_ADDRESS`, `WG_ROUTES` and `WG_MTU` in
`/etc/default/wireguard`, then run `/etc/init.d/S42wireguard restart`.
`wg show` shows the handshake. The CPU limits the throughput.

### Firewall

`/etc/nftables.conf` loads at boot. The board accepts
ping, mDNS, SSH, DHCP replies, and on the disk boards the Thread mesh
and the border agent (UDP 49191 and 49192). These ports are open only
while their feature runs: DHCP (UDP 67) on the access point and on the
USB port to a PC, the `ListenPort` of `wg0`, TCP 6053 for `BT_PROXY_ALLOW`
and TCP 6638 for `RELAY_ALLOW`. The firewall drops and logs all other new
connections.
`nft insert rule inet filter input tcp dport 8080 accept` opens a port
until the next boot; a line in the file keeps it.

### Web page

Open port 8080, then
`httpd -p 8080 -h /usr/share/examples/www` serves a page that sets the
pins, and on the disk boards also the LED. It has no password: open the
port only on a network that you trust.

### Start at boot

The board runs `autostart.sh` from p1 of the disk
(`/mnt/sd` on a microSD card, `/mnt/usb` on a USB stick), or
`/root/autostart.sh`. The output is in `/tmp/autostart.log`.
`/usr/share/examples/autostart.sh` is a template. `scp file
root@<address>:/mnt/sd/` puts a file on p1.

### LCD

`/usr/share/examples/touch.sh` prints the touches. In tmux on the
LCD: `Ctrl-b c` opens a window, `Ctrl-b n` goes to the next,
`Ctrl-b %` and `Ctrl-b "` split, `Ctrl-b d` logs out. Kernel messages go
to `tty2` (`Alt-F2`, back with `Alt-F1`).

### Recovery

The board reboots 10 s after a kernel panic, and 60 s
after user space stops (`/etc/init.d/S15watchdog stop` turns this off).
SysRq works with `/proc/sysrq-trigger`: `s` syncs, `u` remounts
read-only, `b` reboots.
After a panic or a watchdog reboot, the crash log is in `crash/` on p1
of the disk (`/root/crash` with the root in the flash). The reset button and a
power cycle clear it.

### Time

Only the Touch-LCD-4.3C has an RTC. `ntpd` uses the NTP servers
from DHCP and `NTP_SERVERS` in `/etc/default/ntp` (`pool.ntp.org`); `NTP=no`
turns it off. The clock is UTC. Set a local zone with a POSIX string in
`/etc/default/tz`, for example `TZ="CET-1CEST,M3.5.0,M10.5.0/3"`, or on the
disk boards with `ln -sf /usr/share/zoneinfo/Europe/Zurich /etc/localtime`.

## Limits

- The disk boards do not boot without their root disk. The kernel waits for
  it.
- `IMAGE_VERSION` in `/etc/os-release` is the version of the root. The
  loader prints the version of the flash image as `App version` at the
  start of the boot log. On the disk boards the two are updated separately:
  write the flash image and the disk from the same release. On the boards
  with an LCD, the kernel also loads its modules from the microSD card.
- With the root in the flash, `flash_erase /dev/mtd1 0 0` and a reboot put
  the root back to the image. `flash.bin` and `make flash` do not write the
  `data` partition, so the overlay stays after an update.
- `poweroff` puts the chip into deep sleep. Only the reset button starts it
  again.
- A fatal error of the radio firmware restarts the whole chip, Linux too,
  without a sync, as a power cut does: data that is not yet on the flash
  or the disk is lost.
- Linux is uniprocessor. The FPU is not used (F without D), so userspace is
  soft-float.
- With WPA3-SAE, the first connection can fail. `wpa_supplicant` tries
  again.
- On the access point, use WPA2 (`ap.sh`). WPA3 (SAE) and protected
  management frames on the access point do not work correctly yet. The
  station is not affected.
- `hcitool lescan` fails. Use `bluetoothctl` and `scan le`.
- There is no audio or camera driver.
- The kernel has no kallsyms, debugfs, ftrace, perf events, `/proc/config.gz`,
  core dumps or `/dev/mem`: they cost RAM. A kernel oops shows addresses, not
  function names. On the boards with an LCD, modules load but do not unload
  (no `rmmod`), and the kernel exports only the symbols that its own modules
  use (`TRIM_UNUSED_KSYMS`): an out-of-tree module that needs other symbols
  does not load.
- Use a supply that gives enough current. On the USB port of a computer,
  the Korvo-1 had a brown-out reset and a reset from a power glitch under
  load.
