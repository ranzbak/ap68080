// SPDX-License-Identifier: GPL-2.0-or-later
module selfcpp #(parameter int N = 1) (input logic clk, output logic [31:0] q);
	initial q = 0;
	always_ff @(posedge clk) q <= q + N;
endmodule
