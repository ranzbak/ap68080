// SPDX-License-Identifier: GPL-2.0-or-later
// One block of filler for syn/full.sv: an AMMX unit (logic, LUT RAM, multipliers) and BR block RAMs, all fed from the
// block before, so that nothing merges and nothing is trimmed.
`default_nettype none
module filler #(parameter int BR = 4) (
	input  wire logic        clk, rst,
	input  wire logic [31:0] d,
	output logic      [31:0] q
);
	logic [31:0] a, b, c, r;
	always_ff @(posedge clk) begin
		a <= d; b <= {a[18:0], a[31:19]} ^ d; c <= b + a;
		if (rst) begin a <= '0; b <= '0; c <= '0; end
	end
	ap68080_ammx am (.clk, .rst, .sub_n(b[4:1]), .opw_n(c[15:0]), .ext_n(c[31:16]), .st_ra('0), .st_pk(1'b0), .st_lo('0), .st_rd(), .st_be(), .v_n(1'b0), .ldw_n(1'b0), .ldw('0), .ex_v(c[0]), .sub(c[4:1]), .opw(a[15:0]), .ext(b[15:0]), .av(c), .bv(a ^ {b[15:0], b[31:16]}), .res(r));
	logic [31:0] m [BR+1];
	assign m[0] = r;
	genvar g;
	generate for (g = 0; g < BR; g++) begin : g_br
		ap68080_bram #(.AW(10), .DW(32), .NP(4), .OREG(1)) br (.clk, .we(b[3:0]), .wa(a[9:0]), .wd(m[g]), .ra(c[9:0]), .q(m[g+1]));
	end endgenerate
	always_ff @(posedge clk) q <= {m[BR][0], m[BR][31:1]} ^ r;     // rotated: with BR=0 m[BR] is r, and r ^ r removes the whole chain
endmodule
`default_nettype wire
