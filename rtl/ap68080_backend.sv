// SPDX-License-Identifier: GPL-2.0-or-later
// RR to WB: the wiring of register files, address stage, data cache, execute, commit and bus unit.
`default_nettype none
module ap68080_backend
	import ap68080_pkg::*;
#(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter bit FUSE_ON = ap68080_pkg::FUSE,
	parameter int DC_KB = ap68080_pkg::DC_KB,
	parameter int SB_N  = ap68080_pkg::SB_N,
	parameter bit EXT_WRITER = ap68080_pkg::EXT_WRITER,
	parameter bit EXT_SCREEN = ap68080_pkg::EXT_SCREEN,
	parameter bit EXT_MAP  = ap68080_pkg::EXT_MAP,
	parameter bit EXT_SOUND = ap68080_pkg::EXT_SOUND,
	parameter bit LONG_LINE = ap68080_pkg::LONG_LINE,
	parameter bit STORE_B2B = ap68080_pkg::STORE_B2B,
	parameter bit LINE_WB = ap68080_pkg::LINE_WB,
	parameter int EXT_IDLE = ap68080_pkg::EXT_IDLE,
	parameter bit PAIR_V = ap68080_pkg::PAIR_V,
	parameter int LSW   = ap68080_pkg::LSW,
	parameter bit BLOCK_ST = ap68080_pkg::BLOCK_ST,
	parameter bit TWO_LN = ap68080_pkg::TWO_LN,
	parameter bit AMMX128 = ap68080_pkg::AMMX128,
	parameter bit FPU_ON  = ap68080_pkg::FPU,
	parameter bit X080_ON = ap68080_pkg::X080,
	parameter bit FINT_ON = ap68080_pkg::FINT_HW,
	parameter bit FTRANS_ON = ap68080_pkg::FTRANS_HW,
	parameter int FPU_BANK = ap68080_pkg::FPU_BANK,
	parameter int PCR_M   = ap68080_pkg::PCR_MODE
)(
	input  wire logic                clk, rst,
	// D3
	input  wire logic    [PIPES-1:0] in_v,         // slot 0 first; taken when in_rdy
	input  wire uop_t    [PIPES-1:0] in_uop,
	output logic                     in_rdy, in_room, empty,
	output logic                     redir,        // everything in front dies; uops offered in this clock are dropped
	output logic                     jump,         // ... and the front end continues at target.  Without it:
	output logic                     hold,         // ... a level from the next clock on: nothing but this record
	output logic                     x_v,
	output logic  [9:0]              x_rt,
	output logic [31:0]              x_pc,
	output logic [31:0]              target,
	output bres_t                    res,          // a branch has been resolved; the one that redirects: with redir
	// regions: the address in DC1, and in the clock after it whether it may be cached
	output logic [31:0]              dc_addr,
	output logic                     dc_su,        // ... FC2
	output logic                     dc_mnt,       // the data cache works on its lines: dc_cach must be high
	input  wire logic                dc_cach, dc_cb, dc_wp, dc_blk,     // may be cached; copyback; write protected; stores may go 16 bytes at a time
	input  wire logic                dc_de,        // the data cache may take new lines (CACR.DE)
	// the unit behind the data cache (EXT_WRITER, ap68080_dcache.sv)
	input  wire logic                ext_stb, ext_busy, ext_scr, ext_card, scr_all, snd_req,
	input  wire logic [6:0]          scr_n,
	input  wire logic [31:6]         snd_ln,
	output logic                     snd_ok,
	input  wire logic [5:0]          ext_wtb,
	input  wire logic [21:6]         ext_ln,
	output logic                     dc_wt,        // dc_cb must be low
	// wide register file, for the 64-bit instructions (T030, T032)
	input  wire logic                w_we,
	input  wire logic [4:0]          w_wa,
	input  wire logic [63:0]         w_wd,
	input  wire logic [2:0][4:0]     w_ra,
	output logic      [2:0][63:0]    w_rd,
	// instruction line fill
	input  wire logic                fill_req, fill_cach,
	input  wire logic                fill_dc,      // the data cache may have it
	input  wire logic [31:4]         fill_addr,
	output logic                     fill_v, fill_last, fill_keep, fill_bad,
	output logic [31:0]              fill_data,
	input  wire logic                fe_v,         // a bus error instead of the next instruction
	input  wire logic [31:1]         fe_pc, fe_fa,
	// control registers; instruction cache invalidation (ap68080_units.sv)
	output logic                     smode, master,
	output logic                     ix_v,         // LOADI, STOREI: a register's number
	output logic  [5:0]              ix,
	output logic [31:0]              cacr, vbr,
	output logic [3:0][31:0]         tt,
	output logic                     inv_v, inv_all,
	output logic [31:6]              inv_addr,
	input  wire logic                inv_rdy, inv_done,
	// stores into code (ap68080_fetch.sv); the invalidation of their lines
	output logic [31:6]              st_ln,
	input  wire logic                st_hit, st_new,
	output logic                     xi_v,
	output logic [31:6]              xi_ln,
	input  wire logic                xi_busy, refetch,
	// a reset is wanted, and may come
	input  wire logic                rst_req,
	output logic                     rst_ack,
	output logic                     halted,       // a double fault, or something the core cannot do yet
	output logic [31:0]              dbg_pc,       // the oldest instruction
	input  wire logic  [2:0]         ipl_n,
	input  wire logic                ipl_v20,
	output logic                     nresetout,
	// memory port
	output logic                     mem_req, mem_write, mem_instr, mem_line, mem_cach,
	output logic  [3:0]              mem_blk,
	output logic  [1:0]              mem_size,
	output logic [31:0]              mem_addr, mem_wdata,
	output logic  [2:0]              mem_fc,
	input  wire logic                mem_ack, mem_burst, mem_berr,
	output logic                     mem_lreq, mem_wv,
	input  wire logic                mem_lroom, mem_lno,
	input  wire logic [31:0]         mem_rdata
`ifndef SYNTHESIS
	,
	output commit_t [1:0]            cmt
