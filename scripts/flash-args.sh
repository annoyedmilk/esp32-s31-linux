#!/bin/sh
# SPDX-License-Identifier: MIT
# Print the flash regions of a built board, one "OFFSET FILE" in each line,
# after a check that each file is there and fits its partition.  "make
# flash" and scripts/package-release.sh write these regions.  The loader
# reads the same partition table (bootloader/sdkconfig.defaults.BOARD).
#
#   scripts/flash-args.sh BOARD
set -eu

cd "$(dirname "$0")/.."
board=${1:?usage: $0 BOARD}
build=build/$board
# shellcheck source=boards/korvo1.conf
. "boards/$board.conf"

# NAME FIELD of the partition table: field 4 is the offset, field 5 the size.
part() {
	awk -F'[ ,]+' -v n="$1" -v f="$2" '$1 == n { print $f }' \
		"bootloader/partitions-${ROOT}root.csv"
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

region "$(part opensbi 4)" "$build/opensbi.bin" "$(part opensbi 5)"
# linux.size is the last flash sector of the linux partition, with the size
# manifest in its last 12 bytes (mklinuxsize.py).
linux=$(part linux 4)
size=$(part linux 5)
region "$linux" "$build/Image" "$size - 4096"
region "$(printf '0x%x' $((linux + size - 4096)))" "$build/linux.size" 4096
# The squashfs root in the flash: not on a board with its root on a disk.
root=$(part rootfs 4)
if [ -n "$root" ]; then
	region "$root" "$build/rootfs.squashfs" "$(part rootfs 5)"
fi
