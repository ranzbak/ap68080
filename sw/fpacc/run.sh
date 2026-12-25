#!/bin/bash
# T027: the functions of 68040.library's FPSP in the reference model, with 64 and with 53 mantissa bits.
# Usage: sw/fpacc/run.sh [calls per group, default 400] [tools/fpacc_ref.py run's options, e.g. --only fsin,ftan]
# Prints SKIPPED (exit code 77) without the library ($LIB68040).  Logs: build/fpacc/.  Takes 15 s with 400.
set -e
cd "$(dirname "$0")/../.."
n=${1:-400}
shift || true
mkdir -p build/fpacc
make -s -f ref/Makefile build/ref/ref_main
${VASM:-/opt/amiga-cc/vbcc/bin/vasmm68k_mot} -quiet -Fbin -m68040 -no-opt -o build/fpacc/fpacc.bin sw/fpacc/fpacc.s
python3 tools/fpacc_ref.py startup || exit
python3 tools/fpacc_ref.py plant
for bits in 64 53; do
	python3 tools/fpacc_ref.py run --bits $bits --n "$n" "$@" > build/fpacc/$bits.txt && rc=0 || rc=$?
	cat build/fpacc/$bits.txt
	[ $rc -le 1 ] || exit $rc
done
