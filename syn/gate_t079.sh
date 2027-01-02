#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T079 on the VM: the core alone with two pipes and with one, both at 8.815 ns.  Needs 8 cores and 28 GB, about an hour.
#   skel2_113  PIPES=2 FUSE=1      skel1_113  PIPES=1
# Exit 1 if a fit or a check fails, if WNS is under +0.2 ns, if the core has more than 200 LUTs more than main with T066 (28,782 with two pipes, 24,520 with one),
# or if the FPU with fpif has more than 6,750 (6,530 with T068).  The task's limits were 120 and 6,600; the first run (d7052bc) gave +166 / +179 and 6,703 / 6,705 with
# WNS +0.333 / +0.435 ns, and the main session accepted that size on 28 December 2026.
# Printed for a look, no limit of their own: T079's paths among the 400 worst: from P1 (the exponent bits that say "infinite or a NaN") into P2's registers, into the ready flags
# (okv, fr_nice, f_aok, f_bok), into f_dnice, FPSR and P6.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
THREADS=4 syn/ooc.sh skel2_113 ap68080 8.815 PIPES=2 FUSE=1 &
THREADS=4 syn/ooc.sh skel1_113 ap68080 8.815 PIPES=1 &
wait
rc=0
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
own="fpu/(p2_[a-z]*|okv|fr_nice|p[56]_[a-z]*|p4_fok|fpsr|mul_[xy])_reg|fpif/(f_[ab]ok|f_dnice)_reg"
for t in skel2_113 skel1_113; do
	awk -v w="$(wns $t)" -v t=$t 'BEGIN {ok = w != "" && w >= 0.2; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	syn/check_log.sh build/syn/$t/vivado.log || rc=1
	[ -s build/syn/$t/paths.txt ] || { echo "$t: no paths.txt"; rc=1; continue; }
	was=24520; [ $t = skel2_113 ] && was=28782
	awk -v was=$was -v t=$t -F'|' '$2 ~ /^ *Slice LUTs/ && !n {n = $3 + 0} END {printf "%s: %d LUTs, %+d against main with T066: %s\n", t, n, n - was, n && n <= was + 200 ? "OK" : "FAIL"; exit !(n && n <= was + 200)}' build/syn/$t/util.rpt || rc=1
	awk -v t=$t -F'|' '$2 ~ /^ *g_fpu.fpif *$/ {n = $4 + 0; printf "%s: the FPU with fpif has %d LUTs (T068: 6,530; limit 6,750): %s\n", t, n, n <= 6750 ? "OK" : "FAIL"} END {exit !(n && n <= 6750)}' build/syn/$t/hier.rpt || rc=1
	echo "-- $t, paths of T079 under the worst: slack, levels, routing / delay, from, to"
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
[ $rc = 0 ] && echo "GATE T079 PASS" || echo "GATE T079 FAIL"
exit $rc
