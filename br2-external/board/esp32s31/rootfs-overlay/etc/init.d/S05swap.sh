#!/bin/sh
# SPDX-License-Identifier: MIT
# Swap to LZ4-compressed RAM first, then to p3 of the disk when the MBR gives
# it the swap type.  zram needs its size in sysfs, so fstab cannot start it.
# A board with its root in the flash swaps to zram only.

ZRAM=/sys/block/zram0
ZRAM_SIZE=6M	# uncompressed
# More RAM, more zram: 16 MB with 32 MB of PSRAM.
read -r _ total _ < /proc/meminfo
[ "$total" -lt 16384 ] || ZRAM_SIZE=16M
. /etc/default/disk

start_zram()
{
	echo $ZRAM_SIZE > $ZRAM/disksize &&
		mkswap /dev/zram0 >/dev/null &&
		swapon -p 100 /dev/zram0 &&
		echo "swap: /dev/zram0 ($ZRAM_SIZE, lz4) active"
}

# Only MBR type 0x82 (byte 482) marks p3 as swap; mkswap fits it at each boot.
start_disk()
{
	[ -b "${DISK_SWAP:-}" ] || return
	type=$(od -An -tx1 -j482 -N1 "$DISK" 2>/dev/null)
	# shellcheck disable=SC2086
	set -- $type
	[ "$1" = 82 ] || return
	mkswap "$DISK_SWAP" >/dev/null &&
		swapon -p 10 "$DISK_SWAP" &&
		echo "swap: $DISK_SWAP active"
}

case "$1" in
start)
	start_zram
	start_disk
	;;
esac

exit 0
