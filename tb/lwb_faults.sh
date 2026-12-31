#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# Planted faults of LINE_WB: the benches must find each.  Works on a copy (build/lwb).  Last line: FAULTS PASS or FAULTS FAIL.
cd "$(dirname "$0")/.." || exit 1
rc=0
while IFS='|' read -r name file args sedx; do
	d=build/lwb/$name; mkdir -p "$d"; cp -r rtl tb tools "$d/"; f=$d/rtl/ap68080_$file.sv
	sed -i "$sedx" "$f"; ! cmp -s "$f" "rtl/ap68080_$file.sv" || { echo "$name: the fault has no place"; rc=1; continue; }
	r=$("$d/tb/run_unit.sh" extw LONG=1 LWB=1 B2B=1 MAP=1 SOUND=1 $args 2>&1 | grep -a "^FAIL" | head -1 | cut -c1-160)
	echo "$name: ${r:-NOT FOUND}"; [ -n "$r" ] || rc=1
done <<'L'
depth|biu|+seeds=12|s/ld\[5\]/ld[4]/g
end|biu|+seeds=12|s/if (mem_lno || l_end)/if (mem_lno || (mem_lroom \&\& l_1))/
drop|biu|+seeds=12|s/(mem_lno || (mem_lroom \&\& l_1))/(mem_lno || l_end)/
norefuse|dcache|+seeds=12 +lno=2|s/if (mem_lno) kref <= 1'b1;//
twice|dcache|+seeds=12|s/(kv \&\& !kon)/kv/
order|dcache|+seeds=12|s/assign l_a   = {kb, kl}/assign l_a   = {kb, ~kl}/
last|dcache|+seeds=12|s/assign l_1   = .*/assign l_1   = 1'b1;/
again|dcache|+seeds=12|s/if (kl == 2'd3) kd\[kb\] <= 1'b0;$/if (kl == 2'd3 \&\& !l_1) kd[kb] <= 1'b0;/
early|dcache|+seeds=12|s/if (kon \&\& w_end) begin/if (kon \&\& (w_end || (mem_lroom \&\& l_1))) begin/
L
[ $rc = 0 ] && echo "FAULTS PASS" || { echo "FAULTS FAIL"; exit 1; }
