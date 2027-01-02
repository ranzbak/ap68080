#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# syn/quartus/run.sh must pass on ap68080_snoop (a block RAM and an MLAB) as it is, and fail on each fault planted in a copy of
# ap68080_ram.sv.  Four runs of quartus_map, two minutes.
cd "$(dirname "$0")/../.." || exit 1
d=build/quartus/test; mkdir -p $d
t() {   # t <pass|fail> <what the output must say> <sed command>
	sed "$3" rtl/ap68080_ram.sv > $d/ap68080_ram.sv
	[ -z "$3" ] || ! cmp -s rtl/ap68080_ram.sv $d/ap68080_ram.sv || { echo "FAIL quartus: nothing planted by $3"; exit 1; }
	TOP=ap68080_snoop SRC="$(tools/rtl_files.sh | head -1) rtl/ap68080_snoop.sv $d/ap68080_ram.sv" syn/quartus/run.sh map > $d/out.txt 2>&1 && r=pass || r=fail
	[ $r = "$1" ] && grep -qE "$2" $d/out.txt || { tail -20 $d/out.txt; echo "FAIL quartus: $r, expected $1 with \"$2\": $3"; exit 1; }
}
t pass 'QUARTUS PASS' ''
t fail 'FAIL: u_q no RAM' 's/ramstyle = "MLAB, no_rw_check"/ramstyle = "logic"/'
t fail 'FAIL: u_tag no RAM' "s/^\t\tq1 <= mem\[ra\];$/&  if (\&we) for (int i = 0; i < (1 << AW); i++) mem[i] <= '0;/"     # a reset (doc/TRAPS.md V4)
t fail 'Error \(10170\)' 's/^\tassign q = mem\[ra\];$/\tassign q = ;/'
echo "PASS quartus: 3 faults"
