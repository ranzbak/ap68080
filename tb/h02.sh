#!/bin/bash
# T045, H02 of the superproject: one program on the simulated core with each memory model.
# Usage: tb/h02.sh <hex> [plusargs ...]     SIM: a simulator built with DEFS="+define+H02_EXP +define+MEM_AW=24" tb/build_sim.sh
#   MODELS="today rd ...": these only.  JOBS=<n> at once (2).  OUT=<directory>: keep the logs there
# Today's memory is the board's (2026-12-28): 28 clocks more before a read's first beat, 7 before a write.
#   rd   a line fill is one request: the first 16 bytes as today, then 4 clocks for each 16 bytes          rd8  ... 8 clocks
#   wb   a dirty block of 16 bytes is one write request, a long word a clock                              wl   all dirty blocks of a line are one
#   rdwb rd + wb         both  rd + wl         both8  rd8 + wl with 8 clocks for each block after the first
#   fast every answer at once: nothing left to gain
#   gw   stores to memory that is not cached (the card) are gathered into one request of 16 bytes        post the card takes a request at once
#   gwp  gw + post       gwt  gw, and the same for written-through fast RAM                               all  both + gw   allt both + gwt
set -e
declare -A M=(
	[today]="+slowack=28 +wrack=7"            [rd]="+slowack=28 +wrack=7 +h02rd"          [rd8]="+slowack=28 +wrack=7 +h02rd +gap16=4"
	[wb]="+slowack=28 +wrack=7 +h02wr=1"      [wl]="+slowack=28 +wrack=7 +h02wr=2"        [rdwb]="+slowack=28 +wrack=7 +h02rd +h02wr=1"
	[both]="+slowack=28 +wrack=7 +h02rd +h02wr=2"   [both8]="+slowack=28 +wrack=7 +h02rd +gap16=4 +h02wr=2 +wgap16=4"   [fast]="+slowack=0 +wrack=0 +h02rd +h02wr=2"
	[gw]="+slowack=28 +wrack=7 +h02gw=1"      [post]="+slowack=28 +wrack=7 +wcard=0"      [gwp]="+slowack=28 +wrack=7 +h02gw=1 +wcard=0"
	[gwt]="+slowack=28 +wrack=7 +h02gw=2"     [all]="+slowack=28 +wrack=7 +h02rd +h02wr=2 +h02gw=1"     [allt]="+slowack=28 +wrack=7 +h02rd +h02wr=2 +h02gw=2")
hex=$1; shift
o=${OUT:-$(mktemp -d)}; mkdir -p "$o"
export SIM hex o; export args="$*"
for m in ${MODELS:-today rd rd8 wb wl both both8 fast}; do echo "$m|${M[$m]}"; done |
	xargs -d '\n' -P "${JOBS:-2}" -I{} bash -c 'm=${1%%|*}; $SIM +prog=$hex +timeout=2000000000 ${1#*|} $args > $o/$m.log 2>&1; echo "$m $(grep -aE "^(PASS|FAIL)" $o/$m.log | head -1 | cut -c1-150)"' _ {}
