// SPDX-License-Identifier: GPL-2.0-or-later
// Instruction lengths, computed while a line is filled (pdl_t and its functions are in ap68080_pkg.sv):
//   ap68080_predec   the operation words of a long word -> lengths assuming brief index extensions (pdl_t): block RAM for bits 15:6
//                    (one, both words use it), then logic for bits 5:0.  Made by tools/ucode.py from the decoder's table (tools/isa.py)
//   ap68080_pdlen    pdl_t and the following words -> the predecode bits of the word (combinational)
`default_nettype none
module ap68080_predec import ap68080_pkg::pdl_t; #(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter bit X080  = ap68080_pkg::X080,
	parameter bit AMMX128 = ap68080_pkg::AMMX128
)(
	input  wire logic        clk, en,
	input  wire logic [1:0][15:0] iw,
	output pdl_t             q [2]    // two enabled clocks after iw
);
(* romstyle = "M10K", rom_style = "block" *) logic [35:0] rom [1024];
logic [35:0] r0, r1;
logic [8:0]  kn [2], kq [2];          // codes of bits 5:0
pdl_t        pn [2];
// with AMMX128 the moves of V registers have a length of their own, so another pair of tables
generate if (AMMX128) begin : g_t
	`include "gen/ap68080_predec_v.svh"
	initial begin
		`include "gen/ap68080_predec_v_rom.svh"
	end
	assign kn[0] = pcol(iw[0][5:0]); assign kn[1] = pcol(iw[1][5:0]);
	assign pn[0] = ppat(r0, kq[0]);  assign pn[1] = ppat(r1, kq[1]);
end else begin : g_t
	`include "gen/ap68080_predec.svh"
	initial begin
		`include "gen/ap68080_predec_rom.svh"
	end
	assign kn[0] = pcol(iw[0][5:0]); assign kn[1] = pcol(iw[1][5:0]);
	assign pn[0] = ppat(r0, kq[0]);  assign pn[1] = ppat(r1, kq[1]);
end endgenerate
always_ff @(posedge clk) if (en) r0 <= rom[iw[0][15:6]];
always_ff @(posedge clk) if (en) r1 <= rom[iw[1][15:6]];
genvar g;
generate for (g = 0; g < 2; g++) begin : g_w
	logic          amw, no1;          // no1: lane 1 of D2 cannot do it, whatever the table says
	always_ff @(posedge clk) if (en) begin
		kq[g] <= kn[g];
		amw <= iw[g][8];
		q[g]     <= pn[g];
		q[g].amw <= amw;
		if (no1) q[g].one <= 1'b0;
	end
	if (PIPES == 1) begin : g_p1
		assign no1 = 1'b1;
	end else if (X080) begin : g_x080
		assign no1 = 1'b0;
	end else begin : g_040
		`include "gen/ap68040_dec_pla.svh"
		always_ff @(posedge clk) if (en) no1 <= x080_only(iw[g]);
	end
end endgenerate
endmodule

module ap68080_pdlen import ap68080_pkg::*; #(
	parameter int PIPES = ap68080_pkg::PIPES
)(
	input  wire pdl_t             d,
	input  wire logic [3:1][15:0] w,     // the words that follow the operation word
	input  wire logic [3:1]       wv,    // ... and which of them are known
	input  wire logic             pre,   // the word in front of it may be a BANK prefix
	output pd_t                   pd
);
always_comb begin
	logic        rr, un;
	logic [1:0]  ix;
	logic [2:0]  e;
	logic [3:0]  t;
	rr = d.fpg && w[1][15:13] == 3'b000;
	ix = d.b[1:0] + (d.x1 ? d.l0 : 2'd0);                    // the index extension: EA1's, else EA0's (1 to 3)
	e  = pd_full(w[ix]);
	un = (d.fpg && !wv[1]) || ((d.x0 || d.x1) && !wv[ix]) || (d.x0 && rr) ||
	     (d.x0 && d.x1 && w[d.b[1:0]][8]);                   // EA1's place is not known then
	t  = {1'b0, d.b} + {2'b0, d.l1} + {1'b0, pd_ea0(d, w[1])} + ((d.x0 || d.x1) ? {1'b0, e} : 4'd0);
	e = (un || t > 4'd5) ? 3'd0 : t[2:0];
	pd = PIPES == 1 ? {d.br, e} : pd_enc(d.br, e, d.one && !pre && !un && t <= 4'd3 && !((d.x0 || d.x1) && w[ix][8]));
end
endmodule
`default_nettype wire
