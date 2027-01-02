#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T082 on the VM: the core alone with two pipes at 8.815 ns, FPU_BANK=0 (as main), 1 (FP8 to FP31, two operands) and 2 (three operands too).
# Needs 12 cores and 42 GB, about an hour.  BANKS="0 1": not all of them.
# Exit 1 if a fit or a check fails, if WNS is under +0.2 ns, if FPU_BANK=0 has more than 150 LUTs more than main (29,207, T081), or another one more than 1,500 more than FPU_BANK=0.
# Printed for a look, no limit of their own: the worst path into each group of registers that T082 made or made longer, however good its slack.  fetch: the BANK prefix is found;
# decode: its fields (fb); agen: the compares of register numbers in RR (fd, fn, fnd) and what they hold back (f_hold's registers: v, rr); exec: the register of a store or a compare
# (cp2, cp3); fpif: the queue's numbers and the ready flags of the request (f_aok, f_bok); fpu: operand select and bypass (p1_a, p1_b), a store's register (st_q, c_a, st_nc), ready flags
# (fr_nice, okv), the write register (pend).  Wanted: 9 levels or fewer.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
export THROUGH="*fpif/f_aok_reg* *fpif/f_bok_reg* *fpif/f_dstr_reg* *fpif/f_resr_reg* *fpu/p1_am_reg* *fpu/p1_ae_reg* *fpu/pend_wa_reg* *fpu/st_nc_reg* *fpu/c_a_reg* *agen/fd_reg* *agen/fnd_reg*"
banks=${BANKS:-0 1 2}
for b in $banks; do THREADS=4 syn/ooc.sh bank${b}_114 ap68080 8.815 PIPES=2 FUSE=1 FPU_BANK=$b & done
wait
rc=0
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
luts() { awk -F'|' '$2 ~ /^ *Slice LUTs/ {print $3 + 0; exit}' "build/syn/$1/util.rpt" 2>/dev/null; }
own="fpif/(f_aok|f_bok|f_srcr|f_dstr|f_resr|f_bk|bsy)_reg|fpu/(p1_a|p1_b|p1_d|pend_wa|st_nc|st_q|c_a|c_az|fr_nice|fr_valid)|agen/(fd|fn|fnd|fs|ft)_reg|exec/(cp2|cp3|fst)_|_fb_|\[fb\]"
for b in $banks; do
	t=bank${b}_114
	awk -v w="$(wns $t)" -v t=$t 'BEGIN {ok = w != "" && w >= 0.2; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	syn/check_log.sh build/syn/$t/vivado.log || rc=1
	[ -s build/syn/$t/paths.txt ] || { echo "$t: no paths.txt"; rc=1; continue; }
	if [ $b = 0 ]; then was=29207 max=150; else was=$(luts bank0_114) max=1500; fi
	awk -v was="${was:-0}" -v max=$max -v n="$(luts $t)" -v t=$t 'BEGIN {ok = n && was && n <= was + max; printf "%s: %d LUTs, %+d against %d: %s\n", t, n, n - was, was, ok ? "OK" : "FAIL"; exit !ok}' || rc=1
	awk -v t=$t -F'|' '$2 ~ /^ *g_fpu.fpif *$/ {printf "%s: the FPU with fpif has %d LUTs\n", t, $4}' build/syn/$t/hier.rpt
	for r in build/syn/$t/through_*.rpt; do
		grep -q 'Logic Levels' "$r" 2>/dev/null || continue
		awk -v r="$t ${r##*/}" '/^Slack/ {s = $4} /Source:/ {a = $2} /Destination:/ {b = $2} /Logic Levels:/ {print r ": slack " s ", " $3 " levels, " a " to " b}' "$r"
	done
	echo "-- $t, paths of T082 among the 400 worst: slack, levels, routing / delay, from, to"
	awk -v own="$own" '$4 ~ own || $5 ~ own' build/syn/$t/paths.txt | head -10
done
for b in $banks; do
	t=bank${b}_114
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs|  LUT as|CARRY4) ' build/syn/$t/util.rpt | tr -s ' '
	sed -n '/^| *Instance/,$p' build/syn/$t/hier.rpt | cut -c1-170
	echo "-- the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -30
done
[ $rc = 0 ] && echo "GATE T082 PASS" || echo "GATE T082 FAIL"
exit $rc
