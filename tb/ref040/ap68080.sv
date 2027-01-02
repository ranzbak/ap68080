// SPDX-License-Identifier: GPL-2.0-or-later
// The AP68040 behind the AP68080's ports: the superproject's bridge, with nothing posted so that write bus errors
// reach the program.  tb/ref040/build.sh builds the benches with it, to check the benches and the test lists
// before the new core can run them.  Not part of the core.
module ap68080 #(
	parameter int PIPES   = 1,
	parameter bit FUSE    = 0,
	parameter bit PAIR_ST = 0,
	parameter bit PAIR_MA = 0,
	parameter bit PAIR_LU = 0,
	parameter bit PAIR_UN = 0,
	parameter bit X080    = 1,
	parameter bit FINT_HW = 0,
	parameter bit FTRANS_HW = 0,
	parameter int PCR_MODE = 0,
	parameter int FPU_DIV = 1,
	parameter bit EXT_WRITER = 0,
	parameter bit EXT_SCREEN = 0,
	parameter bit EXT_MAP = 0,
	parameter bit EXT_SOUND = 0,
	parameter int EXT_IDLE = 0
)(
	input  logic         clk, rst_n, rst_req,
	output logic         rst_ack,

	output logic         mem_req, mem_write, mem_instr, mem_line, mem_cach,
	output logic   [1:0] mem_size,
	output logic  [31:0] mem_addr, mem_wdata,
	output logic   [2:0] mem_fc,
	input  logic         mem_ack, mem_burst, mem_berr,
	input  logic  [31:0] mem_rdata,

	input  logic         z2ram_ena, z3ram_ena0, z3ram_ena2, z3ram_rtg, ichip_ena,
	input  logic   [4:0] z3ram_base0,
	input  logic  [15:0] z3ram_blk,
	input  logic   [7:0] z3ram_base2,
	input  logic   [1:0] slow_cfg,

	input  logic         snoop_stb,
	input  logic  [31:0] snoop_addr,
	/* verilator lint_off UNUSEDSIGNAL */
	input  logic         chip8m, ext_stb, ext_busy, ext_scr, ext_card, scr_all, snd_req,
	input  logic   [6:0] scr_n,
	input  logic  [31:6] snd_ln,
	output logic         snd_ok,
	input  logic  [21:6] ext_addr,
	input  logic         ipl_v20,
	/* verilator lint_on UNUSEDSIGNAL */
	input  logic   [2:0] ipl_n,

	output logic  [31:0] cacr_out, vbr_out,
	output logic         nresetout, cache_maint,
	output logic         debug_halted,
	output logic  [31:0] debug_pc,
	output logic [383:0] debug_fe
);
assign rst_ack = rst_req;                         // (its keyboard reset drops dirty lines)
// what +cb of tb_ap68080.sv drives: no effect here
/* verilator lint_off UNUSEDSIGNAL */
wire logic [31:0] dc_addr = '0;
logic dc_cb;
wire logic dc_wt = 1'b0;
/* verilator lint_on UNUSEDSIGNAL */
ap68040_minimig #(.AMMX(X080), .DUAL(PIPES == 2), .POSTWR(0), .POSTBLT(0), .STOREBUF(0)) u (
	.nreset(rst_n), .xinv_out(), .*
);
endmodule
