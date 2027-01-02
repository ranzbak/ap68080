#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T072 on the VM: the core with FSIN, FCOS, FSINCOS and FTAN (FTRANS_HW=1).  Needs 10 cores and 48 GB, about an hour.
#   skel_137_0, skel_137_1   the core alone at 7.315 ns with FTRANS_HW=0 and 1: what it costs
#   full_128                 the core with FTRANS_HW=1 in a device filled like the final image (13 filler blocks), at 7.815 ns
# Exit 1 if one or a check fails, if FTRANS_HW=1 costs more than 1,000 LUTs or 4 block RAMs, if its ROMs are not in block RAM, if the full
# device does not reach 8.315 ns (+0.5 ns at 8.815 ns), or if a path through the sequencer or the state machine's new states has more than 9 levels.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
THREADS=3 syn/ooc.sh skel_137_0 ap68080 7.315 PIPES=1 FTRANS_HW=0 &
THREADS=3 syn/ooc.sh skel_137_1 ap68080 7.315 PIPES=1 FTRANS_HW=1 &
THREADS=4 syn/ooc.sh full_128 full 7.815 PIPES=1 NF=13 FTRANS_HW=1 &
wait
rc=0
num() { sed -n "s/.* $2 \([0-9.]*\).*/\1/p" "build/syn/$1/result.txt" 2>/dev/null; }
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
n=$(grep -cE '^\| +g_f\[[0-9]+\]\.f ' build/syn/full_128/hier.rpt); l=$(num full_128 LUT)
echo "full_128: $n filler blocks in hier.rpt, ${l:-no} LUTs"
[ "$n" = 13 ] && [ "${l:-0}" -ge 38000 ] || { echo "NOT FULL"; rc=1; }
awk -v a="$(num skel_137_0 LUT)" -v b="$(num skel_137_1 LUT)" -v c="$(num skel_137_0 BRAM)" -v d="$(num skel_137_1 BRAM)" 'BEGIN {
	ok = a != "" && b != "" && c != "" && d != "" && b - a <= 1000 && d - c <= 4 && d - c >= 3
	printf "FTRANS_HW costs %d LUTs (%s to %s; yosys, FPU alone: 260 to 380) and %.1f block RAMs (%s to %s; wanted: 3): %s\n", b - a, a, b, d - c, c, d, ok ? "OK" : "FAIL"; exit !ok}' || rc=1
for t in skel_137_0:7.315:8.315 skel_137_1:7.315:8.315 full_128:7.815:8.315; do
	IFS=: read -r n p r <<< "$t"
	awk -v w="$(wns $n)" -v n=$n -v p=$p -v r=$r 'BEGIN {ok = w != "" && p - w <= r
		printf "%s: WNS %s at %s ns: reaches %.2f ns; %.2f ns left at 8.815 (T046, full: 1.46): %s\n", n, w == "" ? "none" : w, p, p - w, 8.815 - p + w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
done
syn/check_log.sh build/syn/skel_137_1/vivado.log || rc=1
echo "== the FPU's modules (changed in T072: g_fpu, units, issue; ftrans is new)"
for t in 0 1; do grep -E 'Instance|g_fpu|fpif|ftrans|  rf |issue' build/syn/skel_137_$t/hier.rpt | cut -c1-170; done
for t in skel_137_1 full_128; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs) ' build/syn/$t/util.rpt | tr -s ' '
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- paths that T072 made longer or added: worst slack, levels, routing / delay, from, to"
	# the ROMs; operand and registers to P1 (one more source); a program's result and the constants to the write register; rounding mode; states
	for e in 'ftrans' 'f_din.*p1_ae' 'p1_[ab][sem]_reg' 'pend_w[ad]_reg' 'fpu/bank\|rf/bank' 'rm_q' 'fpu/fst_reg\|FSM_[a-z]*_fst' 'tr_on' 'p1_d_reg' 'a_[em]_reg' 'fp_tk' 'g_fpu'; do
		echo "$e: $(grep -- "$e" build/syn/$t/paths.txt | sort -g | head -1)"
	done
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -25
	if grep -E 'ftrans|rm_q|tr_on' build/syn/$t/paths.txt | awk '$2 > 9 {print; f = 1} END {exit !f}'; then echo "MORE THAN 9 LEVELS"; rc=1; fi
done
if head -10 build/syn/full_128/paths.txt | grep -E 'ftrans|rm_q|tr_on'; then echo "T072 AMONG THE TEN WORST"; rc=1; fi
[ $rc = 0 ] && echo "GATE T072 PASS" || echo "GATE T072 FAIL"
exit $rc
