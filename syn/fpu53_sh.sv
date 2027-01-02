// SPDX-License-Identifier: GPL-2.0-or-later
// ap68080_fpu with its surroundings as registers: every input comes from a flip-flop and the operands' ready flags are
// selected a clock ahead, as in rtl/ap68040_fpif.sv; OREG=1 registers the outputs too.  The fit of this module times
// the unit's input and output paths, which an out-of-context fit of the bare unit does not.  tb/unit/fpu53.sv
// simulates the same module with OREG=0.
`default_nettype none
module fpu53_sh #(parameter PIPE = 1, parameter OREG = 1, parameter bit BANK = 1'b0) (
	input  wire         clk, nreset,
	input  wire         n_req, n_send,     // (the END of an integer's store)
	input  wire   [2:0] n_cls, n_fmt, n_sr, n_dr,
	input  wire   [6:0] n_opm,
	input  wire  [95:0] n_din,             // also FMOVEM's data
	input  wire         n_fmwe,
	input  wire   [2:0] n_fmsel,
	input  wire         n_crwe,
	input  wire   [1:0] n_crsel,
	input  wire  [31:0] n_crwd,
	input  wire         n_pcap, n_fsack, n_rwe, n_runimp, n_rbusy, n_ret15, n_rfpt15, n_rst,
	input  wire   [3:0] n_rwf,
	input  wire   [7:0] n_cusave,
	output wire         done, pdone, accepted, wb_ok, unimp, unsupp, exc_req, pbusy, used, bsun_en,
	output wire   [7:0] exc_vec, cur_vec,
	output wire  [95:0] dout, fm_rdata,
	output wire   [3:0] fpcc,
	output wire  [31:0] cr_rdata,
	output wire         fs_unimp, fs_busy, fs_wbte15, e1_pend, resume,
	output wire  [15:0] fs_cmd1, fs_cmd3,
	output wire   [2:0] fs_stag, fs_dtag, fs_flags, fs_grs,
	output wire  [95:0] fs_fpt, fs_et, fs_wbt,
	output wire  [31:0] fs_fpiar
);
/* verilator lint_off UNUSEDSIGNAL */
function automatic logic nice_mem(input logic [95:0] d, input logic [2:0] f);    // ap68040_fpif.sv
	case (f)
		3'd0, 3'd4, 3'd6: nice_mem = 1'b1;
		3'd1: nice_mem = (&d[94:87]) ? d[86] || d[85:64] == 22'd0
		                 : (d[94:64] == 31'd0) || (d[94:87] >= 8'd67 && d[94:87] <= 8'd187);
		3'd5: nice_mem = (&d[94:84]) ? d[83] || d[82:32] == 51'd0
		                 : (d[94:32] == 63'd0) || (d[94:84] >= 11'd963 && d[94:84] <= 11'd1083);
		3'd2: nice_mem = (&d[94:80]) ? d[62] || d[61:0] == 62'd0
		                 : d[63] ? (d[94:80] >= 15'd16323 && d[94:80] <= 15'd16443) : (d[62:0] == 63'd0 && !(&d[94:93]));
		default: nice_mem = 1'b0;
	endcase
endfunction
/* verilator lint_on UNUSEDSIGNAL */
logic        req, st_end, fmwe, crwe, pcap, fsack, rwe, runimp, rbusy, ret15, rfpt15, rst, nice, aok, bok;
logic  [2:0] cls, fmt, sr, dr, fmsel;
logic  [6:0] opm;
logic [95:0] din;
logic  [1:0] crsel;
logic [31:0] crwd;
logic  [3:0] rwf;
logic  [7:0] cusave;
wire         n_aok, n_bok;
always_ff @(posedge clk) begin
	st_end <= n_send & nreset;
	{req, cls, fmt, sr, dr, opm, din} <= {n_req & nreset, n_cls, n_fmt, n_sr, n_dr, n_opm, n_din};
	{fmwe, fmsel, crwe, crsel, crwd} <= {n_fmwe & nreset, n_fmsel, n_crwe & nreset, n_crsel, n_crwd};
	{pcap, fsack, rwe, runimp, rst} <= {n_pcap, n_fsack, n_rwe, n_runimp, n_rst} & {5{nreset}};
	{rbusy, ret15, rfpt15, rwf, cusave} <= {n_rbusy, n_ret15, n_rfpt15, n_rwf, n_cusave};
	nice <= nice_mem(n_din, n_fmt);
	aok  <= n_aok;
	bok  <= n_bok;
end
typedef struct packed {                 // the outputs, in the order of the assignment below
	logic        done, pdone, accepted, wb_ok, unimp, unsupp, exc_req, pbusy, used, bsun_en;
	logic  [7:0] exc_vec, cur_vec;
	logic [95:0] dout, fm_rdata;
	logic  [3:0] fpcc;
	logic [31:0] cr_rdata;
	logic        fs_unimp, fs_busy, fs_wbte15, e1_pend, resume;
	logic [15:0] fs_cmd1, fs_cmd3;
	logic  [2:0] fs_stag, fs_dtag, fs_flags, fs_grs;
	logic [95:0] fs_fpt, fs_et, fs_wbt;
	logic [31:0] fs_fpiar;
} o_t;
o_t o, oq;
always_ff @(posedge clk) oq <= o;
assign {done, pdone, accepted, wb_ok, unimp, unsupp, exc_req, pbusy, used, bsun_en, exc_vec, cur_vec, dout, fm_rdata,
        fpcc, cr_rdata, fs_unimp, fs_busy, fs_wbte15, e1_pend, resume, fs_cmd1, fs_cmd3, fs_stag, fs_dtag, fs_flags,
        fs_grs, fs_fpt, fs_et, fs_wbt, fs_fpiar} = (OREG != 0) ? oq : o;
struct packed {logic taken, nmw, en0, soon, eok, p1; logic [2:0] ce, cp; logic st_ok; logic [7:0] ns, wr; logic [31:0] st;} un;
wire unused = &{1'b0, un};
ap68080_fpu #(.PIPE(PIPE), .BANK(BANK)) u_fpu (
	.clk(clk), .nreset(nreset), .ce(1'b1),
	.req(req), .op_class(cls), .opmode(opm), .src_fmt(fmt), .src_r({2'd0, sr}), .dst_r({2'd0, dr}), .res_r({2'd0, dr}), .bk(1'b0), .din(din), .din_nice(nice),
	.done(o.done), .accepted(o.accepted), .wb_ok(o.wb_ok), .unimp(o.unimp), .unsupp(o.unsupp), .exc_req(o.exc_req),
	.exc_vec(o.exc_vec), .dout(o.dout), .fpcc(o.fpcc), .cp_v(crwe), .cp_t(crsel[0]), .cc_e(un.ce), .cc_eok(un.eok), .cc_p(un.cp), .p1_busy(un.p1),
	.cr_sel(crsel), .cr_we(crwe), .cr_wdata(crwd), .cr_rdata(o.cr_rdata), .bsun_req(1'b0), .bsun_enable(o.bsun_en),
	.ia_we(1'b0), .ia_wdata(32'd0),
	.fm_sel(fmsel), .fm_we(fmwe), .fm_wdata(din), .fm_rdata(o.fm_rdata),
	.st_end(st_end), .use_set(1'b0), .fpu_used(o.used), .pdone(o.pdone), .src_n({2'd0, n_sr}), .dst_n({2'd0, n_dr}), .aok_n(n_aok), .bok_n(n_bok), .sel_x(1'b1), .aok_x(aok), .bok_x(bok),
	.opmode_n(n_opm), .op_class_n(n_cls), .src_fmt_n(n_fmt), .n_ld(1'b1), .taken(un.taken), .fr_ns(un.ns), .nmw(un.nmw), .wr_n(un.wr), .st_rn({2'd0, dr}), .st_ok(un.st_ok), .st_ra({n_fmt, 2'd0, dr, fmsel[1:0]}), .st_rd(un.st), .st_r2(), .en0(un.en0), .pbusy(o.pbusy), .soon(un.soon),
	.fstate_unimp(o.fs_unimp), .fstate_busy(o.fs_busy), .fstate_wbte15(o.fs_wbte15),
	.frestore_e1_pend(o.e1_pend), .frestore_resume(o.resume),
	.fstate_cmd1(o.fs_cmd1), .fstate_cmd3(o.fs_cmd3),
	.fstate_stag(o.fs_stag), .fstate_dtag(o.fs_dtag), .fstate_flags(o.fs_flags), .fstate_grs(o.fs_grs),
	.fstate_fpt(o.fs_fpt), .fstate_et(o.fs_et), .fstate_wbt(o.fs_wbt), .fstate_fpiar_c(o.fs_fpiar),
	.fsave_ack(fsack), .frestore_idle(1'b0), .frestore_unimp(runimp), .pend_capture(pcap), .cur_vec(o.cur_vec),
	.frestore_cusavepc(cusave), .frestore_et15(ret15), .frestore_fpt15(rfpt15), .frestore_busy(rbusy),
	.frestore_we(rwe), .frestore_wf(rwf), .frestore_wd(crwd), .fp_reset(rst)
);
endmodule
`default_nettype wire
