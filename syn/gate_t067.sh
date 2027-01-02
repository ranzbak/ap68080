#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T067 on the VM: FDIV and FSQRT with 18 bits a step.  Needs 12 cores and 48 GB, about an hour.
#   fpu_128             first and by itself, minutes: the FPU in its shell of registers at 7.815 ns; if it fails, the others are not started
#   old_137, skel_137   the core with one pipe at 7.315 ns, before the task and now: what it costs
#   full_128            one pipe in a device filled like the final image (13 filler blocks), at 7.815 ns
#   skel2_113           two pipes, the core alone, at 8.815 ns
# Before: the RTL of main in front of the merge (it has T065) goes to obj/old (the VM's copy has no .git):
#   mkdir -p obj/old && git archive 7558935 | tar x -C obj/old
# Exit 1 if a fit or a check fails, if it costs more than 800 LUTs, one block RAM or 8 DSP blocks, if the full device does not
# reach 7.815 ns (+1.0 ns at 8.815 ns), or if the core with two pipes is slower than 8.815 ns.
cd "$(dirname "$0")/.." || exit 1
[ -d obj/old/rtl ] || { sed -n 8p "$0"; exit 1; }
export TMO=${TMO:-10800}
num() { sed -n "s/.* $2 \([0-9.]*\).*/\1/p" "build/syn/$1/result.txt" 2>/dev/null; }
wns() { sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$1/result.txt" 2>/dev/null; }
rm -f build/syn/fpu_128/result.txt
THREADS=8 syn/ooc.sh fpu_128 fpu53_sh 7.815
if ! awk -v w="$(wns fpu_128)" 'BEGIN {exit !(w != "" && w >= 0)}'; then
	echo "-- fpu_128, the ten worst end points: slack, levels, routing / delay, from, to"
	head -10 build/syn/fpu_128/paths.txt
	echo "GATE T067 FAIL: the FPU alone is too slow"; exit 1
fi
THREADS=3 obj/old/syn/ooc.sh old_137 ap68080 7.315 PIPES=1 &
THREADS=3 syn/ooc.sh skel_137 ap68080 7.315 PIPES=1 &
THREADS=3 syn/ooc.sh full_128 full 7.815 PIPES=1 NF=13 &
THREADS=3 syn/ooc.sh skel2_113 ap68080 8.815 PIPES=2 &
wait
rc=0
mkdir -p build/syn/old_137 && cp obj/old/build/syn/old_137/*.{txt,rpt} build/syn/old_137/
n=$(grep -cE '^\| +g_f\[[0-9]+\]\.f ' build/syn/full_128/hier.rpt); l=$(num full_128 LUT)
echo "full_128: $n filler blocks in hier.rpt, ${l:-no} LUTs"
[ "$n" = 13 ] && [ "${l:-0}" -ge 38000 ] || { echo "NOT FULL"; rc=1; }
for k in LUT:-9999:800 BRAM:1:1 DSP:0:8 FF:-9999:9999; do
	IFS=: read -r u lo hi <<< "$k"
	awk -v u=$u -v a="$(num old_137 $u)" -v b="$(num skel_137 $u)" -v lo=$lo -v hi=$hi 'BEGIN {ok = a != "" && b != "" && b - a >= lo && b - a <= hi
		printf "%s: %s, before %s: %+g: %s\n", u, b, a, b - a, ok ? "OK" : "FAIL"; exit !ok}' || rc=1
done
for t in old_137:7.315:8.815 skel_137:7.315:7.815 full_128:7.815:7.815 skel2_113:8.815:8.815; do
	IFS=: read -r n p r <<< "$t"
	awk -v w="$(wns $n)" -v n=$n -v p=$p -v r=$r 'BEGIN {ok = w != "" && p - w <= r
		printf "%s: WNS %s at %s ns: reaches %.2f ns; %.2f ns left at 8.815 (wanted: %.2f): %s\n", n, w == "" ? "none" : w, p, p - w, 8.815 - p + w, 8.815 - r, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
done
syn/check_log.sh build/syn/skel_137/vivado.log || rc=1
grep -E 'fdiv.*(DSP|RAM|ROM)|dsp48.*fdiv' build/syn/skel_137/vivado.log | head -20
echo "== the FPU's modules"
for t in old_137 skel_137; do grep -E 'Instance|g_fpu|fpif|fdiv|agen|units ' build/syn/$t/hier.rpt | cut -c1-170; done
for t in old_137 skel_137 full_128 skel2_113; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	echo "-- the ten worst end points: slack, levels (carry blocks count), routing / delay, from, to"
	head -10 build/syn/$t/paths.txt
	echo "-- paths that T067 made longer or added: worst slack, levels, routing / delay, from, to"
	# the unit; mantissas to its table and products; the last bit's borrow; what S_INJ loads; the queue's end to RR; replay to fp_odd
	for e in 'fdiv' 'p1_[ab]m_reg.*fdiv' 'fdiv.*fdiv' 'p3_nm_reg' 'p2_bm_reg\|p2_bg_reg' 'jam_rr_reg/D' 'jam_rr_reg/C\|jam_rr_reg/.*agen' 'fp_odd_reg/D' 'fp_odd_reg.*agen' 'agen/fl_reg' 'g_fpu'; do
		echo "$e: $(grep -- "$e" build/syn/$t/paths.txt | sort -g | head -1)"
	done
	echo "-- 400 end points by register: how many, worst slack, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -20
done
if head -10 build/syn/full_128/paths.txt | grep -E 'fdiv|jam_rr|fp_odd|p3_nm'; then echo "T067 AMONG THE TEN WORST"; rc=1; fi
[ $rc = 0 ] && echo "GATE T067 PASS" || echo "GATE T067 FAIL"
exit $rc
