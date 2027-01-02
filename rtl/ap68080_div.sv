// SPDX-License-Identifier: GPL-2.0-or-later
// The integer divide, 64 by 32 bits, signed or not: two steps of 16 bits with a reciprocal, on multipliers.
//
//   0  start: the divisor's leading zeros                        5  the reciprocal, a straight line: rec = c0 - c1 * x
//   1  divisor and dividend times +-2^s, s = 0 to 15 ...         6  q1 = N' * rec, the first 16 bits (or one bit more)
//   2  ... : both positive, D1 = |a| 2^s, N1 = |n| 2^s           7  R1 = N' - q1 * D' * 2^16
//   3  the other shift, by 16: D' = 2^31 to 2^32, N'             8  q2 = R1 * rec + 1, as many
//   4  (the table's output register)                             9  R2 = R1 - q2 * D' is not needed but for its sign
//  10  the quotient, less one if R2 < 0, with its sign          11  overflow; r = n - q * a, the low half
//  12  done; q, r[15:0], ovf are valid, r[31:16] in the next clock.  They stay until the next divide
//
// tools/divrom.py makes the table and proves that q1 * 2^16 + q2 is the quotient or one more.  The operands must stay from start
// to done.  Nothing here is iterative, so nothing needs a multiplexer: the multipliers are DSP blocks, of which there are plenty.
// The sums are cut at 17 bits so that a DSP block has one part each, and its neighbour's in front of it.
`default_nettype none
module ap68080_div (
	input  wire logic        clk, rst,
	input  wire logic        start,                // not while one is under way
	input  wire logic        sg, wd,               // signed; ovf is for a quotient of 16 bits
	input  wire logic [31:0] a, hi, lo,            // divisor, not 0; dividend.  Extended to 32, 64 bits
	output logic             wake, done,           // wake: 4 clocks before done
	output logic [31:0]      q, r,
	output logic             ovf
);
	logic [12:1] v;
	always_ff @(posedge clk) v <= rst ? '0 : {v[11:1], start};
	assign wake = v[8];
	assign done = v[12];

	// 0: the leading zeros, 31 for a = 0 or 1 too.  -2^k counts as if it were -(2^k - 1): then D' is 2^32
	wire logic   an = sg && a[31], nn = sg && hi[31];
	logic  [4:0] lz;
	logic        s16;
	logic        sq;
	logic signed [16:0] pa, pn;                    // +-2^s
	always_comb begin
		logic  [7:0] z;                            // nibbles that are zero, the highest first
		logic [15:0] in;                           // the zeros in each
		for (int i = 0; i < 8; i++) begin
			z[i] = a[31-4*i -: 4] == {4{an}};
			in[2*i +: 2] = a[31-4*i] != an ? 2'd0 : a[30-4*i] != an ? 2'd1 : a[29-4*i] != an ? 2'd2 : 2'd3;
		end
		lz[4:2] = 3'd7;
		for (int i = 6; i >= 0; i--) if (!z[i]) lz[4:2] = 3'(unsigned'(i));
		lz[1:0] = in[{lz[4:2], 1'b0} +: 2];
	end
	function automatic logic signed [16:0] pow(input logic neg, input logic [3:0] s);
		pow[16] = neg;
		for (int i = 0; i < 16; i++) pow[i] = neg ? i >= int'({28'd0, s}) : i == int'({28'd0, s});
	endfunction
	always_ff @(posedge clk) if (start) begin
		s16 <= lz[4]; sq <= an ^ nn;
		pa <= pow(an, lz[3:0]); pn <= pow(nn, lz[3:0]);
	end
	// 1, 2: D1 <= 2^32; N1 has more than 64 bits only if the quotient overflows
	(* use_dsp = "yes" *) logic signed [33:0] md0, mn0, mn1, mn2;
	(* use_dsp = "yes" *) logic signed [15:0] md1, sd1;
	(* use_dsp = "yes" *) logic signed [27:0] mn3, sn3;
	(* use_dsp = "yes" *) logic signed [47:0] sn1, sn2;
	logic [32:0] d1;
	logic [78:0] n1;
	always_ff @(posedge clk) if (v[1]) begin
		md0 <= pa * $signed({1'b0, a[16:0]});
		md1 <= 16'(pa * 33'($signed({an, a[31:17]})));
		mn0 <= pn * $signed({1'b0, lo[16:0]});
		mn1 <= pn * $signed({1'b0, hi[1:0], lo[31:17]});
		mn2 <= pn * $signed({1'b0, hi[18:2]});
		mn3 <= pn * $signed({nn, hi[31:19]});
	end
	assign sd1 = md1 + 16'(md0 >>> 17);
	assign sn1 = 48'(mn1) + 48'(mn0 >>> 17);
	assign sn2 = 48'(mn2) + (sn1 >>> 17);
	assign sn3 = mn3 + 28'(sn2 >>> 17);
	always_ff @(posedge clk) begin
		d1 <= {sd1, md0[16:0]};
		n1 <= {sn3, sn2[16:0], sn1[16:0], mn0[16:0]};
	end

	// 3 to 5: the table is read with D'; 2^32 goes to the end of the last interval
	(* romstyle = "M10K", rom_style = "block" *) logic [35:0] rom [512];
	initial begin
		`include "gen/ap68080_div_rom.svh"
	end
	logic [32:0] d;
	logic [63:0] n;
	logic [35:0] c1, c;
	logic signed [21:0] rc;                        // 1/d in 2^-20
	/* verilator lint_off UNUSEDSIGNAL */
	(* use_dsp = "yes" *) logic [47:0] rec;
	(* use_dsp = "yes" *) logic signed [47:0] a0, a1, b0, b1, e0, e1, f0, f1, p0, p1;
	/* verilator lint_on UNUSEDSIGNAL */
	assign rec = {8'd0, c[35:15], 19'd0} - c[14:0] * {d[32], d[21:6]};
	wire logic [32:0] dn = s16 ? {d1[16:0], 16'd0} : d1;
	always_ff @(posedge clk) begin
		d   <= dn;
		n   <= s16 ? {n1[47:0], 16'd0} : n1[63:0];
		c1  <= rom[dn[30:22] | {9{dn[32]}}];
		c   <= c1;
		rc  <= {1'b0, rec[39:19]};
	end

	// 6 to 9: q1, R1, q2, R2; the estimates from the highest 24 bits
	logic [16:0] q1, q2;
	logic [48:0] r1;
	logic        neg;
	logic [33:0] qm;
	wire logic signed [17:0] dl = {1'b0, d[16:0]}, dh = {2'd0, d[32:17]}, s1 = {1'b0, q1}, s2 = {1'b0, q2};
	assign a0 = rc * $signed({1'b0, n[56:40]});
	assign a1 = rc * $signed({1'b0, n[63:57]}) + (a0 >>> 17);
	assign b0 = $signed({14'd0, n[49:16]}) - s1 * dl;
	assign b1 = (b0 >>> 17) - s1 * dh;
	assign e0 = rc * $signed({1'b0, r1[41:25]}) + 48'sh8000000;       // + 1 in q2
	assign e1 = rc * $signed({1'b0, r1[48:42]}) + (e0 >>> 17);
	assign f0 = $signed({14'd0, r1[33:0]}) - s2 * dl;
	assign f1 = (f0 >>> 17) - s2 * dh;
	always_ff @(posedge clk) begin
		q1  <= a1[27:11];
		r1  <= {b1[15:0], b0[16:0], n[15:0]};
		q2  <= e1[26:10];
		neg <= f1[16];
		qm  <= {q1, 16'd0} + 34'(q2);
	end

	// 10 to 12: what the operands reach directly is kept, for the core reads long results later
	logic [34:0] qs;
	logic [31:0] rl;                               // n - q[16:0] * a[16:0]
	logic [14:0] rh;
	wire logic signed [17:0] ql = {1'b0, qs[16:0]}, al = {1'b0, a[16:0]};
	assign p0 = $signed({16'd0, lo}) - ql * al;
	assign p1 = $signed({33'd0, rl[31:17]}) - $signed({1'b0, qs[31:17]}) * al - ql * $signed({1'b0, a[31:17]});
	always_ff @(posedge clk) begin
		qs <= (sq ? ~{1'b0, qm} : {1'b0, qm}) + (sq ? {34'd0, neg} : {35{neg}}) + 35'(sq);     // qm - neg, or neg - qm
		if (v[11]) begin
			rl  <= p0[31:0];
			ovf <= (s16 ? n1[78:48] != '0 : n1[78:64] != '0) ||
			       (wd ? (sg ? qs[34:15] != {20{qs[34]}} : qs[34:16] != '0) : sg ? qs[34:31] != {4{qs[34]}} : qs[34:32] != '0);
		end
		if (v[12]) rh <= p1[14:0];
	end
	assign q = qs[31:0];
	assign r = {rh, rl[16:0]};

`ifndef SYNTHESIS
	// tools/divrom.py's bounds, while the quotient has at most 33 bits
	logic [48:0] rt;
	always_ff @(posedge clk) begin
		rt <= r1;
		if (!rst && start && v != '0) begin $display("FAIL: div: started while one is under way"); $finish; end
		if (!rst && v[8] && n1[78:48] >> (s16 ? 0 : 16) == '0 && 66'(r1) >= 66'(d) * 66'd83223) begin $display("FAIL: div: q1 is too small"); $finish; end       // 1.27
		if (!rst && v[10] && n1[78:48] >> (s16 ? 0 : 16) == '0 && (66'(rt) + 66'(d) < 66'(q2) * 66'(d) || 66'(rt) * 66'd100 >= (66'(q2) * 66'd100 + 66'd35) * 66'(d))) begin
			$display("FAIL: div: q2 is wrong by more than one"); $finish; end
	end
`endif
endmodule
`default_nettype wire
