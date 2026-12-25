#!/bin/sh
# SPDX-License-Identifier: MIT
# The fast checks of a change, for "make lint" and the check workflow: a
# run of shellcheck on each shell script, a merge of the defconfig fragments (a
# setting in two fragments is an error), a search for the versions of the
# kernel and esptool in each file that repeats them, and a host build of
# the tools where a warning is an error.  Needs shellcheck and the buildroot
# submodule.
set -eu

cd "$(dirname "$0")/.."
# shellcheck disable=SC2046
shellcheck -S warning $(grep -rlE '^#!/bin/(ba)?sh' scripts br2-external/board)
# VERSION FILE...: each file must have the version.
version() {
	v=$1
	shift
	for f; do
		grep -qF -- "$v" "$f" || { echo "lint: $f does not have $v" >&2; exit 1; }
	done
}
kernel=$(sed -n 's/^BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE="\(.*\)"/\1/p' \
	br2-external/board/esp32s31/defconfig/common.fragment)
version "linux-$kernel.tar.xz" br2-external/patches/linux/linux.hash
version "Linux $kernel" README.md README.zh-CN.md CHANGELOG.md
version "esptool==$(cat bootloader/esptool.version)" README.md README.zh-CN.md
# The merge needs GNU sed, and the tools need the Linux headers.
if [ "$(uname -s)" != Linux ]; then
	echo "lint: only shellcheck on this host; the other checks need Linux"
	exit 0
fi
scripts/matrix.sh check
scripts/mkdefconfigs.sh
for tool in tools/*/; do
	make -s -B -C "$tool" CFLAGS='-Os -Werror'
	make -s -C "$tool" clean
done
echo "lint: no errors"
