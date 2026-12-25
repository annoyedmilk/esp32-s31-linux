#!/bin/sh
# SPDX-License-Identifier: MIT
# The Buildroot steps of one root file system of rootfs/*.conf, which all of
# its boards share.  The Makefile runs this where Buildroot runs: on a Linux
# host directly, on macOS in the build container.
#
#   ROOTFS=panel scripts/buildroot.sh COMMAND
#
#   rootfs        kernel, userspace and images, then copy them to
#                 build/rootfs/ROOTFS
#   kernel        only the kernel
#   kernel-check  dry-run linux/patches on a pristine tree
#   kernel-compile  compile the kernel there, without Buildroot, and the
#                 device tree of each build of ROOTFS
#   defconfigs    only write br2-external/configs/
#   vmlinux       copy vmlinux to build/rootfs/ROOTFS
#   clean         remove the Buildroot output of ROOTFS
#   other         a Buildroot target: menuconfig, linux-menuconfig, legal-info
#
# BR is the directory of the outputs (BR/ROOTFS) and the downloads (BR/dl).
set -eu

work=$(cd "$(dirname "$0")/.." && pwd)
rootfs=${ROOTFS:?set ROOTFS}
: "${BR:=$work/build/br}"
# GCC needs approximately 1 GB for each job: with more jobs, OOM killed cc1plus.
: "${BR_JOBS:=5}"
out=$BR/$rootfs
ext=$work/br2-external
linux_version=$(sed -n 's/^BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE="\(.*\)"/\1/p' \
	"$ext/board/esp32s31/defconfig/common.fragment")

# Buildroot has its own ROOTFS: with ours, from the environment or from the
# command line of make (MAKEFLAGS), it installs into / of the host.
br() {
	env -u ROOTFS -u MAKEFLAGS make -C "$work/external/buildroot" --no-print-directory O="$out" \
		BR2_EXTERNAL="$ext" BR2_DL_DIR="$BR/dl" BR2_JLEVEL="$BR_JOBS" "$@"
}

# The fragments in git are the reference.  Each build applies them again.
configure() {
	"$work/scripts/mkdefconfigs.sh" "$rootfs"
	br "${rootfs}_defconfig"
}

# Buildroot ignores changes to linux/ after the extract: hash, then dirclean.
# The kernel does not have the device trees.
kernel_sync() {
	sum=$({
		find "$work/linux" -type f ! -name '._*' ! -path '*/boot/dts/*' | sort | xargs cat
		cat "$ext"/board/esp32s31/linux* "$ext/configs/${rootfs}_defconfig" \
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

# Copy the images to build/rootfs/ROOTFS: Image and linux.size, the root for the
# flash, the marker of a root with files of local-overlay/ (post-build.sh),
# and to its buildroot/ the images for a disk.  include/ has the headers for
# scripts/build-dtb.sh.
copy() {
	dst=$work/build/rootfs/$rootfs
	mkdir -p "$dst/buildroot"
	rm -f "$dst/local-overlay-used"
	cp "$out/images/Image" "$out/images/linux.size" "$dst/"
	dt_bindings "$out/build/linux-$linux_version" "$dst/include"
	for f in local-overlay-used rootfs.squashfs buildroot/rootfs.ext2 buildroot/sdcard.img; do
		if [ -f "$out/images/${f##*/}" ]; then
			cp "$out/images/${f##*/}" "$dst/$f"
		fi
	done
}

# KERNEL DEST: copy the headers of the kernel release that the device trees use.
dt_bindings() {
	rm -rf "$2"
	mkdir -p "$2/dt-bindings"
	for d in gpio input interrupt-controller leds; do
		cp -RL "$1/include/dt-bindings/$d" "$2/dt-bindings/"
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

# Compile the kernel of ROOTFS in BR/check, with the files that external.mk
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
	"$work/scripts/mkdefconfigs.sh" "$rootfs"
	fragments=$(sed -n 's/^BR2_LINUX_KERNEL_CONFIG_FRAGMENT_FILES="\(.*\)"/\1/p' \
		"$ext/configs/${rootfs}_defconfig" | sed "s,\$(BR2_EXTERNAL_ESP32S31_PATH),$ext,g")
	(
		cd "$BR/check"
		export ARCH=riscv CROSS_COMPILE="${CROSS_COMPILE:-riscv64-linux-gnu-}"
		# shellcheck disable=SC2086
		scripts/kconfig/merge_config.sh -m "$ext/board/esp32s31/linux.config" \
			$fragments >/dev/null
		sed -i '/^CONFIG_EXTRA_FIRMWARE/d' .config
		make -s olddefconfig
		targets=Image
		! grep -q '^CONFIG_MODULES=y' .config || targets="$targets modules"
		# shellcheck disable=SC2086
		make -s -j"$(nproc)" KCFLAGS=-Werror $targets
	)
	echo "$rootfs: the kernel compiles"
	dt_bindings "$BR/check" "$BR/check-include"
	for b in $("$work/scripts/matrix.sh" list); do
		(
			eval "$("$work/scripts/matrix.sh" env "$b")"
			[ "$ROOTFS" = "$rootfs" ] || exit 0
			"$work/scripts/build-dtb.sh" "$b" "$BR/check-include" "$BR/check/$b.dtb"
			echo "$b: the device tree compiles"
		)
	done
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
	rm -rf "$BR/check" "$BR/check-hosted" "$BR/check-include"
	;;
defconfigs)
	"$work/scripts/mkdefconfigs.sh"
	;;
# vmlinux has 100 MB of DWARF, so copy it only when GDB needs it.
vmlinux)
	cp "$out/build/linux-$linux_version/vmlinux" "$work/build/rootfs/$rootfs/"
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
