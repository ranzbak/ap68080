#!/bin/bash
# Critic's check of the FPU's state frame without registers of its own: fpu_rand.s on this core and on the one of OLD (1e06512) side by side, every
# output of the core compared at every clock (as tb/run_same.sh does).  Usage: fpu.sh <first seed> <last seed>.  MUT=<sed>: a planted fault in the FPU
cd "$(dirname "$0")/../.."; B=build/f02_crit_fpu; mkdir -p $B; R=$PWD; rc=0
if [ -z "$SIM" ]; then
	O=${OLDDIR:-$B/old}; [ -d $O/rtl ] || { mkdir -p $O; git archive "${OLD:-1e06512}" rtl tools syn | tar x -C $O; }
	d=$R/$B/same; rm -rf "$d"; mkdir -p "$d/new/fpu" "$d/new/gen"
	(cd $O && cp $(tools/rtl_files.sh) "$d" && cp rtl/gen/*.svh rtl/fpu/*.svh "$d" 2>/dev/null)
	names=$(cat "$d"/*.sv "$d"/*.v 2>/dev/null | sed -n 's/^\(module\|package\) \([a-z0-9_]*\).*/\2/p' | sort -u)
	perl -pi -e "s/\\b($(paste -sd'|' <<< "$names"))\\b(?!\\.svh)/n_\$1/g" "$d"/*.sv      # (not the names of include files)
	sed "s/n_ap68080 net/n_ap68080 $(grep -o '#(\.PIPES.*EXT_IDLE(EXT_IDLE))' syn/sim/ap68080_pair.sv | sed 's/[&/]/\\&/g') net/" syn/sim/ap68080_pair.sv > "$d/pair.sv"
	sed -E "${MUT:-}" rtl/ap68080_fpu.sv > "$d/new/ap68080_fpu.sv"
	[ -z "$MUT" ] || ! cmp -s "$d/new/ap68080_fpu.sv" rtl/ap68080_fpu.sv || { echo "the sed changes nothing"; exit 1; }
	export SRCS="$(tools/rtl_files.sh | tr '\n' ' ' | sed "s#rtl/ap68080_fpu.sv#$d/new/ap68080_fpu.sv#") $(cd $O && for f in $(tools/rtl_files.sh); do echo "$d/$(basename "$f")"; done | tr '\n' ' ') $d/pair.sv"
	export INCS="-Irtl -Irtl/fpu -I$d" DEFS="$DEFS +define+NETLIST=other -Wno-IMPLICIT -Wno-UNOPTFLAT"
	SIM=$(tb/build_sim.sh) || { echo "no simulator"; exit 1; }; echo "SIM=$SIM"
fi
one() { s=$1
	c=$([ $((s % 2)) = 1 ] && echo 80008000 || echo 00008000)
	sed "s/CACHE/$c/; s/ROUNDS/${ROUNDS:-400}/; s/dc.l	SEED/dc.l	$((s * 7919 + 12345))/" tb/f02_crit/fpu_rand.s > $B/r$s.s
	${VASM:-/opt/amiga-cc/vbcc/bin/vasmm68k_mot} -quiet -Fbin -m68040 -no-opt -L $B/r$s.lst -o $B/r$s.bin $B/r$s.s && python3 tb/bin2hex.py $B/r$s.bin $B/r$s.hex || exit 1
	r=$($SIM +prog=$B/r$s.hex +timeout=20000000 $([ $((s % 3)) = 0 ] && echo +wait=rand) 2>&1 | grep -a "^PASS\|^FAIL\|^DIFF\|frame_tap" | sort | head -1 | cut -c1-200)     # (DIFFERS before FAIL, which frame_tap.sv may say, before PASS)
	echo "seed $s: ${r:-no result}"
}; export -f one; export SIM B ROUNDS VASM; seq $1 $2 | xargs -P "${JOBS:-1}" -I{} bash -c "one {}" | sort -V -k2 | tee $B/out.txt; ! grep -qv "PASS" $B/out.txt
