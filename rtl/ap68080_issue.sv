// SPDX-License-Identifier: GPL-2.0-only
// D3: records to micro-operations, up to two of them a clock.  From ap68040_useq.sv: the meaning of every field of the microcode word is the same.
//
//   queue   records of D2 (16, one queue for each lane of D2); `stall`, a register, holds fetch when it is half full: D2 never waits
//   I1      the record h and the microcode word at upc are there together: operand selectors, registers' numbers,
//           which of the two addresses; the next word's address
//   I2      (these two for each slot: ap68080_iuop.sv)  base, index, displacement, update; immediates; the unit and its clocks.  The uop goes to the back end's window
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
//
// PIPES=2: records enter in the order lane 0, lane 1 (`fol`), lane 0 ...; `turn` is the lane that has the oldest.  The one behind it goes
// with it, as h2, when both wait in the queue and the issue rules (doc/ARCHITECTURE.md section 4) allow it.  What the rules look at is
// worked out when a record enters the queue (pat_t).  The second one is one uop, and leaves with the last one of the first.  Rule 6 is
// the back end's: it cuts a pair when a trace bit is set or an interrupt waits.
module ap68080_issue
	import ap68040_pkg::*, ap68040_upkg::*;
	import ap68080_pkg::drec_t, ap68080_pkg::dord_t, ap68080_pkg::iseq_t, ap68080_pkg::lane1_rec;
