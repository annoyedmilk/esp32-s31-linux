# Changelog

Each version, newest first. The update notes come first in each version.

## v1.1.0

- Update, all boards: a release now has one zip for each board, with
  `flash.bin`, the disk image if the board needs one, and the steps in
  `INSTALL.txt`. The builds have new names: take yours from the table in the
  README. The module alone is now `esp32s31-n16r16`, and the Waveshare
  ESP32-S31-Zero has its own builds. Write `flash.bin` with esptool 5.7.0.
- Update, Korvo-1 and Function-CoreBoard-1: also write the new disk image.
  This erases the disk: copy your files first.
- Update, module alone: your changed files stay. If you changed
  `/etc/inittab`, merge the new file from `/rom/etc/`: it has the login on
  the native USB port.
- Update, a board with 32 MB of flash: copy your files, then run
  `esptool erase-flash` before you write `flash.bin`. This erases the overlay,
  so that it can use the larger partition.
- Update, build from source: the build needs `dtc`. `BOARD` takes the new
  names (`make boards` lists them), and `make rootfs` builds the root that
  several boards share.
- New build for the WeAct Studio ESP32-S31-A.
- New builds, not tested on hardware: the WROOM modules with 32 MB of flash
  or 32 MB of PSRAM, the Waveshare ESP32-S31-Zero and
  ESP32-S31-Touch-LCD-4.3C, and the Unexpected Maker FeatherS31[D].
- A build for the browser emulator of Espressif, `esp32s31-emulator`: Linux
  without a board, but slow and without Bluetooth.
- Linux uses all 32 MB of flash and all 32 MB of PSRAM.
- The native USB port (USB Serial/JTAG) has the kernel log and a login, on
  `ttyGS0`. The Korvo-1 and the Touch-LCD-4.3C use its pins for the panel.
- Ethernet to a PC over one USB cable, on the high-speed port of the module
  alone, the FeatherS31[D] and the WeAct board: the board is `10.55.0.2`, and
  the PC gets its address with DHCP. By Jeronimo Garcia (bechampion).
- Each board is one file, `boards/*.dts`: the device tree with the settings of
  the build. `docs/internals.md` tells how to add a board.
- The device tree is no longer in the kernel: `flash.bin` has the one of the
  board. A change of it needs `make firmware`, but no new kernel.
- Linux 7.3.11, with security fixes for TCP, ICMP and overlayfs, and a fix
  for Bluetooth.
- Buildroot with new security updates of its stable branch: BlueZ 5.88
  and vim 9.2.1563. The Korvo-1 and the Function-CoreBoard-1 no longer have
  `gatttool`, which BlueZ removed: use the `gatt` menu of `bluetoothctl`.
- ESP-Hosted 1.0.6.0.45: Wi-Fi can connect again after a local disconnect,
  WPA3 uses the SAE method that Linux selects, and a scan of some channels
  scans only these.
- The loader supports the W25Q128JV flash of the FeatherS31[D].
- The two cores can no longer block each other in the L1 D-cache: the loader
  does not use the arbiter mode with this fault of the chip.
- The loader also starts on chips with eFuse block revision 1.x.
- Fixes in the Thread radio for acknowledgements and for timed frames.
- The kernel log names the UART after the ESP32-S31, not the ESP32-S3.

## v1.0.0

- Update, all boards: write the new `flash.bin` with esptool 5.7.0.
- Update, Korvo-1 and Function-CoreBoard-1: also write the disk image of
  this release. This erases the disk: copy your files first.
- Update, module alone: the overlay keeps your changed files. After an
  update from v0.11.0, no file needs a merge.
- Update: a service does not start without its file in `/etc/default`. If
  you deleted one, copy it from the image again.
- Update: `nft` has no interactive mode (`nft -i`) in this image. The other
  `nft` commands do not change.
- Linux 7.3.10, with fixes for Bluetooth, netfilter, cfg80211, swap, the
  USB host, the RISC-V task switch and lost writes to mapped files.
- Buildroot 2026.11 with the security updates of its stable branch: Dropbear
  2026.95, `wpa_supplicant` and `hostapd` 2.12.2, curl 8.24.0, GLib 2.90.2,
  D-Bus 1.16.6, util-linux 2.41.6, xz 5.8.5 and vim. OpenSSL is 3.5 LTS.
- ESP-Hosted 1.0.6.0.42. `iw dev wlan0 set power_save on` turns on the
  modem sleep of the station; it stays off by default.
- OpenThread v2026.12.0, with fixes for the frame checks of the Thread
  radio and for sleepy children (Korvo-1, Function-CoreBoard-1).
- Programs exchange data faster: a pipe round trip takes about 35 % less
  time than in v0.11.0.
- Fixes in the loader: a panic on an interrupt while the cache is off, a
  hang while the flash is busy, and a hang of the boot after a panic.
- The `esp32s31` build supports the GD25Q256E flash of the Waveshare
  ESP32-S31-Zero. A user started Linux on this board; it is not one of the
  boards that each release is tested on.
- The Bluetooth proxy, the MQTT scripts and the Thread relay are tested
  with Home Assistant 2026.12.3.
