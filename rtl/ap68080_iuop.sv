// SPDX-License-Identifier: GPL-2.0-or-later
// D3, clocks I1 and I2 of one slot: from a record and a microcode word to a micro-operation (ap68080_issue.sv).
//
// S1: slot 1, for instructions of one uop that ap68080_pair.svh has with `s1`.  It leaves out what none of them needs: jumps, MOVEM, pointers,
// units, exceptions, the registers of the wide file, words with a sign extended, immediates but for the ALU's operand a and an address, and selectors.
`default_nettype none
module ap68080_iuop
	import ap68040_pkg::*, ap68040_upkg::*;
	import ap68080_pkg::drec_t, ap68080_pkg::iseq_t, ap68080_pkg::unit_t, ap68080_pkg::N_WAIT;
	import ap68080_pkg::U_NONE, ap68080_pkg::U_SH, ap68080_pkg::U_MD, ap68080_pkg::U_FP, ap68080_pkg::U_AM, ap68080_pkg::U_CT;
	import ap68080_pkg::N_SH, ap68080_pkg::N_ROX, ap68080_pkg::N_AM, ap68080_pkg::N_MUL, ap68080_pkg::N_ACC;
	import ap68080_pkg::U_BF, ap68080_pkg::U_CM, ap68080_pkg::RT_NONE, ap68080_pkg::RT_HEAD, ap68080_pkg::RT_TAIL, ap68080_pkg::RT_CAS2;
	import ap68080_pkg::RT_FMV, ap68080_pkg::RT_FLONG, ap68080_pkg::RT_FBUSY;
#(
	parameter bit X080    = ap68080_pkg::X080,
	parameter bit FINT_HW = ap68080_pkg::FINT_HW,
	parameter bit FTRANS_HW = ap68080_pkg::FTRANS_HW,
	parameter int FPU_BANK = ap68080_pkg::FPU_BANK,
	parameter int LSW     = ap68080_pkg::LSW,
	parameter bit AMMX128 = 1'b0,
	parameter bit S1      = 1'b0,
	parameter bit VB      = 1'b0       // MOVEA.L Rn,An has Rn as base: beside uop_t.aq the index is not free
)(
	input  wire logic        clk, rst, flush,
	input  wire logic        emit,                // h and uw give a uop in this clock
	input  wire logic        aq, mv,              // ADDQ, SUBQ #,An, and in slot 0 MOVEA.L Rn,An (mv), as an ALU's operation (uop_t.aq)
	input  wire drec_t       rec,
	input  wire uword_t      word,
	input  wire iseq_t       sq,                  // slot 0: what the sequencer says
	input  wire logic        use0, use1,          // the word uses EA0 or EA1 as a memory address
	input  wire logic [31:0] h_tg,                // the branch's target
	input  wire logic  [4:0] sp_reg,
	output logic             m_v,
	output logic             u_v,
	output ap68080_pkg::uop_t u
);
	function automatic logic [4:0] areg(input logic [2:0] n, input logic [4:0] sp);
		areg = (n == 3'd7) ? sp : (R_A0 + {2'b00, n});
	endfunction
	function automatic logic [4:0] xreg(input logic [15:0] x, input logic [4:0] sp);     // extension word, bits 15 to 12
		xreg = x[15] ? areg(x[14:12], sp) : {2'b00, x[14:12]};
	endfunction


	drec_t  h;
	uword_t uw;
	generate if (S1) begin : g_s1
		always_comb begin
			h = rec;
			h.exc = 8'd0; h.mi = 1'b0; h.po = 1'b0; h.t0 = 1'b0; h.ren = 4'd0; h.ba = 1'b0; h.wx = 5'd0; h.wy = 5'd0; h.wr = 2'd0; h.ext2 = 16'd0;
			h.ea0.mi = 2'd0; h.ea1.mi = 2'd0; h.ea0.od = 32'd0; h.ea1.od = 32'd0;
			uw = word;
			uw.mfc = MFC_NORM; uw.lock = 1'b0; uw.locke = 1'b0; uw.wi = 1'b0; uw.ser = 1'b0; uw.loop = 1'b0; uw.dyn = 3'd0; uw.dynk = 5'd0;
			uw.noupd = 1'b0; uw.upd2 = 1'b0; uw.jc = JC_NEVER; uw.jt = 10'd0; uw.cval = 16'd0; uw.last = 1'b1; uw.cond_inst = 3'd1; uw.cond = 4'd0;
			uw.sxw = 2'd0; if (uw.b == S_OPW) uw.b = S_NONE;
			if (!(word.a inside {S_EA0, S_EA0R, S_EA1, S_DX, S_DY, S_AX, S_AY, S_ZERO, S_LD, S_IMM, S_QUICK, S_MOVEQ, S_NPC})) uw.a = S_NONE;
			uw.agb = word.agb == S_NONE ? S_NONE : word.agb == S_AX ? S_AX : S_AY; uw.agw = word.agw == S_NONE ? S_NONE : word.agw == S_AX ? S_AX : S_AY;
		end
`ifndef SYNTHESIS
		uword_t  w0;
		always_comb begin
			w0 = word; w0.jt = 10'd0;
			if (w0.b == S_OPW) w0.b = S_NONE;                                            // (a mark that nobody reads)
			if (w0.br != BR_COND) begin w0.cond_inst = 3'd1; w0.cond = 4'd0; end
		end
		always_ff @(posedge clk) if (emit && !flush && !rst && (w0 !== uw || rec.exc != 8'd0 || rec.mi || rec.po || rec.t0 || rec.ren != 4'd0 || rec.ba))
			begin $display("FAIL: slot 1 cannot do the instruction at %08x", rec.pc); $finish; end
