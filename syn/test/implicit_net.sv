// SPDX-License-Identifier: GPL-2.0-or-later
// Trap V1: the plain name `we` is used in a generate block and declared behind it, so Vivado drives the instance from a new, undriven
// wire.  The simulators connect it.  The messages it gives are in bad.txt.  (A select, .we(we[g]), or the short form .we is no implicit net.)
module implicit_net (input logic clk, d, output logic q);
	generate if (1) begin : g_r
		implicit_net_reg r (.clk, .we(we), .d, .q);
	end endgenerate
	logic we;
	always_ff @(posedge clk) we <= d;
endmodule
module implicit_net_reg (input logic clk, we, d, output logic q);
	always_ff @(posedge clk) if (we) q <= d;
endmodule
