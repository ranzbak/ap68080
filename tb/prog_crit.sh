#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# The critic's random programs of T087 with LSW=16: gen_own.py (they check themselves), gen_rmw.py (in lock step).  tb/prog_crit.sh <first seed> <number>;  J=<n> at a time.  SW="<defines>".
# VASM as in build_asm.sh.  Last line: PROG PASS or PROG FAIL.
cd "$(dirname "$0")/.." || exit 1
export DEFS="+define+LSW=16 $SW"
export S; S=$(tb/build_sim.sh) || exit 1
export L; L=$(LOCK=1 tb/build_sim.sh) || exit 1
one() {
	s=$1; m=("+wait=0" "+wait=rand +irq=rand" "+wait=rand +lno=3 +snoop=60" "+slowack=9 +wrack=5 +irq=rand" "+wait=rand +noburst"); m=${m[s % 5]}
	python3 tb/tools/gen_own.py "$s" > "tb/asm/x_own$s.s"; python3 tb/tools/gen_rmw.py "$s" > "tb/asm/x_rmw$s.s"
	tb/build_asm.sh "x_own$s" "x_rmw$s" > /dev/null 2>&1
	echo "own $s $m: $($S +prog=tb/build/x_own$s.hex +timeout=3000000 +seed=$s $m 2>&1 | grep -a "^PASS\|^FAIL" | head -1)"
	o=$($L +prog=tb/build/x_rmw$s.hex +timeout=3000000 +seed=$s $m 2>&1 | grep -v "^- ")
	if grep -q "^PASS" <<< "$o" && grep -q "^LOCK PASS" <<< "$o"; then echo "rmw $s $m: PASS $(grep "^LOCK PASS" <<< "$o")"; else echo "rmw $s $m: FAIL $(tail -4 <<< "$o" | tr '\n' ' ' | cut -c1-400)"; fi
	rm -f tb/asm/x_{own,rmw}"$s".s tb/build/x_{own,rmw}"$s".*
}
export -f one
seq "$1" $(($1 + $2 - 1)) | xargs -P "${J:-2}" -I{} bash -c 'one {}' | tee build/prog_crit.log
grep -q "FAIL\|: $" build/prog_crit.log && { echo "PROG FAIL"; exit 1; }; echo "PROG PASS $(wc -l < build/prog_crit.log)"
