#!/bin/sh
# SPDX-License-Identifier: MIT
# Compile the device tree of a build, with the memory sizes and the command
# line from its settings (scripts/matrix.sh).
#
#   scripts/build-dtb.sh BUILD INCLUDE OUTPUT
#
# INCLUDE is a directory with the dt-bindings/ of the kernel release;
# scripts/buildroot.sh copies them to build/rootfs/<rootfs>/include.
set -eu

cd "$(dirname "$0")/.."
include=${2:?usage: $0 BUILD INCLUDE OUTPUT}
output=${3:?usage: $0 BUILD INCLUDE OUTPUT}
settings=$(scripts/matrix.sh env "$1")
eval "$settings"

mkdir -p "$(dirname "$output")"
# Two steps, not a pipe: sh does not see an error of the first command there.
${CC:-cc} -E -nostdinc -undef -D__DTS__ -x assembler-with-cpp \
	-DFLASH_MB="$FLASH_MB" -DPSRAM_MB="$PSRAM_MB" \
	-DBOOTARGS="\"$BOOTARGS\"" -DUSB_CONSOLE="$USB_CONSOLE" \
	-I linux/arch/riscv/boot/dts/espressif -I linux/include -I "$include" \
	-o "$output.dts" "$DTS"
dtc -q -I dts -O dtb -o "$output" "$output.dts"
rm "$output.dts"
# The loader copies 32 KiB (DTB_MAX_SIZE in bootloader/main/main.c).
[ "$(wc -c <"$output")" -le 32768 ] || { echo "$output is too large" >&2; exit 1; }
