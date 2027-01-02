#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T068 on the VM: the core alone with two pipes and with one, both at 8.815 ns.  Needs 8 cores and 28 GB, about an hour.
#   skel2_113  PIPES=2 FUSE=1      skel1_113  PIPES=1
# Exit 1 if a fit or a check fails, if WNS is under 0, if the core has more than 450 LUTs more than main with T077 (28,542 with two pipes, 24,244 with one),
# or if a path through the FPU's third read port (rf_st, then the rounding of a single, to the constant of the uop in DC3), or one of T068's among the 400
# worst, has less than 0.5 ns of slack (levels are printed only: the first is a carry chain).  T068's others: st_ok and the CHK's constant into EX's reject; fp_bsy, fv and fl into RR's hold; f_way into AG's uop; the
# passes of an integer operand (nm) into pipe_issue, the operands' ready flags and jam.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800} THROUGH="backend/g_units.units/g_fpu.fpif/fpu/rf_st/*"
THREADS=4 syn/ooc.sh skel2_113 ap68080 8.815 PIPES=2 FUSE=1 &
THREADS=4 syn/ooc.sh skel1_113 ap68080 8.815 PIPES=1 &
wait
rc=0
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
own="fpu/(rf_st|nm_reg|okv_reg|qs_q_reg|p[1-6]_so_reg)|fpif/(bsy|jam|jam_rr|f_[ab]ok|hv|qw)_reg|agen/(f_way|fv|fd|fl|fn|fnd)_reg|iu/ml_reg"
for t in skel2_113 skel1_113; do
	awk -v w="$(wns $t)" -v t=$t 'BEGIN {ok = w != "" && w >= 0; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	syn/check_log.sh build/syn/$t/vivado.log || rc=1
	[ -s build/syn/$t/paths.txt ] || { echo "$t: no paths.txt"; rc=1; continue; }
	awk -v own="$own" '($4 ~ own || $5 ~ own) && $1 < 0.5 {print "LESS THAN 0.5 ns: " $0; f = 1} END {exit f}' build/syn/$t/paths.txt || rc=1
	for r in build/syn/$t/through_*.rpt; do
		grep -q 'Logic Levels' "$r" 2>/dev/null || { echo "$t: no path in $r"; rc=1; continue; }
		awk -v r="$t ${r##*/}" '/^Slack/ {s = $4} /Source:/ {a = $2} /Destination:/ {b = $2} /Logic Levels:/ {print r ": slack " s ", " $3 " levels, " a " to " b; if (s + 0 < 0.5) {print "LESS THAN 0.5 ns"; f = 1}} END {exit f}' "$r" || rc=1
	done
	was=24244; [ $t = skel2_113 ] && was=28542
	awk -v was=$was -v t=$t -F'|' '$2 ~ /^ *Slice LUTs/ && !n {n = $3 + 0} END {printf "%s: %d LUTs, %+d against main with T077: %s\n", t, n, n - was, n && n <= was + 450 ? "OK" : "FAIL"; exit !(n && n <= was + 450)}' build/syn/$t/util.rpt || rc=1
	awk -v t=$t -F'|' '$2 ~ /^ *g_fpu.fpif *$/ {printf "%s: the FPU with fpif has %d LUTs (T067: 6,457; budget.json: 6,600)\n", t, $4}' build/syn/$t/hier.rpt
	echo "-- $t, paths of T068 under the worst: slack, levels, routing / delay, from, to"
	awk -v own="$own" '$4 ~ own || $5 ~ own' build/syn/$t/paths.txt | head -10
done
for t in skel2_113 skel1_113; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs|  LUT as|CARRY4) ' build/syn/$t/util.rpt | tr -s ' '
	sed -n '/^| *Instance/,$p' build/syn/$t/hier.rpt | cut -c1-170
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -30
done
[ $rc = 0 ] && echo "GATE T068 PASS" || echo "GATE T068 FAIL"
exit $rc
