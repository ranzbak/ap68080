#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Planted faults of STORE_B2B in ap68080_biu.sv: the bench of the bus unit must find each.  Works on a copy (build/b2b).  Last line: FAULTS PASS or FAULTS FAIL.
cd "$(dirname "$0")/.." || exit 1
rc=0
while IFS='|' read -r name sedx; do
	d=build/b2b/$name; mkdir -p "$d"; cp -r rtl tb tools "$d/" ; f=$d/rtl/ap68080_biu.sv
	sed -i "$sedx" "$f"; ! cmp -s "$f" rtl/ap68080_biu.sv || { echo "$name: the fault has no place"; rc=1; continue; }
	r=$("$d/tb/run_unit.sh" biu B2B=1 2>&1 | grep -a "^FAIL" | head -1)
	echo "$name: ${r:-NOT FOUND}"; [ -n "$r" ] || rc=1
done <<'L'
read|s/B_DONE \&\& wr \&\& !err)/B_DONE \&\& !err)/
err|s/B_DONE \&\& wr \&\& !err)/B_DONE \&\& wr)/
late|s/st == B_DONE \&\& wr \&\& !err)/st == B_DONE \&\& wr \&\& !err \&\& beat == 0)/
early|s/(STORE_B2B \&\& st == B_DONE \&\& wr/(STORE_B2B \&\& (st == B_DONE || (st == B_REQ \&\& ack \&\& last \&\& a.be == '0)) \&\& wr/
lost|s/assign now .*/assign now = st;/
twice|s/dw_v \&\& dw_rdy ? B_IDLE/dw_v \&\& st == B_DONE ? B_IDLE/
data|s/^\t\tcase (now)/\t\tcase (st)/
busy|s/assign dw_bus  = st != B_IDLE/assign dw_bus  = st != B_IDLE \&\& st != B_DONE/
L
[ $rc = 0 ] && echo "FAULTS PASS" || { echo "FAULTS FAIL"; exit 1; }