#(
	parameter int PIPES   = ap68080_pkg::PIPES,
	parameter bit FUSE    = ap68080_pkg::FUSE,
	parameter bit PAIR_ST = ap68080_pkg::PAIR_ST,
	parameter bit PAIR_MA = ap68080_pkg::PAIR_MA,
	parameter bit PAIR_LU = ap68080_pkg::PAIR_LU,
	parameter bit PAIR_UN = ap68080_pkg::PAIR_UN,
	parameter bit PAIR_V   = ap68080_pkg::PAIR_V,
	parameter bit X080    = ap68080_pkg::X080,
	parameter bit FINT_HW = ap68080_pkg::FINT_HW,
	parameter bit FTRANS_HW = ap68080_pkg::FTRANS_HW,
	parameter int FPU_BANK = ap68080_pkg::FPU_BANK,
	parameter int LSW     = ap68080_pkg::LSW,
	parameter bit AMMX128 = ap68080_pkg::AMMX128
)(
	input  wire logic       clk, rst, flush,
	input  wire logic  [PIPES-1:0] r_v,
	input  wire drec_t [PIPES-1:0] r,
	input  wire dord_t [PIPES-1:0] ro,
	input  wire logic  [PIPES-1:0][31:0] tg,      // of the record before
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
	output logic              [PIPES-1:0] u_v,    // slot 0 first
	output ap68080_pkg::uop_t [PIPES-1:0] u
);
	//----------------------------------------------------------------------
	// the queue
	//----------------------------------------------------------------------
	localparam int QA = 4;
	drec_t                      first, h;         // the oldest one; ... in I1
	drec_t [PIPES-1:0]          qi, qr_o, qo, hd; // the queues' inputs and heads; hd: lane 0's if it is empty, what comes in
	logic  [PIPES-1:0][31:0]    tr_q, tgs;
	logic  [PIPES-1:0][QA:0]    qw, qr;
	logic  [PIPES-1:0][QA-1:0]  h_ix, tix;
	logic  [PIPES-1:0]          tv, ne, we, pop, half;
	logic                       h_v, h_free, have, turn, h_lane, pair, h_aq, h_mv, h2_aq; // h_aq: uop_t.aq; h_mv: ... of a MOVEA
	always_comb begin                             // (the fields that a routine does not look at stay as they are)
		qi = r;
		we = r_v;
		if (x_v) begin
			we[0] = 1'b1;
			qi[0].pc = x_pc; qi[0].rt = x_rt;
			qi[0].exc = 8'd0; qi[0].mi = 1'b0; qi[0].t0 = 1'b0; qi[0].br_v = 1'b0; qi[0].pred = 1'b0; qi[0].po = 1'b0;
		end
	end
	generate for (genvar g = 0; g < PIPES; g++) begin : g_q
		ap68080_lutram #(.AW(QA), .DW($bits(drec_t))) q (.clk, .we(we[g]), .wa(qw[g][QA-1:0]), .wd(g == 0 ? qi[g] : lane1_rec(qi[g])), .ra(qr[g][QA-1:0]), .q(qr_o[g]));
		assign qo[g]   = g == 0 ? qr_o[g] : lane1_rec(qr_o[g]);
		ap68080_lutram #(.AW(QA), .DW(32)) t (.clk, .we(tv[g]), .wa(tix[g]), .wd(tg[g]), .ra(h_ix[g]), .q(tr_q[g]));
		assign tgs[g]  = (tv[g] && tix[g] == h_ix[g]) ? tg[g] : tr_q[g];
		assign ne[g]   = qw[g] != qr[g];
		assign hd[g]   = ne[g] || g != 0 ? qo[g] : r[g];
		assign half[g] = (QA+1)'(qw[g] - qr[g]) >= (QA+1)'(8);
		always_ff @(posedge clk) begin
			tv[g] <= r_v[g]; tix[g] <= qw[g][QA-1:0];
			if (we[g])  qw[g] <= qw[g] + 1'b1;
			if (pop[g]) qr[g] <= qr[g] + 1'b1;
			if (h_free) h_ix[g] <= qr[g][QA-1:0];
			if (rst || flush) begin qw[g] <= '0; qr[g] <= '0; tv[g] <= 1'b0; end
		end
	end
	if (PIPES == 1) begin : g_one
		assign first = hd[0];
		assign have  = ne[0] || r_v[0];
		assign pop   = h_free && have;
		assign turn  = 1'b0; assign h_lane = 1'b0; assign h_aq = 1'b0; assign h_mv = 1'b0; assign h2_aq = 1'b0; assign pair = 1'b0;
	end else begin : g_two
		// f0, f1, fx: the registers {An, number} of op[2:0] or EA0, of op[11:9] or EA1, and an index; u: used, w: written
		typedef struct packed {
			logic       s0, s1;                   // may be in slot 0, 1
			logic       u0, u1, ux, w0, w1;
			logic [3:0] f0, f1, fx;
			logic       vs, mm, ws;               // an AMMX instruction; an operand in memory, or a stack; a store of 16 bytes
			logic       ad, ix, aq, ma, frd, fwr, br; // uses the address stage; ... with an index; ... but is ADDQ or SUBQ #,An; ... or MOVEA.L Rn,An; reads, writes flags; a branch
			dord_t      o;
		} pat_t;
		`include "gen/ap68080_pair.svh"
		function automatic logic is_a(input logic [3:0] m);          // a mode with an address register
			is_a = m >= EM_AN && m <= EM_AX;
		endfunction
		function automatic pat_t pat(input drec_t d, input dord_t o);
			pairt_t t;
			pat_t   p;
			logic   m0, m1, x0, x1, st, ok, ex;
			t  = pair_tab(d.rt);
			m0 = t.e0 && d.ea0.m >= EM_AI && d.ea0.m != EM_IMM && d.ea0.m != EM_NONE;
			m1 = t.e1 && d.ea1.m >= EM_AI && d.ea1.m != EM_IMM && d.ea1.m != EM_NONE;
			x0 = t.e0 && (d.ea0.m == EM_AX || d.ea0.m == EM_PCX);
			x1 = t.e1 && d.ea1.m == EM_AX;
			p.f0 = t.sp ? 4'd15 : t.e0 ? {d.ea0.m != EM_DN, d.ea0.r} : {t.ya, d.opw[2:0]};
			p.f1 = t.e1 ? {d.ea1.m != EM_DN, d.ea1.r} : {t.xa, d.opw[11:9]};
			p.fx = x1 ? {d.ea1.xa, d.ea1.xr} : {d.ea0.xa, d.ea0.xr};
			p.u0 = t.sp || t.y || (t.e0 && (d.ea0.m == EM_DN || is_a(d.ea0.m)));
			p.u1 = t.x || (t.e1 && (d.ea1.m == EM_DN || is_a(d.ea1.m)));
			p.ux = x0 || x1;
			p.w0 = t.sp || t.wy || (t.e0 && (d.ea0.m == EM_AIP || d.ea0.m == EM_APD || (t.w0 && d.ea0.m <= EM_AN)));
			p.w1 = t.wx || (t.e1 && (d.ea1.m == EM_AIP || d.ea1.m == EM_APD || (t.w1 && d.ea1.m <= EM_AN)));
			p.ad  = t.ag || m0 || m1;
			p.ix  = x0 || x1 || (d.ea0.m <= EM_AN && (t.av || (t.v0 && d.sz != SZ_L)));       // (MOVEA.L Rn,An has Rn as base)
			p.aq  = t.ag && t.ya && t.wy && !(smode && d.opw[2:0] == 3'd7);      // (the back end has it for the registers 8 to 15: not for ISP, MSP)
			p.ma  = p.aq || (PAIR_MA && t.v0 && d.sz == SZ_L && d.ea0.m <= EM_AN && !(smode && d.opw[11:9] == 3'd7));
			p.br  = t.br;
			ex    = t.eop && (d.eop == OP_ADDX || d.eop == OP_SUBX || d.eop == OP_NEGX);
			p.frd = (t.frd && !(t.cc && d.opw[11:9] == 3'd0)) || ex;
			p.fwr = t.fwr;
			st    = (t.w0 && m0) || (t.w1 && m1);
			ok    = (t.ok || (PAIR_LU && t.lu)) && (PAIR_UN || d.rt != UA_UNARY) && !x_v && d.exc == 8'd0 && !d.mi && !d.po && !d.t0 && d.ren == 4'd0 && !d.ba && !o.odd;
			p.s1  = ok && t.s1 && !ex;
			p.s0  = ok && (PAIR_ST || t.lu || !st) && !(t.br && (d.pred || !t.cc));
			p.o   = o;
			if (x_v) p.o = '0;
			// an AMMX instruction whose last step may have an integer one beside it: none that writes D0-D7, for that comes late
			p.mm = m0 || m1 || t.sp;
			p.vs = 1'b0;
			p.ws = PAIR_V && d.v && d.rt inside {UA_AM_ST, UA_AM_PS};
			if (PAIR_V) begin
				logic vm;
				vm = d.ea0.m >= EM_AI && d.ea0.m != EM_IMM && d.ea0.m != EM_NONE;
				p.vs = !x_v && d.exc == 8'd0 && !d.mi && !d.po && !d.t0 && d.ren == 4'd0 && !d.ba && !o.odd &&
				       (d.rt inside {UA_AM_ST, UA_AM_PS} || (d.rt inside {UA_AM_R, UA_AM_M, UA_AM_M + 10'd1, UA_AM_BR, UA_AM_BM, UA_AM_2R, UA_AM_2M} && (d.v || d.opw[6] || d.ext1[11])) ||
				        (d.v && d.rt == UA_AM_SR));
				if (p.vs) begin
					p.s0 = 1'b1; p.s1 = 1'b0; p.ad = vm; p.ix = d.ea0.m inside {EM_AX, EM_PCX}; p.aq = 1'b0; p.ma = 1'b0; p.frd = 1'b0; p.fwr = 1'b0; p.br = 1'b0;
					p.f0 = {1'b1, d.ea0.r}; p.w0 = d.ea0.m inside {EM_AIP, EM_APD}; p.w1 = 1'b0;
				end
			end
			return p;
		endfunction
		function automatic logic hit(input logic w, input logic [3:0] f, input pat_t b);      // b uses f, which is written
			hit = w && ((b.u0 && b.f0 == f) || (b.u1 && b.f1 == f) || (b.ux && b.fx == f));
		endfunction
		pat_t [1:0] pi, pq;
		pat_t       a, b;
		dord_t      oh;
		logic       tn, hl, two;
		logic [2:0] ws_n;                         // stores of 16 bytes in a row, up to 4.  They leave the store buffer in clocks without a load: with a load right behind more of them it gets full, 9 to 11
		logic       ws_x;                         // clocks.  So from the fifth on they go alone, as without PAIR_V.  ws_x: one other instruction (or pair) since, two end the row
		for (genvar g = 0; g < 2; g++) begin : g_p
			assign pi[g] = pat(r[g], ro[g]);
			ap68080_lutram #(.AW(QA), .DW($bits(pat_t))) p (.clk, .we(we[g]), .wa(qw[g][QA-1:0]), .wd(pi[g]), .ra(qr[g][QA-1:0]), .q(pq[g]));
		end
		assign turn   = tn;
		assign h_lane = hl;
		assign first  = turn ? hd[1] : hd[0];     // (what comes in for an empty lane 1 goes through its queue: one multiplexer less on every bit)
		assign have   = turn ? ne[1] : ne[0] || r_v[0];
		assign oh     = ne[0] ? pq[0].o : ro[0];
		assign a = pq[turn];                      // the oldest and the next one
		assign b = pq[!turn];
		// one address stage: beside another use of it, ADDQ #,An, or MOVEA.L Rn,An in slot 0, is an ALU's operation, whose result the next address can have (uop_t.aq)
		assign two  = a.ad && b.ad;
		wire logic flg = a.fwr && b.frd && !(FUSE && b.br && !b.w0);      // (a Bcc may read them, not a DBcc: ex_t.lb)
		assign pair = &ne && (turn || a.o.fol) && a.s0 && b.s1 && !(two && !(a.ma && !b.ix) && !(b.aq && !a.ix)) && !(a.br && b.br) &&       // rules 2, 3
		              !hit(a.w0, a.f0, b) && !hit(a.w1, a.f1, b) && !flg &&             // rule 4
		              !(PAIR_V && a.vs && (b.mm || ws_n[2] && a.ws || (b.br && (b.ad || b.w0))));
		assign pop[0] = h_free && (turn ? pair : have);
		assign pop[1] = h_free && (turn ? have : pair);
		always_ff @(posedge clk) begin
			if (h_free) hl <= turn;
			if (h_free && have) begin
				ws_x <= PAIR_V && !(ne[turn] ? a.ws : pi[0].ws);
				if (ne[turn] ? a.ws : pi[0].ws) ws_n <= ws_n[2] ? ws_n : ws_n + 3'd1;
				else if (ws_x) ws_n <= 3'd0;
			end
			if (rst || flush) begin ws_n <= 3'd0; ws_x <= 1'b0; end
			if (h_free) begin h_aq <= pair && two && !(b.aq && !a.ix); h_mv <= !a.aq; h2_aq <= two && b.aq && !a.ix; end
			if (pop[0])      tn <= oh.fol && !(pop[1] && !turn);
			else if (pop[1]) tn <= 1'b0;
			if (rst || flush) tn <= 1'b0;
		end
`ifndef SYNTHESIS
		// +pairs: what became of every record that left the queue, at the end
		int  nc[16];
		bit  st;
		initial st = $test$plusargs("pairs") != 0;
		always_ff @(posedge clk) if (st && !rst && !flush) begin
			nc[0] <= nc[0] + 1;
			if (!h_free) nc[1] <= nc[1] + 1; else if (!have) nc[2] <= nc[2] + 1;
			else if (pair) nc[4] <= nc[4] + 1;
			else if (!(ne[turn] && ne[!turn])) nc[5] <= nc[5] + 1;                 // the next one was not in the queue
			else if (!turn && !a.o.fol) nc[6] <= nc[6] + 1;                        // there is none in lane 1
			else if (!a.s0) nc[a.s1 ? 7 : 8] <= nc[a.s1 ? 7 : 8] + 1;                         // a branch or a store in slot 0; ... an instruction that goes alone
			else if (!b.s1) nc[9] <= nc[9] + 1;
			else if (two && !(a.ma && !b.ix) && !(b.aq && !a.ix)) nc[10] <= nc[10] + 1;
			else if (flg) nc[11] <= nc[11] + 1;
			else nc[12] <= nc[12] + 1;                                              // registers
			if (h_v && !h_free) nc[!room ? 13 : 14] <= nc[!room ? 13 : 14] + 1;                  // no room in the window; more uops
		end
		final if (st) $display("PAIRS %p", nc);
		// +pairlog: every record that leaves the queue, for tb/tools/pairs.py.  X: why the next one does not go with it; clocks: how long I1 had it
		function automatic logic [2:0] stb(input drec_t d);      // a store, a branch, one predicted taken
			pairt_t t;
			t = pair_tab(d.rt);
			stb = {(t.w0 && is_mem(d.ea0.m)) || (t.w1 && is_mem(d.ea1.m)) || (t.sp && t.br && t.ag && !d.pred), t.br, d.pred};
		endfunction
		bit  lg;
		drec_t ld;
		pat_t  la;
		assign ld = hd[turn];
		assign la = ne[turn] ? a : pi[0];
		initial lg = $test$plusargs("pairlog") != 0;
		always_ff @(posedge clk) if (lg && !rst) begin
			if (flush) $display("QF");
			else for (int k = 0; k < 2; k++) if (h_free && have && (k == 0 || pair))
				$display("Q %0d %08x %04x %b %b %b %h %h %h %s", k, k == 0 ? ld.pc : hd[!turn].pc, k == 0 ? ld.opw : hd[!turn].opw, stb(k == 0 ? ld : hd[!turn]),
					{(k == 0 ? pair_tab(ld.rt) : pair_tab(hd[!turn].rt)) >> 20, k == 0 ? {la.s0, la.s1, la.ad, la.ix, la.ma, la.frd, la.fwr} : {b.s0, b.s1, b.ad, b.ix, b.aq, b.frd, b.fwr}},
					k == 0 ? {la.u0, la.u1, la.ux, la.w0, la.w1} : {b.u0, b.u1, b.ux, b.w0, b.w1}, k == 0 ? la.f0 : b.f0, k == 0 ? la.f1 : b.f1, k == 0 ? la.fx : b.fx,
					pair ? "p" : !(ne[turn] && ne[!turn]) ? "q" : !turn && !oh.fol ? "l" : "r");
		end
