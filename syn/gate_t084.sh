#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T084 on the VM: the core alone with two pipes and with one, both at 8.815 ns.  Needs 8 cores and 28 GB, about an hour.
#   skel2_114  PIPES=2 FUSE=1      skel1_114  PIPES=1
# BASE=<fetch unit of main> (git show e38bf92:rtl/ap68080_fetch.sv > <file> first: the VM has no .git): skel2_114 is fitted with it too, in a copy (base2_114), for the
# difference.  Without BASE the limits are the counts of T083 (29,227) and, with one pipe, T081 (24,883), and 100 more.
# Exit 1 if a fit or a check fails, if WNS is under +0.2 ns, or with more than 100 LUTs more.
# Printed for a look: the worst path to the enable of fetch's queue rows and to the direction table (T084 changes neither), and among the 400 worst what T084 made longer: the condition of
# a late branch to h_q and h_n (one multiplexer more).  Wanted: 9 levels or fewer.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
THREADS=4 syn/ooc.sh skel2_114 ap68080 8.815 PIPES=2 FUSE=1 &
THREADS=4 syn/ooc.sh skel1_114 ap68080 8.815 PIPES=1 &
wait
rc=0 was2=29227 was1=24883
luts() { awk -F'|' '$2 ~ /^ *Slice LUTs/ && !n {n = $3 + 0} END {print n + 0}' "$1/util.rpt"; }
if [ -n "$BASE" ]; then
	c=$PWD/build/base; mkdir -p "$c"; cp -r rtl syn tools "$c/"; cp "$BASE" "$c/rtl/ap68080_fetch.sv" || exit 1
	(cd "$c" && THREADS=8 syn/ooc.sh base2_114 ap68080 8.815 PIPES=2 FUSE=1)
	was2=$(luts "$c/build/syn/base2_114"); echo "base2_114: $(cat "$c/build/syn/base2_114/result.txt")"
	[ "$was2" -gt 0 ] || rc=1
fi
for t in skel2_114 skel1_114; do
	awk -v w="$(sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$t/result.txt" 2>/dev/null)" -v t=$t \
		'BEGIN {ok = w != "" && w >= 0.2; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	syn/check_log.sh build/syn/$t/vivado.log || rc=1
	[ -s build/syn/$t/paths.txt ] || { echo "$t: no paths.txt"; rc=1; continue; }
	was=$was1; [ $t = skel2_114 ] && was=$was2
	n=$(luts build/syn/$t); echo "$t: $n LUTs, $((n - was)) more (limit 100)"
	[ "$n" -gt 0 ] && [ $((n - was)) -le 100 ] || rc=1
	echo "-- $t, paths of T084 among the 400 worst: slack, levels, routing / delay, from, to"
	awk '$4 ~ /fetch\/(h_q|h_n|h_nv|h_st)/ || $5 ~ /fetch\/(h_q|h_n|h_nv|h_st)/' build/syn/$t/paths.txt | head -10
	echo "-- $t, fetch's own worst end points"
	awk '$5 ~ /fetch\//' build/syn/$t/paths.txt | head -10
done
for t in skel2_114 skel1_114; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs|  LUT as|CARRY4) ' build/syn/$t/util.rpt | tr -s ' '
	grep -E 'fetch' build/syn/$t/hier.rpt | cut -c1-170 | head -3
	echo "-- the ten worst end points"
	head -10 build/syn/$t/paths.txt
done
[ $rc = 0 ] && echo "GATE T084 PASS" || echo "GATE T084 FAIL"
exit $rc
