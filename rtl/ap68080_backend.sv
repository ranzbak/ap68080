// SPDX-License-Identifier: GPL-2.0-only
// RR to WB: the wiring of register files, address stage, data cache, execute, commit and bus unit.
`default_nettype none
module ap68080_backend
	import ap68080_pkg::*;
#(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter int DC_KB = ap68080_pkg::DC_KB,
	parameter int SB_N  = ap68080_pkg::SB_N
)(
	input  wire logic                clk, rst,
	// D3
	input  wire logic    [PIPES-1:0] in_v,         // slot 0 first; taken when in_rdy
	input  wire uop_t    [PIPES-1:0] in_uop,
	output logic                     in_rdy,
	output logic                     redir,        // continue at target; uops offered in this clock are dropped
	output logic [31:0]              target,
	// regions: the address in DC1, and in the clock after it whether it may be cached
	output logic [31:0]              dc_addr,
	input  wire logic                dc_cach,
	// wide register file, for the 64-bit instructions (T030, T032)
	input  wire logic                w_we,
	input  wire logic [4:0]          w_wa,
	input  wire logic [63:0]         w_wd,
	input  wire logic [2:0][4:0]     w_ra,
	output logic      [2:0][63:0]    w_rd,
	// instruction line fill
	input  wire logic                fill_req, fill_cach,
	input  wire logic [31:4]         fill_addr,
	output logic                     fill_v, fill_last, fill_keep,
	output logic [31:0]              fill_data,
	// memory port
	input  wire logic                sup,
	output logic                     mem_req, mem_write, mem_instr, mem_line, mem_cach,
	output logic  [1:0]              mem_size,
	output logic [31:0]              mem_addr, mem_wdata,
	output logic  [2:0]              mem_fc,
	input  wire logic                mem_ack, mem_burst, mem_berr,
	input  wire logic [31:0]         mem_rdata
`ifndef SYNTHESIS
	,
	output commit_t [1:0]            cmt
`endif
);
	logic                        kill, kredir, commit, go, part_next, solo;
	logic [PIPES-1:0]            ag_v, ex_v, ex_mis;
	ex_t  [PIPES-1:0]            ag_x;
	logic [PIPES-1:0]            ex_d_v;
	logic [PIPES-1:0][4:0]       ex_d_reg;
	logic                        d1_v;
	ag_t                         d1;
	logic [1:0][4:0]             ra_ag;
	logic [1:0][31:0]            rd_ag;
	logic [PIPES-1:0][1:0][4:0]  ra_ex;
	logic [PIPES-1:0][1:0][31:0] rd_ex;
	logic [PIPES-1:0][31:0]      wb_res, ex_tgt;
	logic [PIPES:0]              rf_we;
	logic [PIPES:0][4:0]         rf_wa;
	logic [PIPES:0][31:0]        rf_wd;
	logic                        ld_ex, ld_wb, wb_slot, ex_slow, ex_st, ex_slot, st_push;
	logic [31:0]                 ld_q, ex_ea, ex_upd_val;
	logic  [1:0]                 ex_size;
	logic                        ex_upd_v, ccr_load;
	logic  [4:0]                 ex_upd_reg, ccr, ccr_arch;
	logic                        dw_v, dw_rdy, dr_v, dr_fill, dr_beat, dr_done;
	acc_t                        dw, dr;
	logic [31:0]                 dw_data;
	logic  [0:7]                 rd_be;
	logic  [3:0]                 rd_word;
	logic                        rd_err;
`ifndef SYNTHESIS
	logic [PIPES-1:0][31:0]      cp_pc;
	logic [PIPES-1:0][15:0]      cp_opw;
	logic [PIPES-1:0]            cp_fused;
	logic  [4:0]                 ccr_s0;
`endif
	assign redir   = kill && kredir;
	assign dc_addr = d1.ea;

	ap68080_rf #(.NW(PIPES + 1), .NR(2 * PIPES + 2), .DW(32)) low (.clk, .we(rf_we), .wa(rf_wa), .wd(rf_wd),
		.ra({ra_ex, ra_ag}), .rd({rd_ex, rd_ag}));
	ap68080_rf #(.NW(1), .NR(3), .DW(64)) wide (.clk, .we(w_we), .wa(w_wa), .wd(w_wd), .ra(w_ra), .rd(w_rd));
	ap68080_agen #(.PIPES(PIPES)) agen (.clk, .rst, .in_v, .in_uop, .in_rdy, .ra(ra_ag), .rd(rd_ag),
		.commit, .kill, .redir(kredir), .wb_res, .go, .part_next, .solo, .ag_v, .ag_x, .d1_v, .d1
`ifndef SYNTHESIS
		, .cp_pc, .cp_opw, .cp_fused
`endif
		);
	ap68080_dcache #(.PIPES(PIPES), .DC_KB(DC_KB), .SB_N(SB_N)) dcache (.clk, .rst, .d1_v, .d1, .d1_cach(dc_cach),
		.ld_ex, .ld_wb, .wb_slot, .ld_q, .ex_slow, .ex_st, .ex_slot, .ex_ea, .ex_size, .kill, .redir(kredir), .st_push, .wb_res,
		.go, .part_next, .solo, .dw_v, .dw, .dw_data, .dw_rdy, .dr_v, .dr_fill, .dr,
		.dr_beat, .dr_word(rd_word), .dr_be(rd_be), .dr_data(fill_data), .dr_done, .dr_err(rd_err));
	ap68080_exec #(.PIPES(PIPES)) exec (.clk, .rst, .kill, .ag_v, .ag_x, .d1, .ra(ra_ex), .rd(rd_ex),
		.ld_q, .ld_ex, .ld_wb, .st_ex_slot(ex_slot), .st_wb_slot(wb_slot), .ex_ea,
		.ex_v, .ex_d_v, .ex_d_reg, .ex_upd_v, .ex_upd_reg, .ex_upd_val, .ex_mis, .ex_tgt, .wb_res, .ccr, .ccr_load, .ccr_arch
`ifndef SYNTHESIS
		, .ccr_s0
`endif
		);
	ap68080_commit #(.PIPES(PIPES)) wb (.clk, .rst, .ex_v, .ex_d_v, .ex_d_reg, .ex_upd_v, .ex_upd_reg, .ex_upd_val, .ex_mis, .ex_tgt,
		.ex_slow, .ex_st, .ex_slot, .wb_res, .ccr, .kill, .redir(kredir), .target, .commit, .st_push, .ccr_load, .ccr_arch,
		.rf_we, .rf_wa, .rf_wd
`ifndef SYNTHESIS
		, .ccr_s0, .ex_ea, .ex_size, .cp_pc, .cp_opw, .cp_fused, .cmt
`endif
		);
	ap68080_biu biu (.clk, .rst, .sup, .dw_v, .dw, .dw_data, .dw_rdy, .dr_v, .dr_fill, .dr,
		.if_v(fill_req), .if_addr(fill_addr), .if_cach(fill_cach), .dr_beat, .if_beat(fill_v), .if_last(fill_last), .if_keep(fill_keep), .rd_word, .rd_be,
		.rd_data(fill_data), .dr_done, .rd_err,
		.mem_req, .mem_write, .mem_instr, .mem_line, .mem_cach, .mem_size, .mem_addr, .mem_wdata, .mem_fc,
		.mem_ack, .mem_burst, .mem_berr, .mem_rdata);
endmodule
`default_nettype wire
