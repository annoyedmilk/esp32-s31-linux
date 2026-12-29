# ESP32-S31 Linux

English | [简体中文](README.zh-CN.md)

Linux 7.3.11 on the Espressif ESP32-S31, a microcontroller with two RISC-V
cores at 320 MHz. You get a shell, Wi-Fi, Bluetooth, SSH and USB.

![fastfetch on the ESP32-S31-Korvo-1](docs/fastfetch.svg)

## Boards

<!-- boards: "scripts/matrix.sh readme" writes this table -->
| Board | Build | Linux is on | Log in over |
| --- | --- | --- | --- |
| ESP32-S31-Function-CoreBoard-1 | `coreboard1` | USB stick | UART |
| ESP32-S31-WROOM modules | `esp32s31-SIZE` | flash | UART |
| Unexpected Maker FeatherS31[D] | `feathers31d` | flash | USB |
| ESP32-S31-Korvo-1 | `korvo1` | microSD card | UART, LCD |
| Waveshare ESP32-S31-Touch-LCD-4.3C | `waveshare-lcd43c` | microSD card | UART, LCD |
| Waveshare ESP32-S31-Zero | `waveshare-zero-SIZE` | flash | USB |
| WeAct Studio ESP32-S31-A | `weact-s31a` | microSD card | USB |
<!-- boards end -->

SIZE is the memory of your module: `n16r16` is 16 MB of flash and 16 MB of
PSRAM. There are also `n32r16`, `n16r32` and, for the Zero, `n32r32`. Smaller
modules do not work.

No board? Load the `flash.bin` of `esp32s31-emulator` into the
[emulator of Espressif](https://espressif.github.io/esp-emulator/), with the
chip ESP32-S31. The boot can take 10 minutes, and there is no Bluetooth.

## Quick start

1. Download the zip of your build, `*-<build>.zip`, from the newest
   [release](https://github.com/annoyedmilk/esp32-s31-linux/releases) and
   unpack it. All files for your board are in it.
2. Install the flash tool: `pip install "esptool==5.7.0"`
3. Connect the board and flash it (`INSTALL.txt` in the zip names the port):

   ```sh
   esptool --chip esp32s31 -p PORT -b 921600 write-flash 0x0 flash.bin
   ```

4. Only with a `disk.img.xz` in the zip: write it to the microSD card or the
   USB stick with [Etcher](https://etcher.io/), and put the disk into the
   board.
5. Open a terminal on the same port at 115200 baud and push reset. You are
   root.

Next: [connect to Wi-Fi](docs/usage.md#wi-fi) and [SSH](docs/usage.md#ssh).

## What works

| Board | USB devices | Ethernet | Display | RGB LED | Thread |
| --- | :-: | --- | :-: | :-: | :-: |
| Function-CoreBoard-1 | ✅ | Gigabit | – | ✅ | ✅ |
| ESP32-S31-WROOM modules | – | over USB to a PC | – | – | – |
| FeatherS31[D] | – | over USB to a PC | – | ✅ | – |
| Korvo-1 | ✅ | USB adapter | ✅ | ✅ | ✅ |
| Touch-LCD-4.3C | ✅ | USB adapter | ✅ | – | ✅ |
| Waveshare Zero | – | – | – | ✅ | – |
| WeAct | – | over USB to a PC | – | ✅ | ✅ |

All boards have Wi-Fi, Bluetooth, SSH, a firewall, WireGuard, GPIO tools, and
a Bluetooth proxy for Home Assistant. The RAM depends on the module: with
16 MB of PSRAM, Linux has 10 to 12 MiB. There is no audio or camera driver.

## Documentation

- [Usage](docs/usage.md): Wi-Fi, SSH, Bluetooth, Thread, MQTT, GPIO, I2C,
  firewall, recovery, the pins of each board, and the limits
- [Build from source](docs/building.md)
- [Internals](docs/internals.md): how the port works, how to add a board, and
  the official documents
- [Changelog](CHANGELOG.md)

## License

MIT for the build system and the scripts. The kernel, the loader and other
parts have their own licences: see [Licences](docs/building.md#licences).
