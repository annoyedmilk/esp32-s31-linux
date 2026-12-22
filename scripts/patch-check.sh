#!/bin/sh
# SPDX-License-Identifier: MIT
# Apply the ESP-Hosted, OpenSBI and ESP-IDF patches to clean trees (the
# commits of the submodules and of bootloader/esp-idf.version), for "make
# patch-check" and the check workflow.  "make kernel-check" does the same
# for the kernel.  Without that commit in IDF_PATH, it gets only the files
# that the patches change from GitHub.
set -eu

cd "$(dirname "$0")/.."
: "${IDF_PATH:=$HOME/esp/esp-idf}"
hosted=$PWD/external/esp-hosted-linux
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# SUBMODULE PATCH...: at zero fuzz, as "make opensbi".
check() {
	name=$1
	shift
	mkdir "$tmp/$name"
	git -C "external/$name" archive HEAD | tar -C "$tmp/$name" -xf -
	for p; do
		patch -d "$tmp/$name" -p1 -F0 -s -f <"$p" ||
			{ echo "$p does not apply" >&2; exit 1; }
	done
	echo "$name: $# patches apply"
}

check esp-hosted-linux br2-external/package/esp-hosted-linux/*.patch
check opensbi opensbi/patches/*.patch

commit=$(cat bootloader/esp-idf.version)
idf=$IDF_PATH
if ! git -C "$idf" cat-file -e "$commit^{commit}" 2>/dev/null; then
	idf=$tmp/esp-idf
	git init -q "$idf"
	git -C "$idf" config maintenance.auto false
	git -C "$idf" remote add origin https://github.com/espressif/esp-idf.git
	git -C "$idf" fetch -q --depth 1 --filter=blob:none origin "$commit"
fi
# In a separate index, as scripts/patch-esp-idf.sh --check.
export GIT_INDEX_FILE="$tmp/index"
git -C "$idf" read-tree "$commit"
set -- "$hosted/esp/esp_driver/lib/rom.patch" \
	"$hosted/esp/esp_driver/lib/idf-openthread-custom-rcp-v6.1.patch" \
	"$PWD"/bootloader/idf-patches/*.patch
for p; do
	git -C "$idf" apply --cached --recount "$p" ||
		{ echo "$p does not apply" >&2; exit 1; }
done
echo "esp-idf: $# patches apply"
