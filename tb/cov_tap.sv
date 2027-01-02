// SPDX-License-Identifier: GPL-2.0-or-later
// What a program made the core do (doc/VERIFICATION.md section 5): +cov=<file> writes a line for each point reached, once.
// Part of the lock step build; tb/cov_check.py compares the files with tb/cov_points.txt.  The names are those of the list.
//   op <word>     executed; opx <word>: ended in an exception            am <n>, fp <n>: operation of an AMMX, FPU instruction
//   vec <n>       exception taken                                        fwd ...: where an operand came from
//   stall ...     why something waited or was issued again               flush ...: why everything younger was thrown away
//   issue ..., fetch ...: special ways through D3 and the front end        pair ...: two instructions as one group (PIPES=2)
// (States and kinds that are enumerations of a module are numbers here: Verilator cannot look them up from outside.)
`timescale 1ns/1ps
module cov_tap;
	string file;
	int    fd = 0;
	initial if ($value$plusargs("cov=%s", file)) fd = $fopen(file, "w");
	bit h [1024];                                     // by line
	bit op [2][65536], am [256], fp [128], vc [256];
`define COV(n, c) if (!h[`__LINE__] && (c)) begin h[`__LINE__] = 1'b1; $fdisplay(fd, n); end
`define BE `DUT.backend
`define AG `BE.agen
`define EX `BE.exec
`define DC `BE.dcache
`define WB `BE.wb
`define IS `DUT.issue
`define FE `DUT.fetch
	wire logic clk = tb_ap68080.clk;

	// instructions and vectors, from the commit port
	always_ff @(posedge clk) if (fd != 0 && tb_ap68080.rst_n)
		for (int i = 0; i < 2; i++) if (`DUT.cmt[i].valid) begin
			automatic logic [15:0] w = `DUT.cmt[i].opw;
			automatic logic [31:0] a = `DUT.cmt[i].pc + 32'd2;
			automatic logic [31:0] l = tb_ap68080.mem.mem[a[19:2]];          // shortcut: memory, not the instruction cache; good enough unless code is changed there
			automatic logic [15:0] x = a[1] ? l[15:0] : l[31:16];
			if (`DUT.cmt[i].exc) begin
				if (!vc[`DUT.cmt[i].vec]) begin vc[`DUT.cmt[i].vec] = 1'b1; $fdisplay(fd, "vec %0d", `DUT.cmt[i].vec); end
				if (!op[1][w]) begin op[1][w] = 1'b1; $fdisplay(fd, "opx %h", w); end
			end
			else if (`DUT.cmt[i].last) begin
				if (!op[0][w]) begin op[0][w] = 1'b1; $fdisplay(fd, "op %h", w); end
				if (w[15:9] == 7'h7F && w[5:0] != 6'h3F && !am[x[7:0]]) begin am[x[7:0]] = 1'b1; $fdisplay(fd, "am %h", x[7:0]); end
				if (w[15:6] == 10'h3C8 && !x[15] && x[14:13] != 2'd3 && !(x[14] && x[12:10] == 3'd7) && !fp[x[6:0]]) begin fp[x[6:0]] = 1'b1; $fdisplay(fd, "fp %h", x[6:0]); end
			end
		end

	// operands
	always_ff @(posedge clk) if (fd != 0 && tb_ap68080.rst_n && !`BE.kill) begin
		if (`EX.v3[0] && !`EX.ex_w) begin                                    // DC3, the selects of EX
			`COV("fwd ex a wb0",   `EX.x3[0].a_src == 0 && `EX.sel[0][0] == 2 && !`EX.x3[0].wst)
			`COV("fwd ex b wb0",   `EX.x3[0].b_src == 0 && `EX.sel[0][1] == 2)
			`COV("fwd ex a late",  `EX.x3[0].a_src == 0 && `EX.sel[0][0] == 3)
			`COV("fwd ex b late",  `EX.x3[0].b_src == 0 && `EX.sel[0][1] == 3)
			`COV("fwd ex a upd",   `EX.x3[0].a_src == 0 && !`EX.x3[0].a_upd && `EX.sel[0][0] == 0 && `EX.ue.v && `EX.ue.r == `EX.x3[0].a_reg)
			`COV("fwd ex b upd",   `EX.x3[0].b_src == 0 && !`EX.x3[0].b_upd && `EX.sel[0][1] == 0 && `EX.ue.v && `EX.ue.r == `EX.x3[0].b_reg)
			`COV("fwd ex a own",   `EX.x3[0].a_src == 0 && `EX.x3[0].a_upd)
			`COV("fwd ex b own",   `EX.x3[0].b_src == 0 && `EX.x3[0].b_upd)
			`COV("fwd ex a rf",    `EX.x3[0].a_src == 0 && `EX.sel[0][0] == 0 && `BE.commit && `BE.rf_we[1] && `BE.rf_wa[1] == `EX.x3[0].a_reg)
			`COV("fwd ex b rf",    `EX.x3[0].b_src == 0 && `EX.sel[0][1] == 0 && `BE.commit && `BE.rf_we[1] && `BE.rf_wa[1] == `EX.x3[0].b_reg)
			`COV("fwd ex a rfupd", `EX.x3[0].a_src == 0 && `EX.sel[0][0] == 0 && `BE.rf_we[0] && `BE.rf_wa[0] == `EX.x3[0].a_reg)
			`COV("fwd ex b rfupd", `EX.x3[0].b_src == 0 && `EX.sel[0][1] == 0 && `BE.rf_we[0] && `BE.rf_wa[0] == `EX.x3[0].b_reg)
			`COV("fwd ex sxw wb0", `EX.x3[0].a_sxw && `EX.sel[0][0] == 2)
			`COV("fwd load a ex",  `EX.x3[0].a_src == 2 && `DC.ld_ex)
			`COV("fwd load b ex",  `EX.x3[0].b_src == 2 && `DC.ld_ex)
			`COV("fwd load a wb",  `EX.x3[0].a_src == 2 && !`DC.ld_ex && `DC.ld_wb)
			`COV("fwd load b wb",  `EX.x3[0].b_src == 2 && !`DC.ld_ex && `DC.ld_wb)
		end
		if (`DC.v2 && `DC.m2.rd) begin                                       // DC2
			`COV("fwd load push",  `DC.pf[2] && !`DC.conf)
			`COV("fwd load sb",    |`DC.one && !`DC.conf)
			`COV("fwd load sb hold", |`DC.one && !`DC.conf && `DC.m2.hold)
			`COV("fwd load hold",  `DC.m2.hold && `DC.part_ok)
			`COV("fwd load fill",  `DC.fl2 && `DC.fok && `DC.d1_cach)
		end
		if (`AG.rr_go) begin
			`COV("fwd ag base upd",   `AG.rrv[0] && `AG.rrs[0] == 1)
			`COV("fwd ag base wb0",   `AG.rrv[0] && `AG.rrs[0] == 2)
			`COV("fwd ag base late",  `AG.rrv[0] && `AG.rrs[0] == 3)
			`COV("fwd ag base front", `AG.rrv[0] && `AG.rrs[0] == 0 && `AG.spec[`AG.rrn[0]])
			`COV("fwd ag base dc1",   `AG.rrv[0] && `AG.rrs[0] == 0 && `AG.spec[`AG.rrn[0]] && `AG.d1_v && `AG.d1.upd_v && `AG.d1.upd_reg == `AG.rrn[0])
			`COV("fwd ag idx upd",    `AG.rrv[1] && `AG.rrs[1] == 1)
			`COV("fwd ag idx wb0",    `AG.rrv[1] && `AG.rrs[1] == 2)
			`COV("fwd ag idx late",   `AG.rrv[1] && `AG.rrs[1] == 3)
			`COV("fwd ag idx front",  `AG.rrv[1] && `AG.rrs[1] == 0 && `AG.spec[`AG.rrn[1]])
			`COV("fwd ag idx dc1",    `AG.rrv[1] && `AG.rrs[1] == 0 && `AG.spec[`AG.rrn[1]] && `AG.d1_v && `AG.d1.upd_v && `AG.d1.upd_reg == `AG.rrn[1])
		end
	end

	// waits
	always_ff @(posedge clk) if (fd != 0 && tb_ap68080.rst_n && !`BE.kill) begin
		if (`AG.rr_v && `AG.go) begin
			`COV("stall rr cc",       `AG.rr.a.frd[0] && `AG.cn != 0)
			`COV("stall rr x",        `AG.rr.a.frd[1] && `AG.cx != 0)
			`COV("stall rr bus upd",  `AG.rr.a.upd_v && `AG.wr[0])
			`COV("stall rr bus late", `AG.rr.a.res && ((`AG.rr.x[0].n == ap68080_pkg::N_SH && `AG.wr[1]) || (`AG.rr.x[0].n == ap68080_pkg::N_ROX && `AG.wr[2])))
			`COV("stall rr far",      `AG.rr.x[0].n != 0 && !`AG.rr.a.late && !`AG.f_left && `AG.far)
			`COV("stall rr late a",   `AG.rr.x[0].a_src == 0 && !`AG.rr.x[0].a_reg[3] && `AG.bx[{`AG.rr.x[0].a_reg[4], `AG.rr.x[0].a_reg[2:0]}])
			`COV("stall rr late b",   `AG.rr.x[0].b_src == 0 && !`AG.rr.x[0].b_reg[3] && `AG.bx[{`AG.rr.x[0].b_reg[4], `AG.rr.x[0].b_reg[2:0]}])
			`COV("stall rr late d",   `AG.rr.x[0].d_v && !`AG.rr.x[0].d_reg[3] && `AG.bx[{`AG.rr.x[0].d_reg[4], `AG.rr.x[0].d_reg[2:0]}])
			`COV("stall rr late base", `AG.rrv[0] && !`AG.rrn[0][3] && `AG.ba[{`AG.rrn[0][4], `AG.rrn[0][2:0]}])
			`COV("stall rr late idx", `AG.rrv[1] && !`AG.rrn[1][3] && `AG.ba[{`AG.rrn[1][4], `AG.rrn[1][2:0]}])
			`COV("stall rr ammx a",   `AG.hv[0] && `AG.rr.a.wa.v && `AG.hr[0] == `AG.rr.a.wa.r)
			`COV("stall rr ammx b",   `AG.hv[0] && `AG.rr.a.wb.v && `AG.hr[0] == `AG.rr.a.wb.r)
			`COV("stall rr ammx store", `AG.rr.a.wst && |{`AG.hv[1] && `AG.hr[1] == `AG.rr.a.wb.r, `AG.hv[2] && `AG.hr[2] == `AG.rr.a.wb.r, `AG.hv[3] && `AG.hr[3] == `AG.rr.a.wb.r})
			`COV("stall rr base",     `AG.rrv[0] && |{`AG.pv[0][0] && `AG.pr[0][0] == `AG.rrn[0], `AG.pv[1][0] && `AG.pr[1][0] == `AG.rrn[0], `AG.pv[2][0] && `AG.pr[2][0] == `AG.rrn[0], `AG.pv[3][0] && `AG.pr[3][0] == `AG.rrn[0]})
			`COV("stall rr idx",      `AG.rrv[1] && |{`AG.pv[0][0] && `AG.pr[0][0] == `AG.rrn[1], `AG.pv[1][0] && `AG.pr[1][0] == `AG.rrn[1], `AG.pv[2][0] && `AG.pr[2][0] == `AG.rrn[1], `AG.pv[3][0] && `AG.pr[3][0] == `AG.rrn[1]})
			`COV("stall rr fpu jam",  `AG.rr.a.fpu && `AG.fp_jam)
			`COV("stall rr fpu long", `AG.rr.a.fpu && !`AG.fp_jam && `AG.fl != 0)
			`COV("stall rr fpu fpcr", `AG.rr.a.fp.ov && `AG.fc != 0)
			`COV("stall rr fpu src",  `AG.rr.a.fp.s_v && |{`AG.fv[0] && `AG.fd[0] == `AG.rr.a.fp.s, `AG.fv[1] && `AG.fd[1] == `AG.rr.a.fp.s, `AG.fv[2] && `AG.fd[2] == `AG.rr.a.fp.s, `AG.fv[3] && `AG.fd[3] == `AG.rr.a.fp.s})
			`COV("stall rr fpu dst",  `AG.rr.a.fp.d_v && |{`AG.fv[0] && `AG.fd[0] == `AG.rr.a.fp.d, `AG.fv[1] && `AG.fd[1] == `AG.rr.a.fp.d, `AG.fv[2] && `AG.fd[2] == `AG.rr.a.fp.d, `AG.fv[3] && `AG.fd[3] == `AG.rr.a.fp.d})
			`COV("stall rr unit",     `AG.blk)
			`COV("stall rr alone",    `AG.alone)
			`COV("stall rr front exc", `AG.rr.bad)
		end
		`COV("stall window full",   !`AG.in_rdy && !`BE.rst)
		`COV("stall issue queue",   `IS.stall && !`IS.hold)
		`COV("stall replay full",   `BE.ex_v[0] && `DC.ve && `DC.ce == 0 && `DC.full)
		`COV("stall replay cross rd", `BE.ex_v[0] && `DC.ve && `DC.ce == 2 && `DC.me.rd)
		`COV("stall replay cross wr", `BE.ex_v[0] && `DC.ve && `DC.ce == 2 && `DC.me.wr)
		`COV("stall replay cross wr dev", `BE.ex_v[0] && `DC.ve && `DC.ce == 2 && `DC.me.wr && !`DC.me.a.cach)
		`COV("stall replay read",   `BE.ex_v[0] && `DC.ve && `DC.ce == 3)
		`COV("stall replay overlap", `BE.ex_v[0] && `DC.ve && `DC.ce == 4)
		`COV("stall replay miss rd", `BE.ex_v[0] && `DC.ve && `DC.ce == 5 && `DC.me.rd)
		`COV("stall replay miss wr", `BE.ex_v[0] && `DC.ve && `DC.ce == 5 && `DC.me.wr)
		`COV("stall replay evict",  `BE.ex_v[0] && `DC.ve && `DC.ce == 6)
		`COV("stall replay fill",   `BE.ex_v[0] && `DC.ve && `DC.ce == 7)
		`COV("stall replay fpu",    `BE.frej)
		`COV("stall victim",        `DC.st == 2)
		`COV("stall commit late",   `WB.sx == 1 && `WB.u_late)
		`COV("stall commit code",   `WB.sx == 1 && `WB.xi_busy)
		`COV("stall commit store",  `WB.sx == 1 && `WB.st_busy && (`WB.vx || `WB.we_v || `WB.x_stop || (`WB.x_e && `WB.x_vec[7:1] == 7'd1)))
	end

	// kills
	always_ff @(posedge clk) if (fd != 0 && tb_ap68080.rst_n) begin
		if (`WB.done && |(`BE.ex_v & `BE.ex_mis)) begin
			`COV("flush mispredict taken",   `EX.ex_x[0].br == 1 && !`EX.ex_x[0].pred && !`EX.ex_c[0].dec)
			`COV("flush mispredict not taken", `EX.ex_x[0].br == 1 && `EX.ex_x[0].pred && !`EX.ex_c[0].dec)
			`COV("flush mispredict dbcc taken", `EX.ex_x[0].br == 1 && !`EX.ex_x[0].pred && `EX.ex_c[0].dec)
			`COV("flush mispredict dbcc not taken", `EX.ex_x[0].br == 1 && `EX.ex_x[0].pred && `EX.ex_c[0].dec)
			`COV("flush mispredict address", `EX.ex_x[0].br == ap68040_pkg::BR_EA)
			`COV("flush mispredict memory or register", `EX.ex_x[0].br == ap68040_pkg::BR_A || `EX.ex_x[0].br == ap68040_pkg::BR_B)
		end
		if (`WB.done && `BE.ex_last) begin
			`COV("flush irq",        `WB.x_any && `WB.irq)
			`COV("flush irq nmi",    `WB.x_any && `WB.nmi)
			`COV("flush trace t1",   `WB.x_any && `WB.tb[1])
			`COV("flush trace t0",   `WB.x_any && `WB.tb == 2'b01)
			`COV("flush trace behind exception", `WB.x_any && `WB.tr)
			`COV("flush code",       `BE.ex_code)
			`COV("flush store error", `WB.we_v && !`WB.we_push)
			`COV("flush push error", `WB.we_v && `WB.we_push)
		end
		if (`WB.done && `WB.uxv) begin
			`COV("flush unit exception", `WB.ux.k == ap68080_pkg::X_EXC)
			`COV("flush stop",       `WB.ux.k == ap68080_pkg::X_STOP)
			`COV("flush again",      `WB.ux.k == 3'd4)          // X_AGAIN; a number, for CORE=<an older checkout>
			`COV("flush reset",      `WB.ux.k == ap68080_pkg::X_RESET)
			`COV("flush rte",        `WB.ux.k == ap68080_pkg::X_RTE)
		end
		`COV("flush trap",           `WB.done && `WB.ex_trap && !`BE.ex_chk)
		`COV("flush chk",            `WB.done && `WB.ex_trap && `BE.ex_chk)
		`COV("flush odd target",     `WB.done && `WB.odd)
		`COV("flush front exception", `WB.bad && !`WB.kill)
		`COV("flush fetch error",    `WB.fe && !`WB.kill)
		`COV("flush load error",     `WB.kill && `WB.att && `WB.c_flt && !`WB.we_ldx && !`WB.wb_ssw[10])
		`COV("flush protected",      `WB.kill && `WB.att && `WB.c_flt && !`WB.we_ldx && `WB.wb_ssw[10])
		`COV("flush protected cross", `WB.kill && `WB.att && `WB.c_flt && !`WB.we_ldx && `WB.wb_ssw[11])
		`COV("flush load behind store error", `WB.kill && `WB.att && `WB.we_ldx)
	end

	// front end
	always_ff @(posedge clk) if (fd != 0 && tb_ap68080.rst_n) begin
		if (`FE.tkn && !`FE.flush) begin
			`COV("fetch predicted cond", |(`FE.sel & {`FE.f2_e[3].kind == 0, `FE.f2_e[2].kind == 0, `FE.f2_e[1].kind == 0, `FE.f2_e[0].kind == 0}))
			`COV("fetch predicted jump", |(`FE.sel & {`FE.f2_e[3].kind == 1, `FE.f2_e[2].kind == 1, `FE.f2_e[1].kind == 1, `FE.f2_e[0].kind == 1}))
			`COV("fetch predicted call", `FE.s_call)
			`COV("fetch predicted return", `FE.s_ret)
		end
		if (`FE.dec_v && !`FE.ex_v) begin
			`COV("fetch decode jump",  `FE.dec_kind == 1)
			`COV("fetch decode call",  `FE.dec_kind == 2)
			`COV("fetch decode return", `FE.dec_kind == 3)
		end
		`COV("fetch wrong entry",    `FE.bad_r && !`FE.ex_v)
		`COV("fetch miss",           `FE.miss)
		`COV("fetch miss device",    `FE.miss_dev && `FE.x_wait)
		`COV("fetch return stack repaired", `FE.rep_v)
		`COV("fetch invalidate line", `FE.inv_v && `FE.inv_rdy && !`FE.inv_all)
		`COV("fetch invalidate all", `FE.inv_v && `FE.inv_rdy && `FE.inv_all)
		`COV("fetch bypass",         `FE.byp)
		if (`IS.h_v && `IS.step) begin
			`COV("issue indirect ea0",  `IS.ptr && !`IS.ptr1)
			`COV("issue indirect ea1",  `IS.ptr && `IS.ptr1)
			`COV("issue movem base",    `IS.mv_act && `IS.mv_mask[16])
			`COV("issue movem index",   `IS.mv_act && `IS.mv_mask[17])
			`COV("issue movem copy",    `IS.emit && `IS.mv_copy && `IS.uw.loop && !`IS.mv_act)
			`COV("issue wide update",   `IS.post)
			`COV("issue register number q", `IS.ixr && `IS.ixk == 0)
			`COV("issue register number a", `IS.ixr && `IS.ixk == 1)
			`COV("issue register number b", `IS.ixr && `IS.ixk == 2)
		end
	end

	// pairs: how they are made, where slot 1's operands come from, what happens to them
	generate if (`PIPES == 2) begin : g_pair
		always_ff @(posedge clk) if (fd != 0 && tb_ap68080.rst_n) begin
			`COV("pair", 1'b1)                                                   // (this list counts then)
			`COV("pair order lane 0 first", `IS.em[1] && !`IS.h_lane)
			`COV("pair order lane 1 first", `IS.em[1] && `IS.h_lane)
			`COV("pair addq first", `IS.em[1] && `IS.h_aq)
			`COV("pair movea first", `IS.em[1] && `IS.h_aq && `IS.h_mv)
			`COV("pair last uop first", `IS.em[1] && `IS.upc != `IS.h.rt)
			`COV("pair neg first", `IS.em[1] && `IS.h.rt == ap68040_upkg::UA_UNARY)
			`COV("pair addq second", `IS.em[1] && `IS.h2_aq)
			if (`EX.v3[1] && !`EX.ex_w && !`BE.kill) begin                                       // DC3
				`COV("pair fwd first a wb1", `EX.x3[0].a_src == 0 && `EX.sel[0][0] == 3)
				`COV("pair fwd first b wb1", `EX.x3[0].b_src == 0 && `EX.sel[0][1] == 3)
				`COV("pair fwd second a wb0", `EX.x3[1].a_src == 0 && `EX.sel[1][0] == 2)
				`COV("pair fwd second b wb0", `EX.x3[1].b_src == 0 && `EX.sel[1][1] == 2)
				`COV("pair fwd second a wb1", `EX.x3[1].a_src == 0 && `EX.sel[1][0] == 3)
				`COV("pair fwd second b wb1", `EX.x3[1].b_src == 0 && `EX.sel[1][1] == 3)
				`COV("pair fwd second a load", `EX.x3[1].a_src == 2)
				`COV("pair fwd second b load", `EX.x3[1].b_src == 2)
			end
			if (`AG.rr_go) begin                                       // RR
				`COV("pair fwd base addq bank", `AG.rrv[0] && `AG.spec[`AG.rrn[0]] && `AG.aq_b[0])
				`COV("pair fwd index addq bank", `AG.rrv[1] && `AG.spec[`AG.rrn[1]] && `AG.aq_b[1])
				`COV("pair fwd base wb1", `AG.rrv[0] && `AG.rrs[0] == 3)
				`COV("pair fwd index wb1", `AG.rrv[1] && `AG.rrs[1] == 3)
			end
			`COV("pair late branch right", `WB.lbw && !`WB.lmis)
			`COV("pair late branch wrong", `WB.lmis)
			if (`WB.done && `WB.two) begin                                       // EX, the pair commits or is cut
				`COV("pair branch first right", `EX.ex_x[0].br == 1 && !`BE.ex_mis[0])
				`COV("pair branch first wrong", `EX.ex_x[0].br == 1 && `BE.ex_mis[0])
				`COV("pair branch second right", !`BE.ex_mis[0] && `EX.ex_x[1].br == 1 && !`BE.ex_mis[1])
				`COV("pair branch second wrong", !`BE.ex_mis[0] && `EX.ex_x[1].br == 1 && `BE.ex_mis[1])
				`COV("pair late branch cut", `WB.ex_lb && `WB.cut)
				`COV("pair jump second", `EX.ex_x[1].br == ap68040_pkg::BR_IMM || `EX.ex_x[1].br == ap68040_pkg::BR_EA)
				`COV("pair return second", `EX.ex_x[1].br == ap68040_pkg::BR_A)
				`COV("pair load first", `BE.ex_rd && !`WB.ex_slot)
				`COV("pair load second", `BE.ex_rd && `WB.ex_slot)
				`COV("pair store first", `BE.ex_st && !`WB.ex_slot)
				`COV("pair cut code", `BE.ex_code && !`WB.ex_slot)
				`COV("pair store second", `BE.ex_st && `WB.ex_slot)
				`COV("pair flags of both", |`EX.ex_x[0].ccr_we && |`EX.ex_x[1].ccr_we)
				`COV("pair flags x of the first", `EX.ex_x[0].ccr_we[4] && |`EX.ex_x[1].ccr_we && !`EX.ex_x[1].ccr_we[4])
				`COV("pair flags of the first", |`EX.ex_x[0].ccr_we && !(|`EX.ex_x[1].ccr_we))
				`COV("pair cut fault second", `WB.ex_slot && `WB.ex_flt)
				`COV("pair irq behind", `WB.x_any && `WB.irq)
			end
			if (`BE.ex_v[1] && !`BE.kill) begin                                       // EX, it does not
				`COV("pair replay", `BE.again && !`WB.flt)
				`COV("pair fault first", `WB.flt)
			end
		end
	end endgenerate
	// the units' own forwarding
	generate if (1) begin : g_u
		always_ff @(posedge clk) if (fd != 0 && tb_ap68080.rst_n) begin
			`COV("fwd ammx a t3",    |{`BE.g_units.units.g_am.ammx.fwa[0][0], `BE.g_units.units.g_am.ammx.fwa[1][0]})
			`COV("fwd ammx a t4",    |{`BE.g_units.units.g_am.ammx.fwa[0][1], `BE.g_units.units.g_am.ammx.fwa[1][1]})
			`COV("fwd ammx b t3",    |{`BE.g_units.units.g_am.ammx.fwb[0][0], `BE.g_units.units.g_am.ammx.fwb[1][0]})
			`COV("fwd ammx b t4",    |{`BE.g_units.units.g_am.ammx.fwb[0][1], `BE.g_units.units.g_am.ammx.fwb[1][1]})
			if (`EX.v2[0] && `EX.x2[0].wst) begin
				`COV("fwd ammx store t3", `BE.g_units.units.g_am.ammx.v3 && |`BE.g_units.units.g_am.ammx.we3 && `BE.g_units.units.g_am.ammx.d3 == `EX.wst_ra)
				`COV("fwd ammx store t4", |`BE.g_units.units.g_am.ammx.wq_we && `BE.g_units.units.g_am.ammx.wq_d == `EX.wst_ra)
			end
		end
	end endgenerate
	final if (fd != 0) $fclose(fd);
endmodule
bind tb_ap68080 cov_tap cov ();
