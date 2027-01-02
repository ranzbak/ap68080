#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T020 on the VM: the core with cache modes, copyback and write protection.  Needs 7 cores and 32 GB, about an hour.
#   skel_137            the core alone at 7.315 ns
#   full_128            the core in a device filled like the final image (13 filler blocks, as in T012), at 7.815 ns
# The tight fits only: they measure the reach.  The device must keep 1.0 ns at 8.815 ns: WNS of full_128 not under 0.0; the core alone not more
# than 0.2 ns below T030 (+0.089).  The device: T017 +0.210, T028 +0.331, T018 +0.136, T030 +0.140.  Exit 1 if a fit or a check fails.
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
for t in skel_137:0.089 full_128:0.200; do
	w=$(wns ${t%:*})
	awk -v w="$w" -v o="${t#*:}" -v t="${t%:*}" 'BEGIN {ok = w != "" && w >= o - 0.2; printf "%s: WNS %s, at least %s: %s\n", t, w == "" ? "none" : w, o - 0.2, ok ? "OK" : "WORSE"; exit !ok}' || rc=1
done
syn/check_log.sh build/syn/skel_137/vivado.log || rc=1
echo "== the core's modules (new in T020: the walk over lines and the dirty bits in dcache)"
sed -n '/^| *Instance/,$p' build/syn/skel_137/hier.rpt | cut -c1-170
for t in skel_137 full_128; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs) ' build/syn/$t/util.rpt | tr -s ' '
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- paths that T020 made longer or added: worst slack, levels, routing / delay, from, to"
	for e in 'dc_cach\|dc_cb\|dc_wp' 'miss_dev\|fill_cach' 'fetch/.*qc\|fetch/.*sure\|b_go' 'dcache/k\|dcache/.*dirty\|g_dirty' 'dcache/sb\|dcache/scnt' 'miss3\|ev3' 'agen/ag_disp\|agen/ag_o' 'biu/wd' 'units/ms\|units/m_ic\|units/dc_do'; do
		echo "$e: $(grep -- "$e" build/syn/$t/paths.txt | sort -g | head -1)"
	done
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -25
done
[ $rc = 0 ] && echo "GATE T020 PASS" || echo "GATE T020 FAIL"
exit $rc
