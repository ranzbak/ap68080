// SPDX-License-Identifier: GPL-2.0-or-later
// Fit wrapper of the media unit: ap68080_ammx (AMMX128=0) or ap68080_ammxv (1), a register at every port, as in the core
// (ap68080_units.sv holds the uop of T for T+1, the data cache takes st_rd into st_w).
`default_nettype none
module ammx_fit import ap68040_pkg::*; #(parameter bit AMMX128 = 1'b0, parameter int LSW = 16) (
	input  wire logic         clk, rst, v_n, ldw_n, ex_n, st_pk,
	input  wire logic   [3:0] sub_n,
	input  wire logic  [15:0] opw_n, ext_n,
	input  wire logic   [5:0] st_ra,
	input  wire logic  [31:0] st_lo, av, bv,
	input  wire logic [127:0] ldw,
	output logic      [127:0] st_rd,
	output logic       [15:0] st_be,
	output logic       [31:0] res
);
	logic         rst_r, v_r, ldw_r, ex_r, pk_r, ex1;
	logic   [3:0] sub_r, sub1;
	logic  [15:0] opw_r, ext_r, opw1, ext1, be;
	logic   [5:0] ra_r;
	logic  [31:0] lo_r, av_r, bv_r, rs;
	logic [127:0] ld_r, rd;
	always_ff @(posedge clk) begin
		rst_r <= rst; v_r <= v_n; ldw_r <= ldw_n; ex_r <= ex_n; pk_r <= st_pk; sub_r <= sub_n; opw_r <= opw_n; ext_r <= ext_n; ra_r <= st_ra;
		lo_r <= st_lo; av_r <= av; bv_r <= bv; ld_r <= ldw;
		ex1 <= ex_r; sub1 <= sub_r; opw1 <= opw_r; ext1 <= ext_r;
		st_rd <= rd; st_be <= be; res <= rs;
	end
	generate
		if (AMMX128) begin : g
			ap68080_ammxv am (.clk, .rst(rst_r), .v_n(v_r), .ldw_n(ldw_r), .sub_n(sub_r), .opw_n(opw_r), .ext_n(ext_r), .st_ra(ra_r), .st_pk(pk_r), .st_lo(lo_r),
				.st_rd(rd), .st_be(be), .ex_v(ex1), .sub(sub1), .opw(opw1), .ext(ext1), .av(av_r), .bv(bv_r), .ldw(ld_r), .res(rs));
		end
		else begin : g
			ap68080_ammx #(.LSW(LSW)) am (.clk, .rst(rst_r), .v_n(v_r), .ldw_n(ldw_r), .sub_n(sub_r), .opw_n(opw_r), .ext_n(ext_r), .st_ra(ra_r), .st_pk(pk_r), .st_lo(lo_r),
				.st_rd(rd), .st_be(be), .ex_v(ex1), .sub(sub1), .opw(opw1), .ext(ext1), .av(av_r), .bv(bv_r), .ldw(ld_r), .res(rs));
		end
	endgenerate
endmodule
`default_nettype wire
