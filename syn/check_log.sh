#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Fails (exit 1) on the synthesis messages that hid real faults (doc/TRAPS.md V1 to V4): syn/check_log.sh <vivado.log>
#   8-3848 net without driver       8-11241 undeclared name became a wire     8-3331, 8-7129 (its new number) unconnected port
#   8-3332, 8-6014 register removed 8-3333 register became a constant         8-327 latch
#   8-324, 8-524 index, part-select out of range: the bit read is 0 (V10)
#   8-6901, 8-8895 name used before its declaration, and declared after an implicit net of that name: outside of a generate block
#     Vivado joins them, and the netlist run (syn/netlist_regress.sh) says so for the names waived; a new name fails
#   8-87 always_comb that is a latch    8-567 sensitivity list    8-689, 8-7023, 8-7071 port widths, missing ports
#   8-6858, 8-6859 two drivers    8-10929 literal cut    8-151 case item never reached    8-693 replication of zero length, left out
#   8-223 "identical" instances merged    8-7257 and "inactive write enable": RAM removed
# A line that matches a pattern of syn/log_waivers.txt does not count; log_waivers_1pipe.txt too if the core was built with PIPES=1 only,
# log_waivers_nobank.txt if with FPU_BANK=0 only, log_waivers_nomap.txt if with EXT_MAP=0, log_waivers_nosound.txt if with EXT_SOUND=0.
[ -r "$1" ] || { echo "check_log.sh: cannot read '$1'" >&2; exit 1; }
w=("$(dirname "$0")/log_waivers.txt")
only() {     # <parameter> <pattern of its value>: it is in the log, with this value everywhere
	local p="Parameter $1 bound to"
	grep -q "$p" "$log" && ! grep "$p" "$log" | grep -qvE "$p: $2 *$"
}
log=$1
only PIPES '32.sb0*1' && w+=("$(dirname "$0")/log_waivers_1pipe.txt")
only FPU_BANK '32.sb0*' && w+=("$(dirname "$0")/log_waivers_nobank.txt")
only EXT_MAP '(1.b0|32.sb0*)' && w+=("$(dirname "$0")/log_waivers_nomap.txt")
only EXT_SOUND '(1.b0|32.sb0*)' && w+=("$(dirname "$0")/log_waivers_nosound.txt")
bad=$(grep -E 'Synth 8-(3848|11241|3331|7129|3332|3333|6014|327|324|524|6901|8895|87|567|689|7023|7071|6858|6859|10929|151|693|223|7257)\]|decloning instance|inactive write enable' "$1" |
	grep -vEf <(grep -hvE '^(#|$)' "${w[@]}"))
[ -z "$bad" ] && { echo "LOG CLEAN: $1"; exit 0; }
echo "$bad" | cut -c1-240 | sort | uniq -c
echo "LOG FAIL: $(echo "$bad" | wc -l) messages in $1"
exit 1
