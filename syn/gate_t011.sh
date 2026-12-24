#!/bin/bash
# T011's fits and long bench runs, in parallel; run on the VM.  be_p1 is the gate (WNS >= +1.5 ns, <= 6,500 LUTs, <= 19 block RAM).
# be_p1_7315: the same against the period that margin means (8.815 - 1.5), because the tools stop when the goal is met.
# through_*.rpt in each result directory: the three worst paths of every unit.
cd "$(dirname "$0")/.."
export THROUGH="be/low* be/agen* be/dcache* be/exec* be/wb* be/biu*"
syn/ooc.sh be_p1      ap68080_backend_top 8.815 PIPES=1 &
syn/ooc.sh be_p2      ap68080_backend_top 8.815 PIPES=2 &
syn/ooc.sh be_p1_7315 ap68080_backend_top 7.315 PIPES=1 &
DENSE=0.9 syn/ooc.sh be_p1_d90 ap68080_backend_top 8.815 PIPES=1 &
tb/run_unit.sh backend +seeds=200 PIPES=1 &
tb/run_unit.sh backend +seeds=200 PIPES=2 &
wait
syn/check_log.sh build/syn/be_p1/vivado.log
syn/check_log.sh build/syn/be_p2/vivado.log
cat build/syn/be_p1/hier.rpt
