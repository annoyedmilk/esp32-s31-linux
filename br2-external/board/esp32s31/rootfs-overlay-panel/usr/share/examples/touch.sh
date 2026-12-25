#!/bin/sh
# SPDX-License-Identifier: MIT
# Print the touches on the LCD.  The touch controller (GT1151 on the Korvo-1,
# GT911 on the Touch-LCD-4.3C) is on the I2C bus.  Stop with Ctrl-C.

dev=$(awk '/^N: Name="Goodix/ { found = 1 }
	found && /^H: Handlers=/ {
		for (i = 2; i <= NF; i++)
			if ($i ~ /^event/)
				print "/dev/input/" $i
		exit
	}' /proc/bus/input/devices)
[ -n "$dev" ] || { echo "no touch controller" >&2; exit 1; }
exec evtest "$dev"
