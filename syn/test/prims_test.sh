#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# syn/sim/prims.sv against Vivado's models, for all that a netlist uses (prims_test.py), and faults in ours that must show.
# Usage: syn/test/prims_test.sh [net.v] (build/netlist/main/net.v).  Needs iverilog and Vivado's data directory (UNISIMS).  JOBS faults at once (3); some minutes.
cd "$(dirname "$0")/../.." || exit 1
u=${UNISIMS:-/opt/Xilinx/Vivado/2023.2/data/verilog/src/unisims}
d=build/netlist/prims; mkdir -p $d
python3 syn/test/prims_test.py "${1:-build/netlist/main/net.v}" $d/tb.v || exit 1
# no global set/reset pulse: iverilog does not end the vendor's `assign` with its `deassign`.  So the flip-flops' INIT is not checked
echo "module glbl; wire GSR = 1'b0; endmodule" > $d/glbl.v
t() {   # t <folder> [+stop] [-e <sed command>]: ours (with a fault) beside the vendor's, result in <folder>/out.txt
	local o=$d/$1 stop=; shift; [ "$1" = +stop ] && { stop=+stop; shift; }; mkdir -p "$o"
	sed -E -e 's/^module ([A-Z])/module my_\1/' -e 's/!\((OPMODE\[6:4\]) inside.*\}\)/0/' "$@" syn/sim/prims.sv > "$o/my.sv"
	iverilog -g2012 -s prims_tb -s glbl -o "$o/tb.vvp" -y "$u" $d/glbl.v "$o/my.sv" $d/tb.v 2> "$o/iverilog.txt" && vvp -n "$o/tb.vvp" $stop > "$o/out.txt"
	# a clash at the two ports of a block RAM: both models must see it, equally often in each pair
	cmp -s <(grep -oE 'CLASH prims_tb\.p[0-9]+' "$o/out.txt" | grep -oE 'p[0-9]+$' | sort | uniq -c) \
	       <(grep -oE 'Collision Error on RAMB.*prims_tb\.p[0-9]+_v' "$o/out.txt" | grep -oE 'p[0-9]+_v' | tr -d _v | sort | uniq -c) || echo "FAIL prims: the models see different clashes" >> "$o/out.txt"
}
t ours; grep -E '^(PASS|FAIL|DIFFERS)' $d/ours/out.txt | cut -c1-300
grep -q '^PASS' $d/ours/out.txt && ! grep -q '^FAIL' $d/ours/out.txt || exit 1
fault() {   # fault <number> <sed command>: planted, and seen
	t "fault$1" +stop -e "$2"
	cmp -s "$d/fault$1/my.sv" $d/ours/my.sv && { echo "FAIL prims_test: nothing planted by $2"; return; }
	grep -q '^FAIL' "$d/fault$1/out.txt" && echo "seen: $2" || echo "FAIL prims_test: not seen: $2"
}
n=0
while read -r f; do     # a fault each in the carry, the shift register, the byte write, the multiplier's cascade, subtraction and third term, the held outputs, the clash
	n=$((n + 1)); while [ "$(jobs -rp | wc -l)" -ge "${JOBS:-3}" ]; do wait -n; done
	fault $n "$f" > $d/verdict$n.txt &
done << 'END'
s/S\[2\] \? c2/S[1] ? c2/
s/r\[14:0\], D/r[14:0], !D/
s/if \(web\[4 \+ i\]\)/if (web[i])/
s/\{\{17\{PCIN\[47\]\}\}/{17'd0/
s/\? z - xy/? z + xy/
s/2'b11 \? \(CREG/2'b10 ? (CREG/
s/if \(ena && /if (1 \&\& /
s/!\(NCA && ma != 0\)/1/
s/\(ena && ca != 0\) \|\| //
END
wait
for i in $(seq $n); do cat $d/verdict$i.txt; done | tee $d/verdicts.txt
[ "$(grep -c '^seen' $d/verdicts.txt)" = $n ] || exit 1
echo "PASS prims_test: $n faults seen"