- The sensors of `mqtt-report.sh` show their values after its first run.
- Improv Wi-Fi setup ends when the board has a default route, for example
  on Ethernet.
- `/etc/os-release` has the version of the image (`IMAGE_VERSION`), and the
  loader prints the same version at boot.
- Each release has the licence texts and the sources of its images.
- The build also runs on a Linux host, with the same `make` targets.
- A later minor release can change the partition table of the module alone.
  Its release page then says so.

## v0.11.0

- Update, module alone: the overlay keeps your changed files. If you changed
  `/etc/nftables.conf` or `/etc/fstab`, merge the new file from `/rom/etc/`.
- Linux 7.3.1.
- WireGuard on all boards (`wg`, `wg-setup.sh`, `S42wireguard`).
- The access point gives addresses with DHCP and can route to `eth0` with
  NAT (`ap.sh`).
- GPIO interrupts on all pins (`gpiomon`), I2C for user space, MQTT clients
  with TLS, and a crash log of the last panic.
- More free memory: MemAvailable on an idle Korvo-1 went from 2.3 to 3.2 MiB.

## v0.10.0

- Update, module alone: the `data` partition moved. The first boot erases
  it, and the files of the overlay are lost: copy them first.
- Update, module alone: the firewall drops new connections except ping,
  DHCP, mDNS and SSH. A server on another port needs a rule.
- Bluetooth proxy and Wi-Fi setup for Home Assistant (`ble-ha`).
- `pinctrl` as on the Raspberry Pi. Thread: credential sharing, NAT64, and
  the board as the radio of Home Assistant.
- A watchdog, mDNS (`esp32s31.local`) and an SFTP server on all boards.
- iperf3 RX on the Korvo-1: about 37 Mbit/s (before 30).

## v0.9.1

- Update: only the root changed. To keep the disk, copy
  `/etc/nftables.conf` of the image and run `/etc/init.d/S35nftables start`.
- Open a port with `nft insert rule ...`, not `nft add rule ...`.
- The firewall logs its drops to `dmesg` only.

## v0.9.0

- Update: flash the new `flash.bin` on all boards, and write the new disk
  image on the Korvo-1 and the Function-CoreBoard-1.
- A firewall on the Korvo-1 and the Function-CoreBoard-1.
- Thread border router (`thread-start`, `ot-ctl`).
- `stty` on the serial console, from 9767 to 5 Mbaud.

## v0.8.1

- Update: flash the new `flash.bin` on all boards. The root password is
  locked; the consoles log in without one, and SSH takes keys.
- Module alone: Wi-Fi TX during a flash write is about 36 Mbit/s (before 25).
- Fixes: a bad frame length from the firmware no longer crashes the kernel.

## v0.8.0

- Update: the loader, OpenSBI and the kernel must come from the same
  release.
- The trap code runs from on-chip SRAM: a pipe round trip takes about 20 %
  less time.
- SD card reads on the Korvo-1: about 19 MB/s (before 6 to 9).
- About 360 KiB more RAM on each board.

## v0.7.1

- Fix: the RGB LED works again.

## v0.7.0

- `tmux` on the LCD of the Korvo-1, and more tools on the disk boards
  (`nano`, `nnn`, `ncdu`, `sqlite3`).
- The time zone database on the disk boards.

## v0.6.1

- Update, Function-CoreBoard-1: write the new USB image; the kernel finds
  its root by the disk signature.
- Fix: USB disk data was wrong in the last 4 bytes of some 4 KiB blocks.
- Fix: `eth0` on the Function-CoreBoard-1.

## v0.6.0

- Update: `make` without `BOARD` builds the module alone.
- The `coreboard1` build: root on a USB stick, Gigabit Ethernet, RGB LED.
- Drivers for the pins, the clocks and resets, and I2C.

## v0.5.0

- Update: write the new card image (a larger root and a swap partition).
  On the module alone, the first boot formats `data`.
- Update: SSH takes root only with a key.
- Linux 7.3. The module alone has a squashfs root with a writable overlay.
- WPA3 and WPA2-Enterprise, and `curl` with HTTPS.

## v0.4.0

- Update: the builds are `korvo1` and `esp32s31` (the module alone).
- Wi-Fi on the Korvo-1: about 44 Mbit/s TX and 38 Mbit/s RX.
- `poweroff` puts the chip into deep sleep.

## v0.3.1

- Update: write the new `flash.bin` and the new card image together.
- Bluetooth (`hci0`) and the 802.15.4 radio.

## v0.3.0

- Update: write the new `flash.bin` and the new card image together.
- Wi-Fi with ESP-Hosted, `wpa_supplicant` and `hostapd`.

## v0.2.2

- Fix: self-modified code (a JIT, a breakpoint) could run old code.

## v0.2.1

- Fix: about 2 % of the boots stopped early.

## v0.2.0

- Update: write the new card image; it erases the card.
- Linux is 2 to 10 times faster with the LCD (an uncached frame buffer).
- `htop`, `curl`, `httpd`, libgpiod tools and an autostart script.

## v0.1.0

- The first release.
