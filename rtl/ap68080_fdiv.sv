// SPDX-License-Identifier: GPL-2.0-or-later
// The mantissas of FDIV and FSQRT (T067): three digits of 18 bits, each an estimate from the remainder and a table's
// value for 1 / a or 1 / (2 sqrt x), then taken out of the remainder exactly.  tools/fdiv.py makes the table, explains the
// method and proves that q (54 places, times 2) is the result, or one unit in place 54 above it: then the remainder is negative.
//   E  the estimate d        (A  root only: q + d)        M  d times the divisor, or the root 2 q + d        S  the remainder
// 9 clocks, a root 12.  q holds twice the sum of the digits, so a digit is added twice, for a root once in front of M and once behind it.
// The remainder's first value comes the same way, as -d a from 0 with d = -1 (a root: -4 or -2, then half of it: the first estimate wants
// the double), while the state machine classifies: a and b must hold from S_CLS on, or from the clock in front of S_TAG.
`default_nettype none
module ap68080_fdiv (
	input  wire logic        clk, ce,
	input  wire logic        sq, odd,             // a square root, of 2 a
	input  wire logic [52:0] a, b,                // b / a
	input  wire logic        cls, dec, run, inj,  // the state machine's S_CLS, S_DEC, S_DIV, S_INJ
	output logic             last,                // of run
	output logic      [55:1] q,                   // in S_INJ
	output logic             neg, nz              // the remainder is below 0; it is not 0
);
	(* romstyle = "M10K", rom_style = "block" *) logic [35:0] rom [1024];
	initial begin
		`include "gen/ap68080_fdiv_rom.svh"
	end
	logic [35:0] w1;
	logic [22:0] v;
	logic [12:0] s;
	/* verilator lint_off UNUSEDSIGNAL */         // (bits below the places kept)
	(* use_dsp = "yes" *) logic [37:0] rp;
	/* verilator lint_on UNUSEDSIGNAL */
	wire  [23:0] r = rp[37:14];
	always_ff @(posedge clk) if (ce) begin
		w1     <= rom[{sq, a[51:44], sq ? odd : a[43]}];
		{v, s} <= w1;
		rp     <= {v, 15'd0} - {8'd0, s} * a[43:27];
	end

	logic signed [57:0] rm;                       // the remainder: 54 places
	logic        [56:0] qq;
	logic               pa, pm, ps;               // the step (none: E)
	logic         [2:0] j;                        // the digit
	assign last = ps && j[2];
	assign neg  = rm[57];
	assign nz   = |rm;
	assign q    = qq[55:1];
	always_ff @(posedge clk) if (ce) begin
		pa <= run && !pa && !pm && !ps && sq;
		pm <= run && (sq ? pa : !pm && !ps);
		ps <= run && pm;
		j  <= !run ? 3'b001 : ps ? {j[1:0], 1'b0} : j;
	end

	// E: rounded; the table's value in two parts, each product in one DSP block
	wire signed  [24:0] rt = rm[57:33];
	/* verilator lint_off UNUSEDSIGNAL */
	(* use_dsp = "yes" *) logic signed [41:0] eh;
	(* use_dsp = "yes" *) logic signed [31:0] el;
	wire signed   [5:0] l0 = !sq ? -6'sd1 : cls ? (odd ? -6'sd4 : -6'sd2) : odd ? -6'sd2 : -6'sd1;
	wire signed  [41:0] ec = run ? 42'sd637010 : 42'($signed({l0, 20'd0}));
	always_ff @(posedge clk) if (ce && !(pa || pm || ps)) begin
		eh <= rt * $signed({1'b0, r[23:7]}) + ec;
		el <= rt * $signed({1'b0, r[6:0]});
	end
	wire signed  [24:0] ds = $signed(eh[41:17]) + 25'($signed(el[31:24]));
	/* verilator lint_on UNUSEDSIGNAL */
	wire signed  [20:0] d  = ds[23:3];

	// M, S: every product fits one DSP block (25 x 18, signed); y3 is what y2's is short of, 7 bits that count
	wire         [56:0] m  = !run ? {2'd0, sq ? a : b, 2'd0} : sq ? qq : {2'd0, a, 2'd0};
	(* use_dsp = "yes" *) logic signed [38:0] y0, y1;
	(* use_dsp = "yes" *) logic signed [23:0] y2;
	logic         [6:0] y3;
	wire          [6:0] yt = y2[23:17] - y3;
	wire signed  [57:0] rn = $signed({yt, y2[16:0], 34'd0}) + 58'($signed({y1, 17'd0})) + 58'(y0);
	always_ff @(posedge clk) if (ce) begin
		y0 <= -(d * $signed({1'b0, m[16:0]}));
		y1 <= $signed({22'd0, rm[15:0], 1'b0}) - d * $signed({1'b0, m[33:17]});
		y2 <= $signed(rm[39:16]) - 24'(d * $signed({1'b0, m[50:34]}));
		y3 <= d[6:0] * {1'b0, m[56:51]};
		if (!(dec || run || inj))                                  rm <= '0;
		else if (dec || ps || (run && !pa && !pm && j[0]))         rm <= rn;
	end
	always_ff @(posedge clk) if (ce) begin
		if (dec)                               qq <= '0;
		else if (pa || ps || (pm && !sq))      qq <= qq + (j[0] ? {d, 36'd0} : j[1] ? {{18{d[20]}}, d, 18'd0} : {{36{d[20]}}, d});
	end
endmodule
`default_nettype wire
