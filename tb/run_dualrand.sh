#!/bin/bash
# Dual-issue differential test: random programs (tools/dualrand/gen.py) on
# the core with two pipes and with one, under the port modes of
# run_tests.sh; every checkpoint's registers, CCR and the final buffer
# checksum must agree.
# Usage: run_dualrand.sh [first seed] [count]   JOBS=<n> (2), DEFS for both
# builds, SIM2= and SIM1=<simulator>: no build
# UNITS=1: programs with the units beside the ALU instead, in lock step with the reference model (two pipes; DEFS="+define+PIPES=1": one);
# UNITS=0: the programs without units, in lock step
set -e
cd "$(dirname "$0")"
S0=${1:-1}; N=${2:-50}
VASM=${VASM:-/opt/amiga-cc/vbcc/bin/vasmm68k_mot}
if [ -n "$UNITS" ]; then
	SIM=${SIM:-$(LOCK=1 ./build_sim.sh)}; mkdir -p build/dualrand; export SIM VASM UNITS
	seq $S0 $((S0 + N - 1)) | xargs -P "${JOBS:-2}" -I{} bash -c '
		s={}; p=build/dualrand/u$s
		python3 ../tools/dualrand/gen.py $s $p.s 40 $([ $UNITS = 0 ] || echo units)
		$VASM -quiet -Fbin -m68040 -no-opt -o $p.bin $p.s && python3 bin2hex.py $p.bin $p.hex
		cfgs=("+wait=0" "+wait=rand" "+wait=rand +noburst +slowack=6" "+wait=1 +snoop=40")
		r=$($SIM +prog=$p.hex ${cfgs[$((s % 4))]} +seed=$s +timeout=8000000 2>&1)
		grep -q "^PASS" <<< "$r" && grep -q "^LOCK PASS" <<< "$r" && echo "seed $s: $(grep "^LOCK PASS" <<< "$r")" || echo "seed $s: FAIL $(grep "^LOCK\|^FAIL" <<< "$r" | tail -1)"' |
		sort -n -k2 > build/dualrand/units.txt
	grep FAIL build/dualrand/units.txt && { echo "UNITS FAILURES"; exit 1; }
	awk '{n += $5} END {printf "ALL IN STEP: %d programs, %d instructions\n", NR, n}' build/dualrand/units.txt
	exit
fi
SIM2=${SIM2:-$(DEFS="$DEFS +define+PIPES=2" ./build_sim.sh)}
SIM1=${SIM1:-$(DEFS="$DEFS +define+PIPES=1" ./build_sim.sh)}
mkdir -p build/dualrand
export SIM1 SIM2 VASM
seq $S0 $((S0 + N - 1)) | xargs -P "${JOBS:-2}" -I{} bash -c '
	s={}; p=build/dualrand/r$s
	python3 ../tools/dualrand/gen.py $s $p.s 40
	$VASM -quiet -Fbin -m68040 -no-opt -o $p.bin $p.s 2>/dev/null
	python3 bin2hex.py $p.bin $p.hex
	c=$(( s % 4 ))
	cfgs=("+wait=0" "+wait=rand +seed=$s" "+wait=rand +noburst +slowack=6 +seed=$s" "+wait=1 +snoop=40 +seed=$s")
	cfg=${cfgs[$c]}
	o1=$($SIM2 +prog=$p.hex $cfg +timeout=8000000 2>&1)
	o0=$($SIM1 +prog=$p.hex $cfg +timeout=8000000 2>&1)
	r1=$(echo "$o1" | grep -E "^(PASS|FAIL)" | tail -1); r0=$(echo "$o0" | grep -E "^(PASS|FAIL)" | tail -1)
	if [ "$(echo "$o1" | grep ^STAMP | awk "{print \$2}")" != "$(echo "$o0" | grep ^STAMP | awk "{print \$2}")" ] ||
	   [ "${r1%% *}" != PASS ] || [ "${r0%% *}" != PASS ]; then
		echo "seed $s $cfg: DIFFER ($r1 | $r0)"
	else
		c1=${r1##*cycles=}; c0=${r0##*cycles=}
		echo "seed $s $cfg: same, cycles $c1 vs $c0"
	fi' | sort -n -k2 | tee build/dualrand/summary.txt
grep -q DIFFER build/dualrand/summary.txt && { echo "DUALRAND FAILURES"; exit 1; }
awk '/same/ {a += $(NF-2); b += $NF} END {printf "ALL SAME: %d cycles dual, %d single (%.1f%%)\n", a, b, 100*(b-a)/b}' build/dualrand/summary.txt
