#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T060b on the VM: the back half (RR to WB, units, data cache) by itself.  Needs 9 cores and 32 GB, under an hour.
#   old_p1  be_p1       one pipe before the task and now, at 8.815 ns: must not grow
#   be_p2               two pipes at 7.815 ns: must reach 8.315 ns
# Before: the RTL of the commit in front of the task goes to obj/old (the VM's copy has no .git):
#   mkdir -p obj/old && git archive 399dd84 | tar x -C obj/old
# The whole core with two pipes is the gate of T060.  Exit 1 if a fit or a check fails.
cd "$(dirname "$0")/.." || exit 1
[ -d obj/old/rtl ] || { sed -n 7p "$0"; exit 1; }
export TMO=${TMO:-7200}
THREADS=3 obj/old/syn/ooc.sh old_p1 ap68080_backend 8.815 PIPES=1 &
THREADS=3 syn/ooc.sh be_p1 ap68080_backend 8.815 PIPES=1 &
THREADS=3 syn/ooc.sh be_p2 ap68080_backend 7.815 PIPES=2 &
wait
rc=0
mkdir -p build/syn/old_p1 && cp obj/old/build/syn/old_p1/*.{txt,rpt} build/syn/old_p1/
num() { sed -n "s/.* $2 \([0-9]*\).*/\1/p" "build/syn/$1/result.txt" 2>/dev/null; }
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
# (placement alone moves the LUTs by some tens; the registers do not move)
awk -v a="$(num old_p1 LUT)" -v b="$(num be_p1 LUT)" -v f="$(num old_p1 FF)" -v g="$(num be_p1 FF)" 'BEGIN {ok = a > 0 && b > 0 && b <= a + 50 && g <= f + 20
	printf "one pipe: LUT %d, before %d; FF %d, before %d: %s\n", b, a, g, f, ok ? "OK" : "GROWN"; exit !ok}' || rc=1
awk -v a="$(wns old_p1)" -v b="$(wns be_p1)" 'BEGIN {ok = a != "" && b != "" && b >= a - 0.2; printf "one pipe: WNS %s, before %s: %s\n", b, a, ok ? "OK" : "WORSE"; exit !ok}' || rc=1
awk -v w="$(wns be_p2)" 'BEGIN {ok = w != "" && w >= -0.5; printf "two pipes: WNS %s at 7.815 ns, reaches %.2f ns: %s\n", w == "" ? "none" : w, 7.815 - w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
syn/check_log.sh build/syn/be_p2/vivado.log || rc=1
for t in old_p1 be_p1 be_p2; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs) ' build/syn/$t/util.rpt | tr -s ' '
	sed -n '/^| *Instance/,$p' build/syn/$t/hier.rpt | cut -c1-170 | head -40
done
echo "== be_p2: paths with more than 9 levels"
awk '$2 > 9' build/syn/be_p2/paths.txt | head -20
echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
head -10 build/syn/be_p2/paths.txt
echo "-- paths that T060b made longer: worst slack, levels, routing / delay, from, to"
for e in 'g_aq' 'agen/ag_o_reg' 'agen/ag_s_reg' 'win.*/D\|win.*/I' 'd1_reg.*dcache.*ADDR' 'units.* .*exec/own_q' 'units.*/u_res_reg.*/D' 'exec/own_q_reg' 'commit/.*att\|commit/s_reg' 'exec/ccr' 'exec/ow[et]' 'cp_bs' 'target_reg\|res_reg' 'wb_reg.*/D'; do
	echo "$e: $(grep -- "$e" build/syn/be_p2/paths.txt | sort -g | head -1)"
done
echo "-- 400 end points by register: how many, worst slack, from, to"
sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/be_p2/paths.txt |
	awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -25
[ $rc = 0 ] && echo "GATE T060B PASS" || echo "GATE T060B FAIL"
exit $rc
