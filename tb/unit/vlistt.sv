// SPDX-License-Identifier: GPL-2.0-or-later
// For tb_vlistt.cpp: ap68080_vlist with the record it gets from D2, flat.
`default_nettype none
module vlistt
	import ap68040_pkg::*;
(
	input  wire logic        clk, load, step,
	input  wire logic [15:0] op, x,
	input  wire logic  [3:0] m,
	input  wire logic  [2:0] r, xr,
	input  wire logic        xa, bs, is, ba,
	output logic             t, lt, last, low, tmp, drop, rs,
	output logic  [4:0]      n,
	output logic  [1:0]      k,
	output logic  [9:0]      off,
	output logic [10:0]      amt
);
	ap68080_pkg::drec_t f, h;
	always_comb begin
		f = '0; f.v = 1'b1; f.opw = op; f.ext1 = x; f.ba = ba;
		f.ea0.m = m; f.ea0.r = r; f.ea0.xr = xr; f.ea0.xa = xa; f.ea0.bs = bs; f.ea0.is = is;
	end
	always_ff @(posedge clk) if (load) h <= f;
	ap68080_pkg::vlist_t q;
	ap68080_vlist dut (.clk, .load, .f, .h, .step, .q);
	assign {t, lt, last, n, low, tmp, k, drop, rs, off, amt} = q;
endmodule
`default_nettype wire
