// SPDX-License-Identifier: GPL-2.0-or-later
// FSIN, FCOS, FSINCOS, FTAN (T072): the sequencer in the FPU, its microprograms and its constants, both in block RAM.
// tools/ftrans.py makes the contents and explains the method; doc/ARCHITECTURE.md section 9.
// A word starts one operation of the FPU's pipeline (v ... d) on the working registers behind FP0 to FP7, and one read of the
// constants (ca), which the write field of the word two behind (cv, cd) puts into a register.  All waiting is in the
// program: words that do nothing.  ca: 0kkkk constant; 10jjj chunk j of 1/(2 pi) for x's exponent; 11vlo the table,
// v: the factor of sin r, l: the low part, o: a quarter turn further.
// No jumps: the counter runs from start (or tail: the second result of FSINCOS) until the state machine has seen fin and
// takes run away, and then stands on an empty word.
`default_nettype none
module ap68080_ftrans (
	input  wire logic        clk, nreset, ce,
	input  wire logic        start, both, big,   // the program for both functions; |x| >= 2^17
	input  wire logic  [5:0] row,                // with start: x's exponent / 16
	input  wire logic        quarter,            // FCOS
	input  wire logic        tail, run,
	input  wire logic  [8:0] n,                  // the last bits of the pipeline's result
	output logic             fin,                // add a and b, the user's rounding ...
	output logic             v, neg, sgl, fi, af, bf, cv,       // d = b +- a, ...; af, bf: a, b come from P6 into P1
	output logic       [1:0] k,
	output logic       [4:0] a, b, d, cd,        // d[0] with fin: ... or divide b by a, if it is FTAN
	output logic      [68:0] c                   // the constant
);
	(* romstyle = "M10K", rom_style = "block" *) logic [35:0] prog [1024];
	(* romstyle = "M10K", rom_style = "block" *) logic [68:0] crom [1024];
	initial begin
		`include "gen/ap68080_ftrans_prog.svh"
	end
	initial begin
		`include "gen/ap68080_ftrans_rom.svh"
	end
	logic  [9:0] pc, ca_x;
	logic [35:0] w1;
	logic [68:0] c1;
	logic  [4:0] ca;
	logic        lx, s1, qt;
	logic  [5:0] rw;
	logic  [8:0] ix;                             // {quarter of a turn, angle in the table}
	wire logic   q0 = ix[7] ^ (ca[0] | qt);
	wire logic   q1 = ix[8] ^ (ix[7] & (ca[0] | qt));
	always_comb begin
		ca_x = {1'b0, rw, ca[2:0]};
		if (!ca[4])     ca_x = {3'd0, ca[3:0], 3'd7};
		else if (ca[3]) ca_x = {1'b1, ix[6:0], q0 ^ ca[2], ca[1]};
	end
	always_ff @(posedge clk) if (ce) begin
		w1 <= prog[pc];
		{fin, lx, cv, cd, ca, d, b, a, bf, af, fi, sgl, neg, k, v} <= w1;
	end
	always_ff @(posedge clk) if (ce) begin
		c1 <= crom[ca_x];
		c  <= {c1[68] ^ s1, c1[67:0]};
	end
	always_ff @(posedge clk) if (ce) begin
		s1 <= ca[4] && ca[3] && (q1 ^ (ca[2] && q0));
		if (lx) ix <= n;
		if (start) begin rw <= row; qt <= quarter; end
	end
	always_ff @(posedge clk)
		if (!nreset) pc <= 10'h0FF;
		else if (ce) begin
			if (start)     pc <= {both, big, 8'd0};
			else if (tail) pc[7:0] <= 8'hF0;
			else if (run)  pc[7:0] <= pc[7:0] + 8'd1;
		end
endmodule
`default_nettype wire
