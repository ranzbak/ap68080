#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T012 on the VM, the clock gate.  Needs 16 cores and 64 GB; the full devices take one to two hours.
#   skel_113 skel_127 skel_094   the core alone at 8.815, 7.815 and 10.578 ns
#   full_113 full_120 full_094   the core in a device filled like the final image (IMG LUTs), at 8.815, 8.315 and 10.578 ns
#   dense_113                    ... filled to 90 % of the LUTs, at 8.815 ns
# The number of filler blocks follows from the size of skel_113 and of one block.  SKEL=1: only the core alone.
cd "$(dirname "$0")/.." || exit 1
IMG=${IMG:-45500} DEN=${DEN:-57000}
export TMO=${TMO:-10800}
num() { sed -n "s/.* $2 \([0-9]*\).*/\1/p" "build/syn/$1/result.txt" 2>/dev/null; }
THREADS=3 syn/ooc.sh skel_113 ap68080 8.815 PIPES=1 & first=$!
THREADS=3 syn/ooc.sh skel_127 ap68080 7.815 PIPES=1 &
THREADS=2 syn/ooc.sh skel_094 ap68080 10.578 PIPES=1 &
syn/ooc.sh filler filler 17.630 BR=5 & fill=$!
wait $first $fill
s=$(num skel_113 LUT) f=$(num filler LUT)
if [ -z "$SKEL" ] && [ -n "$s" ] && [ -n "$f" ]; then
	n=$(((IMG - s + f / 2) / f)) d=$(((DEN - s + f / 2) / f))
	echo "core $s LUTs, a filler block $f: $n blocks for the image, $d for the dense device"
	export THREADS=4
	syn/ooc.sh full_113  full 8.815  PIPES=1 NF=$n &
	syn/ooc.sh full_120  full 8.315  PIPES=1 NF=$n &
	syn/ooc.sh full_094  full 10.578 PIPES=1 NF=$n &
	syn/ooc.sh dense_113 full 8.815  PIPES=1 NF=$d &
fi
wait
for t in full_113:$IMG full_120:$IMG full_094:$IMG dense_113:$DEN; do      # a device that is not full proves nothing
	l=$(num ${t%:*} LUT); [ -n "$l" ] && [ "$l" -lt $((${t#*:} * 9 / 10)) ] && { echo "NOT FULL: ${t%:*} has $l LUTs, wanted ${t#*:}"; rm build/syn/${t%:*}/result.txt; }
done
syn/check_log.sh build/syn/skel_113/vivado.log
echo "== the core's modules"
sed -n '/^| *Instance/,$p' build/syn/skel_113/hier.rpt | cut -c1-170
for t in skel_113 skel_127 skel_094 full_113 full_120 full_094 dense_113; do
	[ -d build/syn/$t ] || continue
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs) ' build/syn/$t/util.rpt | tr -s ' '
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -25
done
