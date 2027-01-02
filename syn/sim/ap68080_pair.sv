// SPDX-License-Identifier: GPL-2.0-or-later
// In place of the core in tb_ap68080.sv (+define+NETLIST, syn/netlist_regress.sh): the netlist drives the bus, the RTL runs
// beside it on the same inputs, and every output is compared at every clock.  While `bad` is 0 the two are the same machine
// for this program, clock counts included.
`default_nettype none
module ap68080_pair #(
	parameter int PIPES = 1, parameter bit FUSE = 1, PAIR_ST = 1, PAIR_MA = 1, PAIR_LU = 1, PAIR_UN = 1, PAIR_V = 0, X080 = 1, FINT_HW = 1, FTRANS_HW = 1, parameter int FPU_BANK = 0, PCR_MODE = 1, FPU_DIV = 1, parameter bit EXT_WRITER = 0, EXT_SCREEN = 0, EXT_MAP = 0, EXT_SOUND = 0, LONG_LINE = 0, STORE_B2B = 0, LINE_WB = 0, parameter int EXT_IDLE = 17, LSW = 4, parameter bit AMMX128 = 0
)(
	input  wire logic         clk, rst_n, rst_req,
	output logic              rst_ack, mem_req, mem_write, mem_instr, mem_line, mem_cach,
	output logic  [1:0]       mem_size,
	output logic  [3:0]       mem_blk,
	output logic [31:0]       mem_addr, mem_wdata,
	output logic  [2:0]       mem_fc,
	input  wire logic         mem_ack, mem_burst, mem_berr, mem_lroom, mem_lno,
	output logic              mem_lreq, mem_wv,
	input  wire logic [31:0]  mem_rdata,
	input  wire logic         z2ram_ena, z3ram_ena0, z3ram_ena2, z3ram_rtg, ichip_ena, chip8m,
	input  wire logic  [4:0]  z3ram_base0,
	input  wire logic [15:0]  z3ram_blk,
	input  wire logic  [7:0]  z3ram_base2,
	input  wire logic  [1:0]  slow_cfg,
	input  wire logic         snoop_stb,
	input  wire logic [31:0]  snoop_addr,
	input  wire logic         ext_stb, ext_busy, ext_scr, ext_card, scr_all, snd_req,
	input  wire logic  [6:0]  scr_n,
	input  wire logic [31:6]  snd_ln,
	output logic              snd_ok,
	input  wire logic [21:6]  ext_addr,
	input  wire logic  [2:0]  ipl_n,
	input  wire logic         ipl_v20,
	output logic [31:0]       cacr_out, vbr_out,
	output logic              nresetout, cache_maint, debug_halted,
	output logic [31:0]       debug_pc,
	output logic [383:0]      debug_fe
);
	typedef struct packed {
		logic        snd_ok, rst_ack, mem_req, mem_write, mem_instr, mem_line, mem_cach, nresetout, cache_maint, debug_halted, mem_lreq, mem_wv;
		logic  [1:0] mem_size;
		logic  [3:0] mem_blk;
		logic  [2:0] mem_fc;
		logic [31:0] mem_addr, mem_wdata, cacr_out, vbr_out, debug_pc;
	} out_t;
	out_t r, n;
	ap68080 #(.PAIR_V(PAIR_V), .LSW(LSW), .AMMX128(AMMX128), .PIPES(PIPES), .FUSE(FUSE), .PAIR_ST(PAIR_ST), .PAIR_MA(PAIR_MA), .PAIR_LU(PAIR_LU), .PAIR_UN(PAIR_UN), .X080(X080), .FINT_HW(FINT_HW), .FTRANS_HW(FTRANS_HW), .FPU_BANK(FPU_BANK), .PCR_MODE(PCR_MODE), .FPU_DIV(FPU_DIV), .EXT_WRITER(EXT_WRITER), .EXT_SCREEN(EXT_SCREEN), .EXT_MAP(EXT_MAP), .EXT_SOUND(EXT_SOUND), .LONG_LINE(LONG_LINE), .STORE_B2B(STORE_B2B), .LINE_WB(LINE_WB), .EXT_IDLE(EXT_IDLE)) rtl (
		.snd_ok(r.snd_ok), .rst_ack(r.rst_ack), .mem_req(r.mem_req), .mem_write(r.mem_write), .mem_instr(r.mem_instr), .mem_line(r.mem_line), .mem_cach(r.mem_cach),
		.nresetout(r.nresetout), .cache_maint(r.cache_maint), .debug_halted(r.debug_halted), .mem_size(r.mem_size), .mem_blk(r.mem_blk), .mem_lreq(r.mem_lreq), .mem_wv(r.mem_wv), .mem_fc(r.mem_fc),
		.mem_addr(r.mem_addr), .mem_wdata(r.mem_wdata), .cacr_out(r.cacr_out), .vbr_out(r.vbr_out), .debug_pc(r.debug_pc), .debug_fe(), .*);
	n_ap68080 net (
		.snd_ok(n.snd_ok), .rst_ack(n.rst_ack), .mem_req(n.mem_req), .mem_write(n.mem_write), .mem_instr(n.mem_instr), .mem_line(n.mem_line), .mem_cach(n.mem_cach),
		.nresetout(n.nresetout), .cache_maint(n.cache_maint), .debug_halted(n.debug_halted), .mem_size(n.mem_size), .mem_blk(n.mem_blk), .mem_lreq(n.mem_lreq), .mem_wv(n.mem_wv), .mem_fc(n.mem_fc),
		.mem_addr(n.mem_addr), .mem_wdata(n.mem_wdata), .cacr_out(n.cacr_out), .vbr_out(n.vbr_out), .debug_pc(n.debug_pc), .debug_fe(), .*);
	assign {snd_ok, rst_ack, mem_req, mem_write, mem_instr, mem_line, mem_cach, nresetout, cache_maint, debug_halted, mem_lreq, mem_wv, mem_size, mem_blk, mem_fc,
	        mem_addr, mem_wdata, cacr_out, vbr_out, debug_pc} = n;
	assign debug_fe = '0;

	int bad = 0, clocks = 0;
	always_ff @(posedge clk) begin
		clocks <= clocks + 1;
		if (rst_n && n != r) begin
			bad <= bad + 1;
			if (bad < 3) begin
				$display("DIFFERS netlist and RTL, clock %0d:", clocks);
				$display("  net req=%b wr=%b line=%b size=%0d fc=%0d a=%08x d=%08x pc=%08x halted=%b flags=%b cacr=%08x vbr=%08x", n.mem_req, n.mem_write, n.mem_line,
				         n.mem_size, n.mem_fc, n.mem_addr, n.mem_wdata, n.debug_pc, n.debug_halted, {n.rst_ack, n.mem_instr, n.mem_cach, n.nresetout, n.cache_maint}, n.cacr_out, n.vbr_out);
				$display("  rtl req=%b wr=%b line=%b size=%0d fc=%0d a=%08x d=%08x pc=%08x halted=%b flags=%b cacr=%08x vbr=%08x", r.mem_req, r.mem_write, r.mem_line,
				         r.mem_size, r.mem_fc, r.mem_addr, r.mem_wdata, r.debug_pc, r.debug_halted, {r.rst_ack, r.mem_instr, r.mem_cach, r.nresetout, r.cache_maint}, r.cacr_out, r.vbr_out);
			end
		end
	end
endmodule
`default_nettype wire
