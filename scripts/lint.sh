#!/bin/sh
# SPDX-License-Identifier: MIT
# The fast checks of a change, for "make lint" and the check workflow: a
# run of shellcheck on each shell script, a merge of the defconfig fragments (a
# setting in two fragments is an error), and a host build of the tools
# where a warning is an error.  Needs shellcheck and the buildroot submodule.
set -eu

cd "$(dirname "$0")/.."
# shellcheck disable=SC2046
shellcheck -S warning $(grep -rlE '^#!/bin/(ba)?sh' scripts br2-external/board)
# The merge needs GNU sed, and the tools need the Linux headers.
if [ "$(uname -s)" != Linux ]; then
	echo "lint: only shellcheck on this host; the other checks need Linux"
	exit 0
fi
scripts/mkdefconfigs.sh
for tool in tools/*/; do
	make -s -B -C "$tool" CFLAGS='-Os -Werror'
	make -s -C "$tool" clean
done
echo "lint: no errors"
