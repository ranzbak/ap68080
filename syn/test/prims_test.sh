#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# syn/sim/prims.sv against Vivado's models, for all that a netlist uses (prims_test.py), and faults in ours that must show.
# Usage: syn/test/prims_test.sh [net.v] (build/netlist/main/net.v).  Needs iverilog and Vivado's data directory (UNISIMS).  A minute.
cd "$(dirname "$0")/../.." || exit 1
u=${UNISIMS:-/opt/Xilinx/Vivado/2023.2/data/verilog/src/unisims}
d=build/netlist/prims; mkdir -p $d
python3 syn/test/prims_test.py "${1:-build/netlist/main/net.v}" $d/tb.v || exit 1
# no global set/reset pulse: iverilog does not end the vendor's `assign` with its `deassign`.  So the flip-flops' INIT is not checked
echo "module glbl; wire GSR = 1'b0; endmodule" > $d/glbl.v
t() {   # t <out> [-e <sed command>]
	sed -E -e 's/^module ([A-Z])/module my_\1/' -e 's/!\((OPMODE\[6:4\]) inside.*\}\)/0/' "${@:2}" syn/sim/prims.sv > $d/my.sv
	iverilog -g2012 -s prims_tb -s glbl -o $d/tb.vvp -y "$u" $d/glbl.v $d/my.sv $d/tb.v 2> $d/iverilog.txt && vvp -n $d/tb.vvp > "$d/$1"
}
t ours.txt; grep -E '^(PASS|FAIL|DIFFERS)' $d/ours.txt | cut -c1-300
grep -q '^PASS' $d/ours.txt || exit 1
cp $d/my.sv $d/my_ok.sv
n=0
while read -r f; do     # a fault each in the carry, the shift register, the byte write, the multiplier's cascade, subtraction and third term, the held output
	t fault.txt -e "$f"
	cmp -s $d/my.sv $d/my_ok.sv && { echo "FAIL prims_test: nothing planted by $f"; exit 1; }
	grep -q '^FAIL' $d/fault.txt || { echo "FAIL prims_test: not seen: $f"; exit 1; }
	n=$((n + 1))
done << 'END'
s/S\[2\] \? c2/S[1] ? c2/
s/r\[14:0\], D/r[14:0], !D/
s/if \(web\[4 \+ i\]\)/if (web[i])/
s/\{\{17\{PCIN\[47\]\}\}/{17'd0/
s/\? z - xy/? z + xy/
s/2'b11 \? \(CREG/2'b10 ? (CREG/
s/if \(ena\) la <= rd/la <= rd/
END
echo "PASS prims_test: $n faults seen"
