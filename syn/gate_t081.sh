#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T081 on the VM: the core alone with two pipes and with one, both at 8.815 ns.  Needs 8 cores and 28 GB, about an hour.
#   skel2_114  PIPES=2 FUSE=1      skel1_114  PIPES=1
# Exit 1 if a fit or a check fails, if WNS is under +0.2 ns, or if the core has more than 190 LUTs more than main with T080 (29,045 with two pipes, 24,828 with one).
# Printed for a look, no limit of their own: the worst path into EX's flag for a uop that is issued again (frej: now also an FBcc whose condition codes are not there), and the one from or to the compare's answer (cc_e: its carry chain, and
# from it the branch decision of slot 0); among the 400 worst what else T081 made or made longer: where RR sends an FBcc and how long it holds it (bsr, bct, ccb), the compare's operands (c_a, c_b, c_az), P2's codes (cc_q), the registers' port for
# stores and compares (cp2, cp3), FPSR as a source of the branch, and the direction table's write port (h_st, h_a, h_pos, h_tk).  Wanted: 9 levels or fewer.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800} THROUGH="backend/frej* *fpu/cc_e_reg*"
THREADS=4 syn/ooc.sh skel2_114 ap68080 8.815 PIPES=2 FUSE=1 &
THREADS=4 syn/ooc.sh skel1_114 ap68080 8.815 PIPES=1 &
wait
rc=0
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
own="backend/frej_reg|agen/(bsr|bct|fs)_reg|exec/(cp2|cp3|ex_fcp|ex_fbc)_reg|fpif/ccb_reg|fpu/(c_a|c_b|c_az|cc_e|cc_eok|cc_q|fpsr|p2_s|p2_z)_reg|fetch/(h_st|h_a|h_pos|h_tk)_reg"
for t in skel2_114 skel1_114; do
	awk -v w="$(wns $t)" -v t=$t 'BEGIN {ok = w != "" && w >= 0.2; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	syn/check_log.sh build/syn/$t/vivado.log || rc=1
	[ -s build/syn/$t/paths.txt ] || { echo "$t: no paths.txt"; rc=1; continue; }
	for r in build/syn/$t/through_*.rpt; do
		grep -q 'Logic Levels' "$r" 2>/dev/null || { echo "$t: no path in $r"; rc=1; continue; }
		awk -v r="$t ${r##*/}" '/^Slack/ {s = $4} /Source:/ {a = $2} /Destination:/ {b = $2} /Logic Levels:/ {print r ": slack " s ", " $3 " levels, " a " to " b}' "$r"
	done
	was=24828; [ $t = skel2_114 ] && was=29045
	awk -v was=$was -v t=$t -F'|' '$2 ~ /^ *Slice LUTs/ && !n {n = $3 + 0} END {printf "%s: %d LUTs, %+d against main with T080: %s\n", t, n, n - was, n && n <= was + 190 ? "OK" : "FAIL"; exit !(n && n <= was + 190)}' build/syn/$t/util.rpt || rc=1
	awk -v t=$t -F'|' '$2 ~ /^ *g_fpu.fpif *$/ {printf "%s: the FPU with fpif has %d LUTs (T080: 6,737 with two pipes, 6,740 with one)\n", t, $4}' build/syn/$t/hier.rpt
	echo "-- $t, paths of T081 under the worst: slack, levels, routing / delay, from, to"
	awk -v own="$own" '$4 ~ own || $5 ~ own' build/syn/$t/paths.txt | head -10
done
for t in skel2_114 skel1_114; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs|  LUT as|CARRY4) ' build/syn/$t/util.rpt | tr -s ' '
	sed -n '/^| *Instance/,$p' build/syn/$t/hier.rpt | cut -c1-170
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -30
done
[ $rc = 0 ] && echo "GATE T081 PASS" || echo "GATE T081 FAIL"
exit $rc
