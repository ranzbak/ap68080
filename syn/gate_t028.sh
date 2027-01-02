#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T028 on the VM: the core whose units work beside each other (late results).  Needs 7 cores and 32 GB, about an hour.
#   skel_137            the core alone at 7.315 ns
#   full_128            the core in a device filled like the final image (13 filler blocks, as in T012), at 7.815 ns
# The tight fits only: they measure the reach.  Exit 1 if one or a check fails, or if the full device does not reach 8.315 ns
# (+0.5 ns at 8.815 ns, the task).  T017 is printed beside it.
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
for t in skel_137:7.315:0.116:8.315 full_128:7.815:0.210:8.315; do
	IFS=: read -r n p o r <<< "$t"
	awk -v w="$(wns $n)" -v n=$n -v p=$p -v o=$o -v r=$r 'BEGIN {ok = w != "" && p - w <= r
		printf "%s: WNS %s at %s ns: reaches %.2f ns, T017 %.2f; %.2f ns left at 8.815: %s\n", n, w == "" ? "none" : w, p, p - w, p - o, 8.815 - p + w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
done
syn/check_log.sh build/syn/skel_137/vivado.log || rc=1
echo "== the core's modules (agen: the waits of RR; units, ammx: the pipelines)"
sed -n '/^| *Instance/,$p' build/syn/skel_137/hier.rpt | cut -c1-170
for t in skel_137 full_128; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs) ' build/syn/$t/util.rpt | tr -s ' '
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- paths that T028 made longer or added: worst slack, levels, routing / delay, from, to"
	for e in 'agen/\(bx\|ba\|wr\|far\|cn\|cx\|hv\|hr\|lv\|lr\|ln\)_reg' 'u_res_reg.* exec\|u_res_reg.* agen' 'exec/ow[et]\|exec/ccr' 'u[ab]_reg.*p2\|/p[23]_reg\|p64' 'units/\(lc\|lv\|ls\|us\)' 'fw[ab]_reg\|rfs\|x3_reg.*imm' 'low/' 'issue/m.*win'; do
		echo "$e: $(grep -- "$e" build/syn/$t/paths.txt | sort -g | head -1)"
	done
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -25
done
[ $rc = 0 ] && echo "GATE T028 PASS" || echo "GATE T028 FAIL"
exit $rc
