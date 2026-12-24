#!/bin/bash
# VM batch 1 (study/README.md): out-of-context fits of the trial modules, and of today's core pushed to 12 ns.
# Run in study/:  hzsim.sh run <AP68080> study -- bash vm/run1.sh      Results: build/<name>/result.txt, build/summary.txt
export LD_LIBRARY_PATH=/root/lib/tinfo5
V=/opt/Xilinx/Vivado/2023.2/bin/vivado
H=$(pwd); mkdir -p build; PER=${PER:-8.815}
one() {   # name top period threads "files" generics...
	local n=$1 top=$2 per=$3 thr=$4 files=$5; shift 5
	mkdir -p build/$n
	( cd build/$n && nice timeout ${TMO:-3000} $V -mode batch -nojournal -log vivado.log -source $H/vm/ooc.tcl -tclargs . $top $per $thr "$files" "$@" > run.out 2>&1 )
	echo "$n: $(cat build/$n/result.txt 2>/dev/null || echo FAILED: $(grep -m1 ERROR build/$n/vivado.log))"
}
export -f one; export V H PER
R=$H/ext/ap68040/rtl
CORE="$R/ap68040_pkg.sv $R/gen/ap68040_upkg.sv $R/ap68040_alu.sv $R/ap68040_alu_slow.sv $R/ap68040_muldiv.sv $R/ap68040_biu.sv $R/ap68040_ram.sv $R/ap68040_atc.sv $R/ap68040_dmu.sv $R/ap68040_predec.sv $R/ap68040_fetch.sv $R/ap68040_decode.sv $R/ap68040_useq.sv $R/ap68040_fpif.sv $R/ap68040_ammx.sv $R/ap68040_backend.sv $R/ap68040_snoop.sv $R/ap68040.sv $R/fpu/ap040_fpu.v"
# today's core, whole, pushed: what this architecture reaches, and its paths through the ALU and the register file
( THROUGH="be/alu be/rff dmu" one core_12p0 ap68040 12.0 4 "$CORE" ) > build/core.out 2>&1 &
( one fpu_10p0 ap040_fpu 10.0 2 "$R/fpu/ap040_fpu.v" ) > build/fpu.out 2>&1 &
cat > build/jobs.txt <<J
ex_np1 x_ex $PER 2 $H/rtl/x_ex.sv NP=1
ex_np2 x_ex $PER 2 $H/rtl/x_ex.sv NP=2
ex_np3 x_ex $PER 2 $H/rtl/x_ex.sv NP=3
ex_np2_ccreg x_ex $PER 2 $H/rtl/x_ex.sv NP=2 CCSAME=0
ex_np3_ccreg x_ex $PER 2 $H/rtl/x_ex.sv NP=3 CCSAME=0
rf_2w4r_32 x_rf $PER 2 $H/rtl/x_rf.sv NW=2 NR=4 DEPTH=32
rf_4w8r_32 x_rf $PER 2 $H/rtl/x_rf.sv NW=4 NR=8 DEPTH=32
rf_4w8r_64 x_rf $PER 2 $H/rtl/x_rf.sv NW=4 NR=8 DEPTH=64
rf_6w12r_64 x_rf $PER 2 $H/rtl/x_rf.sv NW=6 NR=12 DEPTH=64
rf_1w3r_64x64 x_rf $PER 2 $H/rtl/x_rf.sv NW=1 NR=3 DEPTH=32 DW=64
dc_16k_2st x_dc $PER 2 $H/rtl/x_dc.sv SIZE=16384 WAYS=4 AGDC=0 DOREG=0
dc_32k_2st x_dc $PER 2 $H/rtl/x_dc.sv SIZE=32768 WAYS=4 AGDC=0 DOREG=0
dc_128k_2st x_dc $PER 2 $H/rtl/x_dc.sv SIZE=131072 WAYS=4 AGDC=0 DOREG=0
dc_128k_3st x_dc $PER 2 $H/rtl/x_dc.sv SIZE=131072 WAYS=4 AGDC=0 DOREG=1
dc_128k_3st_agdc x_dc $PER 2 $H/rtl/x_dc.sv SIZE=131072 WAYS=4 AGDC=1 DOREG=1
dc_128k_dm_2st x_dc $PER 2 $H/rtl/x_dc.sv SIZE=131072 WAYS=1 AGDC=0 DOREG=0
dc_32k_3st x_dc $PER 2 $H/rtl/x_dc.sv SIZE=32768 WAYS=4 AGDC=0 DOREG=1
ifq_w1 x_ifq $PER 2 $H/rtl/x_ifq.sv W=1
ifq_w2 x_ifq $PER 2 $H/rtl/x_ifq.sv W=2
ifq_w3 x_ifq $PER 2 $H/rtl/x_ifq.sv W=3
ifq_w3_32b x_ifq $PER 2 $H/rtl/x_ifq.sv W=3 WN=32 GW=16
btc_loop1 x_btc $PER 2 $H/rtl/x_btc.sv LOOP=1
btc_loop2 x_btc $PER 2 $H/rtl/x_btc.sv LOOP=2
btc_loop1_dm x_btc $PER 2 $H/rtl/x_btc.sv LOOP=1 WAYS=1
J
xargs -P 6 -L 1 bash -c 'one "$@"' _ < build/jobs.txt | tee build/summary.txt
wait
cat build/core.out build/fpu.out | tee -a build/summary.txt
