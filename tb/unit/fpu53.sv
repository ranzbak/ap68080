// SPDX-License-Identifier: GPL-2.0-or-later
// The new FPU in the shell it is fitted in, and the imported 80-bit FPU, each on its own clock (tb_fpu53.cpp).
`include "syn/fpu53_sh.sv"
module fpu53 #(parameter PIPE = 1) (
	input  logic         clk, clk_o, nreset,
	// the new unit: everything "n_" is what its input registers take at the next edge
	input  logic         n_req, n_send,
	input  logic   [2:0] n_cls, n_fmt, n_sr, n_dr,
	input  logic   [6:0] n_opm,
	input  logic  [95:0] n_din,
	input  logic         n_fmwe, n_crwe, n_pcap, n_fsack, n_rwe, n_runimp, n_rbusy, n_ret15, n_rfpt15, n_rst,
	input  logic   [2:0] n_fmsel,
	input  logic   [1:0] n_crsel,
	input  logic  [31:0] n_crwd,
	input  logic   [3:0] n_rwf,
	input  logic   [7:0] n_cusave,
	output logic         done, pdone, unimp, unsupp, exc_req, pbusy, accepted, wb_ok,
	output logic   [7:0] exc_vec,
	output logic  [95:0] dout, fm_rdata,
	output logic  [31:0] cr_rdata,
	output logic         fs_unimp, fs_busy, fs_wbte15, resume,
	output logic  [15:0] fs_cmd1, fs_cmd3,
	output logic   [2:0] fs_stag, fs_dtag, fs_flags, fs_grs,
	output logic  [95:0] fs_fpt, fs_et, fs_wbt,
	output logic         idle, w_we, w_x,        // the state machine is idle; a register write, by the state machine
	output logic   [2:0] w_wa,
	output logic  [68:0] w_wd,
	// the old unit
	input  logic         o_req,
	input  logic   [2:0] o_cls, o_fmt, o_sr, o_dr,
	input  logic   [6:0] o_opm,
	input  logic  [95:0] o_din,
	input  logic         o_fmwe, o_crwe, o_pcap, o_rwe, o_runimp, o_rbusy, o_ret15, o_rfpt15,
	input  logic   [1:0] o_crsel,
	input  logic  [31:0] o_crwd,
	input  logic   [3:0] o_rwf,
	input  logic   [7:0] o_cusave,
	output logic         o_done, o_pdone, o_unimp, o_unsupp, o_exc, o_idle,
	output logic   [7:0] o_vec,
	output logic  [95:0] o_dout, o_fmrd,
	output logic  [31:0] o_crrd,
	output logic         o_fs_unimp, o_fs_busy, o_fs_wbte15,
	output logic  [15:0] o_fs_cmd1, o_fs_cmd3,
	output logic   [2:0] o_fs_stag, o_fs_dtag, o_fs_flags, o_fs_grs,
	output logic  [95:0] o_fs_fpt, o_fs_et, o_fs_wbt
);
fpu53_sh #(.PIPE(PIPE), .OREG(0)) n (.*, .used(), .bsun_en(), .cur_vec(), .fpcc(), .e1_pend(), .fs_fpiar());
assign idle = n.u_fpu.idle_r;
assign w_we = n.u_fpu.pend_we;
assign w_x  = n.u_fpu.cls_v;
assign w_wa = n.u_fpu.pend_wa;
assign w_wd = n.u_fpu.pend_wd;
wire o_pbusy;
assign o_idle = (o.fst == 5'd0) && !o_pbusy;
function automatic logic o_nice(input logic [95:0] d, input logic [2:0] f);      // (what its pipeline takes: no infinity, no NaN)
	o_nice = n.nice_mem(d, f) && !(f == 3'd1 && &d[94:87] || f == 3'd5 && &d[94:84] || f == 3'd2 && &d[94:80]) || (f == 3'd2 && d[63:0] == 64'd0 && !(&d[94:80]));
endfunction
ap040_fpu #(.PIPE(1)) o (
	.clk(clk_o), .nreset(nreset), .ce(1'b1), .req(o_req), .op_class(o_cls), .opmode(o_opm), .src_fmt(o_fmt),
	.src_r(o_sr), .dst_r(o_dr), .din(o_din), .din_nice(o_nice(o_din, o_fmt)), .done(o_done), .accepted(), .wb_ok(),
	.unimp(o_unimp), .unsupp(o_unsupp), .exc_req(o_exc), .exc_vec(o_vec), .dout(o_dout), .fpcc(),
	.cr_sel(o_crsel), .cr_we(o_crwe), .cr_wdata(o_crwd), .cr_rdata(o_crrd), .bsun_req(1'b0), .bsun_enable(),
	.ia_we(1'b0), .ia_wdata(32'd0), .fm_sel(o_dr), .fm_we(o_fmwe), .fm_wdata(o_din), .fm_rdata(o_fmrd),
	.fpu_used(), .pdone(o_pdone), .okv_next(), .sel_x(1'b0), .aok_x(1'b0), .bok_x(1'b0), .opmode_n(7'd0),
	.op_class_n(3'd0), .src_fmt_n(3'd0), .pbusy(o_pbusy),
	.fstate_unimp(o_fs_unimp), .fstate_cmd1(o_fs_cmd1), .fstate_cmd3(o_fs_cmd3), .fstate_stag(o_fs_stag),
	.fstate_dtag(o_fs_dtag), .fstate_flags(o_fs_flags), .fstate_fpt(o_fs_fpt), .fstate_et(o_fs_et),
	.fsave_ack(1'b0), .frestore_idle(1'b0), .frestore_unimp(o_runimp), .pend_capture(o_pcap), .cur_vec(),
	.frestore_e1_pend(), .frestore_cusavepc(o_cusave), .frestore_et15(o_ret15), .frestore_fpt15(o_rfpt15),
	.frestore_resume(), .fstate_grs(o_fs_grs), .fstate_wbte15(o_fs_wbte15), .fstate_busy(o_fs_busy),
	.fstate_wbt(o_fs_wbt), .fstate_fpiar_c(), .frestore_busy(o_rbusy), .frestore_we(o_rwe), .frestore_wf(o_rwf),
	.frestore_wd(o_crwd), .fp_reset(1'b0)
);
endmodule
