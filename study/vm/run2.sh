#!/bin/bash
# VM batch 2: the joined trial (E10), free and squeezed to 85 % and 95 % LUT filling, at 113.5 and 85 MHz.
export LD_LIBRARY_PATH=/root/lib/tinfo5
V=/opt/Xilinx/Vivado/2023.2/bin/vivado
H=$(pwd); mkdir -p build
one() {   # name dense period generics...
	local n=$1 dn=$2 per=$3; shift 3
	mkdir -p build/$n
	( cd build/$n && [ "$dn" != 0 ] && export DENSE=$dn; nice timeout ${TMO:-1500} $V -mode batch -nojournal -log vivado.log -source $H/vm/ooc.tcl -tclargs . x_join $per 2 "$H/rtl/x_join.sv $H/rtl/x_ifq.sv $H/rtl/x_rf.sv $H/rtl/x_dc.sv $H/rtl/x_ex.sv" "$@" > run.out 2>&1 )
	echo "$n: $(cat build/$n/result.txt 2>/dev/null || echo FAILED: $(grep -m1 ERROR build/$n/vivado.log)) $(grep -m1 DENSE: build/$n/vivado.log)"
}
export -f one; export V H
cat > build/jobs2.txt <<J
join1_free 0 8.815 NP=1
join2_free 0 8.815 NP=2
join1_d85 0.85 8.815 NP=1
join2_d85 0.85 8.815 NP=2
join2_d95 0.95 8.815 NP=2
join1_d95 0.95 8.815 NP=1
join2_d85_85mhz 0.85 11.75 NP=2
join2_d95_85mhz 0.95 11.75 NP=2
J
xargs -P 8 -L 1 bash -c 'one "$@"' _ < build/jobs2.txt | tee build/summary2.txt
