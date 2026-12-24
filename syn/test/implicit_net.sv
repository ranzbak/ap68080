// SPDX-License-Identifier: GPL-2.0-only
// Trap V1: `we` is used before its declaration, so Vivado drives the instance from a new, undriven wire.
// The simulators connect it. For the netlist regression (T050); the messages it gives are in bad.txt.
module implicit_net #(parameter int N = 2) (input logic clk, d, output logic [N-1:0] q);
	generate for (genvar g = 0; g < N; g++) begin : g_r
		implicit_net_reg r (.clk, .we(we[g]), .d, .q(q[g]));
	end endgenerate
	logic [N-1:0] we;
	always_ff @(posedge clk) we <= {N{d}};
endmodule
module implicit_net_reg (input logic clk, we, d, output logic q);
	always_ff @(posedge clk) if (we) q <= d;
endmodule
