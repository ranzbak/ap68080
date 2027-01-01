#!/usr/bin/env bash
# Proof with yosys (induction) that the FPU's state frame, kept in the operation's shadow and result registers, holds what a trap or FRESTORE
# put there, and that no command has touched it, for as long as FSAVE may read it (tb/frame_tap.sv), whatever the rest of the FPU does.  2 minutes.
# It assumes that a deferred trap's capture, and FRESTORE's words, come while the state machine rests, and that FRESTORE writes all words of its
# frame: the programs of tb/run_tests.sh check that.
# tb/frame_proof.sh ; tb/frame_proof.sh mutants: planted faults, each must be found
set -uo pipefail; cd "$(dirname "$0")/../.."; B=build/frame_proof_ft; mkdir -p $B
run() { # file
	python3 -I - "$1" > $B/fpu.sv <<'P'
import re, sys
t = open(sys.argv[1]).read(); tap = re.search(r'bind ap68080_fpu (.*?\);)\n`endif', open('tb/frame_tap.sv').read(), re.S).group(1)
fn = r'(\w+)\(sh_cmd\[6:0\]\)'      # (and no function in a port's connection)
tap = ''.join('wire x_%s = %s(sh_cmd[6:0]);\n' % (f, f) for f in re.findall(fn, tap)) + re.sub(fn, r'x_\1', tap)
i = t.index('\nendmodule') + 1
sys.stdout.write(t[:i] + tap + """
	wire [2:0] nx = p1_x + p2_x + p3_x + p4_x + p5_x + p6_x;
	reg up = 0; always @(posedge clk) begin up <= 1; assume (up || !nreset); end       // (it begins with a reset)
	always @(posedge clk) if (nreset) begin
		assume (!(pcap_q || frestore_we) || fst == S_IDLE);
		assert (nx <= 1 && (nx == 0 || fst == S_X));
	end
""" + t[i:])
P
	sed -i "s/\\bRW'(/(RW)'(/g; /c_a <= '{/{s/'{/{/; s/\\b[a-z]*: //g}" $B/fpu.sv        # (yosys reads no cast by a name and no assignment pattern)
	nice -n 19 yosys -p "read_verilog -sv -formal -DFRAME_PROOF $B/fpu.sv tb/frame_tap.sv; read_verilog -sv -lib rtl/ap68080_fdiv.sv rtl/ap68080_ftrans.sv
		hierarchy -top ap68080_fpu -chparam BANK 1 -chparam FTRANS_HW 1 -chparam FINT_HW 1 -chparam X080 1; delete t:ap68080_*; proc; flatten; opt -fast; memory_map; opt -fast; async2sync
		sat -prove-asserts -set-assumes -tempinduct -maxsteps 4 -verify" > $B/log 2>&1; }
if [ "${1:-}" = mutants ]; then
	rc=0
	mut() { sed "$2" rtl/ap68080_fpu.sv > $B/m.sv; cmp -s $B/m.sv rtl/ap68080_fpu.sv && { echo "$1: the sed changes nothing"; rc=1; return; }
		if run $B/m.sv; then echo "$1: NOT FOUND"; rc=1; else grep -q "proof did fail" $B/log && echo "$1: found" || { echo "$1: no verdict"; rc=1; }; fi; }
	mut snan  "s/ sh_src\[62\] <= 1'b1;/ ;/"
	mut short "s/sh_stag == 3'd5) sh_src\[80\] <= 1'b0;/sh_stag == 3'd5) ;/"
	mut image "s/? w_img : 96'd0;/? 96'd0 : 96'd0;/"
	mut wbt0  "s/w_m <= 53'd0; w_g <= 3'd0; w_up <= 1'b0; w_x <= 8'd0;/w_m <= 53'd0; w_g <= 3'd0; w_x <= 8'd0;/"
	mut bits  "s/w_x <= {frestore_wd\[9\], frestore_wd\[7:1\]};/w_x <= {frestore_wd[9], frestore_wd[7:2], 1'b0};/"
	mut stale "s/^\t\t\tw_x         <= 8'd0;//"
	mut early "s/fstate_unimp <= 1'b0; fstate_e1 <= 1'b0; fstate_busy <= 1'b0;\$/fstate_e1 <= 1'b0; fstate_busy <= 1'b0;/"
	exit $rc
fi
run rtl/ap68080_fpu.sv && echo "FRAME PROOF: PASS" || { echo "FRAME PROOF: FAIL, see $B/log"; exit 1; }
