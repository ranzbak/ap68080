#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Does the core as convert.py writes it for Quartus still do the same?  All programs of tb/run_tests.sh (or those named) on both,
# every result line with its clock count must be equal.  JOBS=<n> simulations in parallel (2).  Needs VASM.
#   hzsim.sh run $PWD . -- env VASM=/root/tools/vasmm68k_mot JOBS=6 bash syn/quartus/same.sh
cd "$(dirname "$0")/../.." || exit 1
d=build/quartus/same; mkdir -p $d/rtl
tb/run_tests.sh "$@" > $d/rtl.txt || { tail -5 $d/rtl.txt; echo "SAME FAIL: the core itself"; exit 1; }
for f in $(tools/rtl_files.sh); do
	python3 syn/quartus/convert.py "$f" "$d/rtl/${f##*/}" || exit 1
	srcs+=" $d/rtl/${f##*/}"
done
SIM=$(SRCS=$srcs INCS="-Irtl -Irtl/fpu" tb/build_sim.sh) || exit 1
SIM=$SIM tb/run_tests.sh "$@" > $d/converted.txt
diff $d/rtl.txt $d/converted.txt || { echo "SAME FAIL"; exit 1; }
echo "SAME PASS: $(grep -c ' PASS ' $d/rtl.txt) runs, $(diff -rq rtl $d/rtl | grep -c ' differ$') files rewritten"
