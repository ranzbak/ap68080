#!/bin/bash
# gen.sh <folder of the core>: its rtl/ap68080.sv becomes the generator of stub_body.sv with the same ports, and rtl/ap68080_biu_x.sv a bus unit whose jobs may go over lines
set -e; D=$(cd "$(dirname "$0")" && pwd); cd "$1/rtl"
[ -f ap68080.real ] || cp ap68080.sv ap68080.real
e=$(grep -n '^);' ap68080.real | head -1 | cut -d: -f1)
{ head -n "$e" ap68080.real; cat "$D/stub_body.sv"; } > ap68080.sv
python3 - <<'P'
s = open('ap68080_biu.sv').read()
for a, b in (("input  wire logic  [3:0]  l_a,", "input  wire logic [29:0]  l_a,"), ("logic  [5:0][5:0] ld;", "logic  [5:0][31:0] ld;"),
	("ld[5][5] && ld[5][4]", "ld[5][31] && ld[5][30]"), ("LINE_WB && ld[5][5];", "LINE_WB && ld[5][31];"), ("mem_addr[5:2] <= ld[5][3:0]", "mem_addr[31:2] <= ld[5][29:0]")):
	assert s.count(a) == 1, a; s = s.replace(a, b)
open('ap68080_biu_x.sv', 'w').write(s)
P
