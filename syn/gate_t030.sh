#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T030 on the VM: the core with the 68080's integer additions (BANK, E and B registers, MACL).  Needs 7 cores and 32 GB, about an hour.
#   skel_137            the core alone at 7.315 ns
#   full_128            the core in a device filled like the final image (13 filler blocks, as in T012), at 7.815 ns
# The tight fits only: they measure the reach.  Exit 1 if one or a check fails, or if the full device does not reach 8.315 ns
# (+0.5 ns at 8.815 ns).  T028 is printed beside it (+1.33 ns in the full device).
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
for t in skel_137:7.315:8.315 full_128:7.815:8.315; do
	IFS=: read -r n p r <<< "$t"
	awk -v w="$(wns $n)" -v n=$n -v p=$p -v r=$r 'BEGIN {ok = w != "" && p - w <= r
		printf "%s: WNS %s at %s ns: reaches %.2f ns; %.2f ns left at 8.815 (T028, full: 1.33): %s\n", n, w == "" ? "none" : w, p, p - w, 8.815 - p + w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
done
syn/check_log.sh build/syn/skel_137/vivado.log || rc=1
echo "== the core's modules (decode: ap68080_x080 and the longer list of words beside the table; units: the accumulators)"
sed -n '/^| *Instance/,$p' build/syn/skel_137/hier.rpt | cut -c1-170
for t in skel_137 full_128; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs) ' build/syn/$t/util.rpt | tr -s ' '
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- paths that T030 made longer or added: worst slack, levels, routing / delay, from, to"
	for e in 'decode/.*r_x_reg' 'decode/\(pre\|ppc\|pop\|r_pre\|r_ppc\)_reg' 'decode/.*q_op.*decode/r_pd' ' [^ ]*decode/s_rt_reg' 'decode/s_reg.* [^ ]*\(issue\|decode\)/' 'issue/uw_raw.*issue/uw_raw' 'issue/uw_raw.*issue/j_[tc]' 'issue/h_reg.*issue/m_reg' 'issue/h_reg.*issue/\(uw_raw\|upc\)' 'g[234]_reg\|acc[^ ]*_reg' 'slow/' 'ammx/\(fw[ab]\|we[23]\|wq\|ls\)' 'exec/.*redir\|exec/.*taken'; do
		echo "$e: $(grep -- "$e" build/syn/$t/paths.txt | sort -g | head -1)"
	done
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -25
done
[ $rc = 0 ] && echo "GATE T030 PASS" || echo "GATE T030 FAIL"
exit $rc
