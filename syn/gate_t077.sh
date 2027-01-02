#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T077 on the VM: the core alone with two pipes and with one, both at 8.815 ns.  Needs 8 cores and 28 GB, about an hour.
#   skel2_113  PIPES=2 FUSE=1      skel1_113  PIPES=1
# Exit 1 if a fit or a check fails, if WNS is under 0, if the fetch unit has more than 20 LUTs more than on main (gate_t075.sh at b9eaefc, whose RTL main has:
# 4,163 with two pipes, 3,608 with one; the whole core 28,543 and 24,228), or if a path through the turns of the sets (fetch/turns), or to or from the
# registers fl_way, fl_vv and f3_tv, has more than 9 levels (the registers: only if it is among the 400 worst).
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800} THROUGH="fetch/turns/*"
THREADS=4 syn/ooc.sh skel2_113 ap68080 8.815 PIPES=2 FUSE=1 &
THREADS=4 syn/ooc.sh skel1_113 ap68080 8.815 PIPES=1 &
wait
rc=0
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
own="fetch/(turns/|fl_way_reg|fl_vv_reg|f3_tv_reg)"
for t in skel2_113 skel1_113; do
	awk -v w="$(wns $t)" -v t=$t 'BEGIN {ok = w != "" && w >= 0; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	syn/check_log.sh build/syn/$t/vivado.log || rc=1
	[ -s build/syn/$t/paths.txt ] || { echo "$t: no paths.txt"; rc=1; continue; }
	awk -v own="$own" '($4 ~ own || $5 ~ own) && $2 > 9 {print "MORE THAN 9 LEVELS: " $0; f = 1} END {exit f}' build/syn/$t/paths.txt || rc=1
	for r in build/syn/$t/through_*.rpt; do
		grep -q 'Logic Levels' "$r" 2>/dev/null || { echo "$t: no path in $r"; rc=1; continue; }
		awk -v r="$t ${r##*/}" '/^Slack/ {s = $4} /Source:/ {a = $2} /Destination:/ {b = $2} /Logic Levels:/ {print r ": slack " s ", " $3 " levels, " a " to " b; if ($3 > 9) {print "MORE THAN 9 LEVELS"; f = 1}} END {exit f}' "$r" || rc=1
	done
	was=3608; [ $t = skel2_113 ] && was=4163
	awk -v was=$was -v t=$t -F'|' '$2 ~ /^ *fetch *$/ {n = $4 + 0} END {printf "%s: the fetch unit has %d LUTs, %+d against main: %s\n", t, n, n - was, n && n <= was + 20 ? "OK" : "FAIL"; exit !(n && n <= was + 20)}' build/syn/$t/hier.rpt || rc=1
	echo "-- $t, paths of T077 under the worst: slack, levels, routing / delay, from, to"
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
[ $rc = 0 ] && echo "GATE T077 PASS" || echo "GATE T077 FAIL"
exit $rc
