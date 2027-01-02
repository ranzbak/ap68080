#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T060 on the VM: the core alone with two pipes and with one, both at 8.815 ns.  Needs 8 cores and 32 GB, about an hour.
#   skel2_113  PIPES=2      skel1_113  PIPES=1
# Exit 1 if a fit or a check fails or if WNS is under 0.  The LUTs of the second pipe are the difference (doc/BUDGET.md has 4,700 for it).
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
THREADS=4 syn/ooc.sh skel2_113 ap68080 8.815 PIPES=2 &
THREADS=4 syn/ooc.sh skel1_113 ap68080 8.815 PIPES=1 &
wait
rc=0
num() { sed -n "s/.* $2 \([0-9]*\).*/\1/p" "build/syn/$1/result.txt" 2>/dev/null; }
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
for t in skel2_113 skel1_113; do
	awk -v w="$(wns $t)" -v t=$t 'BEGIN {ok = w != "" && w >= 0; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
done
echo "the second pipe: $(($(num skel2_113 LUT) - $(num skel1_113 LUT))) LUTs"
syn/check_log.sh build/syn/skel2_113/vivado.log || rc=1
for t in skel2_113 skel1_113; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs) ' build/syn/$t/util.rpt | tr -s ' '
	sed -n '/^| *Instance/,$p' build/syn/$t/hier.rpt | cut -c1-170
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -30
done
[ $rc = 0 ] && echo "GATE T060 PASS" || echo "GATE T060 FAIL"
exit $rc
