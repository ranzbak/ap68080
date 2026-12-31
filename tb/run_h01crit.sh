#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# The adversary of the map of marked blocks (tb/unit/tb_h01crit.sv, T086): its findings at many timings, and random programs.
# Usage: [PART=dir|rnd|all] [FIRST=1] [LAST=300] [JOBS=2] tb/run_h01crit.sh [NAME=value ...]     PART: the findings only, the random seeds only
# Prints how many runs passed and those that did not; last line H01CRIT PASS or H01CRIT FAIL.  Run it after every change of the push or of g_map.
cd "$(dirname "$0")/.." || exit 1
l=$(tb/run_unit.sh h01crit +seeds=0 "$@" | tail -1); [[ $l == PASS* ]] || { echo "$l"; echo "H01CRIT FAIL"; exit 1; }
g=$(printf '_%s' "$@"); [ $# -gt 0 ] || g=
d=build/unit/$(hostname)/h01crit$g; export B=$d/Vtb_h01crit
t() { echo "$*: $("$B" "$@" | grep -a '^FAIL\|^PASS' | cut -c1-200 | head -1)"; }; export -f t
{
case ${PART:-all} in all|dir)
	for g in "" " +gate" " +fastlen"; do for k in 0 1; do for n in 0 1 2 3 4 5 6 7 8 10 12 14 16 18 20 22 24 28 32 40 48 64 100 200 400 800 1600; do for s in 8 9 10; do
		echo "+case=1 +kept=$k +nop=$n +first=$s +seeds=1$g"; done; done; done; done
	for s in 1 2 3 4 5 6 7 8 9 10 11 12; do for n in 0 1 2; do echo "+case=2 +aim +nop=$n +first=$s +seeds=1"; done; done
	for n in 5 50 100 150 200 250 300 350 400 450; do echo "+case=4 +nop=$n +first=9 +seeds=1 +irqp=999999999"; done
	for k in 0 1 2 3 4 5 6; do for n in $(seq 10 10 400) 500 700 1000 1500 2000 3000 4000 6000 $(seq 7000 500 16000); do echo "+case=5 +kept=$k +nop=$n +first=9 +seeds=1"; done; done
	for f in $(seq 595 650); do echo "+case=7 +fill=$f +first=9 +seeds=1 +irqp=999999999"; done
	for f in "" +fastlen; do echo "+case=6 +first=9 +seeds=1 +irqp=999999999 $f"; done
	for i in 700 1000 1500 2500 4000 6000 8000; do for f in 25 50 100; do echo "+case=3 +lim=1500000 +first=11 +seeds=1 +irqp=$i +fill=$f"; done; done;;
esac
case ${PART:-all} in all|rnd) for s in $(seq "${FIRST:-1}" 10 "${LAST:-300}"); do echo "+first=$s +seeds=10"; done;; esac
} | xargs -d '\n' -P "${JOBS:-2}" -I{} bash -c 't {}' > "$d/crit.txt" 2>&1
echo "$(grep -c ': PASS' "$d/crit.txt") runs passed"
grep -v ': PASS' "$d/crit.txt" | sort | head -30
grep -q ': PASS' "$d/crit.txt" && ! grep -qv ': PASS' "$d/crit.txt" && echo "H01CRIT PASS" || { echo "H01CRIT FAIL"; exit 1; }
