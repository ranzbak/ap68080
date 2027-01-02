#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# tb/build_sim.sh with the AP68040 as the core, its MMU registers forced to the EC040 behaviour of doc/ISA.md
# section 4: writes to TC, URP, SRP and MMUSR and PTEST's result do nothing.  Prints the simulator's path:
#   SIM=$(tb/ref040/build.sh) tb/run_tests.sh ...
#   CPUTEST_SIM=$(tb/ref040/build.sh tb_cputest) tb/run_cputest.py ...
# AP040=<AP68040 tree> BRIDGE=<ap68040_minimig.sv> (read only); MMU=1 leaves the MMU registers alone.
set -e
cd "$(dirname "$0")/../.."
AP040=${AP040:-../AP68040-queue12}
BRIDGE=${BRIDGE:-../MinimigAGA_TC64/rtl/soc/ap68040_minimig.sv}
b=build/ref040${MMU:+_mmu}; mkdir -p "$b"
r=$AP040/rtl
if [ -z "$MMU" ]; then
	sed -E 's,^(\s*8.h(03|15|16|17): *)(tc_r|mmusr_r|urp_r|srp_r) *<=.*,\1;,; s,^(\s*)if \(wb_u.cond == 4.d5\) mmusr_r <= mt_mmusr;,\1,' \
		"$r/ap68040_backend.sv" > "$b/new.sv"
	[ "$(diff "$r/ap68040_backend.sv" "$b/new.sv" | grep -c '^>')" = 5 ] || { echo "ref040: the MMU register lines moved" >&2; exit 1; }
else
	cp "$r/ap68040_backend.sv" "$b/new.sv"
fi
cmp -s "$b/new.sv" "$b/ap68040_backend.sv" || mv "$b/new.sv" "$b/ap68040_backend.sv"
f="$r/ap68040_pkg.sv $r/gen/ap68040_upkg.sv"
for m in "$r"/*.sv; do case $m in */ap68040_pkg.sv|*/ap68040_backend.sv) ;; *) f="$f $m";; esac; done
SRCS="$f $r/fpu/ap040_fpu.v $b/ap68040_backend.sv $BRIDGE tb/ref040/ap68080.sv" INCS="-I$r -I$r/fpu" \
	DEFS="$DEFS +define+X080=0${MMU:+ +define+REF_MMU}" exec tb/build_sim.sh "$@"
