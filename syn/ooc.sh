#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# One out-of-context fit: syn/ooc.sh <name> <top> <period ns> [NAME=value ...]
# Results in build/syn/<name>/: result.txt (one line, also printed), util.rpt, hier.rpt, top20.rpt, timing.rpt, vivado.log.
# Several fits can run at the same time under different names. The environment reaches ooc.tcl:
#   DENSE=<0..1>     squeeze the logic into a region filled to this share of its LUTs
#   AREA="<cells>"   synthesise these cells for area    OPT_DIRECTIVE=<name>  for opt_design, ExploreArea as in the image
#   THROUGH="<cells>" also report the worst paths through these cells
#   THREADS=<n> (2)  TMO=<seconds> (3000)  VIVADO=<program>
# On the VM, from the superproject:  tools/cloud/hzsim.sh run <this directory> . -- bash syn/<script with ooc.sh lines>.sh
[ $# -ge 3 ] || { sed -n 3p "$0"; exit 1; }
R=$(cd "$(dirname "$0")/.." && pwd)
name=$1 top=$2 per=$3; shift 3
[ -d /root/lib/tinfo5 ] && export LD_LIBRARY_PATH=/root/lib/tinfo5     # libtinfo.so.5 for Vivado on the VM
files=$(cd "$R" && { tools/rtl_files.sh; ls syn/*.sv 2>/dev/null; } | tr ' ' '\n' | sed "s|^|$R/|" | tr '\n' ' ')
d=$R/build/syn/$name
mkdir -p "$d" && cd "$d" || exit 1
rm -f result.txt vivado.log
nice timeout "${TMO:-3000}" "${VIVADO:-/opt/Xilinx/Vivado/2023.2/bin/vivado}" -mode batch -nojournal -log vivado.log \
	-source "$R/syn/ooc.tcl" -tclargs . "$top" "$per" "${THREADS:-2}" "$files" "$@" > run.out 2>&1
[ -s result.txt ] || { echo "$name: FAILED or timed out: $(grep -shm1 ERROR vivado.log run.out)"; exit 1; }
echo "$name: $(cat result.txt)"