`endif
	end else begin : g_s0
		assign h = rec; assign uw = word;
	end endgenerate

	//----------------------------------------------------------------------
	// I1: selectors
	//----------------------------------------------------------------------
	typedef enum logic [2:0] {I_SM, I_BD, I_OD, I_IMM, I_NPC, I_PC} isel_t;
	typedef struct packed {
		logic       v;
		logic [1:0] src;
		logic [4:0] r;
		logic       mem;
	} opsel_t;
	function automatic opsel_t opsel(input logic [5:0] s, input drec_t d, input logic [4:0] sp, input logic [3:0] mvn);
		opsel_t o;
		ea_t    e;
		logic   n;                            // the register field names a temporary, with `ren` in front (ap68080_x080.sv)
		n = (s == S_EA1 || s == S_EA1R) ? d.ren[1] : d.ren[0];
		o = '{v: s != S_NONE, src: OS_REG, r: 5'd0, mem: 1'b0};
		e = (s == S_EA1 || s == S_EA1R) ? d.ea1 : d.ea0;
		if (!S1 && s >= 6'd40) o.r = 5'(s - 6'd25);
		else case (s)
			S_EA0, S_EA0R, S_EA1, S_EA1R:
				if (e.m == EM_DN || e.m == EM_AN) o.r = (e.m == EM_AN) ? areg(e.r, sp) : {n, 1'b0, e.r};
				else if (e.m == EM_IMM) o.src = OS_IMM;
				else if (s == S_EA0R || s == S_EA1R) o.v = 1'b0;
				else begin o.src = OS_MEM; o.mem = 1'b1; end
			S_DX:    o.r = {d.ren[1], 1'b0, d.opw[11:9]};
			S_DY:    o.r = {d.ren[0], 1'b0, d.opw[2:0]};
			S_AX:    o.r = areg(d.opw[11:9], sp);
			S_AY:    o.r = areg(d.opw[2:0], sp);
			S_ZERO:  o.src = OS_ZERO;
			S_LD:    o.src = OS_MEM;
			S_IMM, S_QUICK, S_MOVEQ, S_NPC, S_OPW: o.src = OS_IMM;
			default: if (S1) o.v = 1'b0; else case (s)
				S_SP:    o.r = sp;
				S_X1R:   o.r = xreg(d.ext1, sp) | {d.ren[2], 4'd0};
				S_X2R:   o.r = xreg(d.ext2, sp) | {d.ren[3], 4'd0};
				S_X1DL:  o.r = {d.ren[2], 1'b0, d.ext1[14:12]};
				S_X1D:   o.r = {2'b00, d.ext1[10:8]};
				S_X1D1:  o.r = {2'b00, d.ext1[10:9], 1'b1};
				S_TS1, S_TS2, S_TS3: o.r = {2'b00, d.opw[2], (s == S_TS1) ? 2'd1 : (s == S_TS2) ? 2'd2 : 2'd3};
				S_X1DH:  o.r = {2'b00, d.ext1[2:0]};
				S_X1DU:  o.r = {2'b00, d.ext1[8:6]};
				S_X2DC:  o.r = {2'b00, d.ext2[2:0]};
				S_X2DU:  o.r = {2'b00, d.ext2[8:6]};
				S_MVR:   o.r = mvn[3] ? areg(mvn[2:0], sp) : {2'b00, mvn[2:0]};
				S_FPDL:  o.r = {2'b00, d.ext1[6:4]};
				S_CREGR: o.r = (d.ext1[2:0] == 3'd0) ? R_USP : (d.ext1[2:0] == 3'd3) ? R_MSP : R_ISP;
				S_SHCNT: if (d.opw[5]) o.r = {d.ren[1], 1'b0, d.opw[11:9]}; else o.src = OS_IMM;
				S_BFO:   if (d.ext1[11]) o.r = {2'b00, d.ext1[8:6]}; else o.src = OS_IMM;
				S_BFW:   if (d.ext1[5])  o.r = {2'b00, d.ext1[2:0]}; else o.src = OS_IMM;
				S_PC, S_CONST, S_CREG, S_IMM2: o.src = OS_IMM;
				default: o.v = 1'b0;
			endcase
		endcase
		return o;
	endfunction
	// constants of at most 16 bits, with their sign
	function automatic logic [16:0] small_(input logic [5:0] s, input drec_t d, input logic [15:0] c);
		case (s)
			S_QUICK, S_SHCNT: small_ = {13'd0, d.opw[11:9] == 3'd0, d.opw[11:9]};
			S_MOVEQ: small_ = {{9{d.opw[7]}}, d.opw[7:0]};
			S_CREG:  small_ = {12'd0, d.ext1[11], d.ext1[3:0]};
			S_BFO:   small_ = {12'd0, d.ext1[10:6]};
			S_BFW:   small_ = {12'd0, d.ext1[4:0]};
			S_OPW:   small_ = {1'b0, d.opw};
			S_EA0:   small_ = {d.ea0.bd[31], d.ea0.bd[15:0]};
			default: small_ = {c[15], c};
		endcase
	endfunction
	typedef struct packed {
		logic        [31:0] pc, npc;
		logic         [3:0] ilen;
		logic         [7:0] exc;
		uword_t             uw;                   // (not all of it is used)
		logic         [6:0] op;
		logic         [3:0] cnd;
		logic         [4:0] ccr;
		logic         [1:0] sz, msz, isz;         // isz: the instruction's
		opsel_t             oa, ob, od;
		isel_t              ia;
		logic        [16:0] sa, sb;
		logic        [31:0] ival;                 // ia's
		logic        [31:0] imm;
		logic        [15:0] opw, ext1;
		ap68080_pkg::fbank_t fb;
		logic               sxw;
		ea_t                me;
		logic               me1, use_me, ptr, ind, ren;   // ren: me's register is a temporary
		logic         [4:0] bre, xr, rb, rw;
		logic               rb_v;
		logic               mv, mv1, mvl, mv_t11, mv_an, mv_ld;   // MOVEM: its first clock; the last transfer
		logic               mv_x, mv_t2, mv_t3;   // ... the base or index gets its value; its load goes to T2, T3
		logic         [6:0] mv_off, mv_add;
		logic         [4:0] sp;
		logic        [31:0] tg;
		logic               br_v, pred, known, wrong;
		ap68080_pkg::brk_t  kind;
		logic         [1:0] way;
		logic               vx, vm;               // AMMX128: a step of the 128-bit form; a uop of its register lists
		ap68080_pkg::vlist_t vl;
		logic               pgm;                  // MFC_EAP: the operand is in program space
		logic               off;                  // FMOVE(M): this control register is not in the list
`ifndef SYNTHESIS
		logic        [15:0] opc;
