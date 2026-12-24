#!/bin/bash
# Verilate the program bench or the corpus bench and print the simulator's path (only that, on stdout).
# Usage: tb/build_sim.sh [tb_ap68080|tb_cputest]
# DEFS="+define+X080=0 ...": the core's options (tb_ap68080.sv); every set has its own build directory.
# SRCS="<files>": instead of rtl/ (tb/ref040/build.sh).  VJ=<n>: compile jobs (2).
set -e
cd "$(dirname "$0")/.."
top=${1:-tb_ap68080}
d=obj/$(hostname)/$top${SRCS:+_ref040}${DEFS//[^A-Za-z0-9_=]/}
mkdir -p "$d"
(	flock 9
	verilator --binary --timing -j "${VJ:-2}" --build-jobs "${VJ:-2}" -O3 -CFLAGS "-O2 -march=native" \
		-Wno-fatal -Werror-PINMISSING -Werror-IMPLICIT -Werror-ALWCOMBORDER -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-UNUSEDSIGNAL -Wno-PINCONNECTEMPTY \
		--top-module "$top" --Mdir "$d" -o "$top" $DEFS ${INCS:--Irtl -Irtl/fpu} \
		${SRCS:-$(tools/rtl_files.sh)} "tb/$top.sv" -y tb > "$d/build.log" 2>&1 || { tail -30 "$d/build.log" >&2; exit 1; }
) 9> "$d/lock"
echo "$PWD/$d/$top"