`endif
);
	logic                        ex_code, st_code, if_ok, clear, flushed;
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
	logic [PIPES-1:0][1:0]       rfv_ex;
	logic [PIPES-1:0][1:0][2:0]  rfs_ex;
	logic [PIPES-1:0][1:0][31:0] rd_ex;
	logic [PIPES-1:0][31:0]      wb_res, ex_tgt;
	logic [PIPES:0]              rf_we;
	logic [PIPES:0][4:0]         rf_wa;
	logic [PIPES:0][31:0]        rf_wd;
	logic                        solo3, dep_cf, dep_ov;
	logic [2:0]                  st_cnt;
	logic                        ld_ex, ld_wb, wb_slot, ex_slow, ex_st, ex_slot, st_push;
	logic [31:0]                 ld_q, ex_ea, ex_upd_val;
	logic  [1:0]                 ex_size;
	logic [127:0]                ld_w, st_w;     // LSW=16, the first byte on top: a wide load's data, in EX; a wide store's, one clock behind its st_push
	logic [15:0]                 st_be;          // ... and its bytes that are written, in the same clock; bit 15: the first
	logic                        ex_upd_v, ccr_load;
	logic  [4:0]                 ex_upd_reg, ccr, ccr_arch;
	logic                        dw_v, dr_v, dr_fill, dr_beat, dr_done;
	acc_t                        dw, dr;
	logic [31:0]                 dw_data;
	logic  [0:7]                 rd_be;
	logic  [3:0]                 rd_word;
	logic                        rd_err;
	winfo_t                      dw_i;
	logic                        w_end, w_bad, we_v, we_st, we_over, we_pop, we_push, we_frz, we_ld, dw_go, dw_free, dw_ln, l_1, l_v, l_e;
	logic  [3:0]                 l_a;
	logic [31:0]                 w_addr, w_data, we_fa, we_data;
	logic  [9:0]                 we_ssw;
`ifndef SYNTHESIS
	logic [PIPES-1:0][31:0]      cp_pcs;
	logic [PIPES-1:0][15:0]      cp_opw;
	logic [PIPES-1:0]            cp_fused, cp_last;
	logic  [4:0]                 ccr_s0, owe, owe_s0;
	logic  [4:0][2:0]            owt;
	late_t                       wl;
	commit_t [1:0]               cmt_c, cmt_wb;
	ap68080_cmtq cmtq (.clk, .rst, .in(cmt_wb), .in_16(AMMX128 && cmt_c[0].store && wd[3][1]), .st_be, .wl, .owe, .owe0(owe_s0), .owt, .lw, .u_res, .cmt);
