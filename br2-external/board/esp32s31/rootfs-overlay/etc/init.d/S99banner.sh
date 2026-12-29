#!/bin/sh
# SPDX-License-Identifier: MIT
# make monitor waits for the banner: change it with the Makefile pattern.
# After the boot, only warnings reach the consoles (dmesg keeps all).

[ "$1" = start ] || exit 0

# On each console: the scripts write only to the main one.
read -r consoles < /sys/class/tty/console/active
for tty in $consoles; do
	printf '\n=== ESP32-S31 Linux / Buildroot ===\n' > "/dev/$tty"
done
echo 5 > /proc/sys/kernel/printk
