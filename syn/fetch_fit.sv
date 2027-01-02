// SPDX-License-Identifier: GPL-2.0-or-later
// Fit wrapper of ap68080_fetch: a register at every port, as in the core (EX, D2, D3 and the bus unit drive registers).
// Without it the stall and redirect paths would start at ports and not be timed.
`default_nettype none
module fetch_fit import ap68080_pkg::*; #(parameter int PIPES = 1) (
	input  wire logic        clk, rst_n,
	output logic [PIPES-1:0] d1_v,
	output dslot_t           d1 [PIPES],
	input  wire logic        stall, ex_v, dec_v, fill_v, fill_last, fill_keep, inv_v, inv_all,
	input  wire logic [31:1] ex_pc, dec_last, dec_target,
	input  wire bres_t       res,
	input  wire brk_t        dec_kind,
	input  wire logic [31:0] fill_data,
	input  wire logic [31:6] inv_addr,
	output logic [31:1]      ras_top,
	output logic [15:3]      d1_nop,
	output logic             fill_req, inv_rdy, inv_done, inv_hit,
	output logic [31:4]      fill_addr,
	output logic [31:16]     miss_addr,
	input  wire logic        miss_dev, empty,
	input  wire logic [31:6] st_ln,
	output logic             st_hit, st_new,
	input  wire logic        fill_bad,
	output logic             fe_v,
	output logic [31:1]      fe_pc, fe_fa
);
logic [31:6] st_ln_r; logic st_hit_w, st_new_w, fill_bad_r, fe_v_w; logic [31:1] fe_pc_w, fe_fa_w;
logic rst_n_r, stall_r, ex_v_r, dec_v_r, fill_v_r, fill_last_r, fill_keep_r, inv_v_r, inv_all_r;
logic [31:1] ex_pc_r, dec_last_r, dec_target_r, ras_top_w;
bres_t res_r; brk_t dec_kind_r; logic [31:0] fill_data_r; logic [31:6] inv_addr_r;
logic [PIPES-1:0] d1_v_w; dslot_t d1_w [PIPES];
logic fill_req_w, inv_rdy_w, inv_done_w, inv_hit_w; logic [31:4] fill_addr_w; logic [31:16] miss_addr_w; logic miss_dev_r, empty_r; logic [15:3] d1_nop_w;
always_ff @(posedge clk) begin
	{rst_n_r, stall_r, ex_v_r, dec_v_r, fill_v_r, fill_last_r, fill_keep_r, inv_v_r, inv_all_r} <=
		{rst_n, stall, ex_v, dec_v, fill_v, fill_last, fill_keep, inv_v, inv_all};
	miss_addr <= miss_addr_w; miss_dev_r <= miss_dev; empty_r <= empty;
	ex_pc_r <= ex_pc; dec_last_r <= dec_last; dec_target_r <= dec_target; res_r <= res; dec_kind_r <= dec_kind;
	fill_data_r <= fill_data; inv_addr_r <= inv_addr;
	d1_v <= d1_v_w; d1 <= d1_w; ras_top <= ras_top_w; d1_nop <= d1_nop_w;
	fill_bad_r <= fill_bad; fe_v <= fe_v_w; fe_pc <= fe_pc_w; fe_fa <= fe_fa_w;
	st_ln_r <= st_ln; st_hit <= st_hit_w; st_new <= st_new_w;
	fill_req <= fill_req_w; inv_rdy <= inv_rdy_w; inv_done <= inv_done_w; inv_hit <= inv_hit_w; fill_addr <= fill_addr_w;
end
ap68080_fetch #(.PIPES(PIPES)) u (.clk, .rst_n(rst_n_r), .d1_v(d1_v_w), .d1(d1_w), .stall(stall_r), .d1_nop(d1_nop_w),
	.ex_v(ex_v_r), .exc(1'b0), .ex_pc(ex_pc_r), .res(res_r), .dec_v(dec_v_r), .dec_kind(dec_kind_r), .dec_last(dec_last_r),
	.dec_target(dec_target_r), .ras_top(ras_top_w), .miss_addr(miss_addr_w), .miss_dev(miss_dev_r), .empty(empty_r), .fill_req(fill_req_w), .fill_addr(fill_addr_w), .fill_v(fill_v_r),
	.fill_data(fill_data_r), .fill_last(fill_last_r), .fill_keep(fill_keep_r), .inv_v(inv_v_r), .inv_all(inv_all_r),
	.inv_addr(inv_addr_r), .inv_rdy(inv_rdy_w), .inv_done(inv_done_w), .inv_hit(inv_hit_w),
	.st_ln(st_ln_r), .st_hit(st_hit_w), .st_new(st_new_w),
	.tag_we(), .tag_wv(), .tag_ln(), .fl_on(), .fl_kill(), .sn_ln(st_ln_r[11:6]), .sn_gone(), .fill_bad(fill_bad_r), .fe_v(fe_v_w), .fe_pc(fe_pc_w), .fe_fa(fe_fa_w));
endmodule
`default_nettype wire
