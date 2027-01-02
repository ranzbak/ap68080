// SPDX-License-Identifier: GPL-2.0-or-later
// The FPU and the one before T067 (tb/run_fdiv_old.sh makes tb/unit/fpu53_sh_old.sv from git) with the same inputs (tb_fdiv_pair.cpp).
`include "syn/fpu53_sh.sv"
module fdiv_pair (
	input  logic         clk, nreset,
	input  logic         n_req,
	input  logic   [2:0] n_cls, n_fmt, n_sr, n_dr,
	input  logic   [6:0] n_opm,
	input  logic  [95:0] n_din,
	input  logic         n_fmwe, n_crwe, n_pcap, n_rwe, n_runimp, n_rbusy, n_ret15, n_rfpt15,
	input  logic   [2:0] n_fmsel,
	input  logic   [1:0] n_crsel,
	input  logic  [31:0] n_crwd,
	input  logic   [3:0] n_rwf,
	output logic   [1:0] fin,                // {old, new}: the operation has ended (one clock)
	output logic   [1:0] idle,
	output logic [703:0] st [2],             // everything that can be seen
	output logic  [31:0] fpsr,               // the new unit's
	output logic   [2:0] kind                // its outcome: {unimplemented, data type, exception}
);
logic [1:0] done, pdone, unimp, unsupp, exc_req, pbusy, fs_unimp, fs_busy, fs_wbte15;
logic [7:0] vec [2], evec [2], cvec [2];
logic [95:0] dout [2], fm [2], fpt [2], et [2], wbt [2];
logic [31:0] cr [2];
logic [15:0] c1 [2], c3 [2];
logic [2:0] stag [2], dtag [2], fl [2], grs [2];
logic [2:0] kd [2];
assign kind = kd[0], fpsr = cr[0];
`define P(M, I) M #(.OREG(0)) u``I (.*, .n_fsack(1'b0), .n_rst(1'b0), .n_cusave(8'hFE), \
	.done(done[I]), .pdone(pdone[I]), .accepted(), .wb_ok(), .unimp(unimp[I]), .unsupp(unsupp[I]), .exc_req(exc_req[I]), .pbusy(pbusy[I]), .used(), .bsun_en(), \
	.exc_vec(vec[I]), .cur_vec(cvec[I]), .dout(dout[I]), .fm_rdata(fm[I]), .fpcc(), .cr_rdata(cr[I]), .fs_unimp(fs_unimp[I]), .fs_busy(fs_busy[I]), .fs_wbte15(fs_wbte15[I]), \
	.e1_pend(), .resume(), .fs_cmd1(c1[I]), .fs_cmd3(c3[I]), .fs_stag(stag[I]), .fs_dtag(dtag[I]), .fs_flags(fl[I]), .fs_grs(grs[I]), \
	.fs_fpt(fpt[I]), .fs_et(et[I]), .fs_wbt(wbt[I]), .fs_fpiar()); \
	assign idle[I] = u``I.u_fpu.idle_r && !pbusy[I];
`P(fpu53_sh, 0)
`P(fpu53_sh_old, 1)
always_comb for (int i = 0; i < 2; i++) begin
	fin[i] = done[i] | pdone[i] | unimp[i] | unsupp[i] | exc_req[i];
	st[i] = 704'({kd[i], evec[i], cvec[i], dout[i], fm[i], cr[i], fs_unimp[i], fs_busy[i], fs_wbte15[i], c1[i], c3[i], stag[i], dtag[i], fl[i], grs[i], fpt[i], et[i], wbt[i]});
end
always_ff @(posedge clk) for (int i = 0; i < 2; i++) if (fin[i]) begin kd[i] <= {unimp[i], unsupp[i], exc_req[i]}; evec[i] <= exc_req[i] ? vec[i] : 8'd0; end
endmodule
