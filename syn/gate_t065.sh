#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T065 on the VM: the core alone with two pipes and with one, both at 8.815 ns, and the divider alone.  Needs 9 cores and 34 GB, about an hour.
#   skel2_113  PIPES=2 FUSE=1      skel1_113  PIPES=1      div_113  ap68080_div
# Exit 1 if a fit or a check fails, if WNS is under 0, if the divider has more than 450 LUTs (the old one: 832) or not its one RAMB18, or if a path
# of the divider has more than 9 levels.  To compare: T061's fit of the same core (28,887 LUTs), or this script's skel* lines on main.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
THREADS=4 syn/ooc.sh skel2_113 ap68080 8.815 PIPES=2 FUSE=1 &
THREADS=4 syn/ooc.sh skel1_113 ap68080 8.815 PIPES=1 &
THREADS=1 syn/ooc.sh div_113 ap68080_div 8.815 &
wait
rc=0
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
for t in skel2_113 skel1_113; do
	awk -v w="$(wns $t)" -v t=$t 'BEGIN {ok = w != "" && w >= 0; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	syn/check_log.sh build/syn/$t/vivado.log || rc=1
	# (a row's columns: instance, module, LUTs, logic, RAM, SRL, FF, RAMB36, RAMB18, DSP)
	awk -F'|' -v t=$t '$3 ~ /ap68080_div/ && $2 !~ /\(/ {n = 1; ok = $4 <= 450 && $10 == 1 && $9 == 0
		printf "%s: divider %d LUTs (450), %d flip-flops, %d RAMB18 (1), %d DSP (18): %s\n", t, $4, $8, $10, $11, ok ? "OK" : "FAIL"}
		END {if (!n) print t ": no divider in hier.rpt"; exit !(n && ok)}' build/syn/$t/hier.rpt || rc=1
	awk '/g_units.units\/md\// && $2 > 9 {print "MORE THAN 9 LEVELS: " $0; f = 1} END {exit f}' build/syn/$t/paths.txt || rc=1
done
echo "== where Vivado put the sums of the divider: an adder in LUTs here belongs into a DSP block"
grep -A60 'DSP Final Report\|DSP: Preliminary' build/syn/div_113/vivado.log | grep -E 'ap68080_div|Module Name' | cut -c1-200
for t in div_113 skel2_113 skel1_113; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs|  LUT as|CARRY4) ' build/syn/$t/util.rpt | tr -s ' '
	sed -n '/^| *Instance/,$p' build/syn/$t/hier.rpt | cut -c1-170
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -30
done
[ $rc = 0 ] && echo "GATE T065 PASS" || echo "GATE T065 FAIL"
exit $rc
