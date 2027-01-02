#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Planted faults that lock step (tb/lock_tap.sv, tb/lockstep.cpp) must see with LSW=16 (T087): a wrong address of a bus error, and a store of 8 bytes that
# has written its first long word when the second one is protected (the core as it is with LSW=4, the model told that it is LSW=16).
# Works on copies (build/lockf).  Usage: tb/lock_faults.sh     Last line: FAULTS PASS or FAULTS FAIL.
cd "$(dirname "$0")/.." || exit 1
one() {       # name, LSW, file, sed, what the run must end with, programs
	d=build/lockf/$1; rm -rf "$d"; mkdir -p "$d"; cp -r rtl tb ref tools "$d/"
	[ -z "$4" ] || { sed -i "$4" "$d/$3"; ! cmp -s "$d/$3" "$3" || { echo "$1: NO PLACE for the fault"; return; }; }
	for p in $6; do
		r=$(cd "$d" && DEFS="+define+LSW=$2 $XDEFS" tb/run_lock.sh "$p" 2>&1 | grep -a "^LOCK\|^  store\|^  a[0-7]\|^  d[0-7]" | tail -n 2 | tr '\n' ';' | cut -c1-200)
		[[ $r == *"$5"* ]] && echo "$1: $p: $r" || echo "$1: $p: NOT FOUND: $r"
	done
	rm -rf "${d:?}"
}
mkdir -p build
{
	one none 16 "" "" "LOCK PASS" "t_ammx t_path_flt"
	one fault_address 16 rtl/ap68080_dcache.sv "s/wire logic \[1:0\] fk = .*/wire logic [1:0] fk = 2'd0;/" "LOCK FAIL" t_ammx
	one first_half_written 4 tb/lock_tap.sv 's/1.(`AMMX128), `LSW == 16);/1'"'"'(`AMMX128), 1'"'b1"');/' "LOCK FAIL" t_path_flt
} | tee build/lock_faults.log
n=$(grep -c "NOT FOUND\|NO PLACE" build/lock_faults.log)
[ "$n" = 0 ] && echo "FAULTS PASS" || { echo "FAULTS FAIL: $n"; exit 1; }