`endif
	late_t                       lw;
	logic                        ln_v, u_late;
	logic  [4:0]                 ln_d, l_arch;
	logic  [5:0]                 wst_ra;
	logic                        wst_pk;
	logic  [1:0]                 wst_k;
	logic  [2:0]                 now;
	logic [127:0]                wst_rd, st_wn;  // st_wn: st_w a clock earlier
	logic [15:0]                 wst_be;
	logic [31:0]                 wst_f2, fst_r2, fget_r2;
	logic  [9:0]                 fst_ra;
	logic  [7:0]                 fp_bsy;
	logic  [4:0]                 fst_rn;
	logic [31:0]                 fst_rd;
	logic [PIPES:0]              cm_we;
	logic [PIPES:0][4:0]         cm_wa;
	logic [PIPES:0][31:0]        cm_wd;
	bside_t                      cp_bs;
	ee_t                         ux;
	logic                        ex_w, ex_first, ex_rd, ex_taken, ex_trap, ex_chk, ex_u, ex_last, ex_lb, w_lb, w_tk, w_wrong, u_fin, u_wfin, u_wake, u_no, u_dk, u_tk, bad, cp_t0;
	logic [PIPES-1:0]            ex_odd;
	uexc_t                       uexc;
	logic                        sr_we, quiet, idle, dw_busy, dw_bus;
	logic [15:8]                 sr, sr_d;
	logic  [3:0]                 cp_ilen;
	logic  [7:0]                 cp_exc;
	logic [31:0]                 cp_pc, cp_pc0, x_ipc;
	logic                        cp_bs1, cut, commit_f;
	logic  [2:0]                 bf_nb;
	logic                        cas2_eq, sfc2, dfc2, dc_do, dc_rdy, dc_int, dc_cut, dc_wrap, x_irq, ex_flt, ex_ag, dw_pend;
	dcop_t                       dc_op;
	logic [31:4]                 cm_addr;
	logic [31:2]                 mnt_a;
	logic [31:0]                 wb_ea;
	logic [11:0]                 wb_ssw;
	logic  [7:0]                 fp_slots;
	logic  [1:0]                 fp_frame;
	logic [31:0]                 ua, ub, u_res, n_res;
	logic                        fp_jam, fp_piped, fp_odd, fp_slow, fp_stsy, fp_ccb, ex_fcp, ex_fbc, fbc_tk, rej, rej_x, u_rej, u_rejd, again, ex_rejd, frej;
	logic  [4:0]                 u_fl, u_fm;
	always_ff @(posedge clk) rst_ack <= flushed && rst_req && !dw_busy;
	assign redir   = kill && kredir;
	assign rej     = u_rej && ex_v[0];
	assign again   = ex_slow || rej;              // the group in EX is killed and issued again
	assign ex_rejd = u_rejd && ex_v[0] && !ex_slow;   // ... for this one, too.  Late in the clock: it goes only where the group commits, not into `again`
	always_ff @(posedge clk) frej <= ex_v[0] && !ex_slow && (rej_x || u_rejd);
	// an FPU operation came too early, behind one that the pipeline did not take (a signalling NaN, a large number): the next ones wait, until it takes one
	always_ff @(posedge clk) fp_odd <= !rst && (fp_odd ? !fp_piped : ex_v[0] && !ex_slow && u_rej && !rej_x);
	assign dbg_pc  = halted ? x_ipc : cp_pc;
	assign dc_addr = d1.ea;
	assign dc_su   = d1.su;

	// a late result takes the address updates' port: RR has kept the clock free (ap68080_agen.sv)
	always_comb begin
		rf_we = cm_we; rf_wa = cm_wa; rf_wd = cm_wd;
		if (lw.d_v) begin rf_we[0] = 1'b1; rf_wa[0] = lw.d; rf_wd[0] = u_res; end
	end
`ifndef SYNTHESIS
	always_ff @(posedge clk) if (!rst && lw.d_v && cm_we[0]) begin $display("FAIL: a late result and an address update at once"); $finish; end
