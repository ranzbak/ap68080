#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Planted faults of the way that the store of an FP register takes (f_way in ap68080_agen.sv): the check in ap68080_units.sv must find each (C04), and nothing without one.
# Works on a copy (build/way).  Last line: FAULTS PASS or FAULTS FAIL.
cd "$(dirname "$0")/.." || exit 1
rc=0
while IFS='|' read -r name prog want sedx; do
	d=build/way/$name; mkdir -p "$d"; cp -r rtl tb tools "$d/"; f=$d/rtl/ap68080_agen.sv
	[ -z "$sedx" ] || { sed -i "$sedx" "$f"; ! cmp -s "$f" rtl/ap68080_agen.sv || { echo "$name: the fault has no place"; rc=1; continue; }; }
	"$d/tb/build_asm.sh" "$prog"
	r=$("$(cd "$d" && tb/build_sim.sh)" "+prog=$d/tb/build/$prog.hex" +wait=0 +timeout=3000000 2>&1 | grep -a "^FAIL\|^PASS" | head -1)
	echo "$name: ${r:-no result}"; [[ $r == $want* ]] || rc=1
done <<'L'
none|t_fpstway|PASS|
short|t_fpstore|FAIL: units: a store of an FP register|s/(rr.a.fp.sd \&\& f_way);/rr.a.fp.sd;/
unit|t_fpstore|FAIL: units: a store of an FP register|s/rr.a.fp.st) f_way <= way_n;/rr.a.fp.st) f_way <= way_n \&\& rr.a.fp.si;/
end|t_fpstway|FAIL: units: a store of an FP register|s/(rr.a.fp.sd \&\& f_way);/(rr.a.fp.sd \&\& f_way \&\& !rr.a.fp.se);/
L
[ $rc = 0 ] && echo "FAULTS PASS" || { echo "FAULTS FAIL"; exit 1; }