`endif
		logic               words;                // the unit gets the instruction's two words, not a target
		logic               t0, ser, aq;
		unit_t              un;                   // the uop's unit, before MOVEM and pointers
		logic         [2:0] n;
		logic               miss;                 // the core cannot do this yet
		ap68080_pkg::jclass_t jc;
	} m_t;
	m_t   m, mn;
	always_comb begin
		logic [2:0] crl;
		logic       acc;
		logic [4:0] wn;
		logic       ld, lv, am;               // a list of the 128-bit AMMX
		opsel_t     tk, t5;
		ld = h.ext1[1]; lv = h.ext1[0];
		am = lv || sq.vl.rs || (!sq.vl.low && !(sq.vl.t && (!ld || sq.vl.tmp || sq.vl.drop)));
		tk = '{v: 1'b1, src: OS_REG, r: R_T0 + {3'd0, sq.vl.k}, mem: 1'b0};
		t5 = '{v: 1'b1, src: OS_REG, r: R_T0 + 5'd5, mem: 1'b0};
		wn  = uw.cval[0] ? h.wy : h.wx;
		acc = X080 && h.opw[15:1] == 15'b0100_1110_0111_101 && h.ext1[11] && h.ext1[3:1] == 3'b110;      // MOVEC, ACC0 or ACC1
		mn = '0;
		mn.pc = h.pc; mn.npc = h.npc; mn.ilen = h.ilen; mn.exc = h.exc; mn.uw = uw;
		mn.uw.last = uw.last && !h.po;
		mn.op = uw.op_inst ? h.eop : uw.op;
		case (uw.cond_inst)
			3'd1:    mn.cnd = h.opw[11:8];
			3'd2:    mn.cnd = h.econd;
			3'd3:    mn.cnd = {2'b00, h.ext1[10], h.ext1[11]};
			3'd4:    mn.cnd = {1'b0, h.opw[10:8]};
			3'd5:    mn.cnd = {1'b1, h.opw[10:8]};
			3'd6:    mn.cnd = {2'b00, !h.ext1[15], h.ext1[11]};
			default: mn.cnd = uw.cond;
		endcase
		mn.ccr = uw.ccr_inst ? h.ccr : uw.ccr;
		mn.isz = h.sz;
		mn.sz  = (uw.sz  == 2'd0) ? h.sz : uw.sz - 2'd1;
		mn.msz = (uw.msz == 3'd0) ? h.sz : 2'(uw.msz - 3'd1);
		mn.oa  = opsel(uw.a, h, sp_reg, sq.mv_n);
		mn.ob  = opsel(uw.b, h, sp_reg, sq.mv_n);
		mn.od  = opsel(uw.d, h, sp_reg, sq.mv_n);
		if (sq.ixr && h.ext1[7:6] == 2'b01 && uw.d == S_X1D) mn.od.r = areg(h.ext1[10:8], sp_reg);        // LOADI to An
		mn.ia  = (uw.a == S_EA0) ? I_BD : (uw.a == S_IMM2) ? I_OD : (uw.a == S_IMM) ? I_IMM :
		         (uw.a == S_NPC) ? I_NPC : (uw.a == S_PC) ? I_PC : I_SM;
		case (mn.ia)
			I_BD:    mn.ival = h.ea0.bd;
			I_OD:    mn.ival = h.ea0.od;
			I_NPC:   mn.ival = h.npc;
			I_PC:    mn.ival = h.pc;
			default: mn.ival = h.imm;
		endcase
		mn.sa  = small_(uw.a, h, uw.cval);
		mn.sb  = S1 ? 17'd0 : small_(uw.b, h, uw.cval);
		mn.imm = h.imm; mn.opw = h.opw; mn.ext1 = h.ext1; mn.fb = S1 ? '0 : ap68080_pkg::fb_on(h.fb, FPU_BANK);
		if (uw.cond_inst == 3'd7) begin        // AMMX STORE and LOAD between a temporary and register wx or wy (cval bit 0); bit 7: ap68080_ammx.sv
			mn.opw  = {8'hFE, {2{wn[4]}}, 6'd0};
			mn.ext1 = {{2{wn[3:0]}}, !uw.cval[1], 7'h01};
		end
		mn.sxw = uw.sxw == 2'd1 || (uw.sxw == 2'd2 && h.sz == SZ_W);
		mn.me1 = h.mi ? sq.s_use1 && !(sq.ptr && !sq.ptr1) : use1;
		mn.me  = mn.me1 ? h.ea1 : h.ea0;
		mn.use_me = mn.me1 || use0;
		mn.ren = h.ren[0];
		mn.ptr = sq.ptr;
		mn.ind = mn.me1 ? sq.ind1 : sq.ind0;
		mn.bre = h.ba ? R_T0 + 5'd4 : areg(mn.me.r, sp_reg);
		mn.xr  = mn.me.xa ? areg(mn.me.xr, sp_reg) : {2'b00, mn.me.xr};
		mn.rb_v = uw.agb != S_NONE && uw.agb != S_ZERO;
		case (uw.agb)
			S_X1R:   mn.rb = xreg(h.ext1, sp_reg);
			S_X2R:   mn.rb = xreg(h.ext2, sp_reg);
			S_AX:    mn.rb = areg(h.opw[11:9], sp_reg);
			S_AY:    mn.rb = areg(h.opw[2:0], sp_reg);
			S_SP, S_SSP: mn.rb = sp_reg;           // (in an exception routine S is set already)
			default: mn.rb = 5'(uw.agb - 6'd25);
		endcase
		case (uw.agw)
			S_AX:    mn.rw = areg(h.opw[11:9], sp_reg);
			S_AY:    mn.rw = areg(h.opw[2:0], sp_reg);
			S_SP, S_SSP: mn.rw = sp_reg;
			S_NONE:  mn.rw = mn.rb;
			default: mn.rw = 5'(uw.agw - 6'd25);
		endcase
		mn.mv = uw.loop; mn.mv1 = uw.loop && !sq.mv_act; mn.mvl = sq.mv_one; mn.mv_t11 = sq.mv_t11; mn.mv_an = sq.mv_an; mn.mv_ld = sq.mv_ld;
		mn.mv_x  = sq.mv_mask[15:0] == 16'd0;
		mn.mv_t2 = sq.mv_mask[16] && (mn.mv_x || sq.mv_an);
		mn.mv_t3 = sq.mv_mask[17] && !mn.mv_t2 && (mn.mv_x || sq.mv_n == {h.ea0.xa, h.ea0.xr});
		mn.mv_off = sq.mv_off; mn.mv_add = sq.mv_add;
		mn.sp  = sp_reg;
		mn.tg  = h_tg;
		mn.br_v = h.br_v; mn.pred = h.pred; mn.known = h.known; mn.wrong = h.wrong; mn.kind = h.kind; mn.way = h.way;
		mn.pgm = h.ea0.m == EM_PC16 || h.ea0.m == EM_PCX || h.ea0.m == EM_IMM;
		crl = (h.ext1[12:10] == 3'd0) ? 3'b001 : h.ext1[12:10];
		mn.off = (uw.dyn == 3'd4 && !crl[2 - uw.dynk[1:0]]) ||
		         (mn.op == OP_FPU && (mn.cnd == FC_CRR || mn.cnd == FC_CRW) && !crl[2 - uw.cval[1:0]]);
		mn.t0  = h.t0;
		mn.aq  = aq;
		if (aq) begin
			mn.sz = SZ_L; mn.uw.ag = AGM_NONE;
			if (mv) begin
				mn.op = OP_MOV;
				mn.oa = '{v: 1'b1, src: OS_REG, r: h.ea0.m == EM_AN ? areg(h.ea0.r, sp_reg) : {h.ren[0], 1'b0, h.ea0.r}, mem: 1'b0};
				mn.od = '{v: 1'b1, src: OS_REG, r: areg(h.opw[11:9], sp_reg), mem: 1'b0};
				mn.sa = 17'd0;
			end
			else begin
				mn.op = OP_ADD;
				mn.oa = '{v: 1'b1, src: OS_IMM, r: areg(h.opw[2:0], sp_reg), mem: 1'b0};      // (AG looks at operand a's register)
				mn.ob = '{v: 1'b1, src: OS_REG, r: areg(h.opw[2:0], sp_reg), mem: 1'b0};
				mn.od = mn.ob;
				mn.sa = {{13{uw.dsel == DS_NQUICK}}, 4'd0} | {13'd0, uw.dsel == DS_NQUICK ? 4'd0 - {h.opw[11:9] == 3'd0, h.opw[11:9]} : {h.opw[11:9] == 3'd0, h.opw[11:9]}};
			end
		end
`ifndef SYNTHESIS
		mn.opc = h.opc;
