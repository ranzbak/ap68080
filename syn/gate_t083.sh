#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T083 on the VM: the core alone, two pipes, at 8.815 ns, without and with EXT_WRITER.  Needs 8 cores and 28 GB, about an hour.
#   ext0_114  EXT_WRITER=0      ext1_114  EXT_WRITER=1
# Exit 1 if a fit or a check fails, if WNS is under +0.2 ns, or if EXT_WRITER=1 has more than 300 LUTs more.  Without it the core should be what main gives (T081's gate: 29,207 LUTs, +0.276 ns): printed, for main
# has gone on since.
# Printed for a look: among the 400 worst paths what T083 made or made longer: the tags' write port (twe, twa, twd, from dp), copyback's reset (dc_cb, from wt), why a load is issued again (c3, from the
# unit's address), the interrupt into the state machine of the cache (ks, kcut) and into the fault of a store (c_flt, c_ag).  Wanted: 9 levels or fewer.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
own="dcache/(ks|kn|kcut|kx|c3|m3|wt|xok|xrun|xt3|xte|xtw|xsb|cnt|dp|dp_set|fl_kill|x0|x1|ln0|ln1|fl_q)_reg|g_ext|[.]tag/|dc_cb_reg|commit/(c_flt|c_ag|x_un)_reg"
THREADS=4 THROUGH="*g_ext.*" syn/ooc.sh ext1_114 ap68080 8.815 PIPES=2 FUSE=1 EXT_WRITER=1 &
THREADS=4 syn/ooc.sh ext0_114 ap68080 8.815 PIPES=2 FUSE=1 EXT_WRITER=0 &
wait
rc=0
luts() { awk -F'|' '$2 ~ /^ *Slice LUTs/ && !n {n = $3 + 0} END {print n + 0}' "build/syn/$1/util.rpt"; }
for t in ext0_114 ext1_114; do
	awk -v w="$(sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$t/result.txt" 2>/dev/null)" -v t=$t \
		'BEGIN {ok = w != "" && w >= 0.2; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	syn/check_log.sh build/syn/$t/vivado.log || rc=1
	[ -s build/syn/$t/paths.txt ] || { echo "$t: no paths.txt"; rc=1; continue; }
	echo "-- $t, paths of T083 among the 400 worst: slack, levels, routing / delay, from, to"
	awk -v own="$own" '$4 ~ own || $5 ~ own' build/syn/$t/paths.txt | head -15
done
grep -E 'Synth 8-7129\] Port (ext_(stb|busy|ln\[|addr\[)|irq |dw_busy ).* in module ap68080' build/syn/ext1_114/vivado.log && { echo "ext1_114: a port of T083 leads nowhere"; rc=1; }
a=$(luts ext0_114) b=$(luts ext1_114)
echo "LUTs: $a without EXT_WRITER, $b with it: $((b - a)) more (limit 300)"
[ "$a" -gt 0 ] && [ "$b" -gt 0 ] && [ $((b - a)) -le 300 ] || rc=1
r=$(command ls build/syn/ext1_114/through_*.rpt 2>/dev/null | head -1)
grep -q 'Logic Levels' "$r" 2>/dev/null || { echo "ext1_114: no path through g_ext: is the logic there?"; rc=1; }
awk '/^Slack/ {s = $4} /Source:/ {a = $2} /Destination:/ {b = $2} /Logic Levels:/ {print "through g_ext: slack " s ", " $3 " levels, " a " to " b}' "$r"
for t in ext0_114 ext1_114; do
	echo "== $t: $(cat build/syn/$t/result.txt 2>/dev/null || echo FAILED)"
	grep -E '^\| (Slice LUTs|Slice|Block RAM Tile|DSPs|  LUT as|CARRY4) ' build/syn/$t/util.rpt | tr -s ' '
	grep -E 'dcache|commit' build/syn/$t/hier.rpt | cut -c1-170
	echo "-- the ten worst end points"
	head -10 build/syn/$t/paths.txt
	echo "-- 400 end points by register: worst slack, how many, from, to"
	sed -E 's/\[[0-9]+\]/[]/g; s/_reg[^ ]*//g; s/_rep[^ ]*//g' build/syn/$t/paths.txt |
		awk '{k = $4 " -> " $5; n[k]++; if (!(k in s) || $1 < s[k]) s[k] = $1} END {for (k in n) print s[k], n[k], k}' | sort -g | head -30
done
[ $rc = 0 ] && echo "GATE T083 PASS" || echo "GATE T083 FAIL"
exit $rc