`endif
	ap68080_rf #(.NW(PIPES + 1), .NR(2 * PIPES + 2), .DW(32), .NX(PIPES)) low (.clk, .we(rf_we), .wa(rf_wa), .wd(rf_wd),
		.ra({ra_ex, ra_ag}), .xd((32*PIPES)'({n_res, ex_upd_val})), .fv({rfv_ex, 2'b00}), .fs({rfs_ex, 6'd0}), .rd({rd_ex, rd_ag}));
	ap68080_rf #(.NW(1), .NR(3), .DW(64)) wide (.clk, .we(w_we), .wa(w_wa), .wd(w_wd), .ra(w_ra), .xd('0), .fv('0), .fs('0), .rd(w_rd));
	ap68080_agen #(.PAIR_V(PAIR_V), .PIPES(PIPES), .FUSE(FUSE_ON), .FPU_BANK(FPU_BANK), .LSW(LSW), .AMMX128(AMMX128)) agen (.clk, .rst, .in_v, .in_uop, .in_rdy, .in_room, .empty, .ra(ra_ag), .rd(rd_ag),
		.commit, .kill, .redir(kredir), .wb_res, .go, .clear, .part_next, .solo, .solo3, .dep_cf, .dep_ov, .st_cnt, .mnt(dc_mnt), .mnt_a, .u_fin(u_wfin), .u_dk, .u_wake, .u_no, .fp_jam, .fp_odd, .fp_slow, .fp_stsy, .fp_ccb, .fp_bsy, .frej, .bf_nb, .cas2_eq, .fp_slots, .fp_frame, .smode, .sfc2, .dfc2, .ln_v, .ln_d, .u_res, .cp_bs, .cp_bs1, .cp_pc0, .cp_pc, .cp_ilen, .cp_exc, .cp_t0, .bad, .ag_v, .ag_x, .d1_v, .d1
`ifndef SYNTHESIS
		, .cp_pcs, .cp_opw, .cp_fused, .cp_last
`endif
		);
	ap68080_dcache #(.PIPES(PIPES), .DC_KB(DC_KB), .SB_N(SB_N), .EXT_WRITER(EXT_WRITER), .EXT_SCREEN(EXT_SCREEN), .EXT_MAP(EXT_MAP), .EXT_SOUND(EXT_SOUND), .LINE_WB(LINE_WB), .EXT_IDLE(EXT_IDLE), .LSW(LSW), .BLOCK_ST(BLOCK_ST), .TWO_LN(TWO_LN)) dcache (.clk, .rst, .irq(x_irq), .dw_busy, .dw_bus, .ext_stb, .ext_ln, .ext_busy, .ext_scr, .ext_wtb, .ext_card, .scr_n, .scr_all, .snd_req, .snd_ln, .snd_ok, .wt(dc_wt), .ex_ag, .we_ld, .de(dc_de), .cm(dc_do), .cm_op(dc_op), .cm_addr, .rdy(dc_rdy), .cm_int(dc_int), .cm_cut(dc_cut), .cm_wrap(dc_wrap), .mnt(dc_mnt), .mnt_a,
		.st_ln, .st_hit, .st_new, .ex_code, .st_code, .xi_v, .xi_ln, .if_v(fill_req), .if_dc(fill_dc), .if_ln(fill_addr[31:6]), .if_ok, .clear, .flush(rst_req || quiet), .flushed,
		.d1_v, .d1, .d1_cach(dc_cach), .d1_cb(dc_cb), .d1_wp(dc_wp), .d1_blk(dc_blk), .ex_flt, .wb_ea, .wb_ssw, .dw_pend,
		.ld_ex, .ld_wb, .dep_cf, .dep_ov, .wb_slot, .ld_q, .ld_w, .st_w, .st_be, .ex_w, .ex_rd, .ex_slow, .ex_st, .ex_slot, .ex_ea, .ex_size, .kill, .redir(kredir), .st_push, .wb_res,
		.go, .part_next, .solo, .solo3, .st_cnt, .dw_v, .dw, .dw_data, .dw_i, .dw_rdy(dw_free && !we_frz), .dw_ln, .l_1, .l_v, .l_e, .l_a, .w_end, .mem_lroom, .mem_lno, .dr_v, .dr_fill, .dr,
		.dr_beat, .dr_word(rd_word), .dr_be(rd_be), .dr_data(fill_data), .dr_done, .dr_err(rd_err), .dr_bad(fill_bad));
	assign dw_go = dw_v && !we_frz;
	ap68080_werr werr (.clk, .rst, .dw_take(dw_go && dw_free), .dw_su(dw.su), .dw_be({dw.be[2], dw.be[1]}), .dw_i, .w_end, .w_bad, .w_addr, .w_data, .v(we_v), .st(we_st), .over(we_over), .pop(we_pop),
		.push(we_push), .fa(we_fa), .data(we_data), .ssw(we_ssw));
	ap68080_exec #(.PAIR_V(PAIR_V), .PIPES(PIPES), .LSW(LSW)) exec (.clk, .rst, .kill, .ag_v, .ag_x, .d1, .ra(ra_ex), .rfv(rfv_ex), .rfs(rfs_ex), .rd(rd_ex),
		.ld_q, .ld_ex, .ld_wb, .st_ex_slot(ex_slot), .st_wb_slot(wb_slot), .ex_ea,
		.ex_w, .ex_first, .ux, .ua, .ub, .u_fin, .u_dk, .u_tk, .u_res, .n_res, .u_fl, .u_fm, .lw, .ln_v, .ln_d, .now, .wst_ra, .wst_pk, .wst_k, .wst_rd(wst_rd[127:64]), .fst_ra, .fst_rd, .fst_r2, .wst_f2, .fst_rn, .ex_fcp, .ex_fbc, .fbc_tk, .cut, .commit(commit_f), .l_arch, .ex_taken, .ex_u, .ex_trap, .ex_chk, .ex_odd, .ex_last, .ex_lb, .w_lb, .w_tk, .w_wrong,
		.ex_v, .ex_d_v, .ex_d_reg, .ex_upd_v, .ex_upd_reg, .ex_upd_val, .ex_mis, .ex_tgt, .wb_res, .ccr, .ccr_load, .ccr_arch
`ifndef SYNTHESIS
		, .ccr_s0, .wl, .owe, .owe_s0, .owt
