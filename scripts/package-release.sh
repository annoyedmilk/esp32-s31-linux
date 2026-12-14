#!/bin/sh
# SPDX-License-Identifier: MIT
# Package the build output of one board for a release: a flash bundle and,
# for a board with a disk, a disk image.  Run after "make build" for the
# same board.
#
#   scripts/package-release.sh v0.1.0 korvo1
#
# Output in build/release/, with SHA256SUMS of all files there.  Run it for
# each board.
set -eu

cd "$(dirname "$0")/.."
version=${1:?usage: $0 VERSION BOARD}
board=${2:?usage: $0 VERSION BOARD}
# The root keeps the files of local-overlay/, which can be keys, until make
# rootfs-clean; post-build.sh marks such a build.
if [ -e "build/$board/local-overlay-used" ]; then
	echo "build/$board has files of local-overlay/: run make rootfs-clean and build it again" >&2
	exit 1
fi
name=esp32s31-linux-$version-$board
out=build/release
stage=$out/$name-flash
card=build/$board/buildroot/sdcard.img
esptool=${ESPTOOL:-python3 -m esptool}
esptool_version=$(cat bootloader/esptool.version)
have=$($esptool version 2>/dev/null | tail -1)
if [ "$have" != "$esptool_version" ]; then
	echo "esptool is $have, but bootloader/esptool.version wants $esptool_version" >&2
	exit 1
fi

rm -rf "$stage"
mkdir -p "$stage"

# The flash regions, from the same list as "make flash".
args=$(scripts/flash-args.sh "$board")
flash_args=
# shellcheck disable=SC2086
set -- $args
while [ $# -ge 2 ]; do
	cp "$2" "$stage/"
	flash_args="$flash_args $1 $(basename "$2")"
	shift 2
done
echo "$flash_args" | sed 's/^ //' > "$stage/flash_args"

# One image for offset 0, for the simplest flash command.
flash_files=$(cat "$stage/flash_args")
(cd "$stage" && $esptool --chip esp32s31 merge-bin -o flash.bin $flash_files)

# The first steps, as the quick start of the README.
# shellcheck source=boards/korvo1.conf
. "boards/$board.conf"
disk_step=
last=3
if [ -n "${DISK:-}" ]; then
	last=4
	disk_step="3. Write the disk image to a $DISK_TEXT, for example with Etcher
   (https://etcher.io/).  All data on it is lost.  Then put it into the
   board.  With dd:
     xz -dc $name-$DISK.img.xz | sudo dd of=/dev/sdX bs=4M conv=fsync
"
fi
cat > "$stage/FLASH.txt" <<TXT
ESP32-S31 Linux $version for $TITLE

1. Install the tested esptool:  pip install "esptool==$esptool_version"
2. Connect the UART port of the board and flash:
     esptool --chip esp32s31 -p PORT -b 921600 write-flash 0x0 flash.bin
${disk_step}$last. Open a terminal on the same port at 115200 baud and push reset.
   You are root.

Wi-Fi, SSH and all other steps:
https://github.com/annoyedmilk/esp32-s31-linux/blob/$version/README.md

flash.bin is the full image.  The other files are its parts, for
"write-flash @flash_args".  The licence texts and the sources are in
esp32s31-linux-$version-licenses.tar.xz and
esp32s31-linux-$version-sources.tar of the same release.
TXT

(cd "$out" && zip -qr "$name-flash.zip" "$name-flash")
rm -rf "$stage"
if [ -f "$card" ]; then
	xz -T0 -9 -c "$card" > "$out/$name-$DISK.img.xz"
fi
# The checksums of all packages in build/release, also of other boards.
(cd "$out" && rm -f SHA256SUMS &&
	set -- * &&
	{ sha256sum "$@" 2>/dev/null || shasum -a 256 "$@"; } > SHA256SUMS)
ls -l "$out"
