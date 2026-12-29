#!/bin/sh
# SPDX-License-Identifier: MIT
# Package a build for a release, after "make build" for the same board:
#
#   scripts/package-release.sh zip v0.1.0 korvo1    the zip of a board:
#       flash.bin, INSTALL.txt and, with the root on a disk, disk.img.xz
#   scripts/package-release.sh disk panel           only compress the disk
#       image of a root file system, as build/rootfs/panel/disk.img.xz: the
#       release workflow does this once for all of its boards
#
# Output in build/release/, with SHA256SUMS of all files there.
set -eu

cd "$(dirname "$0")/.."
usage="usage: $0 zip VERSION BUILD | disk ROOTFS"

# The root keeps the files of local-overlay/, which can be keys, until make
# rootfs-clean; post-build.sh marks such a build.
no_local_files() {
	if [ -e "build/rootfs/$1/local-overlay-used" ]; then
		echo "build/rootfs/$1 has files of local-overlay/: run make rootfs-clean and build it again" >&2
		exit 1
	fi
}

# The firmware jobs of the workflow get disk.img.xz without its source.
pack_disk() {
	no_local_files "$1"
	image=build/rootfs/$1/buildroot/sdcard.img
	[ ! -f "$image" ] || xz -T0 -9 -c "$image" > "build/rootfs/$1/disk.img.xz"
	[ -f "build/rootfs/$1/disk.img.xz" ] || { echo "missing $image: build first" >&2; exit 1; }
}

case ${1:-} in
disk)
	pack_disk "${2:?$usage}"
	exit
	;;
zip) ;;
*)
	echo "$usage" >&2
	exit 2
	;;
esac

version=${2:?$usage}
settings=$(scripts/matrix.sh env "${3:?$usage}")
eval "$settings"
no_local_files "$ROOTFS"
out=build/release
name=esp32s31-linux-$version-$BUILD
stage=$out/$name
esptool=${ESPTOOL:-python3 -m esptool}
esptool_version=$(cat bootloader/esptool.version)
have=$($esptool version 2>/dev/null | tail -1)
if [ "$have" != "$esptool_version" ]; then
	echo "esptool is $have, but bootloader/esptool.version wants $esptool_version" >&2
	exit 1
fi

# The regions of "make flash".  An error stops here, before the first output.
args=$(scripts/flash-args.sh "$BUILD")
[ "$ROOT" = flash ] || pack_disk "$ROOTFS"

rm -rf "$stage" "$stage.zip"
mkdir -p "$stage"

# One image for offset 0.
# shellcheck disable=SC2086
$esptool --chip esp32s31 merge-bin -o "$stage/flash.bin" $args

# The port with the main console: the first one of CONSOLE.
port="UART port"
[ "${CONSOLE%% *}" != usb ] || port="native USB port (USB Serial/JTAG)"
disk_step=
update="Write the new flash.bin as in step 3.  Your files and settings stay."
if [ "$ROOT" = disk ]; then
	cp "build/rootfs/$ROOTFS/disk.img.xz" "$stage/"
	disk_step="
Write disk.img.xz to a $DISK_TEXT with Etcher (https://etcher.io/).
   This erases the $DISK_TEXT.  Then put it into the board.
   On Linux, you can also use dd:
     xz -dc disk.img.xz | sudo dd of=/dev/sdX bs=4M conv=fsync"
	update="The new disk image erases your files and settings, so copy them first.  Then
write flash.bin and disk.img.xz of the same release."
fi
# awk numbers the lines that do not start with a space.
steps="Install the flash tool:
     pip install \"esptool==$esptool_version\"
Connect the $port of the board to your computer.${PORT_NOTE:+
   $PORT_NOTE}
Flash the board.  Replace PORT with your port:
     esptool --chip esp32s31 -p PORT -b 921600 write-flash 0x0 flash.bin$disk_step
Open a terminal on the same port at 115200 baud, then press reset.
   When you see \"=== ESP32-S31 Linux / Buildroot ===\", you're logged in
   as root."
if [ "$VARIANT" = emulator ]; then
	steps="Open https://espressif.github.io/esp-emulator/
Select the chip ESP32-S31, choose flash.bin as the firmware and press Run.
Wait for the prompt.  This can take 10 minutes.  You're logged in as root.
   Bluetooth doesn't work in the emulator."
	update="Load the new flash.bin as in step 2."
fi
cat > "$stage/INSTALL.txt" <<TXT
ESP32-S31 Linux $version for the $TITLE
(${FLASH_MB} MB of flash, ${PSRAM_MB} MB of PSRAM)

Install
-------
$(echo "$steps" | awk '/^[^ ]/ { $0 = ++n ". " $0 } 1')

Update
------
$update
Before you start, read what changed:
https://github.com/annoyedmilk/esp32-s31-linux/releases/tag/$version

Learn more
----------
Connect to Wi-Fi, log in with SSH, and more:
https://github.com/annoyedmilk/esp32-s31-linux/blob/$version/docs/usage.md
The licence texts and the sources are in the same release:
esp32s31-linux-$version-licenses.tar.xz and esp32s31-linux-$version-sources.tar
TXT

# The time of the commit, a fixed order and no owner: the zip is reproducible.
export TZ=UTC0
touch -t "$(git log -1 --format=%cd --date=format-local:%Y%m%d%H%M.%S)" "$stage"/*
(cd "$out" && find "$name" -type f | sort | zip -qX "$name.zip" -@)
rm -rf "$stage"
# The checksums of all zips, also of other builds.
(cd "$out" && set -- *.zip &&
	{ sha256sum "$@" 2>/dev/null || shasum -a 256 "$@"; } > SHA256SUMS)
ls -l "$out"
