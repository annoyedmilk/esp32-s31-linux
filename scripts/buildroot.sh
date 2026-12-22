#!/bin/sh
# SPDX-License-Identifier: MIT
# The Buildroot steps of one board.  The Makefile runs this where Buildroot
# runs: on a Linux host directly, on macOS in the build container.
#
#   BOARD=korvo1 scripts/buildroot.sh COMMAND
#
#   rootfs        kernel, userspace and images, then copy them to build/BOARD
#   kernel        only the kernel
#   kernel-check  dry-run linux/patches on a pristine tree
#   kernel-compile  compile the kernel of the board there, without Buildroot
#   defconfigs    only write br2-external/configs/
#   vmlinux       copy vmlinux to build/BOARD
#   clean         remove the Buildroot output of the board
#   other         a Buildroot target: menuconfig, linux-menuconfig, legal-info
#
# BR is the directory of the outputs (BR/BOARD) and the downloads (BR/dl).
set -eu

work=$(cd "$(dirname "$0")/.." && pwd)
board=${BOARD:?set BOARD}
: "${BR:=$work/build/br}"
# GCC needs approximately 1 GB for each job: with more jobs, OOM killed cc1plus.
: "${BR_JOBS:=5}"
out=$BR/$board
ext=$work/br2-external
linux_version=$(sed -n 's/^BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE="\(.*\)"/\1/p' \
	"$ext/board/esp32s31/defconfig/common.fragment")

br() {
	make -C "$work/external/buildroot" --no-print-directory O="$out" \
		BR2_EXTERNAL="$ext" BR2_DL_DIR="$BR/dl" BR2_JLEVEL="$BR_JOBS" "$@"
}

# The fragments in git are the reference.  Each build applies them again.
configure() {
	"$work/scripts/mkdefconfigs.sh" "$board"
	br "${board}_defconfig"
}

# Buildroot ignores changes to linux/ after the extract: hash, then dirclean.
kernel_sync() {
	sum=$({
		find "$work/linux" -type f ! -name '._*' | sort | xargs cat
		cat "$ext"/board/esp32s31/linux* "$ext/configs/${board}_defconfig" \
			"$work"/shared/*.h "$ext"/package/esp-hosted-linux/* \
			"$work"/external/esp-hosted-linux/host/*.c \
			"$work"/external/esp-hosted-linux/host/include/*.h
	} | sha256sum | cut -d' ' -f1)
	stamp=$out/.esp32s31-kernel-inputs
	if [ "$(cat "$stamp" 2>/dev/null)" != "$sum" ]; then
		echo "kernel sources or config changed: extracting the kernel again"
		br linux-dirclean linux-headers-dirclean esp-hosted-linux-dirclean
	fi
	echo "$sum" >"$stamp"
}

# Buildroot copies a local package (tools/) again only at its rebuild
# target: name it for each tool that the board has.
tools() {
	for p in ble-ha esp32s31-pinctrl thread-relay; do
		if grep -q "^BR2_PACKAGE_$(echo "$p" | tr a-z- A-Z_)=y" "$out/.config"; then
			echo "$p-rebuild"
		fi
	done
}

# Copy the images to build/BOARD: Image and linux.size, the root for the
# flash, the marker of a root with files of local-overlay/ (post-build.sh),
# and to build/BOARD/buildroot the images for a disk.
copy() {
	dst=$work/build/$board
	mkdir -p "$dst/buildroot"
	rm -f "$dst/local-overlay-used"
	cp "$out/images/Image" "$out/images/linux.size" "$dst/"
	for f in local-overlay-used rootfs.squashfs buildroot/rootfs.ext2 buildroot/sdcard.img; do
		if [ -f "$out/images/${f##*/}" ]; then
			cp "$out/images/${f##*/}" "$dst/$f"
		fi
	done
}

# DIR PATCH...: apply the patches at zero fuzz, and with GNU patch: the macOS
# patch is lenient.
apply() {
	dir=$1
	shift
	fail=0
	for p; do
		printf '%-50s ' "${p##*/}"
		if patch -d "$dir" -p1 -F0 -s -f <"$p" >/dev/null 2>&1; then
			echo applies
		else
			echo FAILS
			fail=1
		fi
	done
	return $fail
}

# Extract the kernel release to BR/check and apply linux/patches there.
kernel_tree() {
	tarball=$BR/dl/linux/linux-$linux_version.tar.xz
	if [ ! -f "$tarball" ]; then
		configure >/dev/null
		br linux-source >/dev/null
	fi
	rm -rf "$BR/check"
	mkdir -p "$BR/check"
	tar -xf "$tarball" --strip-components=1 -C "$BR/check"
	apply "$BR/check" "$work"/linux/patches/*.patch
}

# Compile the kernel of the board in BR/check, with the files that external.mk
# and br2-external/linux/ copy.  Without the regulatory.db of the root.
kernel_compile() {
	tar -C "$work/linux" --exclude=./patches -cf - . | tar -C "$BR/check" -xf -
	rm -rf "$BR/check-hosted"
	mkdir -p "$BR/check-hosted"
	cp -R "$work/external/esp-hosted-linux/host" "$BR/check-hosted/"
	apply "$BR/check-hosted" "$ext"/package/esp-hosted-linux/*.patch
	cp -R "$BR/check-hosted"/host/*.c "$BR/check-hosted/host/include" \
		"$work/shared/esp32s31-hosted-shm.h" \
		"$BR/check/drivers/net/wireless/espressif/esp_hosted/"
	"$work/scripts/mkdefconfigs.sh" "$board"
	fragments=$(sed -n 's/^BR2_LINUX_KERNEL_CONFIG_FRAGMENT_FILES="\(.*\)"/\1/p' \
		"$ext/configs/${board}_defconfig" | sed "s,\$(BR2_EXTERNAL_ESP32S31_PATH),$ext,g")
	(
		cd "$BR/check"
		export ARCH=riscv CROSS_COMPILE="${CROSS_COMPILE:-riscv64-linux-gnu-}"
		# shellcheck disable=SC2086
		scripts/kconfig/merge_config.sh -m "$ext/board/esp32s31/linux.config" \
			$fragments >/dev/null
		sed -i '/^CONFIG_EXTRA_FIRMWARE/d' .config
		make -s olddefconfig
		targets="Image dtbs"
		! grep -q '^CONFIG_MODULES=y' .config || targets="$targets modules"
		# shellcheck disable=SC2086
		make -s -j"$(nproc)" KCFLAGS=-Werror $targets
	)
	echo "$board: the kernel compiles"
}

case ${1:?usage: $0 COMMAND} in
rootfs)
	configure
	kernel_sync
	# shellcheck disable=SC2046
	br $(tools) all
	copy
	;;
# The images do not contain the kernel, so "all" would only write the disk
# image again.
kernel)
	configure
	kernel_sync
	br linux-rebuild
	"$ext/board/esp32s31/mklinuxsize.py" "$out/images/Image" "$out/images/linux.size"
	copy
	;;
kernel-check)
	kernel_tree
	rm -rf "$BR/check"
	;;
# With the compiler of the distribution: minutes, not the hours of an image.
kernel-compile)
	kernel_tree
	kernel_compile
	rm -rf "$BR/check" "$BR/check-hosted"
	;;
defconfigs)
	"$work/scripts/mkdefconfigs.sh"
	;;
# vmlinux has 100 MB of DWARF, so copy it only when GDB needs it.
vmlinux)
	cp "$out/build/linux-$linux_version/vmlinux" "$work/build/$board/"
	;;
# The downloads stay.
clean)
	rm -rf "$out"
	;;
*)
	configure
	br "$@"
	;;
esac
