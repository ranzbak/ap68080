// SPDX-License-Identifier: GPL-2.0-only
// Placeholder with the ports of doc/INTERFACES.md section 1, so that the benches build before the core exists.
// It does nothing. T012 writes rtl/ap68080.sv and deletes this file.
module ap68080 #(
	parameter int PIPES     = 1,
	parameter bit FUSE      = 0,
	parameter bit X080      = 1,
	parameter bit FINT_HW   = 1,
	parameter int DC_KB     = 64,
	parameter int IC_KB     = 32,
	parameter int FPU_DIV   = 1,
	parameter bit FPU       = 1,
	parameter int BTC_N     = 1024,
	parameter int BTC_WAYS  = 4,
	parameter int BHT_N     = 4096,
	parameter int RAS_N     = 16,
	parameter int SB_N      = 4,
	parameter bit XC7       = 0
)(
	input  logic         clk, rst_n,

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
	input  logic   [2:0] ipl_n,

	output logic  [31:0] cacr_out, vbr_out,
	output logic         nresetout, cache_maint,
	output logic         debug_halted,
	output logic  [31:0] debug_pc,
	output logic [383:0] debug_fe
);
assign {mem_req, mem_write, mem_instr, mem_line, mem_cach, mem_size, mem_addr, mem_wdata, mem_fc} = '0;
assign {cacr_out, vbr_out, cache_maint, debug_halted, debug_pc, debug_fe} = '0;
assign nresetout = 1'b1;
endmodule
