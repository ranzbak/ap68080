#!/usr/bin/env bash
# Proof with yosys (SAT) that the bit field unit gives the same res, fl and nb as an earlier version (REF), for every operation, offset, width and operand,
# whatever both units hold at the start: BFSET, a pause, BF, BFSET for the byte behind (after a BF that writes, the only place where microcode asks for it).
# About 2 minutes.  tb/bf_proof.sh ; FILE=<another new version> ; tb/bf_proof.sh mutants: planted faults, each must be found
set -uo pipefail; cd "$(dirname "$0")/.."; B=build/bf_proof; mkdir -p $B; rc=0
unit() { sed 's/^\s*import ap68040_pkg::\*;//; s/^module ap68080_bf$/module '$1'/'; }
git show "${REF:-1539877}:rtl/ap68080_bf.sv" | unit bf_old > $B/old.sv; unit bf_new < "${FILE:-rtl/ap68080_bf.sv}" > $B/new.sv
cat > $B/top.sv <<'S'
module top #(parameter C = 0, G = 3)(input clk, input [135:0] d);
	reg [31:0] off, wid, a, b; reg [7:0] tail;
	always @(posedge clk) if (t == 0) {off, wid, a, b, tail} <= d;
	reg [3:0] t = 0; always @(posedge clk) if (t != 15) t <= t + 1;
	wire [3:0] bc = C;
	wire s1 = t == 1, go = t == 2 + G, s2 = t == 7 + G + (bc[2:0] == 7);
	wire bf = t > 2 + G && !s2;
	wire [3:0] cond = bf ? bc : s2 ? 4'd1 : 4'd0;
	wire set = !bf, set_v = s1 || s2;
	wire [31:0] ua = bf ? a : off, ub = bf ? b : wid, r0, r1; wire [3:0] f0, f1; wire [2:0] n0, n1;
	bf_old o(.clk, .go, .cond_n(bc), .set_v, .set, .cond, .a(ua), .b(ub), .tail, .nb(n0), .res(r0), .fl(f0));
	bf_new n(.clk, .go, .cond_n(bc), .set_v, .set, .cond, .a(ua), .b(ub), .tail, .nb(n1), .res(r1), .fl(f1));
	always @* begin
		if (t > 1) assert (n0 == n1);
		if (s1) assert (r0 == r1);
		if (t == 5 + G + (bc[2:0] == 7)) assert (r0 == r1 && f0 == f1);
		if (s2 && bc[3] && (bc[2] || !bc[0])) assert (r0 == r1);
	end
endmodule
S
leg() { # operation, clocks between BFSET and BF
	nice -n 19 yosys -p "read_verilog -sv -formal $B/old.sv $B/new.sv $B/top.sv; chparam -set C $1 -set G $2 top; hierarchy -top top; proc; flatten; async2sync; opt -fast
		sat -prove-asserts -seq 1 -tempinduct-baseonly -maxsteps 14 -tempinduct -verify" > $B/p$1_$2.log 2>&1 && grep -q "proved base case for 14 steps: SUCCESS" $B/p$1_$2.log; }
if [ "${1:-}" = mutants ]; then
	mut() { sed "$3" rtl/ap68080_bf.sv > $B/m.sv; ! cmp -s $B/m.sv rtl/ap68080_bf.sv || { echo "$1: the sed changes nothing"; rc=1; return; }
		unit bf_new < $B/m.sv > $B/new.sv; if leg $2 3; then echo "$1: NOT FOUND"; rc=1; else grep -q "proof did fail" $B/p$2_3.log && echo "$1: found" || { echo "$1: no verdict"; rc=1; }; fi; }
	mut turn  15 "s/{i\[3\], i\[4\], i\[0\], i\[1\], i\[2\]}/{i[3], i[0], i[4], i[1], i[2]}/"
	mut ring  2  "s/if (!r) i\[4\] = i\[0\];//"
	mut fill  1  "s/cond\[1\] && x\[39\]/x[39]/"
	mut field 2  "s/{32{cond\[1:0\] == 2'd2}}/32'd0/"
	mut zeros 5  "s/f\[29-4\*k\] ? 2'd2/f[29-4*k] ? 2'd3/"
	mut flags 7  "s/ph == (is_ins ? 2'd1 : 2'd2)/ph == 2'd2/"
	exit $rc
fi
for c in $(seq 0 15); do for g in $((c / 8)) 3; do leg $c $g || { echo "operation $c, pause $g: NOT PROVEN, see $B/p${c}_$g.log"; rc=1; }; done; done
[ $rc = 0 ] && echo "BF PROOF: PASS, 16 operations"; exit $rc
