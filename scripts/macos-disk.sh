#!/bin/sh
# SPDX-License-Identifier: MIT
# Write the disk of a board (the card or the USB stick) on a Mac, for the
# sd* targets of the Makefile.  Each command asks before it writes.
#
#   scripts/macos-disk.sh part  /dev/diskN IMAGES_DIR   lay out a large disk
#   scripts/macos-disk.sh write /dev/diskN IMAGES_DIR   write sdcard.img
#   scripts/macos-disk.sh root  /dev/diskN IMAGES_DIR   write only the root
#
# On Linux, write sdcard.img with dd.
set -eu

cmd=${1:?usage: $0 part|write|root /dev/diskN IMAGES_DIR}
disk=${2:-}
images=${3:?usage: $0 part|write|root /dev/diskN IMAGES_DIR}
# The FAT partition of "part", not below 4G.  The root gets the rest minus swap.
: "${SD_DATA_SIZE:=28G}"

test "$(uname -s)" = Darwin ||
	{ echo "the sd targets need macOS: write $images/sdcard.img with dd"; exit 1; }
# Stop unless the disk is a whole disk: dd to a bare diskN writes a file.
echo "$disk" | grep -Eqx '/dev/disk[0-9]+' ||
	{ echo 'set SD_DISK=/dev/diskN (see: diskutil list external)'; exit 1; }
raw=/dev/r${disk#/dev/}

# FILE: stop when the image is not there.
need() {
	test -f "$images/$1" || { echo "no $images/$1; build it first"; exit 1; }
}

# WORD TEXT: show the disk, then stop if the user does not type WORD.
confirm() {
	diskutil info "$disk" | grep -E 'Device Node|Media Name|Disk Size|Removable Media'
	echo "$2"
	printf 'Type %s to continue: ' "$1"
	read -r reply
	test "$reply" = "$1" || { echo aborted; exit 1; }
	diskutil unmountDisk "$disk"
}

case $cmd in
# For a disk larger than the image.  64 KiB clusters, for fsck.fat: 4G or more.
part)
	confirm ERASE "This ERASES $disk and everything on it."
	diskutil partitionDisk "$disk" MBR \
		"MS-DOS FAT32" ESP32S31 "$SD_DATA_SIZE" "MS-DOS FAT32" ROOTFS R \
		"MS-DOS FAT32" SWAP 64M
	diskutil unmountDisk "$disk"
	sudo newfs_msdos -F 32 -c 128 -v ESP32S31 "${raw}s1"
	# As genimage.cfg: signature, 0x83 (macOS skips p2), 0x82 (S05swap.sh uses p3).
	mbr=$(mktemp)
	sudo sh -c "dd if='$raw' of='$mbr' bs=512 count=1 &&
		printf '\\x31\\x33\\x53\\x45' | dd of='$mbr' bs=1 seek=440 conv=notrunc &&
		printf '\\x83' | dd of='$mbr' bs=1 seek=466 conv=notrunc &&
		printf '\\x82' | dd of='$mbr' bs=1 seek=482 conv=notrunc &&
		dd if='$mbr' of='$raw' bs=512 count=1" ||
		echo 'warning: MBR unchanged; no disk swap, and the CoreBoard-1 does not boot'
	sudo rm -f "$mbr"
	diskutil list "$disk"
	echo "now: make sdroot SD_DISK=$disk"
	;;
# Erases the disk.  On a large disk, the space after p3 is not used.
write)
	need sdcard.img
	confirm ERASE "This ERASES $disk and everything on it."
	sudo dd if="$images/sdcard.img" of="$raw" bs=4m
	sync
	diskutil eject "$disk"
	;;
# For updates: does not change the data partition or the partition sizes.
root)
	need rootfs.ext2
	test -e "${disk}s2" || { echo "${disk}s2 does not exist; run make sdpart first"; exit 1; }
	part=$(diskutil info -plist "${disk}s2" | plutil -extract TotalSize raw -)
	test "$part" -ge "$(stat -f %z "$images/rootfs.ext2")" ||
		{ echo "${disk}s2 is smaller than rootfs.ext2; run make sdpart or sdwrite"; exit 1; }
	confirm WRITE "This overwrites the root partition ${disk}s2."
	sudo dd if="$images/rootfs.ext2" of="${raw}s2" bs=4m
	sync
	diskutil eject "$disk"
	;;
*)
	echo "usage: $0 part|write|root /dev/diskN IMAGES_DIR"
	exit 1
	;;
esac
