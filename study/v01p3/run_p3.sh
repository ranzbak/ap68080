#!/bin/bash
# run_p3.sh: in sim/ap080_port of the MinimigAGA_TC64 tree, its lib/AP68080 a copy that gen.sh has changed
n=$(grep -n '^leg() {' run.sh | cut -d: -f1); head -n $((n - 1)) run.sh > build_p.sh; . ./build_p.sh
W=$R/rtl/soc/ap68080_minimig.sv; export POST=1 LINE64=1 LINEW=1 B2B=1; CORE=$(echo "$CORE" | grep -v '_x\.sv')
synth "$R/rtl/soc/TG68K.vhd" build/tg68k_p7.v "-gz3ram3_size_log2=27 -gddr3_extra_boards=3 -ghonig=1 -gddr_post=1 -gddr_line64=1 -gddr_linew=1"
sed -i 's/hc % 8 == 7 && lvl/hc % (8 * scandiv) == 7 \&\& lvl/; s/^int result = 0, nline/int scandiv = 1; initial void'"'"'($value$plusargs("scandiv=%d", scandiv));\n&/' tb_ap080_port.sv
build c build/tg68k_p7.v "$W" & COH="$COH +define+JOB_LINES" BIU=$C/rtl/ap68080_biu_x.sv build x build/tg68k_p7.v "$W" & wait
run() { echo "$* | $(build/obj_$1/tb +prog=build/t_skel.hex +turbo=1 ${@:2} 2>&1 | grep "^P3\|FIFO\|RULE\|ERROR\|FAIL" | paste -sd' ')"; }
date; job() { run $*; }; export -f run
L() { for s in "" "+scan +scandiv=4" "+scan"; do
	echo "c +mode=0 $s"; for n in 1 2 3 4; do echo "c +mode=1 +n=$n $s"; done; echo "x +mode=2 +n=1000000 +any $s"
done; }
Q() { for s in "" "+scan"; do for p in 2 6 9 12 15 18 24 30; do
	echo "c +mode=0 +p=$p $s"; for h in "" +held; do echo "c +mode=2 +n=1 +p=$p $h $s"; echo "c +mode=2 +n=4 +p=$p $h $s"; echo "x +mode=2 +n=4 +any +p=$p $h $s"; done
done; done; }
K() { for s in "" "+scan +scandiv=4" "+scan"; do for p in 2 6; do
	echo "c +mode=0 +rd +p=$p $s"; echo "c +mode=2 +n=1 +rd +p=$p $s"; echo "c +mode=2 +n=4 +rd +p=$p $s"; echo "x +mode=2 +n=4 +any +rd +p=$p $s"
done; done; }
# RiVA: 16 bytes out cost c clocks of the CPU; a line of the source for every 5 (YUYV) or 11 (TrueColor) blocks.  w: today's buffer of long words; LSW=16 without jobs; jobs of one block; of up to 4; of up to 4 from stores of 8 bytes
V() { for s in "+scan +scandiv=4" "+scan"; do for c in 5:18 5:11 5:5 11:56 11:29 11:9; do r="+rd +rdn=${c%:*} +p=${c#*:} $s"
	echo "c +mode=0 $r"; echo "c +mode=0 +depth=4 $r"; echo "c +mode=2 +n=1 $r"; echo "c +mode=2 +n=4 $r"; echo "c +mode=2 +n=4 +depth=2 $r"
done; done; }
E() { for s in "" "+scan +scandiv=4" "+scan"; do for p in 2 6 12; do echo "c +mode=2 +n=4 +depth=2 +p=$p $s"; echo "c +mode=2 +n=1 +depth=2 +p=$p $s"; done; done; }
for l in ${*:-L Q K V E}; do echo "== $l"; $l | xargs -P 2 -I{} bash -c 'run {}'; done
