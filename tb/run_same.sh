#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Another checkout's core beside this one on the same inputs, every output compared at every clock (syn/sim/ap68080_pair.sv, there with
# the netlist): is a change behind a switch nothing with the switch off?  An input that the other core does not have must be 0 in the programs.
# So t_vec20 must differ from a core without ipl_v20, and says that the comparison sees something.
# Usage: tb/run_same.sh <directory with the other rtl/ and tools/> <run_tests.sh arguments>;  LOCKED="<seeds>": t_irq_fuzz +irq=rand with these too
# DEFS and JOBS as in build_sim.sh and run_tests.sh.  Last line: SAME PASS or SAME FAIL.
cd "$(dirname "$0")/.." || exit 1
o=$1; shift
d=$PWD/obj/same; rm -rf "$d"; mkdir -p "$d/gen"
(cd "$o" && cp $(tools/rtl_files.sh) "$d" && cp rtl/gen/*.svh "$d/gen" && cp rtl/fpu/*.svh "$d" 2>/dev/null)
# (LSW and AMMX128 are not on the parameter list below, for an older core may not have them: what DEFS says of them goes into the other core's package)
for k in LSW AMMX128; do v=$(grep -o "+define+$k=[0-9]*" <<< "$DEFS" | tail -1); v=${v##*=}; [ -n "$v" ] || continue
	grep -q "^\sparameter [a-z]* $k  *=" "$d/ap68080_pkg.sv" || { [ $((v)) = $([ $k = LSW ] && echo 4 || echo 0) ] && continue; echo "SAME FAIL: the other core has no $k"; exit 1; }
	sed -i "s/^\(\sparameter [a-z]* $k  *=\) *[^;]*;/\1 $v;/" "$d/ap68080_pkg.sv"; done
names=$(cat "$d"/*.sv "$d"/*.v | sed -n 's/^\(module\|package\) \([a-z0-9_]*\).*/\2/p' | sort -u)      # all of them get the prefix n_
sed -i "$(sed 's/.*/s,\\b&\\b,n_&,g/' <<< "$names")" "$d"/*.sv "$d"/*.v
sed -i "/^\s*\`include/{s,\bn_,,g; s,\"gen/,\"$d/gen/,}" "$d"/*.sv "$d"/*.v            # (not in a file's name; and its own tables, not this core's)
sed "s/n_ap68080 net/n_ap68080 #($(grep -o '\.PIPES.*EXT_IDLE(EXT_IDLE))' syn/sim/ap68080_pair.sv | sed 's/[&/]/\\&/g') net/" syn/sim/ap68080_pair.sv > "$d/pair.sv"
export JOBS=${JOBS:-2} SRCS="$(tools/rtl_files.sh | tr '\n' ' ') $(cd "$o" && for f in $(tools/rtl_files.sh); do echo "$d/$(basename "$f")"; done | tr '\n' ' ') $d/pair.sv"
export INCS="-Irtl -Irtl/fpu -I$d" DEFS="$DEFS +define+NETLIST=other -Wno-IMPLICIT -Wno-UNOPTFLAT"
sim=$(tb/build_sim.sh) || { echo "SAME FAIL: no simulator"; exit 1; }
[ -z "$LOCKED" ] || tb/build_asm.sh t_irq_fuzz
rc=0
SIM=$sim tb/run_tests.sh "$@" | tee "$d/out.txt"; [ "${PIPESTATUS[0]}" = 0 ] || rc=1
for s in $LOCKED; do "$sim" +prog=tb/build/t_irq_fuzz.hex +wait=rand +irq=rand "+seed=$s" | grep -a "^PASS\|^FAIL\|^DIFF" | head -2; done | tee -a "$d/out.txt"
grep -q "FAIL\|DIFF" "$d/out.txt" && rc=1
grep " *PASS " "$d/out.txt" | grep -qv "/netlist" && { echo "a run without the other core"; rc=1; }
[ $rc = 0 ] && echo "SAME PASS $(grep -c "PASS .*cycles=" "$d/out.txt") runs" || { echo "SAME FAIL"; exit 1; }
