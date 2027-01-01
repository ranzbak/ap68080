#!/bin/bash
# Critic's check of rtl/ap68080_bf.sv (bf_tb.sv).  MUT=<sed>: a planted fault.  F=<another version>
cd "$(dirname "$0")"; B=../../build/f02_crit_bf; mkdir -p $B
sed -E "${MUT:-}" ${F:-../../rtl/ap68080_bf.sv} | sed 's/^\s*import ap68040_pkg::\*;//' > $B/bf.sv
verilator --binary --timing -O3 -j 2 -Wno-fatal -Wno-lint --top-module bf_tb --Mdir $B/o $B/bf.sv bf_tb.sv > $B/log 2>&1 || { tail $B/log; exit 1; }
$B/o/Vbf_tb +n=${N:-2000000} +verilator+seed+${SEED:-1} | grep -v "^- "
