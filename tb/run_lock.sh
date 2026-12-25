#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# A program on the core in lock step with the reference model: tb/lockstep.cpp compares every commit.
# Usage: tb/run_lock.sh <program> [+self] [+corrupt=reg|wide|sr|pc|stdata|staddr|fp] [+corrupt_at=<commit>] [+plusarg ...]
# +self: the model against itself (+x080=0: without the 68080 part, for t_fpu), no simulator (this is the only mode while rtl/ap68080.sv does not exist).
# CORE=<directory>: another checkout's rtl/ and programs.  Last line: LOCK PASS ... or LOCK FAIL ...
set -e
cd "$(dirname "$0")/.."
[ $# -gt 0 ] || { echo "usage: tb/run_lock.sh <program> [+self] [+plusarg ...]" >&2; exit 2; }
core=${CORE:-.} prog=$1; shift
"$core/tb/build_asm.sh" "$prog" >&2
hex=$core/tb/build/$prog.hex
if [[ " $* " == *" +self "* || ! -f $core/rtl/ap68080.sv ]]; then
	[[ " $* " == *" +self "* ]] || echo "no rtl/ap68080.sv: THE MODEL AGAINST ITSELF, not the core" 
	make -s -f ref/Makefile build/ref/lock_self
	cmd=(build/ref/lock_self "+prog=$hex" "$@")
else
	[ "$core" = . ] || export SRCS="$("$core/tools/rtl_files.sh" | tr '\n' ' ' | sed "s#rtl/#$core/rtl/#g")" INCS="-I$core/rtl -I$core/rtl/fpu"
	sim=$(LOCK=1 tb/build_sim.sh)
	cmd=("$sim" "+prog=$hex" +timeout=8000000 "$@")
fi
out=$("${cmd[@]}" 2>&1) || true
grep -v '^- ' <<< "$out" | grep -v '^LOCK FAIL\|^LOCK PASS' || true
# the summary last; a program that fails its own checks is no pass either
if grep -q '^LOCK PASS' <<< "$out" && grep -q '^PASS' <<< "$out"; then grep '^LOCK PASS' <<< "$out"
else grep '^LOCK' <<< "$out" | tail -1 | sed 's/^LOCK PASS/LOCK FAIL: the program failed, but in step:/' | grep . || echo "LOCK FAIL: no result"; exit 1; fi
