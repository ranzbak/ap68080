// SPDX-License-Identifier: GPL-2.0-only
// D3: records to micro-operations.  From ap68040_useq.sv: the meaning of every field of the microcode word is the same.
//
//   queue   records of D2 (16); `stall`, a register, holds fetch when it is half full: D2 never waits
//   I1      the record h and the microcode word at upc are there together: operand selectors, registers' numbers,
//           which of the two addresses; the next word's address
//   I2      base, index, displacement, update; immediates; the unit and its clocks.  The uop goes to the back end's window
//
// I1 goes on only when the window has room for what is on the way (`room`, a register), so I2 needs no enable.
// A word with a jump takes two clocks and gives no uop; a record with a memory-indirect address takes two clocks a word.
//
// An exception enters as a record with the address of its routine and zeros else, as the reset does.
//
// Other than in the AP68040: an update of the first address is made at once, never deferred into a later uop, and MOVEM
// loads its registers in order.  After a bus error the instruction starts again from its beginning, so what gives the address must
// not be loaded before the last read is done: such a register waits in T2 (base) or T3 (index).
`default_nettype none
module ap68080_issue
	import ap68040_pkg::*, ap68040_upkg::*;
	import ap68080_pkg::drec_t, ap68080_pkg::unit_t, ap68080_pkg::N_WAIT;
	import ap68080_pkg::U_NONE, ap68080_pkg::U_SH, ap68080_pkg::U_MD, ap68080_pkg::U_FP, ap68080_pkg::U_AM, ap68080_pkg::U_CT;
	import ap68080_pkg::N_SH, ap68080_pkg::N_ROX, ap68080_pkg::N_AM, ap68080_pkg::N_MUL, ap68080_pkg::N_ACC;
	import ap68080_pkg::U_BF, ap68080_pkg::U_CM, ap68080_pkg::RT_NONE, ap68080_pkg::RT_HEAD, ap68080_pkg::RT_TAIL, ap68080_pkg::RT_CAS2;
	import ap68080_pkg::RT_FMV, ap68080_pkg::RT_FLONG, ap68080_pkg::RT_FBUSY;
#(
	parameter bit X080    = ap68080_pkg::X080,
	parameter bit FINT_HW = ap68080_pkg::FINT_HW,
	parameter bit FTRANS_HW = ap68080_pkg::FTRANS_HW
)(
	input  wire logic       clk, rst, flush,
	input  wire logic       r_v,
	input  wire drec_t      r,
	input  wire logic [31:0] tg,                  // of the record before
	input  wire logic       hold,                 // nothing comes until the back end's record ...
	input  wire logic       x_v,                  // ... : the routine at x_rt, for the instruction at x_pc (ap68080_commit.sv)
	input  wire logic [9:0] x_rt,
	input  wire logic [31:0] x_pc,
	output logic            stall,
	input  wire logic       smode, master,
	input  wire logic       ix_v,                 // LOADI, STOREI: the number of the register, which only its data register had
	input  wire logic [5:0] ix,
	input  wire logic       room,
	output logic            empty,                // no record and no uop here
	output logic            u_v,
	output ap68080_pkg::uop_t u
);
	//----------------------------------------------------------------------
	// the queue
	//----------------------------------------------------------------------
	localparam int QA = 4;
	drec_t       qo, h, qi;
	logic [31:0] tr_q, h_tg;
	logic [QA:0] qw, qr;
	logic [QA-1:0] h_ix, tix;
	logic        tv, h_v, h_free, have;
	wire logic   q_ne = qw != qr;
	always_comb begin                             // (the fields that a routine does not look at stay as they are)
		qi = r;
		if (x_v) begin
			qi.pc = x_pc; qi.rt = x_rt;
			qi.exc = 8'd0; qi.mi = 1'b0; qi.t0 = 1'b0; qi.br_v = 1'b0; qi.pred = 1'b0; qi.po = 1'b0;
		end
	end
	ap68080_lutram #(.AW(QA), .DW($bits(drec_t))) q (.clk, .we(r_v || x_v), .wa(qw[QA-1:0]), .wd(qi), .ra(qr[QA-1:0]), .q(qo));
	ap68080_lutram #(.AW(QA), .DW(32)) t (.clk, .we(tv), .wa(tix), .wd(tg), .ra(h_ix), .q(tr_q));
	assign h_tg = (tv && tix == h_ix) ? tg : tr_q;
	assign have = q_ne || r_v;
	always_ff @(posedge clk) begin
		tv <= r_v; tix <= qw[QA-1:0];
		if (r_v || x_v) qw <= qw + 1'b1;
		if (h_free && have) qr <= qr + 1'b1;
		stall <= hold || (QA+1)'(qw - qr) >= (QA+1)'(8);
		if (rst || flush) begin qw <= '0; qr <= '0; tv <= 1'b0; stall <= 1'b0; end
	end

	//----------------------------------------------------------------------
	// I1: the word
	//----------------------------------------------------------------------
	(* romstyle = "M10K", rom_style = "block" *) logic [$bits(uword_t)-1:0] urom [1024];
	initial begin
		`include "gen/ap68040_ucode_init.svh"
	end
	logic [$bits(uword_t)-1:0] uw_raw;
	uword_t      uw;
	logic [9:0]  upc, na;
	always_ff @(posedge clk) uw_raw <= urom[na];
	assign uw = uword_t'(uw_raw);

	function automatic logic is_mem(input logic [3:0] m);
		is_mem = (m >= EM_AI) && (m != EM_IMM) && (m != EM_NONE);
	endfunction
	wire logic [4:0] sp_reg = !smode ? R_USP : master ? R_MSP : R_ISP;
	function automatic logic [4:0] areg(input logic [2:0] n, input logic [4:0] sp);
		areg = (n == 3'd7) ? sp : (R_A0 + {2'b00, n});
	endfunction
	function automatic logic [4:0] xreg(input logic [15:0] x, input logic [4:0] sp);     // extension word, bits 15 to 12
		xreg = x[15] ? areg(x[14:12], sp) : {2'b00, x[14:12]};
	endfunction

	// the word uses EA0 or EA1 as a memory address
	logic        h0m, h1m, use1, use0;
	always_comb begin
		h0m  = is_mem(h.ea0.m); h1m = is_mem(h.ea1.m);
		use1 = h1m && (uw.a == S_EA1 || uw.b == S_EA1 || uw.d == S_EA1 || uw.ag == AGM_EA1);
		use0 = h0m && (uw.a == S_EA0 || uw.b == S_EA0 || uw.d == S_EA0 ||
		               uw.ag == AGM_EA0 || uw.ag == AGM_LEA0 || uw.ag == AGM_FEA);
	end

	// sequencing
	logic        j_v, s_v, s_use0, s_use1;        // a jump's second clock; ... of a word of a record with mi
	logic [5:0]  j_c;
	logic [9:0]  j_t;
	logic        ind0, ind1, ptr, ptr1;           // the pointer of EA0 / EA1 is loaded; this uop loads one
	logic        emit, done, jc;
	logic        ixr;                             // the number has come: it is in the record now, as what the instruction says
	logic [1:0]  ixk;                             // ... and is that of an 0 AMMX register, 1 An, 2 Bn, 3 none
	logic        mv_act, mv_copy, mv_t11, mv_one, mv_an;  // MOVEM (below)
	always_comb begin
		logic [15:0] x;
		x = h.ext1;
		case (j_c)
			JC_ALWAYS, JC_RT2: jc = 1'b1;
			JC_EXT10:    jc = x[10];
			JC_EXT11:    jc = x[11];
			JC_EXT13:    jc = x[13];
			JC_X1A:      jc = x[15];
			JC_EA0_MEM:  jc = h0m;
			JC_EA0_DN:   jc = h.ea0.m == EM_DN;
			JC_EA0_AN:   jc = h.ea0.m == EM_AN;
			JC_EA0_IMM:  jc = h.ea0.m == EM_IMM;
			JC_EA0_APD:  jc = h.ea0.m == EM_APD;
			JC_EA0_AIP:  jc = h.ea0.m == EM_AIP;
			JC_SZ_L:     jc = h.sz == SZ_L;
			JC_SZ_B:     jc = h.sz == SZ_B;
			JC_AY7:      jc = h.opw[2:0] == 3'd7;
			JC_SUPER:    jc = smode;
			JC_MASK0:    jc = x == 16'd0;
			JC_FP_OC0:   jc = x[15:13] == 3'b000;
			JC_FP_OC2:   jc = x[15:13] == 3'b010;
			JC_FP_OC3:   jc = x[15:13] == 3'b011;
			JC_FP_OC45:  jc = x[15:14] == 2'b10;
			JC_FP_OC67:  jc = x[15:14] == 2'b11;
			JC_FMT_1:    jc = x[12:10] == 3'd6;
			JC_FMT_2:    jc = x[12:10] == 3'd4;
			JC_FMT_8:    jc = x[12:10] == 3'd5;
			JC_FMT_12:   jc = x[12:11] == 2'd1;
			JC_FMT_7:    jc = x[12:10] == 3'd7;
			JC_IX_WAIT:  jc = !ixr;
			JC_IX_Q:     jc = ixk == 2'd0;
			JC_IX_A:     jc = ixk == 2'd1;
			JC_IX_B:     jc = ixk == 2'd2;
			JC_CREG_RF:  jc = x[11:0] == 12'h800 || x[11:0] == 12'h803 || x[11:0] == 12'h804;
			default:     jc = 1'b0;
		endcase
	end
	logic is_j, step, post;                       // post: the routine's last word, and the wide file's registers are to be written
	always_comb begin
		is_j = uw.jc != JC_NEVER;
		step = h_v && room && !flush;
		emit = 1'b0; done = 1'b0; post = 1'b0; na = upc; ptr = 1'b0;
		ptr1 = s_use1 && h.ea1.mi != 2'd0 && !ind1;
		if (step) begin
			if (j_v) na = jc ? j_t : upc + 10'd1;
			else if (is_j) ;
			else if (h.mi && !s_v) ;
			else if (h.mi && (ptr1 || (s_use0 && h.ea0.mi != 2'd0 && !ind0))) begin emit = 1'b1; ptr = 1'b1; end
			else if (uw.loop && !mv_act) emit = mv_copy;                        // MOVEM's first clock
			else begin
				emit = 1'b1;
				done = uw.last && !h.po && !(uw.loop && !mv_one);
				post = uw.last && h.po;                             // (the word stays for a clock, as a jump)
				if (!uw.loop && !uw.last) na = upc + 10'd1;
			end
		end
		h_free = !h_v || done;
		if (h_free) na = q_ne ? qo.rt : r.rt;
		if (rst)    na = UA_EXC_RESET;
	end
	always_ff @(posedge clk) begin
		upc <= na;
		if (h_free) begin
			h_v  <= have;
			h    <= q_ne ? qo : r;
			h_ix <= qr[QA-1:0];
		end
		if (ix_v) begin                            // D0-D7, A0-A7, B0-B7, 16 without a register, E0-E23
			ixr <= 1'b1;
			ixk <= ix[5:3] == 3'd0 || (ix[5] && ix[4:3] != 2'd0) ? 2'd0 : ix[5:3] == 3'd1 ? 2'd1 : ix[5:3] == 3'd2 ? 2'd2 : 2'd3;
			h.wy <= {2'd0, ix[2:0]};
			if (h.ext1[2]) begin h.opw[7] <= ix[4]; h.ext1[15:12] <= ix[3:0]; h.ren[2] <= 1'b0; end        // STOREI: b
			else begin                             // LOADI: d; bits 7 and 6 for An, Bn and none: ap68080_ammx.sv
				h.ext1[11] <= ix[3] && ix[5]; h.ext1[10:8] <= ix[2:0]; h.opw[6] <= ix[4] && ix[5];
				h.ext1[7:6] <= ix[5:3] == 3'd1 ? 2'b01 : ix[5:3] == 3'd2 ? 2'b10 : {2{ix[5:3] == 3'd3 || ix[5:3] == 3'd4}};
				if (h.ba && ix[5:3] == 3'd2 && ix[2:0] == h.wx[2:0]) h.po <= 1'b0;             // LOADI (Bn)+: Bn itself keeps what was loaded
			end
		end
		if (h_free || flush || rst) ixr <= 1'b0;
		if (step) begin
			j_v  <= !j_v && (is_j || post);
			if (post) h.po <= 1'b0;
			s_v  <= !j_v && !is_j && h.mi && (!s_v || ptr);
			if (ptr && ptr1)  ind1 <= 1'b1;
			if (ptr && !ptr1) ind0 <= 1'b1;
		end
		j_c <= uw.last ? JC_ALWAYS : uw.jc;                    // (looked at behind a jump and behind `post` only)
		j_t <= uw.last ? (!h.wr[1] ? UA_POST_X : !h.wr[0] ? UA_POST_Y : UA_POST_XY) : uw.jc == JC_RT2 ? h.rt2 : uw.jt;
		if (!s_v) begin s_use0 <= use0; s_use1 <= use1; end
		if (h_free || flush || rst) begin j_v <= 1'b0; s_v <= 1'b0; ind0 <= 1'b0; ind1 <= 1'b0; end
		if (flush) h_v <= 1'b0;
		if (rst) begin h_v <= 1'b1; h <= '0; end   // the reset routine is the first "record"
	end

	//----------------------------------------------------------------------
	// MOVEM: the first clock takes the mask and, where the transfers cannot use the address register itself, copies the
	// address into T11; then one transfer a clock.  -(An): mask bit 0 is A7, addresses go down.  Bits 16 and 17 of the mask: the
	// base or the index is on the list; at the end it takes what was loaded for it
	//----------------------------------------------------------------------
	logic [17:0] mv_mask, mv_low, mv_rest;
	logic  [3:0] mv_n;
	logic  [6:0] mv_off, mv_add;
	logic        mv_pd, mv_pi, mv_ld, mv_tb, mv_ti;
	always_comb begin
		logic [3:0] bi;
		mv_pd = h.ea0.m == EM_APD; mv_pi = h.ea0.m == EM_AIP;
		mv_ld = h.opw[10];
		bi = 4'd0;
		for (int i = 15; i >= 0; i--) if (mv_mask[i]) bi = 4'(i);
		mv_n    = bi ^ {4{mv_pd}};
		mv_low  = mv_mask & (~mv_mask + 18'd1);
		mv_rest = mv_mask & ~mv_low;
		mv_one  = mv_rest == 18'd0;
		mv_an   = mv_n == {1'b1, h.ea0.r};
		mv_add  = (h.sz == SZ_L) ? 7'd4 : 7'd2;
		mv_copy = !mv_pd && !mv_pi && h.ea0.m != EM_AI;
		mv_tb   = mv_ld && (h.ea0.m == EM_AI || h.ea0.m == EM_AD16 || (h.ea0.m == EM_AX && !h.ea0.bs)) && h.ext1[{1'b1, h.ea0.r}];
		mv_ti   = mv_ld && (h.ea0.m == EM_AX || h.ea0.m == EM_PCX) && !h.ea0.is && h.ext1[{h.ea0.xa, h.ea0.xr}] &&
		          !(mv_tb && {h.ea0.xa, h.ea0.xr} == {1'b1, h.ea0.r});
	end
	always_ff @(posedge clk) begin
		if (step && uw.loop && !j_v && !(h.mi && !s_v) && !ptr) begin
			mv_act  <= 1'b1;
			mv_mask <= mv_act ? mv_rest : {mv_ti, mv_tb, h.ext1};
			mv_off  <= mv_act ? mv_off + (mv_pd ? -mv_add : mv_add) : mv_pd ? -mv_add : 7'd0;
			mv_t11  <= mv_copy;
		end
		if (h_free || flush || rst) mv_act <= 1'b0;
	end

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
		if (s >= 6'd40) o.r = 5'(s - 6'd25);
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
			S_ZERO:  o.src = OS_ZERO;
			S_LD:    o.src = OS_MEM;
			S_SHCNT: if (d.opw[5]) o.r = {d.ren[1], 1'b0, d.opw[11:9]}; else o.src = OS_IMM;
			S_BFO:   if (d.ext1[11]) o.r = {2'b00, d.ext1[8:6]}; else o.src = OS_IMM;
			S_BFW:   if (d.ext1[5])  o.r = {2'b00, d.ext1[2:0]}; else o.src = OS_IMM;
			S_IMM, S_QUICK, S_MOVEQ, S_NPC, S_PC, S_CONST, S_CREG, S_OPW, S_IMM2: o.src = OS_IMM;
			default: o.v = 1'b0;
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
		logic               pgm;                  // MFC_EAP: the operand is in program space
		logic               off;                  // FMOVE(M): this control register is not in the list
`ifndef SYNTHESIS
		logic        [15:0] opc;
`endif
		logic               words;                // the unit gets the instruction's two words, not a target
		logic               t0, ser;
		unit_t              un;                   // the uop's unit, before MOVEM and pointers
		logic         [2:0] n;
		logic               miss;                 // the core cannot do this yet
		ap68080_pkg::jclass_t jc;
	} m_t;
	m_t   m, mn;
	logic m_v;
	always_comb begin
		logic [2:0] crl;
		logic       acc;
		logic [4:0] wn;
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
		mn.oa  = opsel(uw.a, h, sp_reg, mv_n);
		mn.ob  = opsel(uw.b, h, sp_reg, mv_n);
		mn.od  = opsel(uw.d, h, sp_reg, mv_n);
		if (ixr && h.ext1[7:6] == 2'b01 && uw.d == S_X1D) mn.od.r = areg(h.ext1[10:8], sp_reg);        // LOADI to An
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
		mn.sb  = small_(uw.b, h, uw.cval);
		mn.imm = h.imm; mn.opw = h.opw; mn.ext1 = h.ext1;
		if (uw.cond_inst == 3'd7) begin        // AMMX STORE and LOAD between a temporary and register wx or wy (cval bit 0); bit 7: ap68080_ammx.sv
			mn.opw  = {8'hFE, {2{wn[4]}}, 6'd0};
			mn.ext1 = {{2{wn[3:0]}}, !uw.cval[1], 7'h01};
		end
		mn.sxw = uw.sxw == 2'd1 || (uw.sxw == 2'd2 && h.sz == SZ_W);
		mn.me1 = h.mi ? s_use1 && !(ptr && !ptr1) : use1;
		mn.me  = mn.me1 ? h.ea1 : h.ea0;
		mn.use_me = mn.me1 || use0;
		mn.ren = h.ren[0];
		mn.ptr = ptr;
		mn.ind = mn.me1 ? ind1 : ind0;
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
		mn.mv = uw.loop; mn.mv1 = uw.loop && !mv_act; mn.mvl = mv_one; mn.mv_t11 = mv_t11; mn.mv_an = mv_an; mn.mv_ld = mv_ld;
		mn.mv_x  = mv_mask[15:0] == 16'd0;
		mn.mv_t2 = mv_mask[16] && (mn.mv_x || mv_an);
		mn.mv_t3 = mv_mask[17] && !mn.mv_t2 && (mn.mv_x || mv_n == {h.ea0.xa, h.ea0.xr});
		mn.mv_off = mv_off; mn.mv_add = mv_add;
		mn.sp  = sp_reg;
		mn.tg  = h_tg;
		mn.br_v = h.br_v; mn.pred = h.pred; mn.known = h.known; mn.wrong = h.wrong; mn.kind = h.kind; mn.way = h.way;
		mn.pgm = h.ea0.m == EM_PC16 || h.ea0.m == EM_PCX || h.ea0.m == EM_IMM;
		crl = (h.ext1[12:10] == 3'd0) ? 3'b001 : h.ext1[12:10];
		mn.off = (uw.dyn == 3'd4 && !crl[2 - uw.dynk[1:0]]) ||
		         (mn.op == OP_FPU && (mn.cnd == FC_CRR || mn.cnd == FC_CRW) && !crl[2 - uw.cval[1:0]]);
		mn.t0  = h.t0;
`ifndef SYNTHESIS
		mn.opc = h.opc;
`endif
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
					FC_CRR:  mn.n = 3'd4;
					FC_EAL, FC_CRW, FC_MVW: mn.n = 3'd0;
					default: mn.n = N_WAIT;
				endcase
			end
			OP_AM:  begin mn.un = U_AM; mn.n = N_AM; end
			OP_SPR, OP_RTEF: begin mn.un = U_CT; mn.n = acc ? N_ACC : 3'd2; end
			OP_SRLOG, OP_RTE, OP_MDRES: begin mn.un = U_CT; mn.n = N_WAIT; end      // (MDRES may leave its register alone)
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
		if (mn.off) begin mn.un = U_NONE; mn.n = 3'd0; end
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
		bytes = (s == SZ_L) ? 8'd4 : (s == SZ_W || is_sp) ? 8'd2 : 8'd1;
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
	end
	always_comb begin
		logic [31:0] dsv, x, y;
		logic  [7:0] amt;
		logic        ci, pd, pi;
		nu = '0;
		nu.pc = m.pc; nu.ilen = m.ilen; nu.exc = m.exc; nu.last = m.uw.last && (!m.mv || (m.mvl && !m.mv1));
		nu.op = m.op; nu.sz = m.sz; nu.msz = m.msz; nu.cond = m.cnd; nu.ccr_we = m.ccr;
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
		nu.mlock = m.uw.lock; nu.mlocke = m.uw.locke; nu.mwi = m.uw.wi;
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
		amt = bytes(m.msz, m.me.r == 3'd7);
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
			AGM_POPR: begin
				nu.ag = 1'b1; nu.base_v = 1'b1; nu.base = m.rb; nu.pinc = 1'b1;
				nu.upd_v = 1'b1; nu.upd_reg = m.rw; nu.upd_amt = bytes(m.msz, 1'b0);
			end
			AGM_BASED, AGM_BASEDU, AGM_ADDC: begin
				nu.ag = 1'b1; nu.base_v = m.rb_v; nu.base = m.rb; nu.disp = dsv;
				nu.upd_v = m.uw.ag != AGM_BASED || m.uw.agw != S_NONE; nu.upd_reg = m.rw;
			end
			AGM_VAL0, AGM_ADDV: begin
				nu.ag = 1'b1; nu.base_v = m.uw.ag == AGM_ADDV; nu.base = m.rb;
				if (m.me.m == EM_IMM) nu.disp = (m.isz == SZ_W) ? {{16{m.me.bd[15]}}, m.me.bd[15:0]} : m.me.bd;
				else begin
					nu.idx_v = 1'b1; nu.idx = (m.me.m == EM_AN) ? m.bre : {m.ren, 1'b0, m.me.r}; nu.idx_l = m.isz == SZ_L;
				end
				nu.upd_v = 1'b1; nu.upd_reg = m.rw;
			end
			AGM_ADDT0: begin
				nu.ag = 1'b1; nu.base_v = 1'b1; nu.base = m.rb; nu.idx_v = 1'b1; nu.idx = R_T0; nu.idx_l = 1'b1;
				nu.upd_v = 1'b1; nu.upd_reg = m.rw;
			end
			AGM_LEA0: begin
				if (m.uw.agw != S_NONE) begin nu.upd_v = 1'b1; nu.upd_reg = m.rw; nu.pinc = 1'b0; end
				nu.mem = M_NONE;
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
		if (m.off) begin nu.mem = M_NONE; nu.ag = 1'b0; nu.upd_v = 1'b0; nu.d_v = 1'b0; end
		if (m.mv) begin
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
		if (m.ptr) begin                          // load the pointer of a memory-indirect address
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
	logic               am_pk;
	always_comb begin
		logic [4:0] rv, rd;
		rv    = {m.opw[8], m.opw[3], m.opw[2:0]};
		rd    = {m.opw[6], m.ext1[11:8]};
		am_pk = m.ext1[5:1] == 5'h03 && m.cnd != AM_VPM;
		am_a  = '{v: m.cnd inside {AM_BS2, AM_MSK, AM_VPM, AM_TR1, AM_TR2} || (m.cnd inside {AM_EX1, AM_BS1} && m.opw[5:3] != 3'd7),
		          r: m.cnd inside {AM_BS2, AM_MSK} ? rd : m.cnd == AM_VPM ? {m.opw[8], m.ext1[3:0]} : m.cnd == AM_TR2 ? {rv[4:2], 2'b10} : rv};
		am_b  = '{v: !(m.cnd inside {AM_LDH, AM_MRH, AM_MRL, AM_SEC}),
		          r: m.cnd inside {AM_TR1, AM_TR2} ? {rv[4:2], m.cnd == AM_TR2, 1'b1} : am_pk && m.cnd != AM_STH ? rd : {m.opw[7], m.ext1[15:12]}};
		am_d  = '{v: m.cnd inside {AM_EX1, AM_EXM, AM_BS2, AM_STR, AM_VPM, AM_SEC} || m.cnd == (m.ext1[5:0] == 6'h2A ? AM_TR1 : AM_TR2),
		          r: m.cnd == AM_STR ? rv : {rd[4:1], rd[0] || m.cnd == AM_SEC}};
	end
	wire logic odd = m.br_v && m.tg[0] && m.uw.br != BR_NONE;     // a direct branch to an odd address, taken or not
	// the FPU's: an operation (the fused CHK) that the hardware does, on operands it has the format for; and the CHK of a
	// store or a condition, which finds nothing wrong with the instruction's words
	ap68080_pkg::freg_t fr;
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
		fr.ov  = m.un == U_FP && m.cnd == FC_CHK && (m.sz == SZ_W ? gen && ari && (op_in_hw(o) || (FINT_HW && (o == 7'h01 || o == 7'h03)) || tr) :
		         gen ? m.ext1[15:13] == 3'b011 && mem : m.opw[8] == 1'b0);
		fr.sys = m.un == U_FP && (m.cnd == FC_CRW || (m.cnd == FC_END && !gen));
		fr.s_v = fr.ov && m.sz == SZ_W && m.ext1[15:13] == 3'b000;
		fr.d_v = fr.ov && m.sz == SZ_W && o[5] && o != 7'h3A;
		fr.w   = fr.ov && m.sz == SZ_W && o != 7'h38 && o != 7'h3A;
		fr.s   = f;
		fr.d   = m.ext1[9:7];
		// divide, root, FSGLMUL, FSIN and its like, and an integer operand to anything but a move (q_static in ap68080_fpu.sv)
		fr.lng = m.sz == SZ_W && (o inside {7'h20, 7'h24, 7'h60, 7'h64, 7'h04, 7'h41, 7'h45, 7'h27} || tr || (m.ext1[15:13] != 3'b000 && i && o[5]));
	end
	always_comb begin
		u = '0;
		u.u = nu;
		if (!m.mv && !m.ptr) u.fp = fr;
		// MOVEM's uops and pointers have no unit; a store holds RR until the unit is done: RR must not compare a load with a
		// store that is still in EX (behind the FPU's stores of a fixed length comes its END, 4 clocks or more)
		if (!m.mv && !m.ptr) begin u.un = m.un; u.n = (nu.mem[1] && m.un != U_NONE && m.un != U_FP) ? N_WAIT : m.n; end
		if (!m.mv && !m.ptr) begin
			// the second and third uop of a 64-bit multiply: the multiplier's pipeline again
			if (m.op == OP_MDRES && !m.opw[6]) begin u.un = U_MD; u.n = N_MUL; end
			if (m.un == U_AM) begin u.wa = am_a; u.wb = am_b; u.wd = am_d; end
			if (m.un == U_AM && m.cnd inside {AM_STH, AM_STL} && !am_pk) begin u.wst = 1'b1; u.un = U_NONE; u.n = 3'd0; end
			u.late = u.un inside {U_SH, U_AM, U_MD} && m.op != OP_DIV && !nu.mem[1] && !(nu.d_v && nu.d_reg[3]);
			// (a shift takes X from the unit itself)
			u.frd[1] = m.op inside {OP_ADDX, OP_SUBX, OP_NEGX, OP_ABCD, OP_SBCD, OP_NBCD, OP_CCRLOG, OP_SRLOG, OP_SPR};
			u.frd[0] = u.frd[1] || (nu.br == BR_COND && nu.cond != 4'd1) || m.op inside {OP_SCC, OP_TRAPCC, OP_CHK, OP_CHK2A, OP_CHK2B, OP_CAS2C, OP_DIV};
		end
		u.rt = m.mv || m.ptr ? RT_NONE : m.op == OP_MOV && m.cnd == 4'd14 ? RT_HEAD : m.op == OP_MOV && m.cnd == 4'd13 ? RT_TAIL :
		       m.op == OP_CAS2W && !m.cnd[0] ? RT_CAS2 : m.uw.dyn == 3'd1 ? RT_FMV :
		       m.uw.dyn != 3'd2 && m.uw.dyn != 3'd3 || m.uw.dynk == 5'd0 ? RT_NONE : m.uw.dynk < 5'd13 ? RT_FLONG : RT_FBUSY;
		if (m.exc != 8'd0 || odd || (m.miss && !m.ptr)) begin
			u.u.exc = m.exc != 8'd0 ? m.exc : odd ? 8'd3 : ap68080_pkg::EXC_MISS;
			u.un = U_NONE; u.n = 3'd0; u.late = 1'b0; u.wst = 1'b0; u.wa = '0; u.wb = '0; u.wd = '0;
			u.u.mem = M_NONE; u.u.upd_v = 1'b0; u.u.d_v = 1'b0; u.u.br = BR_NONE; u.u.ccr_we = 5'd0;
		end
		u.bs = '{v: m.br_v && m.uw.br != BR_NONE, kind: m.kind, pred: m.pred, known: m.known, way: m.way, wrong: m.wrong,
		         last: m.npc[31:1] - 31'd1, target: m.tg[31:1], jc: m.jc};
`ifndef SYNTHESIS
		u.opw = m.opc;
`endif
	end
	assign u_v = m_v && !flush;
	assign empty = !h_v && !q_ne && !m_v;
endmodule
`default_nettype wire