`endif
		// the 128-bit AMMX.  A list's word is MOVEM's: V registers go by the unit, one step each, as a single one does; D0-D7 and A0-A7 as MOVEM's do;
		// what is in the wide file is loaded as the E register of an integer instruction is written, and stored by way of T5
		if (AMMX128 && !S1 && h.v) begin
			mn.vm = uw.loop && sq.mv_act;
			mn.vl = sq.vl;
			mn.vx = mn.op == OP_AM && uw.cond_inst != 3'd7;
			if (mn.vx && uw.cval[0]) begin mn.opw[6] = h.opw[7]; mn.ext1[11:8] = h.ext1[15:12]; end
			if (mn.vm) begin
				if (!sq.vl.t) mn.oa = tk;
				else if (!ld) begin
					if (lv || sq.vl.rs) mn.oa.v = 1'b0;
					else if (!sq.vl.low) mn.oa = t5;
				end
				if (sq.vl.rs) mn.od = t5;
				else if (sq.vl.t && ld && sq.vl.tmp) mn.od = tk;
				else if ((!sq.vl.t || ld) && (am || sq.vl.drop)) mn.od.v = 1'b0;
				if (am) begin
					mn.op  = OP_AM;
					mn.cnd = lv ? (ld ? AM_EXM : AM_STL) : sq.vl.rs ? AM_STR : AM_EX1;
					wn  = h.ext1[7] ? {2'd0, sq.vl.n[2:0]} : sq.vl.n;           // (B0-B7 are 0 to 7 in the wide file)
					mn.opw = {8'hFE, {2{wn[4]}}, 6'd0};
					mn.ext1 = {{2{wn[3:0]}}, lv ? h.ext1[7:0] : 8'h81};
				end
				if (lv) begin mn.vx = 1'b1; mn.msz = 2'd3; end
			end
		end
		if (AMMX128 && !S1 && mn.op == OP_AM && uw.cval[3]) mn.ext1[5:1] = 5'h03;       // VMOVE8, VMOVE16: the store takes what the unit has, as PACK's does
		mn.ser = uw.ser || mn.op == OP_SRLOG;
		mn.words = (mn.op == OP_FPU && uw.br == BR_NONE) || mn.op == OP_AM || mn.op == OP_PERM || (mn.op == OP_MUL && mn.cnd[2]);
		// the unit
		mn.un = U_NONE; mn.n = 3'd0;
		mn.miss = 1'b0;
		case (mn.op)
			OP_ASL, OP_ASR, OP_LSL, OP_LSR, OP_ROL, OP_ROR, OP_ABCD, OP_SBCD, OP_NBCD, OP_PACK, OP_UNPK, OP_PERM:
				begin mn.un = U_SH; mn.n = N_SH; end
			OP_ROXL, OP_ROXR: begin mn.un = U_SH; mn.n = N_ROX; end
			OP_MUL: begin mn.un = U_MD; mn.n = N_MUL; end
			OP_DIV: begin mn.un = U_MD; mn.n = N_WAIT; end
			OP_FPU: begin
				mn.un = U_FP;
				case (mn.cnd)                  // these have nothing to wait for: the CHK or DISP in front of them has
					FC_GET, FC_LIST, FC_MVR, FC_END: mn.n = 3'd3;
					FC_CRR:  mn.n = uw.cval[3] ? N_WAIT : 3'd4;               // (bit 3: no CHK is in front)
					FC_CRW:  mn.n = uw.cval[3] ? N_WAIT : 3'd0;
					FC_EAL, FC_MVW: mn.n = 3'd0;
					default: mn.n = N_WAIT;
				endcase
			end
			OP_AM:  begin mn.un = U_AM; mn.n = N_AM; end
			OP_SPR, OP_RTEF: begin mn.un = U_CT; mn.n = acc ? N_ACC : 3'd2; end
			OP_MDRES: begin                    // a divide's remainder is there; a product comes by the multiplier's pipeline
				mn.un = U_MD; mn.n = mn.cnd[1] ? N_SH : N_MUL;
				if (mn.cnd[1] && h.ext1[2:0] == h.ext1[14:12]) mn.od.v = 1'b0;       // the quotient has gone there
			end
			OP_SRLOG, OP_RTE: begin mn.un = U_CT; mn.n = N_WAIT; end
			OP_SPW, OP_LATCH, OP_MDHI: begin mn.un = U_CT; mn.n = acc ? N_ACC : mn.op == OP_SPW ? N_WAIT : mn.n; end
			OP_MISC: begin mn.un = U_CT; mn.n = N_WAIT; mn.miss = mn.cnd > 4'd3; end
			OP_BFSET: begin mn.un = U_BF; mn.n = 3'd2; end
			OP_BF:  begin mn.un = U_BF; mn.n = mn.cnd[2:0] == 3'd7 ? 3'd5 : 3'd4; end
			OP_CHK2B: begin mn.un = U_CM; mn.n = 3'd3; end
			OP_CAS, OP_CAS2W: begin mn.un = U_CM; mn.n = N_WAIT; end
			OP_CAS2R: begin mn.un = U_CM; mn.n = 3'd2; end
			OP_CAS2C: begin mn.un = U_CM; mn.n = N_WAIT; end      // RT_CAS2 needs its result in RR
			OP_CHKSR, OP_IACKV: mn.miss = 1'b1;
			default: ;
		endcase
		if (S1) begin mn.off = 1'b0; mn.ser = 1'b0; mn.words = 1'b0; mn.miss = 1'b0; end
		if (S1 || mn.off) begin mn.un = U_NONE; mn.n = 3'd0; end
		mn.jc = h.opw[15:8] != 8'h4E || !h.opw[7] ? ap68080_pkg::JC_PC : !h.opw[6] ? ap68080_pkg::JC_JSR :
		        h.ea0.m == EM_AX || h.ea0.m == EM_PCX ? ap68080_pkg::JC_JMPX : ap68080_pkg::JC_JMP;
	end
	always_ff @(posedge clk) begin
		m_v <= emit && !rst;
		m   <= mn;
	end

	//----------------------------------------------------------------------
	// I2
	//----------------------------------------------------------------------
	function automatic logic [31:0] sx17(input logic [16:0] x);
		sx17 = {{15{x[16]}}, x};
	endfunction
	function automatic logic [7:0] bytes(input logic [1:0] s, input logic is_sp);
		bytes = (LSW == 16 && s == 2'd3) ? 8'd8 : (s == SZ_L) ? 8'd4 : (s == SZ_W || is_sp) ? 8'd2 : 8'd1;
	endfunction
	uop_t        nu;
	logic [7:0]  fsz;                             // bytes of an FPU or AMMX operand
	always_comb begin
		logic [2:0]  crl;
		logic [3:0]  c;
		crl = (m.ext1[12:10] == 3'd0) ? 3'b001 : m.ext1[12:10];
		c   = 4'd0;
		for (int i = 0; i < 8; i++) c = c + {3'd0, m.ext1[i]};
		case (m.ext1[15:13])
			3'b010, 3'b011: case (m.ext1[12:10])
				3'd0, 3'd1: fsz = 8'd4;
				3'd4:       fsz = 8'd2;
				3'd6:       fsz = (m.opw[2:0] == 3'd7) ? 8'd2 : 8'd1;
				3'd5:       fsz = 8'd8;
				default:    fsz = 8'd12;
			endcase
			3'b100, 3'b101: fsz = {4'd0, 2'(crl[0]) + 2'(crl[1]) + 2'(crl[2]), 2'b00};
			3'b110, 3'b111: fsz = {2'b00, c, 2'b00} + {1'b0, c, 3'b000};
			default:        fsz = 8'd0;
		endcase
		if (m.opw[11:9] == 3'b111) fsz = 8'd8;
		if (m.opw[15:12] == 4'h0)                 // CLR8, CLR16; MOVE2 (ap68080_x080.sv)
			fsz = !m.ext1[10] && m.ext1[3] ? (m.opw[6] ? 8'd16 : 8'd8) : {4'd0, m.opw[7], m.opw[6], m.opw[7:6] == 2'd0, 1'b0};
		if (AMMX128 && m.opw[15:12] == 4'h1) fsz = m.ext1[1] ? 8'd16 : 8'd8;      // VMOVE16, VMOVE8 (ap68080_dlane.sv)
	end
	always_comb begin
		logic [31:0] dsv, x, y;
		logic  [7:0] amt;
		logic        ci, pd, pi;
		nu = '0;
		nu.pc = m.pc; nu.ilen = m.ilen; nu.exc = m.exc; nu.last = m.uw.last && (!m.mv || (m.mvl && !m.mv1));
		nu.op = m.op; nu.sz = m.un == U_FP && m.cnd == FC_DISP && m.ext1[15:12] == 4'b0111 && !m.ext1[10] ? (m.ext1[11] ? SZ_B : SZ_W) : m.sz; nu.msz = m.msz;      // (an integer of the FPU's into Dn: its upper bits stay)
		 nu.cond = m.cnd; nu.ccr_we = m.ccr;
		nu.a_src = m.oa.v ? m.oa.src : OS_ZERO; nu.a_reg = m.oa.r; nu.a_sxw = m.sxw;
		nu.b_src = m.ob.v ? m.ob.src : OS_ZERO; nu.b_reg = m.ob.r;
		nu.imm   = (m.ia == I_SM) ? sx17(m.sa) : m.ival;
		if (m.sxw) nu.imm[31:16] = {16{nu.imm[15]}};
		nu.imm_b = m.sb;
		nu.d_v   = m.od.v && m.od.src == OS_REG; nu.d_reg = m.od.r;
		if (m.op == OP_AM && ((m.cnd == AM_STR || m.cnd == AM_STH) ? (m.opw[8] || m.opw[3]) : (m.opw[6] || m.ext1[11] || m.ext1[7]))) nu.d_v = 1'b0;
		nu.ser   = m.ser;
		nu.br    = nu.ser ? BR_IMM : m.uw.br;
		nu.pred  = m.pred && m.uw.br != BR_NONE && !nu.ser;
		nu.target = nu.ser ? m.npc : m.words ? {m.ext1, m.opw} : m.tg;
		nu.mem   = m.uw.mem != 2'd0 ? m.uw.mem :
		           (m.uw.a == S_LD || m.uw.b == S_LD) ? M_LD :
		           {m.od.mem, m.oa.mem || m.ob.mem};
		// the access's attributes
		nu.mfc   = m.uw.mfc == MFC_EAP ? MFC_NORM : m.uw.mfc;
		nu.mprog = m.uw.mfc == MFC_EAP ? m.pgm : m.use_me && (m.me.m == EM_PC16 || (m.me.m == EM_PCX && !m.me.bs && !(m.me.mi != 2'd0 && m.ind)));
		nu.mlock = m.uw.lock; nu.mlocke = m.uw.locke && !(AMMX128 && m.vx && m.opw[11:9] != 3'd0); nu.mwi = m.uw.wi;
		nu.dyn   = m.uw.dyn == 3'd4 ? 3'd0 : m.uw.dyn; nu.dynk = m.uw.dynk;
		nu.t0cof = m.t0;
		// displacements
		case (m.uw.dsel)
			DS_NIMM: x = (m.isz == SZ_W) ? ~{{16{m.me.bd[15]}}, m.me.bd[15:0]} : ~m.me.bd;
			default: x = m.imm;
		endcase
		y   = m.uw.dsel == DS_IMMC ? {{16{m.uw.cval[15]}}, m.uw.cval} : 32'd0;
		ci  = m.uw.dsel == DS_NIMM;
		case (m.uw.dsel)
			DS_IMM, DS_NIMM, DS_IMMC: dsv = x + y + {31'd0, ci};
			DS_QUICK:  dsv = {28'd0, m.opw[11:9] == 3'd0, m.opw[11:9]};
			DS_NQUICK: dsv = {{29{1'b1}}, 3'd0 - m.opw[11:9]};
			DS_SZB:    dsv = {24'd0, bytes(m.isz, 1'b0)};
			default:   dsv = {{16{m.uw.cval[15]}}, m.uw.cval};
		endcase
		if (S1) dsv = {{28{m.uw.dsel == DS_NQUICK}}, 4'd0} | {28'd0, m.uw.dsel == DS_NQUICK ? 4'd0 - {m.opw[11:9] == 3'd0, m.opw[11:9]} : {m.opw[11:9] == 3'd0, m.opw[11:9]}};
		amt = m.vx && m.msz == 2'd3 ? 8'd16 : bytes(m.msz, m.me.r == 3'd7);
		pd  = m.me.m == EM_APD; pi = m.me.m == EM_AIP;
		// an operand's address
		if (m.use_me) begin
			nu.ag = 1'b1;
			nu.base = m.bre; nu.idx = m.xr; nu.idx_l = m.me.xl; nu.scale = m.me.sc;
			case (m.me.m)
				EM_AI:   nu.base_v = 1'b1;
				EM_AIP: begin
					nu.base_v = 1'b1; nu.pinc = 1'b1; nu.upd_v = 1'b1; nu.upd_reg = m.bre; nu.upd_amt = amt;
				end
				EM_APD: begin
					nu.base_v = 1'b1; nu.disp = {24'hFFFFFF, 8'd0 - amt}; nu.upd_v = 1'b1; nu.upd_reg = m.bre;
				end
				EM_AX, EM_PCX:
					if (m.me.mi != 2'd0 && m.ind) begin    // through the pointer in T13 or T12
						nu.base_v = 1'b1; nu.base = m.me1 ? R_T0 + 5'd12 : R_T0 + 5'd13;
						nu.disp   = m.me.od;
						nu.idx_v  = !m.me.is && m.me.mi == 2'd2;
					end
					else begin
						nu.base_v = m.me.m == EM_AX && !m.me.bs;
						nu.disp   = m.me.bd;
						nu.idx_v  = !m.me.is && m.me.mi != 2'd2;
					end
				default: begin nu.base_v = m.me.m == EM_AD16; nu.disp = m.me.bd; end
			endcase
		end
		// the destination register read after the operand's update: ADDA.L (A0)+,A0; MOVES A6,-(A6)
		nu.b_upd = m.use_me && !m.me1 && (pd || pi) && nu.b_src == OS_REG && nu.b_reg == m.bre;
		nu.a_upd = m.use_me && (pd || pi) && m.opw[15:8] == 8'h0E && nu.a_src == OS_REG && nu.a_reg == m.bre;
		case (m.uw.ag)
			AGM_PUSH: begin
				nu.ag = 1'b1; nu.base_v = 1'b1; nu.base = m.sp; nu.disp = {24'hFFFFFF, 8'd0 - bytes(m.msz, 1'b1)};
				nu.upd_v = 1'b1; nu.upd_reg = m.sp;
			end
			AGM_POP: begin
				nu.ag = 1'b1; nu.base_v = 1'b1; nu.base = m.sp; nu.pinc = 1'b1;
				nu.upd_v = 1'b1; nu.upd_reg = m.sp; nu.upd_amt = bytes(m.msz, 1'b1);
			end
			AGM_BASED, AGM_BASEDU, AGM_ADDC: begin
				nu.ag = 1'b1; nu.base_v = m.rb_v; nu.base = m.rb; nu.disp = dsv;
				nu.upd_v = m.uw.ag != AGM_BASED || m.uw.agw != S_NONE; nu.upd_reg = m.rw;
			end
			AGM_VAL0, AGM_ADDV: begin
				nu.ag = 1'b1; nu.base_v = m.uw.ag == AGM_ADDV; nu.base = m.rb;
				if (m.me.m == EM_IMM) nu.disp = (m.isz == SZ_W) ? {{16{m.me.bd[15]}}, m.me.bd[15:0]} : m.me.bd;
				else if (VB && m.uw.ag == AGM_VAL0 && m.isz == SZ_L) begin
					nu.base_v = 1'b1; nu.base = (m.me.m == EM_AN) ? m.bre : {m.ren, 1'b0, m.me.r};
				end
				else begin
					nu.idx_v = 1'b1; nu.idx = (m.me.m == EM_AN) ? m.bre : {m.ren, 1'b0, m.me.r}; nu.idx_l = m.isz == SZ_L;
				end
				nu.upd_v = 1'b1; nu.upd_reg = m.rw;
			end
			AGM_LEA0: begin
				if (m.uw.agw != S_NONE) begin nu.upd_v = 1'b1; nu.upd_reg = m.rw; nu.pinc = 1'b0; end
				nu.mem = M_NONE;
			end
			default: if (!S1) case (m.uw.ag)
				AGM_POPR: begin
					nu.ag = 1'b1; nu.base_v = 1'b1; nu.base = m.rb; nu.pinc = 1'b1;
					nu.upd_v = 1'b1; nu.upd_reg = m.rw; nu.upd_amt = bytes(m.msz, 1'b0);
				end
				AGM_ADDT0: begin
					nu.ag = 1'b1; nu.base_v = 1'b1; nu.base = m.rb; nu.idx_v = 1'b1; nu.idx = R_T0; nu.idx_l = 1'b1;
					nu.upd_v = 1'b1; nu.upd_reg = m.rw;
				end
				AGM_FEA: begin
					// the operand's address into agw, the register moves with FUPD
					nu.ag = 1'b1; nu.mem = m.uw.mem;
					if (pi) begin nu.pinc = 1'b0; nu.disp = 32'd0; end
					if (pd) nu.disp = {{24{fsz != 8'd0}}, 8'd0 - fsz};
					if (m.me.m == EM_IMM) nu.disp = {m.me.bd[31:1], m.ext1[15:10] == 6'b010_110};
					nu.upd_v = 1'b1; nu.upd_reg = m.rw;
				end
				AGM_FUPD: begin
					nu.base_v = 1'b1; nu.base = m.bre;
					nu.ag = m.uw.mem != 2'd0 || pd || pi;
					nu.upd_v = pd || pi; nu.upd_reg = m.bre;
					if (m.uw.mem != 2'd0) begin       // the operand's last long word
						nu.pinc = pd || pi;
						nu.disp = pd ? -32'd4 : dsv;
						if (!(pd || pi)) nu.base = m.rb;
						nu.upd_amt = pd ? 8'd0 - fsz : fsz;
					end
					else nu.disp = pd ? {{24{fsz != 8'd0}}, 8'd0 - fsz} : {24'd0, fsz};
				end
				default: ;
			endcase
		endcase
		if (m.off) begin nu.mem = M_NONE; nu.ag = 1'b0; nu.upd_v = 1'b0; nu.d_v = 1'b0; end
		if (!S1 && m.mv && !m.vm) begin
			nu.pinc = 1'b0; nu.upd_v = 1'b0; nu.b_upd = 1'b0;
			if (m.mv1) begin                      // T11 = the address
				nu.op = OP_MOV; nu.a_src = OS_ZERO; nu.d_v = 1'b0; nu.mem = M_NONE;
				nu.upd_v = 1'b1; nu.upd_reg = R_T0 + 5'd11;
			end
			else begin
				nu.base_v = 1'b1; nu.idx_v = 1'b0; nu.disp = {{25{m.mv_off[6]}}, m.mv_off};
				if (m.mv_t11) nu.base = R_T0 + 5'd11;
				if (m.mvl && (pd || pi)) begin
					nu.upd_v = 1'b1; nu.upd_reg = m.bre; nu.pinc = pi; nu.upd_amt = {m.mv_off[6], m.mv_off} + {1'b0, m.mv_add};
				end
				if (m.mv_ld && pi && m.mv_an) nu.d_v = 1'b0;         // (An)+ wins over a loaded An
				if (m.mv_x) begin
					nu.d_reg = m.mv_t2 ? m.bre : m.xr;
					nu.a_src = OS_REG; nu.a_reg = R_T0 + (m.mv_t2 ? 5'd2 : 5'd3); nu.a_sxw = 1'b0;
					nu.base_v = 1'b0; nu.ag = 1'b0; nu.mem = M_NONE;
				end
				else if (m.mv_t2 || m.mv_t3) nu.d_reg = R_T0 + (m.mv_t2 ? 5'd2 : 5'd3);
				if (pd && m.mv_an) begin          // -(An) stores An - size
					nu.op = OP_SUB; nu.sz = SZ_L;
					nu.a_src = OS_IMM; nu.imm = {25'd0, m.mv_add};
					nu.b_src = OS_REG; nu.b_reg = m.bre;
				end
			end
		end
		if (m.vm) begin                                  // a list of the 128-bit AMMX
			nu.pinc = 1'b0; nu.upd_v = 1'b0; nu.a_upd = 1'b0; nu.b_upd = 1'b0; nu.idx_v = 1'b0;
			nu.base_v = 1'b1; nu.disp = {{22{m.vl.off[9]}}, m.vl.off};
			if (m.mv_t11) nu.base = R_T0 + 5'd11;
			if (!m.vl.t || m.vl.rs) begin nu.base_v = 1'b0; nu.ag = 1'b0; nu.mem = M_NONE; end
			else if (m.vl.lt && (pd || pi)) begin nu.upd_v = 1'b1; nu.upd_reg = m.bre; nu.pinc = 1'b1; nu.upd_amt = m.vl.amt[7:0]; end
		end
		if (!S1 && m.ptr) begin                          // load the pointer of a memory-indirect address
			nu.op = OP_MOV; nu.sz = SZ_L; nu.msz = SZ_L; nu.ccr_we = 5'd0; nu.mem = M_LD;
			nu.a_src = OS_MEM; nu.a_sxw = 1'b0; nu.b_src = OS_ZERO; nu.a_upd = 1'b0; nu.b_upd = 1'b0;
			nu.br = BR_NONE; nu.pred = 1'b0; nu.last = 1'b0; nu.ser = 1'b0;
			nu.upd_v = 1'b0; nu.pinc = 1'b0;
			nu.mfc = MFC_NORM; nu.mlock = 1'b0; nu.mlocke = 1'b0; nu.mwi = 1'b0; nu.dyn = 3'd0;
			nu.base_v = m.me.m == EM_AX && !m.me.bs; nu.base = m.bre; nu.disp = m.me.bd;
			nu.idx_v  = !m.me.is && m.me.mi != 2'd2; nu.idx = m.xr; nu.idx_l = m.me.xl; nu.scale = m.me.sc;
			nu.d_v = 1'b1; nu.d_reg = m.me1 ? R_T0 + 5'd12 : R_T0 + 5'd13;
		end
	end
	// AMMX: the registers of the wide file (ap68080_ammx.sv reads the same ones)
	ap68080_pkg::wreg_t am_a, am_b, am_d;
	logic               v_spl;                   // SPLAT
	logic               am_pk;
	generate if (AMMX128 && !S1) begin : g_spl
		`include "gen/ap68080_v128.svh"
		wire v128_t t = v128_dec({m.opw[7], m.ext1});
		assign v_spl = t.kind == VK_SPLAT;
	end else begin : g_spl
		assign v_spl = 1'b0;
	end endgenerate
	always_comb begin
		logic [4:0] rv, rd;
		rv    = {m.opw[8], m.opw[3], m.opw[2:0]};
		rd    = {m.opw[6], m.ext1[11:8]};
		am_pk = m.ext1[5:1] == 5'h03 && m.cnd != AM_VPM;
		am_a  = '{v: m.cnd inside {AM_BS2, AM_MSK, AM_VPM, AM_TR1, AM_TR2} || (m.cnd inside {AM_EX1, AM_BS1} && m.opw[5:3] != 3'd7),
		          r: {1'b0, m.cnd inside {AM_BS2, AM_MSK} ? rd : m.cnd == AM_VPM ? {m.opw[8], m.ext1[3:0]} : m.cnd == AM_TR2 ? {rv[4:2], 2'b10} : rv}};
		am_b  = '{v: !(m.cnd inside {AM_LDH, AM_MRH, AM_MRL, AM_SEC}),
		          r: {1'b0, m.cnd inside {AM_TR1, AM_TR2} ? {rv[4:2], m.cnd == AM_TR2, 1'b1} : am_pk && m.cnd != AM_STH ? rd : {m.opw[7], m.ext1[15:12]}}};
		if (LSW == 16 && am_pk) begin           // one step: <PACK> of b, then of d
			am_a = '{v: m.cnd inside {AM_STH, AM_STR}, r: {1'b0, m.opw[7], m.ext1[15:12]}};
			am_b = '{v: m.cnd inside {AM_STH, AM_STR}, r: {1'b0, rd}};
		end
		am_d  = '{v: m.cnd inside {AM_EX1, AM_EXM, AM_BS2, AM_STR, AM_VPM, AM_SEC} || m.cnd == (m.ext1[5:0] == 6'h2A ? AM_TR1 : AM_TR2),
		          r: {1'b0, m.cnd == AM_STR ? rv : {rd[4:1], rd[0] || m.cnd == AM_SEC}}};
		if (m.vx) begin                         // the same of ap68080_ammxv.sv; SPLAT, STOREMask: a data register
			am_a = '{v: m.cnd inside {AM_BS2, AM_MSK, AM_STH, AM_STR} || (m.cnd inside {AM_EX1, AM_BS1} && m.opw[5:4] == 2'd0),
			         r: {m.cnd != AM_MSK && !v_spl, m.cnd inside {AM_EX1, AM_BS1} ? rv : rd}};
			am_b = '{v: m.cnd inside {AM_EX1, AM_EXM, AM_BS1, AM_BSM, AM_STH, AM_STR, AM_MSK} || (m.cnd == AM_STL && !am_pk), r: {1'b1, m.opw[7], m.ext1[15:12]}};
			am_d = '{v: m.cnd inside {AM_EX1, AM_EXM, AM_BS2, AM_STR, AM_SEC}, r: {1'b1, m.cnd == AM_STR ? rv : rd + 5'(m.cnd == AM_SEC)}};
		end
	end
	wire logic odd = m.br_v && m.tg[0] && m.uw.br != BR_NONE;     // a direct branch to an odd address, taken or not
	// the FPU's: an operation (the fused CHK) that the hardware does, on operands it has the format for; and the CHK of a
	// store or a condition, which finds nothing wrong with the instruction's words
	// FMOVEM of a static list to memory (its routine): MVR and two GETs for each register of the list, which are stores without a unit.
	// ml: the registers left, in the order of their addresses
	ap68080_pkg::freg_t fr;
	logic       fm_l, fm_d, ml_ld;
	logic [7:0] ml;
	logic [2:0] mk, mr;
	logic [1:0] mw;
	always_comb begin
		fm_l  = m.un == U_FP && m.opw[8:6] == 3'd0 && m.ext1[15:13] == 3'b111 && !m.ext1[11] && m.opw[5:4] != 2'd0 && m.opw[5:3] != 3'd3 && (m.opw[5:3] != 3'd7 || m.opw[2:1] == 2'd0);
		fm_d  = fm_l && nu.mem[1];
		ml_ld = m.cnd == FC_CHK;
		mk    = 3'd0;
		for (int k = 7; k >= 0; k--) if (ml[k]) mk = 3'(k);
		// (a list in the other order than its address mode's: the words are reversed, too; as ap68040_fpif.sv has it)
		mr    = mk ^ {3{m.ext1[12] == (m.opw[5:3] == 3'd4)}};
		mw    = m.cnd == FC_MVR ? 2'd0 : nu.imm[3:2];
		if (m.ext1[12] == (m.opw[5:3] == 3'd4)) mw = 2'd2 - mw;
	end
	always_ff @(posedge clk) if (!S1 && m_v) begin
		if (ml_ld) for (int k = 0; k < 8; k++) ml[k] <= m.opw[5:3] == 3'd4 ? m.ext1[k] : m.ext1[7-k];
		else if (fm_d && nu.imm[3]) ml <= ml & (ml - 8'd1);
	end
	always_comb begin
		logic       gen, dn, ari, mem, i;
		logic [6:0] o;
		logic [2:0] f;
		logic       tr;
		gen = m.opw[8:6] == 3'd0;
		dn  = m.opw[5:3] == 3'd0;
		o   = m.ext1[6:0]; f = m.ext1[12:10];
		i   = f == 3'd0 || f == 3'd4 || f == 3'd6;
		tr  = FTRANS_HW && trans_op(o);
		ari = m.ext1[15:13] == 3'b000 || (m.ext1[15:13] == 3'b010 && f != 3'd3 && f != 3'd7 && !(dn && !i && f != 3'd1 && !(X080 && f == 3'd5)) && m.opw[5:3] != 3'd1);
		mem = m.opw[5:4] != 2'd0 ? m.opw[5:3] != 3'd7 || m.opw[2:1] == 2'd0 : dn && (i || f == 3'd1 || (X080 && f == 3'd5));      // data alterable
		fr.cw  = m.un == U_FP && m.cnd == FC_CRW && m.uw.cval[3];
		fr.cr  = m.un == U_FP && m.cnd == FC_CRR && m.uw.cval[3];
		fr.sr  = (fr.cw || fr.cr) && m.uw.cval[0];
		fr.bc  = m.un == U_FP && m.cnd == FC_COND && m.uw.cval[3];
		fr.ov  = fr.cw || fr.cr || fr.bc || m.un == U_FP && m.cnd == FC_CHK && (m.sz == SZ_W ? gen && ari && (op_in_hw(o) || (FINT_HW && (o == 7'h01 || o == 7'h03)) || tr) :
		         gen ? (m.ext1[15:13] == 3'b011 && mem) || (fm_l && m.sz == SZ_B) : m.opw[8] == 1'b0);
		fr.sys = m.un == U_FP && ((m.cnd == FC_CRW && !m.uw.cval[3]) || (m.cnd == FC_END && !gen));
		fr.ni  = m.sz == SZ_W && m.ext1[15:13] != 3'b000 && i && o[5] && !(o inside {7'h20, 7'h24, 7'h60, 7'h64, 7'h27} || tr);
		fr.s_v = fr.ov && m.sz == SZ_W && m.ext1[15:13] == 3'b000;
		fr.d_v = fr.ov && m.sz == SZ_W && o[5] && o != 7'h3A && !fr.ni;       // (ni needs it 5 clocks later)
		fr.cp  = fr.ov && m.sz == SZ_W && (o == 7'h38 || o == 7'h3A);
		fr.w   = fr.ov && m.sz == SZ_W && !fr.cp;
		fr.u   = fr.w && !(m.ext1[15:13] == 3'b010 && (i || f == 3'd1) && !o[5]);
		// a store of a single, double or extended (its routine: the CHK has the address, sz B)
		// ... or of an integer, also to Dn (whose CHK has none)
		fr.st  = m.un == U_FP && gen && m.ext1[15:13] == 3'b011 && mem && (dn ? i : f != 3'd3 && f != 3'd7) && m.cnd == FC_CHK && m.sz == (dn ? SZ_L : SZ_B);
		fr.si  = fr.st && i;
		if (fr.si) fr.s_v = 1'b1;
		fr.sd  = m.un == U_FP && gen && m.ext1[15:13] == 3'b011 && (dn ? i : f != 3'd3 && f != 3'd7) && m.cnd inside {FC_DISP, FC_GET, FC_END};
		fr.se  = m.cnd == FC_END;
		fr.rc  = fr.cr || (fr.st && f == 3'd1);
		fr.r   = (fr.st && !i) || fm_d;
		fr.d   = {m.fb.b, m.ext1[9:7]};
		fr.s   = fm_d ? {2'd0, mr} : fr.st ? fr.d : {m.fb.s, f};
		fr.t   = FPU_BANK == 2 ? m.fb.d : fr.d;
		// divide, root, FSGLMUL, FSIN and its like (q_static in ap68080_fpu.sv)
		fr.lng = m.sz == SZ_W && (o inside {7'h20, 7'h24, 7'h60, 7'h64, 7'h04, 7'h41, 7'h45, 7'h27} || tr);
	end
	always_comb begin
		u = '0;
		u.u = nu;
		if (!S1 && !m.mv && !m.ptr) begin u.fp = fr; u.fb = m.fb; end
		// MOVEM's uops and pointers have no unit; a store holds RR until the unit is done: RR must not compare a load with a
		// store that is still in EX (behind the FPU's stores of a fixed length comes its END, 4 clocks or more)
		u.v = m.vx && !m.ptr; u.amt_h = m.vm ? m.vl.amt[10:8] : {3{nu.upd_amt[7]}};
		if (!S1 && (!m.mv || m.vm) && !m.ptr) begin u.un = m.un; u.n = (nu.mem[1] && m.un != U_NONE && m.un != U_FP) ? N_WAIT : m.n; end
		if (!S1 && (!m.mv || m.vm) && !m.ptr) begin
			if (m.un == U_AM) begin u.wa = am_a; u.wb = am_b; u.wd = am_d; end
			if (LSW == 4 && m.un == U_AM && m.cnd inside {AM_STH, AM_STL} && !am_pk) begin u.wst = 1'b1; u.un = U_NONE; u.n = 3'd0; end
			if (LSW == 16 && m.un == U_AM) begin
				// (a number above 7 is no register of the integer file, unless the long word is for that: ext1[7])
				if (am_a.v && am_a.r[4:3] != 2'd0 && !m.ext1[7]) u.u.a_src = OS_ZERO;
				if (am_b.v && am_b.r[4:3] != 2'd0 && !m.ext1[7]) u.u.b_src = OS_ZERO;
				// a store of 8 bytes: the lower half of D0-D7 goes through the ALU, everything else is read in WB
				if (m.cnd == AM_STL && nu.mem[1]) begin
					u.wst = 1'b1; u.un = U_NONE; u.n = 3'd0;
					u.u.a_src = u.u.b_src; u.u.a_reg = nu.b_reg; u.u.b_src = OS_ZERO;
				end
			end
			if (m.vx) begin
				// of the integer side only what is not in a V register: a data register below 8, a small operand in memory, #imm
				u.u.d_v = 1'b0; u.u.b_src = OS_ZERO;
				if (am_a.v ? am_a.r[5:3] != 3'd0 : m.cnd == AM_STL) u.u.a_src = OS_ZERO;
				if (m.cnd == AM_MSK) begin u.wst = 1'b1; u.n = 3'd0; end        // the store itself, with a step of the unit that is not waited for
			end
			if (fm_d) begin u.wst = 1'b1; u.un = U_NONE; u.n = 3'd0; u.u.target[28:23] = {3'd2, mr}; u.u.imm[3:0] = {mw, 2'd0}; end
			if (fm_l && m.cnd == FC_END) u.n = 3'd0;             // (nothing to wait for, no exception)
			u.late = u.un inside {U_SH, U_AM, U_MD} && m.op != OP_DIV && !nu.mem[1] && !(nu.d_v && nu.d_reg[3]);
		end
		if (S1 || (!m.mv && !m.ptr)) begin
			// (a shift takes X from the unit itself)
			u.frd[1] = m.op inside {OP_ADDX, OP_SUBX, OP_NEGX, OP_ABCD, OP_SBCD, OP_NBCD, OP_CCRLOG, OP_SRLOG, OP_SPR};
			u.frd[0] = u.frd[1] || (nu.br == BR_COND && m.op != OP_FPU && (S1 ? nu.cond[3:1] != 3'd0 : nu.cond != 4'd1)) || m.op inside {OP_SCC, OP_TRAPCC, OP_CHK, OP_CHK2A, OP_CHK2B, OP_CAS2C, OP_DIV};
		end
		u.rt = S1 || m.mv || m.ptr ? RT_NONE : m.op == OP_MOV && m.cnd == 4'd14 ? RT_HEAD : m.op == OP_MOV && m.cnd == 4'd13 ? RT_TAIL :
		       m.op == OP_CAS2W && !m.cnd[0] ? RT_CAS2 : m.uw.dyn == 3'd1 ? RT_FMV :
		       m.uw.dyn != 3'd2 && m.uw.dyn != 3'd3 || m.uw.dynk == 5'd0 ? RT_NONE : m.uw.dynk < 5'd13 ? RT_FLONG : RT_FBUSY;
		if (!S1 && (m.exc != 8'd0 || odd || (m.miss && !m.ptr))) begin
			u.u.exc = m.exc != 8'd0 ? m.exc : odd ? 8'd3 : ap68080_pkg::EXC_MISS;
			u.un = U_NONE; u.n = 3'd0; u.late = 1'b0; u.wst = 1'b0; u.wa = '0; u.wb = '0; u.wd = '0;
			u.u.mem = M_NONE; u.u.upd_v = 1'b0; u.u.d_v = 1'b0; u.u.br = BR_NONE; u.u.ccr_we = 5'd0;
		end
		u.slot = S1;
		u.aq   = m.aq;
		u.swp  = !S1 && m.op == OP_MOV && m.cnd == 4'd12;
		u.bs = '{v: m.br_v && m.uw.br != BR_NONE, kind: m.kind, pred: m.pred, known: m.known, way: m.way, wrong: m.wrong,
		         last: m.npc[31:1] - 31'd1, target: m.tg[31:1], jc: m.jc};
`ifndef SYNTHESIS
		u.opw = m.opc;
`endif
	end
	assign u_v = m_v && !flush;
endmodule
`default_nettype wire
