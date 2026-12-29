# SPDX-License-Identifier: MIT
# The local time zone of /etc/default/tz, as a POSIX TZ string.

. /etc/default/tz
if [ -n "$TZ" ]; then export TZ; else unset TZ; fi
