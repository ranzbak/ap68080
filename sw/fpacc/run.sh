#!/bin/bash
# T027, T071: the functions of 68040.library's FPSP in the reference model: with 64 mantissa bits, with 53 (which must
# fail: that is the fault), and with 53 after sw/fixfpsp/FixFPSP has run there (which must pass).  And what FixFPSP says and does.
# First FSIN, FCOS, FSINCOS and FTAN of the core (T072) in the model, for which no library is needed; SIM=<simulator built with
# +define+FTRANS_HW=1>: on the core, too, bit for bit the same.
# Usage: sw/fpacc/run.sh [calls per group, default 400] [tools/fpacc_ref.py run's options, e.g. --only fsin,ftan]
# Prints SKIPPED (exit code 77) without the library ($LIB68040: 46.3, 40.2 or 37.30).  Logs: build/fpacc/.  Takes 25 s with 400.
set -e
cd "$(dirname "$0")/../.."
n=${1:-400}
shift || true
mkdir -p build/fpacc
export VASM=${VASM:-/opt/amiga-cc/vbcc/bin/vasmm68k_mot}
make -s -f ref/Makefile build/ref/ref_main
make -s -C sw/fixfpsp
$VASM -quiet -Fbin -m68040 -no-opt -o build/fpacc/fpacc.bin sw/fpacc/fpacc.s
python3 tools/fpacc_ref.py run --hw --n "$n" --save build/fpacc/hw.csv
if [ -n "$SIM" ]; then
	python3 tools/fpacc_ref.py run --hw --n "$n" --sim "$SIM" --save build/fpacc/hw_sim.csv
	cmp <(cut -d';' -f1-7 build/fpacc/hw.csv) <(cut -d';' -f1-7 build/fpacc/hw_sim.csv) || { echo "FPACC RUN FAIL: core and model differ"; exit 1; }
fi
python3 tools/fpacc_ref.py startup || exit
python3 tools/fpacc_ref.py plant
python3 tools/fpacc_ref.py tool
bad=0
leg() {		# expected exit code, log, options
	local want=$1 log=build/fpacc/$2.txt rc=0
	shift 2
	python3 tools/fpacc_ref.py run "$@" > "$log" || rc=$?
	cat "$log"
	[ $rc = "$want" ] || { echo "UNEXPECTED: exit code $rc, not $want, for $*"; bad=1; }
}
leg 0 64 --bits 64 --n "$n" "$@"
leg 1 53 --bits 53 --n "$n" "$@"
leg 0 53_fixed --bits 53 --n "$n" --fix "$@"
[ $bad = 0 ] && echo "FPACC RUN PASS" || echo "FPACC RUN FAIL"
exit $bad
