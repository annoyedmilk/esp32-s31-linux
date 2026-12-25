#!/bin/sh
# SPDX-License-Identifier: MIT
# Print the flash regions of a build, one "OFFSET FILE" in each line,
# after a check that each file is there and fits its partition.  "make
# flash" and scripts/package-release.sh write these regions.  The loader
# reads the same partition table (scripts/matrix.sh).
#
#   scripts/flash-args.sh BUILD
set -eu

cd "$(dirname "$0")/.."
settings=$(scripts/matrix.sh env "${1:?usage: $0 BUILD}")
eval "$settings"
build=build/$BUILD
shared=build/rootfs/$ROOTFS

# NAME FIELD of the partition table: field 4 is the offset, field 5 the size.
part() {
	awk -F'[ ,]+' -v n="$1" -v f="$2" '$1 == n { print $f }' \
		"bootloader/$PARTITIONS"
}

# OFFSET FILE MAX: print the region; stop when FILE has more than MAX bytes.
region() {
	test -f "$2" || { echo "missing $2: build first" >&2; exit 1; }
	test "$(wc -c <"$2")" -le $(($3)) ||
		{ echo "$2 is larger than its partition ($(($3)) bytes)" >&2; exit 1; }
	echo "$1 $2"
}

# The 2nd stage, the partition table and the loader: the list of idf.py,
# after its line of options.
test -f "$build/bootloader/flash_args" ||
	{ echo "missing $build/bootloader/flash_args: build first" >&2; exit 1; }
sed -n "s,^\(0x[0-9a-fA-F]*\) ,\1 $build/bootloader/,p" "$build/bootloader/flash_args"

# The loader copies 192 KiB of OpenSBI, then the device tree (main.c).
opensbi=$(part opensbi 4)
region "$opensbi" "$build/opensbi.bin" 0x30000
region "$(printf '0x%x' $((opensbi + 0x30000)))" "$build/board.dtb" 0x8000
# linux.size is the last flash sector of the linux partition, with the size
# manifest in its last 12 bytes (mklinuxsize.py).
linux=$(part linux 4)
size=$(part linux 5)
region "$linux" "$shared/Image" "$size - 4096"
region "$(printf '0x%x' $((linux + size - 4096)))" "$shared/linux.size" 4096
# The squashfs root in the flash: not on a board with its root on a disk.
root=$(part rootfs 4)
if [ -n "$root" ]; then
	region "$root" "$shared/rootfs.squashfs" "$(part rootfs 5)"
fi
