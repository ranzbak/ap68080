#!/bin/bash
# VM batch 3: E11, the joined trial in a device filled to about 80 % and 90 % (study/README.md).
export LD_LIBRARY_PATH=/root/lib/tinfo5
V=/opt/Xilinx/Vivado/2023.2/bin/vivado
H=$(pwd); mkdir -p build
F="$H/rtl/x_full.sv $H/rtl/x_join.sv $H/rtl/x_ifq.sv $H/rtl/x_rf.sv $H/rtl/x_dc.sv $H/rtl/x_ex.sv"
one() { mkdir -p build/$1; ( cd build/$1 && nice timeout ${TMO:-1380} $V -mode batch -nojournal -log vivado.log -source $H/vm/ooc.tcl -tclargs . x_full $2 5 "$F" "${@:3}" > run.out 2>&1 )
	echo "$1: $(cat build/$1/result.txt 2>/dev/null || echo FAILED or timed out: $(grep -m1 ERROR build/$1/vivado.log))"; }
one full_nf17_113 8.815 NF=17 & one full_nf15_113 8.815 NF=15 & one full_nf17_85 11.75 NF=17 & wait
