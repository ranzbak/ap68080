#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Planted faults of the pairs of an AMMX step and an integer instruction (PAIR_V, T087): one of the programs must find each, in lock step with the model.
# Works on copies (build/pairv).  Usage: tb/pairv_faults.sh [name ...]   J=<n>: so many at a time (2).  XDEFS: more switches.  Last line: FAULTS PASS or FAULTS FAIL.
# A fault that has no place in the source any more ends the script before anything runs.
cd "$(dirname "$0")/.." || exit 1
export VASM=${VASM:-/opt/amiga-cc/vbcc/bin/vasmm68k_mot}
[ $# = 0 ] || export ONLY=" $* "
one() {
	IFS='|' read -r name f sedx <<< "$1"
	[[ -z $ONLY || $ONLY == *" $name "* ]] || return
	d=build/pairv/$name; rm -rf "$d"; mkdir -p "$d"; cp -r rtl ref tb tools "$d/"
	[ -z "$sedx" ] || sed -i "$sedx" "$d/rtl/ap68080_$f.sv"
	cd "$d" || return
	export DEFS="+define+LSW=16 +define+AMMX128=1 +define+PAIR_V=1 $XDEFS"
	S=$(LOCK=1 tb/build_sim.sh 2> build.log) || { echo "$name: NOT FOUND (does not build)"; return; }
	r=$(LOCK=1 SIM=$S JOBS=1 tb/run_v128.sh 1 12 2> /dev/null | grep -a FAIL | head -1 | cut -c1-120)
	[ -n "$r" ] || r=$(tb/run_lock.sh t_pairv 2>&1 | grep -a FAIL | head -1 | cut -c1-120)
	[ -n "$sedx" ] || { echo "$name: ${r:+NOT FOUND: must pass: }${r:-pass}"; return; }
	echo "$name: ${r:-NOT FOUND}"
}
export -f one
mkdir -p build
list=$(cat <<'L'
none|issue|
target_not_from_a|exec|s/ || (PAIR_V \&\& g != 0 \&\& ex_x\[g\].v)//
way_on_in_alt|agen|s/if (PAIR_V \&\& p != 0 \&\& rr.x\[p\].v)/if (1'b0)/
beside_late_d|issue|s/ \&\& (d.v || d.opw\[6\] || d.ext1\[11\])//
an_of_the_step|issue|s/p.w0 = d.ea0.m inside {EM_AIP, EM_APD}; p.w1/p.w0 = 1'b0; p.w1/
addq_beside_index|issue|s/p.ix = d.ea0.m inside {EM_AX, EM_PCX}; p.aq/p.ix = 1'b0; p.aq/
two_addresses|issue|s/p.ad = vm; p.ix/p.ad = 1'b0; p.ix/
memory_in_slot_1|issue|s/(b.mm || (b.br/((b.br/
dbcc_beside|issue|s/(b.ad || b.w0)/b.ad/
L
)
no=0
while IFS='|' read -r name f sedx; do
	[ -z "$sedx" ] || ! sed "$sedx" "rtl/ap68080_$f.sv" | cmp -s - "rtl/ap68080_$f.sv" || { echo "$name: NO PLACE for the fault"; no=1; }
done <<< "$list"
[ $no = 0 ] || { echo "FAULTS FAIL: nothing was run"; exit 1; }
tr '\n' '\0' <<< "$list" | xargs -0 -P "${J:-2}" -I{} bash -c 'n=${1%%|*}; (one "$1"); rm -rf "build/pairv/${n:?}"' _ {} | tee build/pairv_faults.log
n=$(grep -c "NOT FOUND" build/pairv_faults.log)
[ "$n" = 0 ] && echo "FAULTS PASS" || { echo "FAULTS FAIL: $n"; exit 1; }
