#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T026 on the VM: the fits of the 53-bit FPU side by side, then the log scans and one line per fit.
#   fpu53        the bare unit: only its register-to-register paths are timed
#   fpu53_sh     in its shell of registers (syn/fpu53_sh.sv): the paths from the command and to pdone and okv_next too
#   fpu53_dense  the shell squeezed into a region 90 % full, as in the real device
#   fpu53_73     the shell asked for 7.3 ns: how fast it is when the tool must try
#   fpu_old      the 80-bit unit at the same period, for comparison
# LONG=<seeds> also runs tb_fpu53 with that many seeds of 1,000,000 commands, 4 at a time (default 40; 0 none).
cd "$(dirname "$0")/.." || exit 1
export THREADS=2
syn/ooc.sh fpu53     ap68080_fpu 8.815 &
syn/ooc.sh fpu53_sh  fpu53_sh    8.815 &
DENSE=0.9 syn/ooc.sh fpu53_dense fpu53_sh 8.815 &
syn/ooc.sh fpu53_73  fpu53_sh    7.300 &
syn/ooc.sh fpu_old   ap040_fpu   8.815 &
if [ "${LONG:-40}" -gt 0 ]; then
	tb/run_unit.sh fpu53 +n=1000 > /dev/null          # build once
	seq 101 $((100 + ${LONG:-40})) | xargs -P 4 -I{} sh -c 'tb/run_unit.sh fpu53 +notiming +seed={} +n=1000000 | tail -3 | sed "s/^/seed {}: /"' > build/long.txt &
fi
wait
[ -f build/long.txt ] && { echo "long run: $(grep -c PASS build/long.txt) seeds of ${LONG:-40} pass"; grep -v PASS build/long.txt; }
for f in fpu53 fpu53_sh; do syn/check_log.sh build/syn/$f/vivado.log; done
for f in fpu53 fpu53_sh fpu53_dense fpu53_73 fpu_old; do echo "$f: $(cat build/syn/$f/result.txt 2>/dev/null || echo FAILED)"; done
for f in fpu53 fpu53_sh fpu53_dense; do
	echo "== $f, the 20 worst end points"
	awk '/^Slack/ {s=$4} /Source:/ {a=$2} /Destination:/ {b=$2} /Logic Levels:/ {print s, "levels", $3, a, "->", b}' build/syn/$f/top20.rpt
done