`endif
	end endgenerate
	always_ff @(posedge clk) begin
		stall <= hold || |half;
		if (rst || flush) stall <= 1'b0;
	end

	//----------------------------------------------------------------------
	// I1: the word
	//----------------------------------------------------------------------
	(* romstyle = "M10K", rom_style = "block" *) logic [$bits(uword_t)-1:0] urom [1024];
	initial begin
		`include "gen/ap68040_ucode_init.svh"
		if (LSW == 16) begin
			`include "gen/ap68080_ucode_w.svh"
		end
	end
	logic [$bits(uword_t)-1:0] uw_raw;
	uword_t      uw;
	logic [9:0]  upc, na;
	logic        emit;                            // h gives a uop in this clock
	always_ff @(posedge clk) uw_raw <= urom[na];
	assign uw = uword_t'(uw_raw);
	logic [PIPES-1:0] em;                         // slots that get a uop
	assign em[0] = emit;
	generate if (PIPES > 1) begin : g_h2
		drec_t       h2;
		logic        h2_v;
		logic [$bits(uword_t)-1:0] uw2;
		uword_t      w2;
		assign w2 = uword_t'(uw2);
		always_ff @(posedge clk) begin
			if (h_free) begin
				h2   <= turn ? qo[0] : qo[1];
				h2_v <= pair;
				uw2  <= urom[turn ? qo[0].rt : qo[1].rt];
			end
			if (rst || flush) h2_v <= 1'b0;
		end
		assign em[1] = emit && uw.last && h2_v;   // (with the last uop of h; one with a partner has no other reason to stay)
		ap68080_iuop #(.X080(X080), .FINT_HW(FINT_HW), .FTRANS_HW(FTRANS_HW), .FPU_BANK(FPU_BANK), .LSW(LSW), .S1(1'b1), .VB(1'b1)) iu (.clk, .rst, .flush, .emit(em[1]), .aq(h2_aq), .mv(1'b0), .rec(h2), .word(w2), .sq('0),
			.use0(uses(h2.ea0.m, w2, S_EA0, 1'b1)), .use1(uses(h2.ea1.m, w2, S_EA1, 1'b0)), .h_tg(h_lane ? tgs[0] : tgs[1]), .sp_reg, .m_v(), .u_v(u_v[1]), .u(u[1]));
	end endgenerate

	function automatic logic is_mem(input logic [3:0] m);
		is_mem = (m >= EM_AI) && (m != EM_IMM) && (m != EM_NONE);
	endfunction
	wire logic [4:0] sp_reg = !smode ? R_USP : master ? R_MSP : R_ISP;

	// the word uses EA0 or EA1, of mode m, as a memory address
	function automatic logic uses(input logic [3:0] m, input uword_t w, input logic [5:0] s, input logic e0);
		uses = is_mem(m) && (w.a == s || w.b == s || w.d == s ||
		       (e0 ? w.ag == AGM_EA0 || w.ag == AGM_LEA0 || w.ag == AGM_FEA : w.ag == AGM_EA1));
	endfunction
	wire logic h0m  = is_mem(h.ea0.m);
	wire logic use0 = uses(h.ea0.m, uw, S_EA0, 1'b1), use1 = uses(h.ea1.m, uw, S_EA1, 1'b0);

	// sequencing
	logic        j_v, s_v, s_use0, s_use1;        // a jump's second clock; ... of a word of a record with mi
	logic [5:0]  j_c;
	logic [9:0]  j_t;
	logic        ind0, ind1, ptr, ptr1;           // the pointer of EA0 / EA1 is loaded; this uop loads one
	logic        done, jc;
	logic        ixr;                             // the number has come: it is in the record now, as what the instruction says
	logic [1:0]  ixk;                             // ... and is that of an 0 AMMX register, 1 An, 2 Bn, 3 none
	logic        mv_act, mv_on, mv_copy, mv_t11, mv_one, mv_an;  // MOVEM (below)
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
			else if (uw.loop && !mv_on) emit = mv_copy;                         // MOVEM's first clock
			else begin
				emit = 1'b1;
				done = uw.last && !h.po && !(uw.loop && !mv_one);
				post = uw.last && h.po && !(uw.loop && !mv_one);                       // (the word stays for a clock, as a jump)
				if (!uw.loop && !uw.last) na = upc + 10'd1;
			end
		end
		h_free = !h_v || done;
		if (h_free) na = first.rt;
		if (rst)    na = UA_EXC_RESET;
	end
	always_ff @(posedge clk) begin
		upc <= na;
		if (h_free) begin
			h_v  <= have;
			h    <= first;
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
	ap68080_pkg::vlist_t vl;                      // the lists of the 128-bit AMMX go the same way, with a walker of their own and no first clock without an address to copy
	wire logic   mv_go = step && uw.loop && !j_v && !(h.mi && !s_v) && !ptr;
	always_comb begin
		logic [3:0] bi;
		mv_pd = h.ea0.m == EM_APD; mv_pi = h.ea0.m == EM_AIP;
		mv_ld = h.opw[10];
		bi = 4'd0;
		for (int i = 15; i >= 0; i--) if (mv_mask[i]) bi = 4'(i);
		mv_n    = bi ^ {4{mv_pd}};
		mv_low  = mv_mask & (~mv_mask + 18'd1);
		mv_rest = mv_mask & ~mv_low;
		mv_one  = h.v ? vl.last : mv_rest == 18'd0;
		mv_an   = mv_n == {1'b1, h.ea0.r};
		mv_add  = (h.sz == SZ_L) ? 7'd4 : 7'd2;
		mv_copy = !mv_pd && !mv_pi && h.ea0.m != EM_AI;
		mv_tb   = mv_ld && (h.ea0.m == EM_AI || h.ea0.m == EM_AD16 || (h.ea0.m == EM_AX && !h.ea0.bs)) && h.ext1[{1'b1, h.ea0.r}];
		mv_ti   = mv_ld && (h.ea0.m == EM_AX || h.ea0.m == EM_PCX) && !h.ea0.is && h.ext1[{h.ea0.xa, h.ea0.xr}] &&
		          !(mv_tb && {h.ea0.xa, h.ea0.xr} == {1'b1, h.ea0.r});
		mv_on   = mv_act || (h.v && !mv_copy);
	end
	always_ff @(posedge clk) begin
		if (mv_go) begin
			mv_act  <= 1'b1;
			mv_mask <= mv_act ? mv_rest : {mv_ti, mv_tb, h.ext1};
			mv_off  <= mv_act ? mv_off + (mv_pd ? -mv_add : mv_add) : mv_pd ? -mv_add : 7'd0;
			mv_t11  <= mv_copy;
		end
		if (h_free || flush || rst) mv_act <= 1'b0;
	end

	generate if (AMMX128) begin : g_vl
		ap68080_vlist walk (.clk, .load(h_free), .f(first), .h, .step(mv_go && mv_on), .q(vl));
	end else begin : g_vl
		assign vl = '0;
	end endgenerate

	iseq_t sq;
	logic  m_v;
	assign sq = '{s_use1: s_use1, ptr: ptr, ptr1: ptr1, ind0: ind0, ind1: ind1, ixr: ixr, mv_act: mv_on, mv_one: mv_one, mv_an: mv_an, mv_ld: mv_ld,
	              mv_t11: mv_t11 && (mv_act || !AMMX128), mv_n: h.v ? {h.ext1[7], vl.n[2:0]} : mv_n, mv_off: mv_off, mv_add: mv_add, mv_mask: mv_mask, vl: vl};
	ap68080_iuop #(.X080(X080), .FINT_HW(FINT_HW), .FTRANS_HW(FTRANS_HW), .FPU_BANK(FPU_BANK), .LSW(LSW), .AMMX128(AMMX128), .VB(PIPES > 1)) iu (.clk, .rst, .flush, .emit, .aq(h_aq), .mv(h_mv), .rec(h), .word(uw), .sq, .use0, .use1,
		.h_tg(tgs[PIPES > 1 && h_lane ? PIPES-1 : 0]), .sp_reg, .m_v, .u_v(u_v[0]), .u(u[0]));
	assign empty = !h_v && !(|ne) && !m_v;
endmodule
`default_nettype wire
