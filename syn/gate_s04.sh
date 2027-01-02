#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task S04 on the VM: the core alone, two pipes, EXT_WRITER=1, at 8.815 ns, without and with EXT_SCREEN.  Needs 8 cores and 28 GB, about an hour.
#   scr0_114  EXT_SCREEN=0      scr1_114  EXT_SCREEN=1
# Exit 1 if a fit or a check of the log fails, if WNS is under +0.2 ns, or if EXT_SCREEN has more than 60 LUTs more.
# Printed for a look: the worst path through g_scr (the bytes of a store's address to the reason why it is issued again, and its value in WB to the start of the push).  Wanted: 9 levels or fewer.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
THREADS=4 THROUGH="*g_scr.*" syn/ooc.sh scr1_114 ap68080 8.815 PIPES=2 FUSE=1 EXT_WRITER=1 EXT_SCREEN=1 &
THREADS=4 syn/ooc.sh scr0_114 ap68080 8.815 PIPES=2 FUSE=1 EXT_WRITER=1 EXT_SCREEN=0 &
wait
rc=0
luts() { awk -F'|' '$2 ~ /^ *Slice LUTs/ && !n {n = $3 + 0} END {print n + 0}' "build/syn/$1/util.rpt"; }
for t in scr0_114 scr1_114; do
	awk -v w="$(sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$t/result.txt" 2>/dev/null)" -v t=$t \
		'BEGIN {ok = w != "" && w >= 0.2; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	syn/check_log.sh build/syn/$t/vivado.log || rc=1
	echo "-- $t, the ten worst end points"; head -10 build/syn/$t/paths.txt || rc=1
done
grep -E 'Synth 8-7129\] Port ext_scr.* in module ap68080' build/syn/scr1_114/vivado.log && { echo "scr1_114: ext_scr leads nowhere"; rc=1; }
a=$(luts scr0_114) b=$(luts scr1_114)
echo "LUTs: $a without EXT_SCREEN, $b with it: $((b - a)) more (limit 60)"
[ "$a" -gt 0 ] && [ "$b" -gt 0 ] && [ $((b - a)) -le 60 ] || rc=1
r=$(command ls build/syn/scr1_114/through_*.rpt 2>/dev/null | head -1)
grep -q 'Logic Levels' "$r" 2>/dev/null || { echo "scr1_114: no path through g_scr: is the logic there?"; rc=1; }
awk '/^Slack/ {s = $4} /Source:/ {a = $2} /Destination:/ {b = $2} /Logic Levels:/ {print "through g_scr: slack " s ", " $3 " levels, " a " to " b}' "$r"
[ $rc = 0 ] && echo "GATE S04 PASS" || echo "GATE S04 FAIL"
exit $rc