`endif
		);
	ap68080_commit #(.PIPES(PIPES)) wb (.clk, .rst, .ex_v, .ex_d_v, .ex_d_reg, .ex_upd_v, .ex_upd_reg, .ex_upd_val, .ex_mis, .ex_tgt,
		.ex_w, .ex_rejd, .ex_taken, .ex_lb, .w_lb, .w_tk, .w_wrong, .ex_last, .ex_u, .ex_trap, .ex_chk, .ex_odd, .ux(uexc), .cp_bs, .cp_bs1, .cp_pc0, .cp_pc, .cp_ilen, .cp_exc, .cp_t0, .bad,
		.res, .ex_slow(again), .ex_flt, .ex_ag, .wb_ea, .wb_ssw, .fe_v, .fe_pc, .fe_fa, .st_busy(dw_busy), .we_v, .we_st, .we_push, .we_over, .we_fa, .we_data, .we_ssw, .we_pop, .we_frz, .we_ld, .ex_st, .ex_slot, .wb_res, .ccr, .kill, .redir(kredir), .jump, .hold, .target, .commit, .commit_f, .cut, .st_push, .ex_code, .st_code, .xi_busy, .refetch, .flushed, .ccr_load, .ccr_arch, .l_arch, .l_f(lw.f), .u_late,
		.rf_we(cm_we), .rf_wa(cm_wa), .rf_wd(cm_wd), .ipl_n, .ipl_v20, .x_irq, .sr, .vbr, .sr_we, .sr_d, .x_v, .x_rt, .x_rpc(x_pc), .quiet, .nresetout, .idle, .halted, .x_ipc
`ifndef SYNTHESIS
		, .ccr_s0, .ex_ea, .ex_size, .cp_pcs, .cp_opw, .cp_fused, .cp_last, .cmt(cmt_c)
