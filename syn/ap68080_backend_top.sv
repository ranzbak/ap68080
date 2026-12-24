// SPDX-License-Identifier: GPL-2.0-only
// The back end with every port registered, for the out-of-context fit (T011).
`default_nettype none
module ap68080_backend_top
	import ap68080_pkg::*;
#(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter int DC_KB = ap68080_pkg::DC_KB,
	parameter int SB_N  = ap68080_pkg::SB_N
)(
	input  wire logic             clk, rst,
	input  wire logic [PIPES-1:0] in_v,
	input  wire uop_t [PIPES-1:0] in_uop,
	output logic                  in_rdy, redir,
	output logic [31:0]           target, dc_addr,
	input  wire logic             dc_cach,
	input  wire logic             w_we,
	input  wire logic [4:0]       w_wa,
	input  wire logic [63:0]      w_wd,
	input  wire logic [2:0][4:0]  w_ra,
	output logic      [2:0][63:0] w_rd,
	input  wire logic             fill_req, fill_cach,
	input  wire logic [31:4]      fill_addr,
	output logic                  fill_v, fill_last, fill_keep,
	output logic [31:0]           fill_data,
	input  wire logic             sup,
	output logic                  mem_req, mem_write, mem_instr, mem_line, mem_cach,
	output logic  [1:0]           mem_size,
	output logic [31:0]           mem_addr, mem_wdata,
	output logic  [2:0]           mem_fc,
	input  wire logic             mem_ack, mem_burst, mem_berr,
	input  wire logic [31:0]      mem_rdata
);
	typedef struct packed {
		logic             rst;
		logic [PIPES-1:0] in_v;
		uop_t [PIPES-1:0] in_uop;
		logic             dc_cach, w_we;
		logic [4:0]       w_wa;
		logic [63:0]      w_wd;
		logic [2:0][4:0]  w_ra;
		logic             fill_req, fill_cach;
		logic [31:4]      fill_addr;
		logic             sup, mem_ack, mem_burst, mem_berr;
		logic [31:0]      mem_rdata;
	} i_t;
	typedef struct packed {
		logic             in_rdy, redir;
		logic [31:0]      target, dc_addr;
		logic [2:0][63:0] w_rd;
		logic             fill_v, fill_last, fill_keep;
		logic [31:0]      fill_data;
		logic             mem_req, mem_write, mem_instr, mem_line, mem_cach;
		logic  [1:0]      mem_size;
		logic [31:0]      mem_addr, mem_wdata;
		logic  [2:0]      mem_fc;
	} o_t;
	i_t i;
	o_t o;
	always_ff @(posedge clk) begin
		i <= {rst, in_v, in_uop, dc_cach, w_we, w_wa, w_wd, w_ra, fill_req, fill_cach, fill_addr, sup, mem_ack, mem_burst, mem_berr,
		      mem_rdata};
		{in_rdy, redir, target, dc_addr, w_rd, fill_v, fill_last, fill_keep, fill_data, mem_req, mem_write, mem_instr, mem_line,
		 mem_cach, mem_size, mem_addr, mem_wdata, mem_fc} <= o;
	end
	ap68080_backend #(.PIPES(PIPES), .DC_KB(DC_KB), .SB_N(SB_N)) be (.clk, .rst(i.rst), .in_v(i.in_v), .in_uop(i.in_uop),
		.in_rdy(o.in_rdy), .redir(o.redir), .target(o.target), .dc_addr(o.dc_addr), .dc_cach(i.dc_cach),
		.w_we(i.w_we), .w_wa(i.w_wa), .w_wd(i.w_wd), .w_ra(i.w_ra), .w_rd(o.w_rd),
		.fill_req(i.fill_req), .fill_cach(i.fill_cach), .fill_addr(i.fill_addr), .fill_v(o.fill_v), .fill_last(o.fill_last),
		.fill_keep(o.fill_keep), .fill_data(o.fill_data), .sup(i.sup), .mem_req(o.mem_req), .mem_write(o.mem_write),
		.mem_instr(o.mem_instr), .mem_line(o.mem_line), .mem_cach(o.mem_cach), .mem_size(o.mem_size), .mem_addr(o.mem_addr),
		.mem_wdata(o.mem_wdata), .mem_fc(o.mem_fc), .mem_ack(i.mem_ack), .mem_burst(i.mem_burst), .mem_berr(i.mem_berr),
		.mem_rdata(i.mem_rdata)
`ifndef SYNTHESIS
		, .cmt()
`endif
		);
endmodule
`default_nettype wire
