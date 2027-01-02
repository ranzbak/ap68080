#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Random programs with the 128-bit AMMX (tb/tools/gen_v128.py rand), each in the memory mode of its seed.
# Usage: tb/run_v128.sh [first seed] [count] [+plusarg ...]     JOBS=<n> (2).  DEFS, SIM: see run_tests.sh.  REF=1: on the reference model.  LOCK=1: in lock step with it.  GEN=mix: gen_v128.py mix.  GEN=two: gen_v128two.py all, seeds 0 to 119 are the whole product.  GEN=two64: all64, 0 to 39, also without AMMX128.  GEN=twotex: TEX and REX, 0 to 15.
# GEN=card: gen_v128card.py, stores that go out as blocks; with CARD="10000000 1000C020" and +define+CARD=1 in DEFS into the board of the graphics card.
#   GEN=vflt: gen_vflt.py, each case again with bus errors, interrupts and trace; in lock step only without the bus errors, with +cap=1.
# Last line: V128 PASS or V128 FAIL.  The program of a seed that fails stays: build/v128/t_<GEN><seed>.s.
set -e
cd "$(dirname "$0")/.."
first=1 count=40 n=0 plus=()
for a; do case $a in +*) plus+=("$a");; *) if [ $n = 0 ]; then first=$a; else count=$a; fi; n=1;; esac; done
export VASM=${VASM:-/opt/amiga-cc/vbcc/bin/vasmm68k_mot} GEN=${GEN:-rand} D=build/v128 REF LOCK CARD
mkdir -p $D
if [ -n "$REF" ]; then make -s -f ref/Makefile; else export SIM=${SIM:-$(tb/build_sim.sh)}; fi
out=$(seq "$first" $((first + count - 1)) | xargs -P "${JOBS:-2}" -I{} bash -c 's=$1; shift; f=$D/t_$GEN$s
	M=("+wait=0" "+wait=rand" "+wait=rand +noburst +slowack=6" "+wait=1 +snoop=40")
	{ case $GEN in two) python3 tb/tools/gen_v128two.py all $s 120;; two64) python3 tb/tools/gen_v128two.py all64 $s 40;; twotex) python3 tb/tools/gen_v128two.py alltex $s 16;; card) python3 tb/tools/gen_v128card.py $s 150 $CARD;; vflt) python3 tb/tools/gen_vflt.py $s;; *) python3 tb/tools/gen_v128.py $GEN $s;; esac; } > $f.s && $VASM -quiet -Itb/asm -Fbin -m68040 -no-opt -o $f.bin $f.s >&2 && python3 tb/bin2hex.py $f.bin $f.hex || { echo "seed $s FAIL: no program"; exit; }
	if [ -n "$REF" ]; then r=$(build/ref/ref_main $f.hex x080 ammx128 | tail -1)
	else r=$($SIM +prog=$f.hex +timeout=60000000 ${M[s / 4 % 4]} +seed=$s "$@" 2>&1 | grep -aE "^(PASS|FAIL|LOCK FAIL)" | sort | head -1); fi
	echo "seed $s ${r:-FAIL: no result}"
	[[ $r != PASS* ]] || rm -f $f.*' _ {} "${plus[@]}")
sort -V <<< "$out"
if grep -q FAIL <<< "$out"; then echo "V128 FAIL"; exit 1; fi
echo "V128 PASS"
