#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# Fails (exit 1) on the synthesis messages that hid real faults (doc/TRAPS.md V1 to V4): syn/check_log.sh <vivado.log>
#   8-3848 net without driver       8-11241 undeclared name became a wire     8-3331, 8-7129 (its new number) unconnected port
#   8-3332, 8-6014 register removed 8-3333 register became a constant         8-327 latch
#   8-324 index out of range: the bit read is anything (V10)
#   8-223 "identical" instances merged    8-7257 and "inactive write enable": RAM removed
# A line that matches a pattern of syn/log_waivers.txt does not count.
[ -r "$1" ] || { echo "check_log.sh: cannot read '$1'" >&2; exit 1; }
bad=$(grep -E 'Synth 8-(3848|11241|3331|7129|3332|3333|6014|327|324|223|7257)\]|decloning instance|inactive write enable' "$1" |
	grep -vEf <(grep -vE '^(#|$)' "$(dirname "$0")/log_waivers.txt"))
[ -z "$bad" ] && { echo "LOG CLEAN: $1"; exit 0; }
echo "$bad" | cut -c1-240 | sort | uniq -c
echo "LOG FAIL: $(echo "$bad" | wc -l) messages in $1"
exit 1
