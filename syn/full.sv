// SPDX-License-Identifier: GPL-2.0-or-later
// T012: the core in a device filled by NF blocks of syn/filler.sv on a second, relaxed clock (17.63 ns); they compete for
// placement and routing as the rest of an image does.  A register at every port of the core, so that its ports are timed.
// NB of the blocks have block RAMs: the rest of the design has 68 tiles.
`default_nettype none
module full #(parameter int PIPES = 1, parameter int NF = 12, parameter int NB = 12, parameter bit FTRANS_HW = 1'b1, parameter int FPU_BANK = ap68080_pkg::FPU_BANK) (
	input  wire logic         clk, clk2, rst_n, rst_req,
	output logic              rst_ack,
	output logic              mem_req, mem_write, mem_instr, mem_line, mem_cach,
	output logic  [1:0]       mem_size,
	output logic [31:0]       mem_addr, mem_wdata,
	output logic  [2:0]       mem_fc,
	input  wire logic         mem_ack, mem_burst, mem_berr,
	input  wire logic [31:0]  mem_rdata,
	input  wire logic         z2ram_ena, z3ram_ena0, z3ram_ena2, z3ram_rtg, ichip_ena, chip8m,
	input  wire logic  [4:0]  z3ram_base0,
	input  wire logic [15:0]  z3ram_blk,
	input  wire logic  [7:0]  z3ram_base2,
	input  wire logic  [1:0]  slow_cfg,
	input  wire logic         snoop_stb,
	input  wire logic [31:0]  snoop_addr,
	input  wire logic  [2:0]  ipl_n,
	output logic [31:0]       cacr_out, vbr_out,
	output logic              nresetout, cache_maint, debug_halted,
	output logic [31:0]       debug_pc,
	output logic [383:0]      debug_fe,
	output logic [31:0]       fill_q
);
	typedef struct packed {
		logic        rst_n, rst_req, ack, burst, berr;
		logic [31:0] rdata;
		logic        z2, z0, z3, rtg, ic, c8;
		logic  [4:0] b0;
		logic [15:0] blk;
		logic  [7:0] b2;
		logic  [1:0] slow;
		logic        ss;
		logic [31:0] sa;
		logic  [2:0] ipl;
	} i_t;
	typedef struct packed {
		logic        rst_ack, req, write, instr, line, cach;
		logic  [1:0] size;
		logic [31:0] addr, wdata;
		logic  [2:0] fc;
		logic [31:0] cacr, vbr;
		logic        nro, cm, halted;
		logic [31:0] pc;
		logic [383:0] fe;
	} o_t;
	i_t i;
	o_t o;
	always_ff @(posedge clk) begin
		i <= {rst_n, rst_req, mem_ack, mem_burst, mem_berr, mem_rdata, z2ram_ena, z3ram_ena0, z3ram_ena2, z3ram_rtg, ichip_ena, chip8m, z3ram_base0,
		      z3ram_blk, z3ram_base2, slow_cfg, snoop_stb, snoop_addr, ipl_n};
		{rst_ack, mem_req, mem_write, mem_instr, mem_line, mem_cach, mem_size, mem_addr, mem_wdata, mem_fc, cacr_out, vbr_out, nresetout,
		 cache_maint, debug_halted, debug_pc, debug_fe} <= o;
	end
	ap68080 #(.PIPES(PIPES), .FTRANS_HW(FTRANS_HW), .FPU_BANK(FPU_BANK)) dut (.clk, .rst_n(i.rst_n), .rst_req(i.rst_req), .rst_ack(o.rst_ack), .mem_req(o.req), .mem_write(o.write), .mem_instr(o.instr), .mem_line(o.line),
		.mem_cach(o.cach), .mem_size(o.size), .mem_blk(), .mem_addr(o.addr), .mem_wdata(o.wdata), .mem_fc(o.fc),
		.mem_ack(i.ack), .mem_burst(i.burst), .mem_berr(i.berr), .mem_lreq(), .mem_wv(), .mem_lroom(1'b0), .mem_lno(1'b0), .mem_rdata(i.rdata),
		.z2ram_ena(i.z2), .z3ram_ena0(i.z0), .z3ram_ena2(i.z3), .z3ram_rtg(i.rtg), .ichip_ena(i.ic), .chip8m(i.c8), .z3ram_base0(i.b0),
		.z3ram_blk(i.blk), .z3ram_base2(i.b2), .slow_cfg(i.slow), .snoop_stb(i.ss), .snoop_addr(i.sa), .ext_stb(1'b0), .ext_addr('0), .ext_busy(1'b0), .ext_scr(1'b0), .ext_card(1'b0), .scr_n(7'd0), .scr_all(1'b0), .snd_req(1'b0), .snd_ln(26'd0), .snd_ok(), .ipl_n(i.ipl), .ipl_v20(1'b0),
		.cacr_out(o.cacr), .vbr_out(o.vbr), .nresetout(o.nro), .cache_maint(o.cm), .debug_halted(o.halted), .debug_pc(o.pc), .debug_fe(o.fe));

	logic        rst2;
	logic [31:0] s0;
	wire  [31:0] s [NF+1];
	assign s[0] = s0;
	always_ff @(posedge clk2) begin rst2 <= !rst_n; s0 <= mem_rdata; fill_q <= s[NF]; end
	genvar g;
	generate for (g = 0; g < NF; g++) begin : g_f
		(* dont_touch = "yes" *)           // without it synthesis removes the whole chain, without a message
		filler #(.BR(g < NB ? 5 : 0)) f (.clk(clk2), .rst(rst2), .d(s[g]), .q(s[g+1]));
	end endgenerate
endmodule
`default_nettype wire
