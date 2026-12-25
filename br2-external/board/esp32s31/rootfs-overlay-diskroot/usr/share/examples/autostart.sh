# SPDX-License-Identifier: MIT
# Example for autostart.sh on the FAT partition of the disk: /mnt/sd on a
# card, /mnt/usb on a stick.  The board runs that file at each boot, as root.
# Its output is in /tmp/autostart.log.

# A dim green LED shows that the boot is complete.
/usr/share/examples/led.sh 0 32 0

# The web page of the examples on port 8080: the LED and the free pins.
# It has no password, so start it only on a network that you trust.
#nft insert rule inet filter input tcp dport 8080 accept
#httpd -p 8080 -h /usr/share/examples/www
