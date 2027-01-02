#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# The core as Vivado builds it runs the programs (doc/VERIFICATION.md section 6, doc/TRAPS.md V5):
#   1. synthesis with the image's options (syn/netlist.tcl; 7 minutes, skipped when rtl/ is as it was), syn/check_log.sh on its log
#   2. the netlist drives the bus of tb_ap68080, the RTL runs beside it and every output is compared at every clock
#      (syn/sim/ap68080_pair.sv); Verilator, with the primitives of syn/sim/prims.sv
#   3. the directed set (tb/run_tests.sh, all four memory modes), then SEEDS random programs (tb/run_rand.sh)
# Usage: syn/netlist_regress.sh [program or pattern ...] [+plusarg ...]
#   NAME=<n>       results in build/netlist/<n>/ (main)          SRC=<dir>   the checkout or copy whose rtl/ is meant (this one)
#   JOBS=<n> (6)   THREADS=<n> (4)  VIVADO=<program>             SYNTH=0     no Vivado: take the netlist that is there
#   OBJ=<dir>      Verilator's directory outside of this tree, so that a VM keeps it from run to run
#   PIPES=1        the core with one pipe (2); with a NAME of its own both netlists stay
#   XDEFS=<...>    more defines for the simulator: +define+EXT_WRITER=1 if the image has it (MAGGIE_COH)
#   NET=<file>     no synthesis: this netlist, the core out of an image (superproject tools/vivado/core_netlist.tcl).  SRC must be that image's rtl/
#   SEEDS=<n>      random programs (200, none if programs are named), from seed SEED1 (1) on;  DIRECTED=0: only these
# On the VM: tools/cloud/hzsim.sh run <this directory> . -- env VASM=/root/tools/vasmm68k_mot bash syn/netlist_regress.sh
# Last line: NETLIST PASS or NETLIST FAIL.
R=$(cd "$(dirname "$0")/.." && pwd); cd "$R" || exit 1
SRC=$(cd "${SRC:-.}" && pwd) name=${NAME:-main}
export JOBS=${JOBS:-6} PIPES=${PIPES:-2}
[ -z "$OBJ" ] || { mkdir -p "$OBJ"; [ -e obj ] || ln -s "$OBJ" obj; }
d=$R/build/netlist/$name; mkdir -p "$d"
files=$("$SRC/tools/rtl_files.sh" | tr ' ' '\n' | sed "s|^|$SRC/|" | tr '\n' ' ')
rc=0
sum=$PIPES$(cat syn/netlist.tcl $files "$SRC"/rtl/gen/*.svh "$SRC"/rtl/fpu/*.svh | md5sum)
if [ -n "$NET" ]; then
	rm -f "$d/src.md5" "$d/vivado.log"; SYNTH=0
	sed '/^`ifndef GLBL/,$d' "$NET" > "$d/net.v" && grep -q '^module n_ap68080\b' "$d/net.v" || { echo "NETLIST FAIL: no module n_ap68080 in $NET"; exit 1; }
fi
if [ "${SYNTH:-1}" = 1 ] && [ "$sum" != "$(cat "$d/src.md5" 2>/dev/null)" ]; then
	rm -f "$d/src.md5" "$d/net.v"
	[ -d /root/lib/tinfo5 ] && tinfo=/root/lib/tinfo5
	(cd "$d" && LD_LIBRARY_PATH=$tinfo LC_ALL=C nice "${VIVADO:-/opt/Xilinx/Vivado/2023.2/bin/vivado}" -mode batch -nojournal -log vivado.log \
		-source "$R/syn/netlist.tcl" -tclargs . "${THREADS:-4}" "$files" PIPES=$PIPES > run.out 2>&1)
	grep -q '^NETLIST DONE' "$d/run.out" || { grep -m3 ERROR "$d/run.out"; echo "NETLIST FAIL: no netlist"; exit 1; }
	sed -i '/^`ifndef GLBL/,$d' "$d/net.v"      # Vivado's glbl module: only its own primitives need it
	echo "$sum" > "$d/src.md5"
fi
[ -s "$d/net.v" ] || { echo "NETLIST FAIL: no $d/net.v"; exit 1; }
[ ! -f "$d/vivado.log" ] || syn/check_log.sh "$d/vivado.log" || rc=1

sim() {
	DEFS="+define+NETLIST=$name +define+PIPES=$PIPES ${XDEFS:-} -Wno-IMPLICIT -Wno-ASCRANGE -Wno-UNOPTFLAT" INCS="-I$SRC/rtl -I$SRC/rtl/fpu" VJ=$JOBS \
		SRCS="$files $R/syn/sim/prims.sv $R/syn/sim/ap68080_pair.sv $d/net.v" tb/build_sim.sh || { echo "NETLIST FAIL: no simulator"; exit 1; }
}
# Without a simulator run_tests.sh and run_rand.sh build that of the RTL: every PASS must be the netlist bench's own.  A program that
# waits (WAITS) may fail, but as it does on the RTL
only_net() {
	! grep ' PASS ' "$1" | grep -v "cycles=[0-9]*/netlist" || { echo "NETLIST FAIL: these did not run on the netlist"; rc=1; }
	! grep 'netlist differs' "$1" || rc=1
}
seeds=${SEEDS:-$([ $# = 0 ] && echo 200 || echo 0)}
if [ $# != 0 ] || [ "${DIRECTED:-1}" = 1 ]; then
	s=$(sim) || { echo "$s"; exit 1; }
	SIM=$s tb/run_tests.sh "$@" | tee "$d/directed.txt"
	[ "${PIPESTATUS[0]}" = 0 ] || rc=1
	only_net "$d/directed.txt"
fi
if [ "$seeds" != 0 ]; then              # the RTL beside the netlist is in step with the reference model, too
	s=$(LOCK=1 sim) || { echo "$s"; exit 1; }
	SIM11=$s X=11 D=$d/rand tb/run_rand.sh "${SEED1:-1}" "$seeds" || rc=1
	cp "$d/rand/summary.txt" "$d/rand.txt"
	only_net "$d/rand.txt"
fi
[ $rc = 0 ] && echo "NETLIST PASS" || echo "NETLIST FAIL"
exit $rc
