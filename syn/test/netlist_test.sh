#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# syn/netlist_regress.sh must see what synthesis changes: faults of doc/TRAPS.md put back into a copy of rtl/.  For each the
# programs must pass on the RTL alone and fail on its netlist.  On the VM; 8 minutes for each fault.
# Usage: syn/test/netlist_test.sh [nosim] [v1] [v10]
cd "$(dirname "$0")/../.." || exit 1
R=$PWD
[ $# -gt 0 ] || set -- nosim v1 v10
rc=0
for m; do
	if [ $m = nosim ]; then          # a netlist that does not compile: no program may run, least of all on the RTL (one minute)
		mkdir -p build/netlist/nosim && echo 'module n_ap68080 broken' > build/netlist/nosim/net.v
		r=$(NAME=nosim SYNTH=0 SEEDS=1 MODE=+wait=0 syn/netlist_regress.sh t_skel 2>/dev/null)
		[ "$r" = "NETLIST FAIL: no simulator" ] || { echo "FAIL nosim: $r"; rc=1; }
		continue
	fi
	s=$R/build/netlist/mut_$m/src
	mkdir -p "$s/tools" && cp -r rtl "$s/" && cp tools/rtl_files.sh "$s/tools/" || exit 1
	case $m in
	v1)	# an implicit net in a generate block: the write enables of the data cache's tags are declared behind the block
		# (behind the use but in the same block, Vivado connects it: it says 8-11241 and builds the right thing)
		f=ap68080_dcache.sv progs="t_cache t_stld"
		sed -i -e 's/`default_nettype none/`default_nettype wire/' -e 's/\.we(twe\[g\])/.we(twe_l[g])/' \
			-e '/^\tgenerate for (g = 0; g < WAYS; g++) begin : g_way/,/^\tend endgenerate/s/^\tend endgenerate/&\n\tlogic [WAYS-1:0] twe_l;\n\tassign twe_l = twe;/' "$s/rtl/$f";;
	v10)	# a negative index: the older of two overlapping stores
		f=ap68080_dcache.sv progs="t_sbyoung"
		sed -i "s/if (sa\[(i+j) % SB_N\]/if (sa[SW'(i+j)]/" "$s/rtl/$f";;
	*)	echo "netlist_test.sh: no fault '$m'"; exit 1;;
	esac
	cmp -s "rtl/$f" "$s/rtl/$f" && { echo "FAIL $m: nothing planted"; rc=1; continue; }
	sim=$(DEFS="+define+MUT=$m -Wno-IMPLICIT" INCS="-I$s/rtl -I$s/rtl/fpu" SRCS=$("$s/tools/rtl_files.sh" | tr ' ' '\n' | sed "s|^|$s/|" | tr '\n' ' ') tb/build_sim.sh)
	SIM=$sim tb/run_tests.sh $progs | tee "build/netlist/mut_$m/rtl.txt"
	[ "${PIPESTATUS[0]}" = 0 ] || { echo "FAIL $m: the RTL alone fails, the fault is no trap"; rc=1; }
	NAME=mut_$m SRC=$s syn/netlist_regress.sh $progs > "build/netlist/mut_$m/net.txt"; r=$?
	cat "build/netlist/mut_$m/net.txt"
	# every program run must fail, not only the log check
	[ $r != 0 ] && grep -q '^t_.* FAIL ' "build/netlist/mut_$m/net.txt" || { echo "FAIL $m: the netlist run passes"; rc=1; }
done
[ $rc = 0 ] && echo "PASS netlist_test: $*" || echo "FAIL netlist_test"
exit $rc
