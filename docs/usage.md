# Use your board

English | [简体中文](usage.zh-CN.md)

This guide starts where the quick start in the [README](../README.md) ends: Linux
runs on your board, and you have a terminal.

- First steps: [open a terminal](#open-a-terminal), [Wi-Fi](#wi-fi), [SSH](#ssh)
- [Know your board](#know-your-board): what it has, and its pins
- [Programs](#programs): what is installed
- [How to](#how-to): Bluetooth, Thread, MQTT, pins, I2C, LED, Ethernet,
  WireGuard, firewall, web page, autostart, LCD, recovery, time
- [Limits](#limits): what doesn't work, and what to look out for

## Open a terminal

Connect your computer to this port, and open a terminal at 115200 baud:

| Board | Port |
| --- | --- |
| Function-CoreBoard-1 | The USB-to-UART port, with a CP2102N or CH9102X USB bridge |
| Korvo-1 | The UART Type-C port, with a CP2102N USB bridge |
| ESP32-S31-WROOM modules | UART0: GPIO58 (TX) and GPIO59 (RX) |
| FeatherS31[D] | The USB-C port, after a push of the USB button: the pink LED goes off |
| Touch-LCD-4.3C | The USB-C port, with a CH343P USB bridge |
| Waveshare Zero | The USB-C port |
| WeAct | The USB-C port USB@FS |

You're logged in as root when you see `=== ESP32-S31 Linux / Buildroot ===`.

The WROOM modules are the WROOM-1, -1U, -3 and -3U. They work on any board that
gives you UART0.

**If your board has an LCD:** You can also work on the board itself. Connect a
USB keyboard and log in on the LCD. This opens a `tmux` desktop with
[its own keys](#use-the-lcd).

**If your board has no LCD:** You can use UART0 (`ttyS0`) or the native USB port
of the chip (`ttyGS0`). To change the speed of UART0, use `stty`. It takes 9767
baud to 5 Mbaud.

## Wi-Fi

### Connect to a Wi-Fi network

Connect your board once. It joins the network again after each restart.

1. Add your network. Replace the name and the password with yours:

   ```sh
   wpa_passphrase "MyNetwork" "MyPassword" >> /etc/wpa_supplicant.conf
   ```

2. Restart Wi-Fi:

   ```sh
   /etc/init.d/S40wifi restart
   ```

3. Wait a few seconds, then check the connection:

   ```sh
   wpa_cli status
   ```

You're connected when you see `wpa_state=COMPLETED` and an `ip_address`.

**If your network uses WPA3 or WPA2/WPA3:** Skip step 1. Add these lines to
`/etc/wpa_supplicant.conf` instead:

```text
network={
	ssid="MyNetwork"
	psk="MyPassword"
	key_mgmt=WPA-PSK SAE
	ieee80211w=1
}
```

**If the board isn't connected yet, and Linux is on a microSD card or a USB
stick:** You can set up Wi-Fi on your computer. Put the card or the stick into
your computer, and save a file with the name `wpa_supplicant.conf` on its FAT
partition. The file needs this line, and then your network as above:

```text
ctrl_interface=/var/run/wpa_supplicant
```

The board uses this file instead of `/etc/wpa_supplicant.conf`.

These commands help you with Wi-Fi:

| Command | Use |
| --- | --- |
| `iw dev wlan0 link` | Show the connection |
| `/usr/share/examples/wifi-scan.sh` | List the networks in range |
| `/usr/share/examples/wifi-monitor.sh [COUNT]` | Show the 802.11 frames (disk boards) |

### How fast is Wi-Fi?

Bluetooth, Thread and Wi-Fi share one radio, so Wi-Fi gets slower while the
others are busy. These are typical speeds on the Korvo-1:

| | TX | RX |
| --- | --- | --- |
| Wi-Fi alone | 45 Mbit/s | 36 Mbit/s |
| While the Bluetooth proxy scans | 17 Mbit/s | 21 Mbit/s |
| While the Thread radio receives | 12 Mbit/s | 17 Mbit/s |

### Make the board an access point

Other devices can connect to your board directly. The board then leaves its
Wi-Fi network.

```sh
/usr/share/examples/ap.sh MyBoard MyPassword
```

This starts a WPA2 network with the name `MyBoard`. The board has the address
192.168.4.1, and other devices get 192.168.4.100 to 192.168.4.200. They can reach
only the board.

- To give the devices a way out through another interface, add `--nat eth0`.
- To see which devices got an address, run
  `dumpleases -f /var/run/udhcpd.wlan0.leases`.
- To go back to your Wi-Fi network, run `/etc/init.d/S40wifi restart`.

## SSH

With SSH, you can work on the board from your computer, without the cable. For
your safety, root can log in only with a key, not with a password.

1. On your computer, show your public key. If you don't have one, make it with
   `ssh-keygen` first.

   ```sh
   cat ~/.ssh/id_ed25519.pub
   ```

2. In the terminal of the board, add the key. Replace `ssh-ed25519 AAAA...` with
   your key:

   ```sh
   mkdir -p /root/.ssh && chmod 700 /root/.ssh && echo 'ssh-ed25519 AAAA... you@host' >> /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys && sync
   ```

3. On your computer, log in:

   ```sh
   ssh root@esp32s31.local
   ```

**If your computer can't find `esp32s31.local`:** Use the address of the board.
To see it, run `ip -4 addr show wlan0` in the terminal of the board. If you use
Gigabit Ethernet, run it with `eth0`.

**If you write a new disk image or run `make sdroot`:** The board gets a new host
key and forgets your key. Add your key again, and run
`ssh-keygen -R esp32s31.local` on your computer.

**If you build the image yourself:** Put your key into
`local-overlay/root/.ssh/authorized_keys`. It is then in each new image.

To check the host key of the board, run this in its terminal:

```sh
dropbearkey -y -f /etc/dropbear/dropbear_ed25519_host_key | tail -1
```

## Know your board

On every board, you can use:

- **Wi-Fi** (`wlan0`): join WPA2 and WPA3 Personal networks, or start a WPA2
  access point. Wi-Fi Enterprise (PEAP, TTLS, TLS) is there, but not tested.
- **Bluetooth** (`hci0`): use BlueZ, make the board a Bluetooth proxy for Home
  Assistant, or set up Wi-Fi over Bluetooth LE.
- **Network tools:** SSH, HTTPS with `curl`, a firewall with NAT (`nft`) and
  WireGuard (`wg`). Your network knows the board as `esp32s31.local`.
- **Pins:** read, set and watch GPIO pins with libgpiod, or use `pinctrl` as on a
  Raspberry Pi.
- **Crash log:** the board restarts after a crash or a hang, and saves the log.

### Memory

The RAM depends on your module. Linux compresses a part of it as swap (zram).

| PSRAM of the module | RAM for Linux | zram swap |
| --- | --- | --- |
| 16 MB | 10 to 12 MiB | 6 MiB |
| 32 MB | about 16 MiB more | 16 MiB |

### Where Linux is

Some boards have Linux in the flash. Others start it from a microSD card or a USB
stick: this guide calls them *disk boards*. A disk board has more space, so it
has more programs:

| | Root in the flash | Disk boards (microSD card or USB stick) |
| --- | --- | --- |
| Root | squashfs, with a writable UBIFS overlay | ext4 |
| Swap | zram | zram, then 64 MiB on p3 of the disk |
| `hostapd`, `wg-quick`, the classic BlueZ tools (`hciconfig`, `hcitool`) | no | yes |
| Thread (IEEE 802.15.4): OpenThread border router for Matter, `ot-ctl`, or the radio of Home Assistant | no | yes |

A disk has three partitions: p1 is a FAT partition that your computer can read
(`/mnt/sd` or `/mnt/usb` on the board), p2 is Linux, and p3 is swap.

### Ports and pins

| Board | High-speed USB | LED | I2C (`/dev/i2c-N`) | Also |
| --- | --- | --- | --- | --- |
| Function-CoreBoard-1 | Host: the root stick | RGB on GPIO60 | GPIO51 (SDA), GPIO50 (SCL) | Gigabit Ethernet (`eth0`) |
| ESP32-S31-WROOM modules | Ethernet to a PC (`usb0`) | no | off: GPIO47, GPIO48 | |
| FeatherS31[D] | Ethernet to a PC (`usb0`) | RGB on GPIO45, blue on GPIO13 | GPIO7, GPIO6 and GPIO16, GPIO15 | Battery gauge (`/sys/class/power_supply`) |
| Korvo-1 | Host: keyboard, mouse, storage, Ethernet adapter | RGB on GPIO37 | GPIO0, GPIO1 | microSD card, LCD, touch (GT1151) |
| Touch-LCD-4.3C | Host: keyboard, mouse, storage, Ethernet adapter | Red on GPIO55 | GPIO0, GPIO1 | microSD card, LCD, touch (GT911), RTC |
| Waveshare Zero | no | RGB on GPIO60 | off: GPIO0, GPIO1 | |
| WeAct | Ethernet to a PC (`usb0`) | RGB on GPIO42 | no | microSD card |

The USB-C port of the Waveshare Zero is only for the terminal and the flash tool.
It can't do Ethernet, because the high-speed USB is only on two test pads.

## Programs

The boards share four images of Linux: `flash` for the boards with Linux in the
flash, `sd` for the WeAct, `panel` for the boards with an LCD, and `usb` for the
Function-CoreBoard-1.

| Root file system | Packages |
| --- | --- |
| All | BusyBox, Dropbear, OpenSSL with the CA bundle, `wpa_supplicant` (WPA3, EAP, access point) with `wpa_cli` and `wpa_passphrase`, `iw`, `curl`, `iperf3`, the libgpiod 2 tools, BlueZ (`bluetoothd`, `bluetoothctl`), Lua, `nft` with a firewall, an SFTP server, `pinctrl`, `ble-ha`, `wg` |
| `flash` also | The MTD tools (`mtdinfo`, `flash_erase`) |
| `sd`, `panel` and `usb` also | `mosquitto_pub`, `mosquitto_sub`, `hostapd`, the classic BlueZ tools (`hciconfig`, `hcitool`), OpenThread (`ot-daemon`, `ot-ctl`), `thread-relay`, bash, coreutils, vim, nano, less, file, tree, bc, htop, fastfetch, strace, `gdbserver`, tcpdump, links, MicroPython, tmux, nnn, ncdu, sqlite3, e2fsprogs, dosfstools |
| `usb` also | `ethtool` |
| `panel` also | `gpm`, `irssi`, `evtest` |

To see the first commands to try, run `cat /etc/motd`. There are example scripts
in `/usr/share/examples`.

## How to

### Use Bluetooth

To see the devices around you, scan for 10 seconds:

```sh
/usr/share/examples/ble-scan.sh 10
```

To do more, run `bluetoothctl`. Then type `scan le` for Bluetooth LE devices,
`scan bredr` for classic devices, or `devices` for the list.

### Add Bluetooth to Home Assistant

Your board can be a Bluetooth proxy: Home Assistant then also hears the Bluetooth
LE devices near the board. Replace `HA_ADDRESS` with the address of your Home
Assistant:

```sh
/usr/share/examples/ha-bluetooth.sh HA_ADDRESS
```

Home Assistant finds the board as an ESPHome device. If it doesn't, add the
ESPHome integration with the address of the board and port 6053. The proxy also
starts at each boot. To turn it off, run
`/usr/share/examples/ha-bluetooth.sh off`.

- Home Assistant receives what the devices send out, but can't connect to them.
- The connection has no encryption. The firewall accepts only the addresses in
  `BT_PROXY_ALLOW`, in `/etc/default/ble-ha`.
- `bluetoothctl` doesn't work while the proxy runs.

This is tested with Home Assistant 2026.12.3.

### Set up Wi-Fi over Bluetooth

A new board has no network. You can give it one over Bluetooth LE, with an app or
a web page that supports Improv Wi-Fi. The board keeps the network if it gets an
address in 30 seconds.

This is on only while the board has no Wi-Fi network and no other connection.
During that time, anyone in range can give the board a network. To turn it off,
set `IMPROV=no` in `/etc/default/ble-ha`.

### Set up a Thread network

*Only on disk boards.*

Your board can be a Thread border router. It connects Thread devices, such as
Matter sensors, to your network.

1. Start the border router:

   ```sh
   thread-start
   ```

2. Make a new Thread network:

   ```sh
   ot-ctl dataset init new
   ot-ctl dataset commit active
   ot-ctl ifconfig up
   ot-ctl thread start
   ```

3. Check the state:

   ```sh
   ot-ctl state
   ```

The network is ready when you see `leader`.

The border router uses Wi-Fi. To use Ethernet, run `thread-start eth0`. To stop
it, run `thread-start stop`. Thread devices reach IPv4 hosts through NAT64
(192.168.255.0/24).

#### Add a device to the Thread network

A new device needs the *dataset*: the name and the keys of your Thread network.
Choose the way that fits your device:

- **With a phone app:** Run `thread-share`, and enter the key that you see in the
  app. The key works for 2 minutes. For more time, add 1 to 10 minutes, for
  example `thread-share 5`. To end it sooner, run `thread-share stop`.
- **With chip-tool:** Run `ot-ctl dataset active -x` on the board to see the
  dataset. Then run `chip-tool pairing code-thread 1 hex:DATASET SETUPCODE`. On a
  Linux PC, also run
  `sysctl -w net.ipv6.conf.IFACE.accept_ra_rt_info_max_plen=64`, so that the PC
  finds the way to the Thread network.
- **Without Matter:** Run `ot-ctl commissioner start`, then
  `ot-ctl commissioner joiner add * PSKD`.

#### Log the data of Thread sensors

`/usr/share/examples/thread-hub.sh` makes a Thread network and writes each UDP
message on port 4242 to a file on p1 of the disk. To stop it, press Ctrl-C.

### Give the Thread radio to Home Assistant

*Only on disk boards.*

Home Assistant can use the Thread radio of your board over the network:

```sh
/usr/share/examples/ha-thread.sh HA_ADDRESS
```

This also starts at each boot. To turn it off, run
`/usr/share/examples/ha-thread.sh off`.

- Home Assistant connects to TCP port 6638. This port gives full control of the
  radio, so the firewall accepts only the addresses in `RELAY_ALLOW`, in
  `/etc/default/thread`.
- If you reload the firewall, run `thread-start stop` and then `thread-start`.

This is tested over Wi-Fi with Home Assistant 2026.12.3 and its OpenThread Border
Router integration. The integration used the REST API of `otbr-agent`, from the
OpenThread Docker image with `socat` added. This is the setting of the image:

```text
OT_RCP_DEVICE=spinel+hdlc+forkpty:///usr/bin/socat?forkpty-arg=-,raw,echo=0&forkpty-arg=tcp:BOARD_ADDRESS:6638
```

The OpenThread Border Router app of Home Assistant OS isn't tested. It needs a
dummy device, and `network_device` set to `BOARD_ADDRESS:6638`.

### Send and receive MQTT messages

*Only on disk boards.*

1. Open `/etc/default/mqtt`, and set the address of your broker, the user and the
   password.
2. Send the uptime, the free memory and the Wi-Fi signal to Home Assistant:

   ```sh
   /usr/share/examples/mqtt-report.sh
   ```

3. Set the LED from MQTT. While this runs, the board waits for messages such as
   `0 32 0` (red, green, blue) on the topic `esp32s31/esp32s31/led`:

   ```sh
   /usr/share/examples/mqtt-led.sh
   ```

The second `esp32s31` in the topic is `MQTT_ID`. If you have more than one board,
give each one its own `MQTT_ID`.

**If your broker uses TLS:** Set `MQTT_PORT=8883`, and set `MQTT_CAFILE` to the CA
file of your broker. TLS works only when the clock of the board is right.

For your own scripts, use `mosquitto_pub` and `mosquitto_sub`. The examples are
tested with Home Assistant 2026.12.3 and Mosquitto 2.

### Read and set pins (GPIO)

| Command | Use |
| --- | --- |
| `gpiodetect`, `gpioinfo` | List the chip and the pins |
| `gpioget --numeric -c gpiochip0 PIN` | Read a pin |
| `gpioset -t0 -c gpiochip0 PIN=1` | Set a pin |
| `gpiomon -p 20ms -c gpiochip0 PIN` | Print the edges, without bounces |
| `/usr/share/examples/gpio.sh PIN [0\|1]` | Read or set a pin |
| `/usr/share/examples/gpio-watch.sh PIN [rising\|falling\|both]` | Print each edge |
| `/usr/share/examples/button.sh PIN COMMAND` | Run a command at each press of a button to GND |

You can't use the pins that the board needs itself. Linux refuses them.

To see or change the function, the pull resistor and the level of a pin, use
`pinctrl`:

| Command | Use |
| --- | --- |
| `pinctrl get 47` | Show a pin |
| `pinctrl funcs 8` | Show the functions of a pin |
| `pinctrl -p get` | Show the J2 pins on the Function-CoreBoard-1, and the pads of the module on the Korvo-1 and the module alone; the other boards have no numbers |
| `pinctrl set 47 op dh` | Set a pin. It writes the registers past the kernel driver: use it only to debug |
| `pinctrl -h` | Help |

### Use I2C devices

| Command | Use |
| --- | --- |
| `i2cdetect -l` | List the buses |
| `i2cdetect -y 0` | Scan bus 0 |
| `i2cget -y 0 0x48 0x00` | Read a register |

Scan only a bus that you know, and don't write to the devices that are part of
the board.

**If the bus is off:** Turn it on in your own build.

1. In `boards/<board>.dts`, set `status = "okay"` for the bus.
2. Run `make firmware`, and flash the board.
3. Connect a 4.7 kOhm resistor from each of the two pins to 3V3.

The Function-CoreBoard-1 has a second bus that is off: `&i2c1` on header J2, with
SDA on pin 13 and SCL on pin 14.

### Set the LED

*Only on boards with an RGB LED.*

The LED stays off until you set it. Give it a color with three numbers from 0 to
255, for red, green and blue:

```sh
/usr/share/examples/led.sh 0 32 0
```

To see red, green and blue one after the other, run it without numbers. To turn
the LED off, use `0 0 0`.

**To show a state with the LED:** Set `LED_TRIGGER` and `LED_COLOR` in
`/etc/default/led`, then restart the board.

| `LED_TRIGGER` | The LED |
| --- | --- |
| `none` | stays off until you set it |
| `heartbeat` | blinks like a heart |
| `timer` | blinks |
| `default-on` | is always on |
| `netdev` | shows the connection and the traffic of `LED_NETDEV` |
| `panic` | turns red if Linux crashes |

For your own programs, the LED is in `/sys/class/leds/rgb:status`. Write the color
to `multi_intensity`, and then `255` to `brightness`. The Korvo-1 also has an
example for MicroPython: `/usr/share/examples/led.py`.

### Connect the board to a PC over USB

*Only on boards with `usb0` in the [table of the ports](#ports-and-pins).*

One USB cable gives you a network between the board and your computer. You don't
need Wi-Fi.

1. Connect the high-speed USB port of the board to a computer with Linux or
   macOS. Don't use the port of the terminal.
2. Log in from your computer:

   ```sh
   ssh root@10.55.0.2
   ```

The board always has the address `10.55.0.2`, and your computer gets 10.55.0.1.
You need [your key](#ssh) on the board.

- The FeatherS31 has one connector for both ports. After you turn it on, it is the
  high-speed port, and the pink LED is on. If you push the USB button, it is the
  port of the terminal.
- The MAC address changes at each boot.
- Windows has no driver for this connection (CDC ECM).

### Use a USB Ethernet adapter

*Only on boards with an LCD.*

Connect the adapter. It becomes `eth0`, and the board gets an address by itself.
You can use adapters with CDC ECM, CDC NCM, ASIX AX88179, Realtek RTL8152 or
RTL8153.

### Send the state of the board to a server

`/usr/share/examples/report.sh URL` sends the uptime and the free memory to your
server with HTTPS.

### Set up WireGuard

1. Make the keys. The script shows the public key of the board: add it to the
   other side.

   ```sh
   /usr/share/examples/wg-setup.sh
   ```

2. In `/etc/wireguard/wg0.conf`, set the `PublicKey`, the `Endpoint` and the
   `AllowedIPs` of the other side. Don't add `Address`, `DNS` or `MTU` here.
3. In `/etc/default/wireguard`, set `WG=yes` and `WG_ADDRESS`. If you want to
   reach more networks through WireGuard, add them to `WG_ROUTES`.
4. Start WireGuard:

   ```sh
   /etc/init.d/S42wireguard restart
   ```

5. Run `wg show`. The connection works when you see a `latest handshake`.

If other devices connect to your board, give `wg-setup.sh` a port, for example
`wg-setup.sh 51820`. The CPU of the board limits the speed.

### Open a port in the firewall

The firewall blocks and logs all new connections to your board, except these:

| Open | When |
| --- | --- |
| ping, mDNS, SSH, DHCP replies | always |
| The Thread mesh, and the border agent (UDP 49191 and 49192) | always, on the disk boards |
| DHCP (UDP 67) | on the access point and on the USB port to a PC |
| The `ListenPort` of `wg0` | while WireGuard runs |
| TCP 6053, for `BT_PROXY_ALLOW` | while the Bluetooth proxy runs |
| TCP 6638, for `RELAY_ALLOW` | while the Thread relay runs |

To open a port until the next boot, for example port 8080:

```sh
nft insert rule inet filter input tcp dport 8080 accept
```

To keep it open, add a rule to `/etc/nftables.conf`.

### Set the pins from a web page

1. [Open port 8080](#open-a-port-in-the-firewall).
2. Start the web server:

   ```sh
   httpd -p 8080 -h /usr/share/examples/www
   ```

3. In your browser, open `http://esp32s31.local:8080`.

On the disk boards, you can also set the LED. The page has no password, so open
the port only on a network that you trust.

### Start a program at boot

Save your commands as `/root/autostart.sh`. The board runs this file at each
boot. For an example, see `/usr/share/examples/autostart.sh`.

On a disk board, you can also save `autostart.sh` on p1 of the disk. The board
then uses this file and not the one in `/root`. To copy it over the network:

```sh
scp autostart.sh root@esp32s31.local:/mnt/sd/
```

On the Function-CoreBoard-1, use `/mnt/usb/`. If your program doesn't start, read
`/tmp/autostart.log`.

### Use the LCD

After you log in on the LCD, you're in `tmux`. These keys help you:

| Keys | Use |
| --- | --- |
| `Ctrl-b c` | Open a window |
| `Ctrl-b n` | Go to the next window |
| `Ctrl-b %`, `Ctrl-b "` | Split the window |
| `Ctrl-b d` | Log out |
| `Alt-F2`, `Alt-F1` | Show the kernel messages (`tty2`), and go back |

To test the touchscreen, run `/usr/share/examples/touch.sh` and touch the LCD. To
stop, press Ctrl-C.

### Recover the board

**If Linux stops:** Wait. The board restarts 10 seconds after a crash of the
kernel, and 60 seconds after all programs hang. To turn off the 60-second
restart, run `/etc/init.d/S15watchdog stop`.

**To find out why it crashed:** Read the log in `crash/` on p1 of the disk. If
Linux is in the flash, it is in `/root/crash`. Don't press the reset button or
unplug the board before it restarts, because that erases the log.

**To restart a board that hardly reacts:** Type these commands. They save your
data, protect the disk and restart the board:

```sh
echo s > /proc/sysrq-trigger
echo u > /proc/sysrq-trigger
echo b > /proc/sysrq-trigger
```

**To erase everything and start again:** If Linux is in the flash, run this. It
erases all your files and settings:

```sh
flash_erase /dev/mtd1 0 0
reboot
```

On a disk board, write the disk image again.

### Set the time

The board gets the time from the internet when it connects to a network. The clock
uses UTC.

To use your local time, set `TZ` in `/etc/default/tz`. This example is for Central
Europe:

```sh
TZ="CET-1CEST,M3.5.0,M10.5.0/3"
```

On a disk board, you can use the name of a city instead:

```sh
ln -sf /usr/share/zoneinfo/Europe/Zurich /etc/localtime
```

The board first asks the time servers of your network, and then `NTP_SERVERS` in
`/etc/default/ntp` (`pool.ntp.org`). To turn this off, set `NTP=no`. Only the Touch-LCD-4.3C has a clock that
runs without power for the board (RTC).

## Limits

### Start and power

- A disk board needs its microSD card or USB stick to start. Without it, Linux
  waits.
- After `poweroff`, only the reset button starts the board again.
- Use a power supply that is strong enough. On the USB port of a computer, the
  Korvo-1 sometimes restarted under load.
- If the radio firmware has a fatal error, the whole board restarts, as after a
  power cut. You can lose data that isn't saved yet.

### Updates

- On a disk board, always write `flash.bin` and the disk image of the same
  release. On a board with an LCD, the kernel also loads parts of itself from the
  card.
- If Linux is in the flash, your files stay after an update.
- To see the version of Linux on the disk, read `IMAGE_VERSION` in
  `/etc/os-release`. To see the version of the flash image, look for
  `App version` at the start of the boot log.

### Wi-Fi and Bluetooth

- On a WPA3 network, the first try to connect can fail. The board tries again by
  itself.
- As an access point, the board supports only WPA2. WPA3 (SAE) and protected
  management frames don't work correctly there yet.
- `hcitool lescan` doesn't work. Use `bluetoothctl` and `scan le`.

### For developers

- Linux uses one of the two cores. It doesn't use the FPU, which has no double
  precision (F without D), so programs are soft-float.
- To save RAM, the kernel has no kallsyms, debugfs, ftrace, perf events,
  `/proc/config.gz`, core dumps or `/dev/mem`. A kernel oops shows addresses, not
  function names.
- On the boards with an LCD, you can load kernel modules, but not unload them. The
  kernel exports only the symbols that its own modules use
  (`TRIM_UNUSED_KSYMS`). A module from outside that needs other symbols doesn't
  load.
- There is no audio or camera driver.
