#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Task T086 (H01 of the superproject) on the VM: the core alone, two pipes, EXT_WRITER=1 EXT_SCREEN=1, at 8.815 ns, without and with EXT_MAP.  Needs 8 cores and 28 GB, about an hour.
#   map0_114  EXT_MAP=0      map1_114  EXT_MAP=1
# Exit 1 if a fit or a check of the log fails, if WNS is under +0.2 ns, or if EXT_MAP has more than 250 LUTs or more than half a block RAM more.
# Printed for a look: the worst path through g_map.  The ones to watch: the map's output to the store buffer's "copyback" bit (beside the tag compare), and the reason why a store is
# issued again (address bytes in DC2, 5 to 6 LUTs).
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-10800}
THREADS=4 THROUGH="*g_map.*" syn/ooc.sh map1_114 ap68080 8.815 PIPES=2 FUSE=1 EXT_WRITER=1 EXT_SCREEN=1 EXT_MAP=1 &
THREADS=4 syn/ooc.sh map0_114 ap68080 8.815 PIPES=2 FUSE=1 EXT_WRITER=1 EXT_SCREEN=1 EXT_MAP=0 &
wait
rc=0
luts() { awk -F'|' '$2 ~ /^ *Slice LUTs/ && !n {n = $3 + 0} END {print n + 0}' "build/syn/$1/util.rpt"; }
for t in map0_114 map1_114; do
	awk -v w="$(sed -n 's/.*WNS \(-\{0,1\}[0-9.]*\).*/\1/p' "build/syn/$t/result.txt" 2>/dev/null)" -v t=$t \
		'BEGIN {ok = w != "" && w >= 0.2; printf "%s: WNS %s at 8.815 ns: %s\n", t, w == "" ? "none" : w, ok ? "OK" : "TOO SLOW"; exit !ok}' || rc=1
	syn/check_log.sh build/syn/$t/vivado.log || rc=1
	echo "-- $t, the ten worst end points"; head -10 build/syn/$t/paths.txt || rc=1
done
grep -E 'Synth 8-7129\] Port (ext_card|scr_all|scr_n).* in module ap68080' build/syn/map1_114/vivado.log && { echo "map1_114: an input leads nowhere"; rc=1; }
a=$(luts map0_114) b=$(luts map1_114)
echo "LUTs: $a without EXT_MAP, $b with it: $((b - a)) more (limit 250)"
[ "$a" -gt 0 ] && [ "$b" -gt 0 ] && [ $((b - a)) -le 250 ] || rc=1
bram() { awk -F'|' '$2 ~ /^ *Block RAM Tile/ && !n {n = $3} END {print n + 0}' "build/syn/$1/util.rpt"; }
awk -v a="$(bram map0_114)" -v b="$(bram map1_114)" 'BEGIN {print "block RAM: " a " without EXT_MAP, " b " with it (limit 0.5 more)"; exit !(a > 0 && b - a <= 0.5)}' || rc=1
r=$(command ls build/syn/map1_114/through_*.rpt 2>/dev/null | head -1)
grep -q 'Logic Levels' "$r" 2>/dev/null || { echo "map1_114: no path through g_map: is the logic there?"; rc=1; }
awk '/^Slack/ {s = $4} /Source:/ {a = $2} /Destination:/ {b = $2} /Logic Levels:/ {print "through g_map: slack " s ", " $3 " levels, " a " to " b}' "$r"
[ $rc = 0 ] && echo "GATE T086 PASS" || echo "GATE T086 FAIL"
exit $rc
