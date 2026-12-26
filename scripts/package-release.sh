#!/bin/sh
# SPDX-License-Identifier: MIT
# Package a build for a release, after "make build" for the same board:
#
#   scripts/package-release.sh flash v0.1.0 korvo1    the flash bundle
#   scripts/package-release.sh disk v0.1.0 panel      the disk image of a
#       root file system with a disk, which all of its boards share
#
# Output in build/release/, with SHA256SUMS of all files there.
set -eu

cd "$(dirname "$0")/.."
usage="usage: $0 flash VERSION BUILD | disk VERSION ROOTFS"
what=${1:?$usage}
version=${2:?$usage}
name=${3:?$usage}
out=build/release
mkdir -p "$out"

# The checksums of all packages in build/release, also of other builds.
sums() {
	(cd "$out" && rm -f SHA256SUMS &&
		set -- * &&
		{ sha256sum "$@" 2>/dev/null || shasum -a 256 "$@"; } > SHA256SUMS)
	ls -l "$out"
}

# The root keeps the files of local-overlay/, which can be keys, until make
# rootfs-clean; post-build.sh marks such a build.
no_local_files() {
	if [ -e "build/rootfs/$1/local-overlay-used" ]; then
		echo "build/rootfs/$1 has files of local-overlay/: run make rootfs-clean and build it again" >&2
		exit 1
	fi
}

case $what in
disk)
	no_local_files "$name"
	xz -T0 -9 -c "build/rootfs/$name/buildroot/sdcard.img" \
		> "$out/esp32s31-linux-$version-disk-$name.img.xz"
	sums
	exit
	;;
flash) ;;
*)
	echo "$usage" >&2
	exit 2
	;;
esac

settings=$(scripts/matrix.sh env "$name")
eval "$settings"
no_local_files "$ROOTFS"
name=esp32s31-linux-$version-$BUILD
stage=$out/$name-flash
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
args=$(scripts/flash-args.sh "$BUILD")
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
disk_step=
last=3
if [ "$ROOT" = disk ]; then
	last=4
	disk_step="3. Write the disk image to a $DISK_TEXT, for example with Etcher
   (https://etcher.io/).  All data on it is lost.  Then put it into the
   board.  With dd:
     xz -dc esp32s31-linux-$version-disk-$ROOTFS.img.xz | sudo dd of=/dev/sdX bs=4M conv=fsync
"
fi
# The port with the main console: the first one of CONSOLE.
port="UART port"
[ "${CONSOLE%% *}" != usb ] || port="native USB port (USB Serial/JTAG)"
port_note=
[ -z "$PORT_NOTE" ] || port_note="   $PORT_NOTE
"
community=
[ "$STATUS" = tested ] || community="
This build is not tested on hardware.  Please report how it runs:
https://github.com/annoyedmilk/esp32-s31-linux/issues
"
cat > "$stage/FLASH.txt" <<TXT
ESP32-S31 Linux $version for the $TITLE
(${FLASH_MB} MB of flash, ${PSRAM_MB} MB of PSRAM)
$community
1. Install the tested esptool:  pip install "esptool==$esptool_version"
2. Connect the $port of the board and flash:
${port_note}     esptool --chip esp32s31 -p PORT -b 921600 write-flash 0x0 flash.bin
${disk_step}$last. Open a terminal on the same port at 115200 baud and push reset.
   You are root.

Wi-Fi, SSH and all other steps:
https://github.com/annoyedmilk/esp32-s31-linux/blob/$version/docs/usage.md

flash.bin is the full image.  The other files are its parts, for
"write-flash @flash_args".  The licence texts and the sources are in
esp32s31-linux-$version-licenses.tar.xz and
esp32s31-linux-$version-sources.tar of the same release.
TXT

(cd "$out" && zip -qr "$name-flash.zip" "$name-flash")
rm -rf "$stage"
sums
