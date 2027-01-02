#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# The adversary of the map of marked blocks (T086): its findings at many timings, and random programs.  tb/unit/tb_h01crit.sv, and tb/unit/tb_h01real.sv with the screen unit's
# own registers: they are the superproject's (public, and not to be kept twice): EAGA=<its rtl/eaga>, found by itself where this folder is its lib/AP68080.
# Usage: [PART=dir|rnd|real|realrnd|8..13|all] [FIRST=1] [LAST=300] [JOBS=2] tb/run_h01crit.sh [NAME=value ...]
#   PART: the first bench's findings, its random seeds, the second one's findings (8 to 13: one of them), its random seeds (FIRST to LAST/3)
# Prints how many runs passed and those that did not; last line H01CRIT PASS or H01CRIT FAIL.  Run it after every change of the push or of g_map.
cd "$(dirname "$0")/.." || exit 1
P=${PART:-all}; q="+first=9 +seeds=1 +irqp=999999999"
want() { [ "$P" = all ] || [[ " $* " == *" $P "* ]]; }
g=$(printf '_%s' "$@"); [ $# -gt 0 ] || g=
build() {    # <bench>
	local l; l=$(tb/run_unit.sh "$1" +seeds=0 "${@:2}" | tail -1); [[ $l == PASS* ]] || { echo "$l"; echo "H01CRIT FAIL"; exit 1; }
}
o=build/unit/$(hostname)/crit$g.$P.txt; mkdir -p "${o%/*}"
if want dir rnd; then build h01crit "$@"; fi
if want real realrnd 8 9 10 11 12 13; then
	EAGA=${EAGA:-../../rtl/eaga}; [ -f "$EAGA/eaga_prog.v" ] || { echo "no eaga_prog.v in $EAGA: set EAGA to rtl/eaga of MinimigAGA_TC64"; echo "H01CRIT FAIL"; exit 1; }
	export LIB=$EAGA; build h01real "$@"
fi
export C=build/unit/$(hostname)/h01crit$g/Vtb_h01crit R=build/unit/$(hostname)/h01real$g/Vtb_h01real
t() { local b=${1%% *}; echo "$1: $("${!b}" ${1#* } | grep -a '^FAIL\|^PASS\|^a name in' | cut -c1-200 | LC_ALL=C sort -u | tr '\n' ' ')"; }; export -f t
{
if want dir; then
	for g in "" " +gate" " +fastlen"; do for k in 0 1; do for n in 0 1 2 3 4 5 6 7 8 10 12 14 16 18 20 22 24 28 32 40 48 64 100 200 400 800 1600; do for s in 8 9 10; do
		echo "C +case=1 +kept=$k +nop=$n +first=$s +seeds=1$g"; done; done; done; done
	for s in 1 2 3 4 5 6 7 8 9 10 11 12; do for n in 0 1 2; do echo "C +case=2 +aim +nop=$n +first=$s +seeds=1"; done; done
	for n in 5 50 100 150 200 250 300 350 400 450; do echo "C +case=4 +nop=$n $q"; done
	for k in 0 1 2 3 4 5 6; do for n in $(seq 10 10 400) 500 700 1000 1500 2000 3000 4000 6000 $(seq 7000 500 16000); do echo "C +case=5 +kept=$k +nop=$n +first=9 +seeds=1"; done; done
	for f in $(seq 595 650); do echo "C +case=7 +fill=$f $q"; done
	for f in "" +fastlen; do echo "C +case=6 $q $f"; done
	for i in 700 1000 1500 2500 4000 6000 8000; do for f in 25 50 100; do echo "C +case=3 +lim=1500000 +first=11 +seeds=1 +irqp=$i +fill=$f"; done; done
fi
if want rnd; then for s in $(seq "${FIRST:-1}" 10 "${LAST:-300}"); do echo "C +first=$s +seeds=10"; done; fi
if want real 8; then for k in 0 1 2 3 4; do for i in 700 5000; do for s in 1 2 3 4; do echo "R +case=8 +kept=$k +first=$s +seeds=1 +irqp=$i"; done; done; done; fi
if want real 9; then       # the length changes n clocks into the push for the address, about 76,700 clocks; or behind it
	for n in 1 2000 8000 20000 30000 40000 60000 $(seq 66000 500 78000) 9999999; do echo "R +case=9 $q +ln=3600 +fill=100 +nop=$n"; done
	for f in 1 2 5 10 20 40; do echo "R +case=9 $q +ln=3600 +fill=$f +nop=1"; done
fi
if want real 10; then      # ... behind the last look at the address, which waits for the 3D unit; an interrupt about when it arrives
	for l in 100 400 3600; do for n in 1 2000; do echo "R +case=10 $q +ln=$l +nop=$n"; for i in $(seq 0 24) 30 40 60; do echo "R +case=10 $q +ln=$l +nop=$n +irqo=$i"; done; done; done
	# ... or a question of the sound's behind the push for the address, which stops the CPU before the store leaves
	[[ " $* " != *" SOUND=1 "* ]] || { for n in 700 2000; do for s in $(seq 0 8); do echo "R +case=10 $q +ln=100 +nop=$n +snda=$s"; done; done; echo "R +case=10 $q +ln=100 +nop=2000 +snda=0 +cw=1"
		for s in 0 2 4 6 8; do echo "R +case=10 $q +ln=100 +nop=2000 +sndx=1 +snda=$s +cw=2"; done
		# ... or the screen goes on behind a mode 0 and the look at the address, which are out by then; the push of the sound's line must take longer than the 60 clocks that the bench forgives: not with LWB=1
		for c in 4 8 12 20; do echo "R +case=10 +first=3 +seeds=1 +irqp=999999999 +quick +lim=600000 +ln=100 +cw=2 +free +snda=4 +sndx=-1 +cxp=$c +cxn=2"; done; }
	# ... the screen goes off between two questions for a mode without a size: that must go out
	for n in $(seq 1 40); do echo "R +case=10 $q +ln=100 +nop=$n +pre +cw=5 +lim=400000"; done
	# ... or a fetch behind the flip, which stops it too, also with an interrupt in that time; and a new length again and again: the store must go out all the same
	for f in 8 11; do for g in $(seq 0 15); do echo "R +case=10 $q +ln=100 +nop=1000 +pre +fd=$f +fg=$g"; echo "R +case=10 $q +ln=100 +pre +fd=$f +fg=$g +ixp=43 +cxp=50"; done; done
	for f in 2 29; do echo "R +case=10 +first=9 +seeds=1 +irqp=999999999 +quick +lim=600000 +ln=100 +pre +fd=$f +fg=0 +cxp=50 +ixp=10 +iw=20"; done      # (an interrupt that goes away again)
	for c in 50 1000; do echo "R +case=10 $q +ln=100 +nop=700 +snda=0 +cper=$c"; echo "R +case=13 $q +ln=100 +cper=$c"; done
fi
if want real 11; then for f in $(seq 400 500); do echo "R +case=11 +first=1 +seeds=1 +irqp=999999999 +nop=2 +fill=$f"; echo "R +case=11 +first=13 +seeds=1 +irqp=999999999 +nop=3 +fill=$f"; done; fi
if want real 12; then for f in $(seq 1 40); do echo "R +case=12 $q +fill=$f"; done; fi
if want real 13; then for k in 0 1; do echo "R +case=13 +kept=$k $q"; done; fi
if want realrnd; then for s in $(seq "${FIRST:-1}" 5 $((${LAST:-300} / 3))); do echo "R +first=$s +seeds=5 +ln=$((s % 2 ? 1200 : 3600))"; done; fi
} | xargs -d '\n' -P "${JOBS:-2}" -I{} bash -c 't "{}"' > "$o" 2>&1
echo "$(grep -c ': PASS' "$o") runs passed"
grep -v ': PASS' "$o" | sort | head -30 | sed 's/^\(.*\): FAIL/FAIL \1:/'
if want real 11 && ! grep -q 'case=11 .*a name in' "$o"; then echo "FAIL case 11 has not met the clock in which write-through ends: search a wider range"; echo "H01CRIT FAIL"; exit 1; fi
grep -q ': PASS' "$o" && ! grep -qv ': PASS' "$o" && echo "PASS all of them" && echo "H01CRIT PASS" || { echo "H01CRIT FAIL"; exit 1; }
