#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T085 on the VM: the core alone with two pipes at 8.815 ns, FPU_BANK=0 and 2, beside the same two fits without T085.  Needs 16 cores and 56 GB, about an hour.
# First, for the VM has no .git:  mkdir -p obj/base_t085 && git archive be8ebfc rtl syn tools | tar x -C obj/base_t085
# Exit 1 if a fit or a check fails, if WNS is under +0.2 ns, or with more than 100 LUTs more than without T085.  (The placement alone moves the WNS of a fit by 0.4 ns: read it beside its base.)
# Printed for a look: the worst paths through what T085 made longer.  RR: a register number in flight and the integer operation that waits for it (fd, fv, ni to rr_go);
# FPU: "in its first pass" (nmw: p1_d to p5_d and f_dstr to jam, jam_rr, bsy).  The ready flags f_aok, f_bok are as before.  Wanted: 9 levels or fewer.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
export THROUGH="*fpif/jam_reg* *fpif/jam_rr_reg* *agen/fd_reg* *agen/fv_reg* *fpif/f_aok_reg* *fpif/f_bok_reg*"
B=obj/base_t085
[ -f $B/rtl/ap68080.sv ] || { echo "no $B: see the head of this script"; echo "GATE T085 FAIL"; exit 1; }
for b in 0 2; do
	THREADS=4 syn/ooc.sh bank${b}_114 ap68080 8.815 PIPES=2 FUSE=1 FPU_BANK=$b &
	(cd $B && THREADS=4 syn/ooc.sh bank${b}_114 ap68080 8.815 PIPES=2 FUSE=1 FPU_BANK=$b | sed 's/^/without T085: /') &
done
wait
rc=0
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "$1/result.txt" 2>/dev/null; }
luts() { awk -F'|' '$2 ~ /^ *Slice LUTs/ {print $3 + 0; exit}' "$1/util.rpt" 2>/dev/null; }
for b in 0 2; do
	t=bank${b}_114 d=build/syn/bank${b}_114
	mkdir -p "build/syn/base_$t" && cp $B/$d/*.{txt,rpt,log} "build/syn/base_$t/"
	awk -v w="$(wns $d)" -v was="$(wns $B/$d)" -v t=$t 'BEGIN {ok = w != "" && w >= 0.2; printf "%s: WNS %s (without T085 %s) at 8.815 ns: %s\n", t, w == "" ? "none" : w, was, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	awk -v n="$(luts $d)" -v was="$(luts $B/$d)" -v t=$t 'BEGIN {ok = n && was && n <= was + 100; printf "%s: %d LUTs, %+d against %d: %s\n", t, n, n - was, was, ok ? "OK" : "FAIL"; exit !ok}' || rc=1
	syn/check_log.sh $d/vivado.log || rc=1
	for r in $B/$d/through_*.rpt $d/through_*.rpt; do
		grep -q 'Logic Levels' "$r" 2>/dev/null || continue
		awk -v r="$r" '/^Slack/ {s = $4} /Source:/ {a = $2} /Destination:/ {b = $2} /Logic Levels:/ {print r ": slack " s ", " $3 " levels, " a " to " b}' "$r"
	done
	echo "== $t: $(cat $d/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs|  LUT as|CARRY4) ' $d/util.rpt | tr -s ' '
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 $d/paths.txt
done
[ $rc = 0 ] && echo "GATE T085 PASS" || echo "GATE T085 FAIL"
exit $rc
