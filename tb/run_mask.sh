#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# A data register that AMMX makes and one of the next four instructions uses (STOREMask's mask, STOREM's, VMOVE's count, MOVE, SPLAT): 13,020 combinations (tb/tools/gen_mask.py).
# DEFS, SIM: see run_tests.sh; needs LSW=16 and AMMX128=1.  The combinations that fail are named.  Last line: MASK PASS or MASK FAIL.
cd "$(dirname "$0")/.." || exit 1
d=build/mask; mkdir -p $d; f=$d/t_mask
python3 -I tb/tools/gen_mask.py $f.s > $d/n && ${VASM:-/opt/amiga-cc/vbcc/bin/vasmm68k_mot} -quiet -Fbin -m68040 -no-opt -o $f.bin $f.s && python3 tb/bin2hex.py $f.bin $f.hex || { echo "MASK FAIL: no program"; exit 1; }
SIM=${SIM:-$(tb/build_sim.sh)}; ok=1
for m in "+wait=0" "+wait=rand"; do
	"$SIM" +prog=$f.hex +timeout=20000000 $m > $d/log 2>&1
	grep -aq "^PASS" $d/log || { ok=0; grep -a "^FAIL" $d/log | head -1; }
	for x in $(sed -n 's/^ *log \([0-9a-f]*\).*/\1/p' $d/log | head -200); do ok=0; sed -n "$((16#$x))p" $f.s.names; done
done
[ $ok = 1 ] && echo "MASK PASS: $(cat $d/n) combinations" || { echo "MASK FAIL"; exit 1; }
