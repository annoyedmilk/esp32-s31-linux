# ESP32-S31 Linux

English | [简体中文](README.zh-CN.md)

Run Linux 7.3.11 on the Espressif ESP32-S31, a microcontroller with two RISC-V
cores at 320 MHz. You get a shell, Wi-Fi, Bluetooth, SSH and USB.

![fastfetch on the ESP32-S31-Korvo-1](docs/fastfetch.svg)

## Find your build

Each board has its own build. Look for your board in this table:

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

SIZE is the memory of your module. For example, `n16r16` has 16 MB of flash and
16 MB of PSRAM. You can also use `n32r16`, `n16r32` and, on the Zero, `n32r32`.
Modules with less memory don't work.

### Try it without a board

You can run Linux in your browser, in the
[emulator from Espressif](https://espressif.github.io/esp-emulator/):

1. Download and unpack the zip of the `esp32s31-emulator` build.
2. In the emulator, choose the chip ESP32-S31 and load `flash.bin`.
3. Wait for the prompt. This can take 10 minutes.

Bluetooth doesn't work in the emulator.

## Quick start

You need your board, a USB cable, and a computer with Python. Some boards also
need a microSD card or a USB stick.

1. Open the newest
   [release](https://github.com/annoyedmilk/esp32-s31-linux/releases), then
   download the zip with the name of your build and unpack it.
2. Install the flash tool: `pip install "esptool==5.7.0"`
3. Connect your board. `INSTALL.txt` in the zip tells you which port to use.
4. Flash the board. Replace `PORT` with your port:

   ```sh
   esptool --chip esp32s31 -p PORT -b 921600 write-flash 0x0 flash.bin
   ```

5. If the zip has a `disk.img.xz`, write it to the microSD card or the USB stick
   with [Etcher](https://etcher.io/). This erases the card or the stick. Then
   put it into your board.
6. Open a terminal on the same port at 115200 baud, then press the reset button.

Linux is ready when you see `=== ESP32-S31 Linux / Buildroot ===`. You're logged
in as root.

Next, [connect to Wi-Fi](docs/usage.md#wi-fi) and
[log in with SSH](docs/usage.md#ssh).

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

On every board, you can use Wi-Fi, Bluetooth, SSH, a firewall, WireGuard and
GPIO tools. You can also make the board a Bluetooth proxy for Home Assistant.

With 16 MB of PSRAM, Linux has 10 to 12 MiB of RAM.

## Learn more

- [Use your board](docs/usage.md): connect to a network, use Bluetooth, Thread
  and the pins, and recover the board
- [Build from source](docs/building.md)
- [See how it works](docs/internals.md): how Linux runs on this chip, and how to
  add a board
- [See what's new](CHANGELOG.md)

## License

The build system and the scripts use the MIT license. The kernel, the loader and
other parts have their own licenses. See
[Licences](docs/building.md#licences).
