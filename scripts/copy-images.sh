#!/bin/sh
# SPDX-License-Identifier: MIT
# Copy the Buildroot images of a board to its build directory, for
# scripts/buildroot.sh.  scripts/flash-args.sh checks that they fit.
#
#   scripts/copy-images.sh IMAGES_DIR OUT_DIR
set -eu

img=$1
out=$2

mkdir -p "$out/buildroot"
# The marker of a root with files of local-overlay/ (post-build.sh).
rm -f "$out/local-overlay-used"
cp "$img/Image" "$img/linux.size" "$out/"
for f in local-overlay-used rootfs.squashfs; do
	if [ -f "$img/$f" ]; then
		cp "$img/$f" "$out/"
	fi
done
for f in rootfs.ext2 sdcard.img; do
	if [ -f "$img/$f" ]; then
		cp "$img/$f" "$out/buildroot/"
	fi
done
