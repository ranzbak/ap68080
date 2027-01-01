#!/bin/bash
# Verilate the program bench or the corpus bench and print the simulator's path (only that, on stdout).
# Usage: tb/build_sim.sh [tb_ap68080|tb_cputest]
# DEFS="+define+X080=0 ...": the core's options (tb_ap68080.sv); every set has its own build directory.
# SRCS="<files>": instead of rtl/ (tb/ref040/build.sh).  VJ=<n>: compile jobs (2).
# LOCK=1: with the reference model on the commit port (tb/run_lock.sh).
set -e
cd "$(dirname "$0")/.."
top=${1:-tb_ap68080}
d=obj/$(hostname)/$top${LOCK:+_lock}${SRCS:+_ref040}${DEFS//[^A-Za-z0-9_=]/}
lock=() std=
[ -n "$SRCS" ] || lock=("$PWD"/tb/frame_tap.sv)
[ -n "$LOCK" ] && std=-std=c++20 lock+=(+define+HI1=0 "$PWD"/tb/lock_tap.sv "$PWD"/tb/cov_tap.sv "$PWD"/tb/lockstep.cpp "$PWD"/ref/{ap68080_ref,ref_fpu}.cpp)
mkdir -p "$d"
(	flock 9
	verilator --binary --timing -j "${VJ:-2}" --build-jobs "${VJ:-2}" -O3 -CFLAGS "-O2 -march=native $std" \
		-Wno-fatal -Werror-PINMISSING -Werror-IMPLICIT -Werror-ALWCOMBORDER -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-UNUSEDSIGNAL -Wno-PINCONNECTEMPTY \
		--top-module "$top" --Mdir "$d" -o "$top" $DEFS ${INCS:--Irtl -Irtl/fpu} \
		${SRCS:-$(tools/rtl_files.sh)} "tb/$top.sv" "${lock[@]}" -y tb > "$d/build.log" 2>&1 || { tail -30 "$d/build.log" >&2; exit 1; }
) 9> "$d/lock"
echo "$PWD/$d/$top"
