#!/bin/sh
# SPDX-License-Identifier: MIT
# Set ESP32S31_VERSION for the steps of a release job.  git describe ignores
# a lightweight tag: then the images would get a hash.
set -eu

cd "$(dirname "$0")/.."
v=$(make -s version)
[ "$GITHUB_REF_TYPE" != tag ] || [ "$v" = "$GITHUB_REF_NAME" ] ||
	{ echo "version $v is not the tag $GITHUB_REF_NAME: use git tag -a" >&2; exit 1; }
echo "ESP32S31_VERSION=$v" >> "$GITHUB_ENV"
