#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T069 on the VM: the core alone with two pipes, with its new pairs and without them, and with one pipe, all at 8.815 ns.  Needs 12 cores and 48 GB, about an hour.
#   skelr_113  PIPES=2 (PAIR_ST, _MA, _LU, _UN = 1)      skel2_113  PIPES=2, the four = 0      skel1_113  PIPES=1
# Exit 1 if a fit or a check fails, if WNS is under 0, if the four rules cost more than 300 LUTs, or if a path that starts or ends in issue, or goes to the
# banks of the ADDQs and MOVEAs in agen (g_aq), has more than 9 levels.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
THREADS=4 syn/ooc.sh skelr_113 ap68080 8.815 PIPES=2 FUSE=1 &
THREADS=4 syn/ooc.sh skel2_113 ap68080 8.815 PIPES=2 FUSE=1 PAIR_ST=0 PAIR_MA=0 PAIR_LU=0 PAIR_UN=0 &
THREADS=4 syn/ooc.sh skel1_113 ap68080 8.815 PIPES=1 &
wait
rc=0
num() { sed -n "s/.* $2 \([0-9]*\).*/\1/p" "build/syn/$1/result.txt" 2>/dev/null; }
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
for t in skelr_113 skel2_113 skel1_113; do
	awk -v w="$(wns $t)" -v t=$t 'BEGIN {ok = w != "" && w >= 0; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
done
syn/check_log.sh build/syn/skelr_113/vivado.log || rc=1
syn/check_log.sh build/syn/skel1_113/vivado.log || rc=1
n=$(($(num skelr_113 LUT) - $(num skel2_113 LUT)))
echo "the four rules: $n LUTs (300)"; [ $n -le 300 ] || rc=1
awk '($4 ~ /^issue\// || $5 ~ /^issue\// || $5 ~ /g_aq/) && $2 > 9 {print "MORE THAN 9 LEVELS: " $0; f = 1} END {exit f}' build/syn/skelr_113/paths.txt || rc=1
for t in skelr_113 skel2_113 skel1_113; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs|  LUT as|CARRY4) ' build/syn/$t/util.rpt | tr -s ' '
	sed -n '/^| *Instance/,$p' build/syn/$t/hier.rpt | cut -c1-170
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -30
done
[ $rc = 0 ] && echo "GATE T069 PASS" || echo "GATE T069 FAIL"
exit $rc
