#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# The core for an Intel Cyclone V with Quartus Prime Lite 20.1 (T051): syn/quartus/run.sh [map|fit]
#   map   analysis and synthesis (3 to 5 minutes, 2.5 GB)
#   fit   ... then place, route and timing, the ports as virtual pins (13 minutes)
# Everything goes to build/quartus/.  Prints a table of the modules and one of the memories (check.py); exit 1 on an error or
# on a memory that became flip-flops.  One processor, no network, nothing written outside of build/.
#   QUARTUS=<folder with quartus_map>  DEVICE=<part> (the one of the Vampire V4)  TOP=<module> SRC=<file> (another design, for tests)
set -o pipefail
cd "$(dirname "$0")/../.." || exit 1
R=$PWD Q=${QUARTUS:-/opt/Intel/intelFPGA_lite/20.1/quartus/bin} mode=${1:-map} top=${TOP:-ap68080}
[[ $mode == map || $mode == fit ]] || { sed -n 3,5p "$0"; exit 1; }
[ -x "$Q/quartus_map" ] || { echo "run.sh: no Quartus in $Q"; exit 1; }
d=build/quartus/$top; mkdir -p "$d/rtl" "$d/home"
rm -f "$d"/core.*.rpt "$d"/core.*.summary

# the sources: the packages, the core, and what it still uses of the AP68040 (the rest is for the unit benches)
files=$SRC
[ -n "$files" ] || files=$(tools/rtl_files.sh | tr ' ' '\n' | grep -E '_u?pkg\.sv$|/ap68080|/ap68040_(fpif|muldiv)\.sv$')
{
	cat <<-E
		set_global_assignment -name FAMILY "Cyclone V"
		set_global_assignment -name DEVICE ${DEVICE:-5CEFA5F23C8}
		set_global_assignment -name TOP_LEVEL_ENTITY $top
		set_global_assignment -name NUM_PARALLEL_PROCESSORS 1
		set_global_assignment -name VERILOG_MACRO "SYNTHESIS=1"
		set_global_assignment -name SEARCH_PATH $R/rtl
		set_global_assignment -name SDC_FILE core.sdc
		set_instance_assignment -name VIRTUAL_PIN ON -to *
		set_instance_assignment -name VIRTUAL_PIN OFF -to clk
	E
	for f in $files; do
		python3 syn/quartus/convert.py "$f" "$d/rtl/${f##*/}" >&2 || exit 1
		echo "set_global_assignment -name SYSTEMVERILOG_FILE rtl/${f##*/}"
	done
} > "$d/core.qsf" || exit 1
cp syn/quartus/core.sdc "$d/"
echo 'PROJECT_REVISION = "core"' > "$d/core.qpf"

# (without a network card Quartus 20.1 dies in libudev, unless that is there from the start)
run() { (cd "$d" && HOME=$PWD/home LD_PRELOAD=libudev.so.1 nice -n 19 unshare -rn "$Q/$1" "${@:2}" core > "$1.out" 2>&1) || {
	grep -E '^ *Error' "$d/$1.out" | cut -c1-300 | head -20; echo "QUARTUS FAIL: $1, see $d/$1.out"; exit 1; }; }
run quartus_map
if [ "$mode" = fit ]; then run quartus_fit; run quartus_sta; fi
python3 syn/quartus/check.py "$d"
