#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T016 on the VM: the core with the bit field unit and the compare for CAS, CAS2 and CHK2.  Needs 10 cores and 48 GB, about an hour.
#   skel_137 skel_113   the core alone at 7.315 and 8.815 ns
#   full_128            the core in a device filled like the final image (13 filler blocks, as in T014), at 7.815 ns
# Compared with T014's final RTL: WNS not more than 0.2 ns lower.  Exit 1 if a fit or a check fails.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
THREADS=3 syn/ooc.sh skel_137 ap68080 7.315 PIPES=1 &
THREADS=3 syn/ooc.sh skel_113 ap68080 8.815 PIPES=1 &
THREADS=4 syn/ooc.sh full_128 full    7.815 PIPES=1 NF=13 &
wait
rc=0
num() { sed -n "s/.* $2 \([0-9]*\).*/\1/p" "build/syn/$1/result.txt" 2>/dev/null; }
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
# the device must really be full: 13 filler blocks, and the LUTs T012's had (42,276) but for a tenth
n=$(grep -cE '^\| +g_f\[[0-9]+\]\.f ' build/syn/full_128/hier.rpt); l=$(num full_128 LUT)
echo "full_128: $n filler blocks in hier.rpt, ${l:-no} LUTs"
[ "$n" = 13 ] && [ "${l:-0}" -ge 38000 ] || { echo "NOT FULL"; rc=1; }
for t in skel_137:0.261 skel_113:0.903 full_128:0.457; do
	w=$(wns ${t%:*})
	awk -v w="$w" -v o="${t#*:}" -v t="${t%:*}" 'BEGIN {ok = w != "" && w >= o - 0.2; printf "%s: WNS %s, T014 %s: %s\n", t, w == "" ? "none" : w, o, ok ? "OK" : "WORSE"; exit !ok}' || rc=1
done
syn/check_log.sh build/syn/skel_113/vivado.log || rc=1
echo "== the core's modules (yosys: bf about 680 LUTs, the compare in units about 350)"
sed -n '/^| *Instance/,$p' build/syn/skel_113/hier.rpt | cut -c1-170
for t in skel_113 skel_137 full_128; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs) ' build/syn/$t/util.rpt | tr -s ' '
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -25
	echo "-- paths that T016 made longer or added: worst slack, from, to"
	for e in 'units/bf' 'cm_\|cas2_eq\|/eq_\|/lt_\|/cy_' 'bf_nb\|/nb_' 'u_res' 'ag_disp\|ag_de\|ag_reg'; do
		echo "$e: $(grep -- "$e" build/syn/$t/paths.txt | sort -g | head -1)"
	done
done
[ $rc = 0 ] && echo "GATE T016 PASS" || echo "GATE T016 FAIL"
exit $rc
