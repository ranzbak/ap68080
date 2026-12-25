#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# Task T032 on the VM: the core with the complete 64-bit AMMX.  Needs 7 cores and 32 GB, about an hour.
#   skel_137            the core alone at 7.315 ns
#   full_128            the core in a device filled like the final image (13 filler blocks, as in T012), at 7.815 ns
# The tight fits only: they measure the reach.  Exit 1 if one or a check fails, or if the full device does not reach 7.875 ns
# (+0.94 ns at 8.815 ns: 0.2 ns below T030's and T018's +1.14, the task), or the AMMX unit has more than 2,800 LUTs or a block RAM.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
THREADS=3 syn/ooc.sh skel_137 ap68080 7.315 PIPES=1 &
THREADS=4 syn/ooc.sh full_128 full    7.815 PIPES=1 NF=13 &
wait
rc=0
num() { sed -n "s/.* $2 \([0-9]*\).*/\1/p" "build/syn/$1/result.txt" 2>/dev/null; }
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
# the device must really be full: 13 filler blocks, and as many LUTs as T012 had (42,276) but for a tenth
n=$(grep -cE '^\| +g_f\[[0-9]+\]\.f ' build/syn/full_128/hier.rpt); l=$(num full_128 LUT)
echo "full_128: $n filler blocks in hier.rpt, ${l:-no} LUTs"
[ "$n" = 13 ] && [ "${l:-0}" -ge 38000 ] || { echo "NOT FULL"; rc=1; }
for t in skel_137:7.315:8.315 full_128:7.815:7.875; do
	IFS=: read -r n p r <<< "$t"
	awk -v w="$(wns $n)" -v n=$n -v p=$p -v r=$r 'BEGIN {ok = w != "" && p - w <= r
		printf "%s: WNS %s at %s ns: reaches %.2f ns; %.2f ns left at 8.815 (T030, full: 1.14): %s\n", n, w == "" ? "none" : w, p, p - w, 8.815 - p + w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
done
syn/check_log.sh build/syn/skel_137/vivado.log || rc=1
echo "== the core's modules"
sed -n '/^| *Instance/,$p' build/syn/skel_137/hier.rpt | cut -c1-170
awk -F'|' '$2 ~ /^ *ammx *$/ {n = 1; l = $4 + 0; b = $9 + $10; ok = l <= 2800 && b == 0
	printf "AMMX unit: %d LUTs (budget 2,500, limit 2,800%s), %d block RAMs (0), %d DSP: %s\n", l, l > 2500 ? ", OVER THE BUDGET LINE" : "", b, $11, ok ? "OK" : "FAIL"}
	END {exit !(n && ok)}' build/syn/skel_137/hier.rpt || rc=1
for t in skel_137 full_128; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs) ' build/syn/$t/util.rpt | tr -s ' '
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- paths that T032 made longer or added: worst slack, levels, routing / delay, from, to"
	for e in 'ammx/' 'ammx/ls_reg.*ammx/lo_q' 'ammx/lt_reg' 'ammx/\(a\|b\)_reg.*ammx/\(p\|[^ ]*0\)_reg' 'ammx/.* [^ ]*ammx/q_reg' 'ammx/.* [^ ]*ammx/m_reg' 'ammx/.* [^ ]*ammx/\(lt\|ls\|we2\)_reg' 'ammx/subt.*sel_q' 'ammx/[ab]_reg.*lo_q' 'latch.* [^ ]*issue/' 'issue/ixr\|issue/ixk' 'issue/uw_raw.*issue/j_[tc]' 'issue/uw_raw.*issue/uw_raw' 'issue/uw_raw.*issue/m_reg' 'issue/h_reg.*issue/m_reg' 'decode/.*r_x_reg' 'decode/s_reg.* [^ ]*\(issue\|decode\)/' ' [^ ]*decode/s_rt_reg'; do
		echo "$e: $(grep -- "$e" build/syn/$t/paths.txt | sort -g | head -1)"
	done
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -25
done
[ $rc = 0 ] && echo "GATE T032 PASS" || echo "GATE T032 FAIL"
exit $rc
