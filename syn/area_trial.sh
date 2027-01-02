#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# What area synthesis of single units saves and costs in time: the core alone with two pipes, opt_design as in the image.
#   area_0    nothing    area_all  FPU, AMMX, bit fields, divide    area_most  the same without the FPU
# Needs 6 cores, about an hour.  Exit 1 if a fit fails or a unit named did not get the property.
cd "$(dirname "$0")/.." || exit 1
export TMO=${TMO:-9000} OPT_DIRECTIVE=ExploreArea
u=backend/g_units.units
most="$u/g_am.ammx $u/bf $u/md"     # not the slow ALU (400 LUTs): get_cells does not find it before synthesis
want() { [[ " ${FITS:-area_0 area_all area_most} " == *" $1 "* ]]; }
want area_0 && syn/ooc.sh area_0 ap68080 8.815 PIPES=2 FUSE=1 &
want area_all && AREA="$u/g_fpu.fpif/fpu $most" syn/ooc.sh area_all ap68080 8.815 PIPES=2 FUSE=1 &
want area_most && AREA="$most" syn/ooc.sh area_most ap68080 8.815 PIPES=2 FUSE=1 &
wait
rc=0
for t in ${FITS:-area_0 area_all area_most}; do
	d=build/syn/$t; [ -s $d/result.txt ] || { rc=1; continue; }
	n=$(cat $d/area.xdc 2>/dev/null | wc -l); g=$(sed -n '/Report Applied BLOCK_SYNTH/,/Report BLOCK_SYNTH/p' $d/vivado.log | grep -c AREA_OPTIMIZED)
	[ "$n" = "$g" ] || { echo "$t: $n units named, $g got the property"; rc=1; }
	echo "== $t: $(cat $d/result.txt)"; grep -E '^\| Slice ' $d/util.rpt
	awk -F'|' '$2 ~ /^ *(backend|agen|biu|dcache|exec|g_units.units|ammx|bf|g_fpu.fpif|fpu|md|slow.*|low|wb|decode|fetch|issue) *$/ {gsub(/ /, "", $2); printf "%s %d  ", $2, $4} END {print ""}' $d/hier.rpt
	head -12 $d/paths.txt
	bash syn/check_log.sh $d/vivado.log | tail -3
done
exit $rc