`endif
		);
	// (always slot 0: their uops come alone)
	always_comb begin
		st_wn = {wb_res[0], wst_k == WS_FR ? wst_f2 : fget_r2, 64'd0};
		if (wst_k == WS_AM) st_wn = wst_rd;
	end
	generate if (LSW == 16) begin : g_stw
		logic am;
		always_ff @(posedge clk) begin st_w <= st_wn; am <= wst_k == WS_AM; end
		assign st_be = am ? wst_be : '1;
	end
	else begin : g_stw
		assign st_w = '0;
		assign st_be = '0;
		wire unused = &{1'b0, st_wn, wst_be};
	end endgenerate
`ifndef SYNTHESIS
	logic [3:0][1:0] wd;                         // WB, EX, DC3, DC2: ag_t.wide
	always_ff @(posedge clk) wd <= {wd[2], ex_w ? wd[2] : wd[1], wd[0], d1.wide};
	always_comb begin
		cmt_wb = cmt_c;
		if (LSW == 16 && cmt_c[0].store && wd[3] != 2'd0) begin cmt_wb[0].st_size = 3'd3; cmt_wb[0].st_be = 16'hFF00; cmt_wb[0].st_data = 128'(st_wn[127:64]); end
		if (AMMX128 && cmt_c[0].store && wd[3][1]) begin cmt_wb[0].st_size = 3'd4; cmt_wb[0].st_data = st_wn; end       // (st_be is later: ap68080_cmtq.sv)
	end
`endif
	generate if (1) begin : g_units
		ap68080_units #(.FPU_ON(FPU_ON), .X080_ON(X080_ON), .FINT_ON(FINT_ON), .FTRANS_ON(FTRANS_ON), .FPU_BANK(FPU_BANK), .PCR_M(PCR_M), .LSW(LSW), .AMMX128(AMMX128)) units (.clk, .rst, .go(ex_v[0] && ex_first && !again && !kill), .x(ux), .now, .rd(ex_rd),
			.a(ua), .b(ub), .ld(ld_q), .ld_w, .ea(ex_ea), .pc(cp_pc), .ccr, .st_busy(dw_busy), .we_v, .fin(u_fin), .fin_wait(u_wfin), .wake(u_wake), .no(u_no),
			.u_res, .n_res, .u_fl, .u_fm, .lw, .ln_v, .ln_d, .u_late, .wst_ra, .wst_pk, .wst_lo(wb_res[0]), .wst_rd, .wst_be, .fst_ra, .fst_rd, .fst_r2, .fget_r2, .fst_rn, .ex_fcp, .ex_fbc, .fbc_tk, .fp_bsy, .ix_v, .ix, .dk(u_dk), .tk(u_tk), .bf_nb, .cas2_eq, .fp_slots, .fp_frame, .fp_jam, .fp_piped, .fp_slow, .fp_stsy, .fp_ccb, .rej(u_rej), .rej_x, .rej_d(u_rejd), .smode, .master, .sfc2, .dfc2, .cacr, .vbr, .sr, .ux(uexc), .sr_we, .sr_d,
			.inv_v, .inv_all, .inv_addr, .inv_rdy, .inv_done, .cm_addr, .dc_do, .dc_op, .dc_rdy, .irq(x_irq), .dc_int, .dc_cut, .dc_wrap, .tt);
	end endgenerate
	ap68080_biu #(.LONG_LINE(LONG_LINE), .STORE_B2B(STORE_B2B), .LINE_WB(LINE_WB)) biu (.clk, .rst, .sup(smode), .quiet, .idle, .dw_pend, .dw_v(dw_go), .dw, .dw_data, .dw_ln, .l_1, .l_v, .l_e, .l_a, .w_end, .w_bad, .w_addr, .w_data, .dw_rdy(dw_free), .dw_busy, .dw_bus, .dr_v, .dr_fill, .dr,
		.if_v(fill_req && if_ok), .if_addr(fill_addr), .if_cach(fill_cach), .dr_beat, .if_beat(fill_v), .if_last(fill_last), .if_keep(fill_keep), .rd_word, .rd_be,
		.rd_data(fill_data), .dr_done, .rd_err, .rd_bad(fill_bad),
		.mem_req, .mem_write, .mem_instr, .mem_line, .mem_cach, .mem_blk, .mem_size, .mem_addr, .mem_wdata, .mem_fc,
		.mem_ack, .mem_burst, .mem_berr, .mem_lreq, .mem_wv, .mem_lroom, .mem_lno, .mem_rdata);
endmodule
`default_nettype wire
