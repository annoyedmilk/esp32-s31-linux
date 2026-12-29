#!/bin/sh
# SPDX-License-Identifier: MIT
# Apply the ESP-IDF patches of ESP-Hosted (the ROM patch for its Wi-Fi
# libraries and the OpenThread custom RCP transport) and the backported
# fixes in bootloader/idf-patches as one local
# commit on the commit in bootloader/esp-idf.version.  A commit keeps the
# ESP-IDF version free of "-dirty".  Its name and date are fixed, so the
# commit, and the version, are the same on each host.  An earlier commit of
# this script is replaced.  With --check, only test that the commit has
# exactly these patches and that the work tree matches the commit.
set -eu

cd "$(dirname "$0")/.."
: "${IDF_PATH:=$HOME/esp/esp-idf}"
lib=$PWD/external/esp-hosted-linux/esp/esp_driver/lib
patches="$lib/rom.patch $lib/idf-openthread-custom-rcp-v6.1.patch $PWD/bootloader/idf-patches/*.patch"
idf() { git -C "$IDF_PATH" "$@"; }

# Apply the series to the parent in a separate index: patches that change
# the same function cannot be checked one by one.
if [ "${1:-}" = --check ]; then
	# shellcheck disable=SC2046
	idf diff --quiet HEAD -- $(idf diff --name-only HEAD~1 HEAD)
	GIT_INDEX_FILE=$(mktemp)
	export GIT_INDEX_FILE
	trap 'rm -f "$GIT_INDEX_FILE"' EXIT
	idf read-tree HEAD~1
	for patch in $patches; do
		idf apply --cached --recount "$patch"
	done
	test "$(idf write-tree)" = "$(idf rev-parse 'HEAD^{tree}')"
	exit
fi

if [ "$(idf rev-parse HEAD~1 2>/dev/null)" = "$(cat bootloader/esp-idf.version)" ] &&
	[ "$(idf log -1 --format=%an)" = esp32s31-linux ]; then
	idf reset -q --keep HEAD~1
fi

files=
for patch in $patches; do
	files="$files $(idf apply --recount --numstat "$patch" | cut -f3)"
	idf apply --recount --reverse --check "$patch" 2>/dev/null ||
		idf apply --recount "$patch"
done
# shellcheck disable=SC2086
idf add -- $files
# shellcheck disable=SC2086
idf diff --cached --quiet HEAD -- $files && exit 0
# shellcheck disable=SC2086
GIT_AUTHOR_DATE="@0 +0000" GIT_COMMITTER_DATE="@0 +0000" \
	idf -c user.name=esp32s31-linux -c user.email=esp32s31-linux@localhost \
	commit -q -m "Apply the ESP-Hosted patches and the backports" -- $files
