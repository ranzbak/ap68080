// SPDX-License-Identifier: GPL-2.0-or-later
// RR and AG: the replay window, the wait for address operands, the address add (doc/ARCHITECTURE.md section 3).
//
// Micro-operations enter a window of QD groups and leave it only when they have committed.  Behind RR nothing ever
// waits: a group that cannot complete (cache miss, full store buffer, ...) reaches WB, is killed there with everything
// younger, and is issued again from the window when `go` returns.  So the only wait in the back end is RR's own.
//
// Base and index are read here; an address register changed by an update ((An)+, -(An), LEA) that has not committed is
// in the front file, marked in `spec`.  A kill clears the marks: the register file has the committed values.
//
// A uop of a unit beside the ALU stays in EX for more than one clock (ap68080_units.sv).  RR lets nothing follow it for
// that long, so nothing has to stop behind it: for uop.n clocks, or until u_fin if the number is not known.  A uop with a
// `late` result leaves EX at once.  What depends on it waits here, by its register, its flags or its AMMX register.
//
// With FUSE slot 1 may have a Bcc that reads the flags which slot 0 writes (ex_t.lb): it is resolved in WB, a clock later than others, and what is
// in EX then goes without effect if the prediction was wrong.  A unit cannot take its start back: its uop does not leave RR directly behind such a pair.
//
// A group of two: what issue has to see to is checked at the end of this file; what may happen between the two, ap68080_commit.sv.
`default_nettype none
module ap68080_agen
	import ap68040_pkg::*;
	import ap68080_pkg::ex_t, ap68080_pkg::ag_t, ap68080_pkg::rt_t, ap68080_pkg::wreg_t, ap68080_pkg::freg_t, ap68080_pkg::U_FP, ap68080_pkg::N_WAIT;
	import ap68080_pkg::N_SH, ap68080_pkg::N_ROX, ap68080_pkg::CC_SR, ap68080_pkg::CC_P2, ap68080_pkg::CC_E;
	import ap68080_pkg::RT_HEAD, ap68080_pkg::RT_TAIL, ap68080_pkg::RT_CAS2, ap68080_pkg::RT_FMV, ap68080_pkg::RT_FLONG, ap68080_pkg::RT_FBUSY;
#(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter bit FUSE  = ap68080_pkg::FUSE,
	parameter int FPU_BANK = ap68080_pkg::FPU_BANK,
	parameter bit PAIR_V  = ap68080_pkg::PAIR_V,
	parameter int LSW   = ap68080_pkg::LSW,
	parameter bit AMMX128 = ap68080_pkg::AMMX128,
	parameter int QD    = 16
)(
	input  wire logic                          clk, rst,
	input  wire logic              [PIPES-1:0] in_v,        // slot 0 first
	input  wire ap68080_pkg::uop_t [PIPES-1:0] in_uop,
	output logic                               in_rdy,
	output logic                               in_room,     // ... and for the uops of the next two clocks as well
	output logic                               empty,       // every group has committed
	output logic                               clear,       // ... or has not left RR, if go has been low for a clock
	// register file, base and index
	output logic      [1:0][4:0]               ra,
	input  wire logic [1:0][31:0]              rd,
	// write back
	input  wire logic                          commit,      // the oldest group has committed
	input  wire logic                          kill, redir, // everything younger dies; redir: and is not issued again
	input  wire logic              [PIPES-1:0][31:0] wb_res,
	// data cache
	input  wire logic                          go,          // RR may issue
	input  wire logic                          part_next,   // the replayed group's first pass: its second line
	input  wire logic                          solo,        // the replayed group runs alone until it has committed
	input  wire logic                          solo3,       // ... no, only for SOLO clocks
	input  wire logic                          dep_cf, dep_ov, // LSW=16, the group in WB: its load is issued again, too close behind a store; its load overlaps a store (or it has none)
	input  wire logic [2:0]                    st_cnt,      // stores in the buffer
	input  wire logic                          mnt,         // nothing is under way: the long word at mnt_a goes through DC1 to DC3
	input  wire logic      [31:2]              mnt_a,
	input  wire logic                          u_fin, u_dk, // a unit's last clock; its uop does not write its register
	input  wire logic                          u_wake,      // it ends in 4 clocks: RR goes on now, as for a uop with uop.n
	input  wire logic                          u_no,        // ... it ends now, and does not write its register
	input  wire logic      [2:0]               bf_nb,       // rt_t: bytes that hold the bit field; CAS2 found its operands equal
	input  wire logic                          cas2_eq,
	input  wire logic                          smode, sfc2, dfc2,   // FC2 of the accesses; MOVES: of SFC, DFC
	input  wire logic      [7:0]               fp_slots,    // FMOVEM: the slots with a register; the kind of FPU state frame
	input  wire logic      [1:0]               fp_frame,
	input  wire logic                          fp_jam, fp_odd, fp_slow,
	input  wire logic                          fp_stsy,     // FPSR does not have everything yet
	input  wire logic                          fp_ccb,      // ... nor will have the condition codes in 5 clocks
	input  wire logic      [7:0]               fp_bsy,      // these FP registers are not in the register file yet
	input  wire logic                          frej,        // with kill: the group is an FPU operation that has to wait in EX
	input  wire logic                          ln_v,        // the late result that is written in the next clock
	input  wire logic      [4:0]               ln_d,
	input  wire logic      [31:0]              u_res,
	// the oldest group: in the clock it is in WB
	output ap68080_pkg::bside_t                cp_bs,
	output logic                               cp_bs1,      // ... which is that of slot 1
	output logic      [31:0]                   cp_pc0,      // of slot 0
	output logic      [31:0]                   cp_pc,       // of its youngest uop, as the next three
	output logic       [3:0]                   cp_ilen,
	output logic       [7:0]                   cp_exc,
	output logic                               cp_t0,       // on the list for the T0 trace
	output logic                               bad,         // the oldest uop has an exception, or the core cannot do it
	// AG: to EX's pipeline; DC1: address
	output logic      [PIPES-1:0]              ag_v,
	output ex_t       [PIPES-1:0]              ag_x,
	output logic                               d1_v,
	output ag_t                                d1
`ifndef SYNTHESIS
	,
	output logic      [PIPES-1:0][31:0]        cp_pcs,      // the oldest group's, for the commit port
	output logic      [PIPES-1:0][15:0]        cp_opw,
	output logic      [PIPES-1:0]              cp_fused, cp_last
`endif
);
	localparam int QA = $clog2(QD);

	// the address part of a group
	typedef struct packed {
		logic        base_v, idx_v, idx_l, pinc, upd_v, rd, wr, sxw, nofw, slot;
		logic  [4:0] base, idx, upd_reg;
		logic  [1:0] scale, msz;
		logic [31:0] disp;
		logic  [7:0] amt;
		rt_t         rt;
		logic        sfc, dfc;     // MOVES
		logic        lk, wi, l16;
		logic  [2:0] slotk;
		logic        v;              // AMMX128: a wide access has 16 bytes
		logic  [2:0] amt_h;          // ... bits 10:8 of amt
		logic        late, res, wst; // res: it takes the units' result bus
		logic  [1:0] frd;
		wreg_t       wa, wb, wd;
		logic        fpu;            // the FPU's; fp: ap68080_pkg::freg_t
		freg_t       fp;
	} adr_t;
	typedef struct packed {
		logic [PIPES-1:0]       v;
		logic                   bad;
		adr_t                   a;
		ex_t  [PIPES-1:0]       x;
		logic [31:0]            pc;     // of the youngest uop: only that one can be a branch predicted taken
		logic  [3:0]            ilen;
	} grp_t;
	// what a uop of slot 1 cannot be (g_rules, below).  The group's one branch has its target in slot 0's `alt`
	function automatic ex_t slot1(input logic v, input ex_t x);
		slot1 = x;
		slot1.ccr_we = {x.ccr_we[4], {4{x.ccr_we[0]}}};
		slot1.br = v ? x.br : BR_NONE;
		{slot1.a_sxw, slot1.a_upd, slot1.imm_b, slot1.alt, slot1.fb, slot1.n, slot1.late, slot1.wst, slot1.swp} = '0;
		slot1.v  = PAIR_V && v && x.v;             // (a branch whose target is operand a: below)
		slot1.un = ap68080_pkg::U_NONE; slot1.last = 1'b1;
		slot1.lb = FUSE && v && x.lb;
	endfunction

	//----------------------------------------------------------------------
	// a group as it enters
	//----------------------------------------------------------------------
	grp_t in_g;
	uop_t [PIPES-1:0] iu;
	uop_t im;
	/* verilator lint_off UNUSEDSIGNAL */
	wire uop_t iy = PIPES > 1 && in_v[PIPES-1] ? iu[PIPES-1] : iu[0];      // the youngest
	/* verilator lint_on UNUSEDSIGNAL */
	logic islot;
	always_comb for (int p = 0; p < PIPES; p++) iu[p] = in_uop[p].u;
	always_comb begin
		islot = PIPES > 1 && in_v[PIPES-1] && (iu[PIPES-1].ag || iu[PIPES-1].upd_v);
		im    = islot ? iu[PIPES-1] : iu[0];
		in_g.v = in_v;
		in_g.bad = iu[0].exc != 8'd0;
		in_g.a = '{base_v: im.base_v, idx_v: im.idx_v, idx_l: im.idx_l, pinc: im.pinc, upd_v: im.upd_v,
		           rd: im.mem[0], wr: im.mem[1], sxw: im.a_sxw && im.a_src == OS_MEM, slot: islot,
		           nofw: !(im.msz == SZ_L || im.msz == im.sz || (im.a_sxw && im.a_src == OS_MEM)) ||
		                 (in_uop[0].un == U_FP && im.a_src != OS_MEM && im.b_src != OS_MEM),
		           base: im.base, idx: im.idx, upd_reg: im.upd_reg, scale: im.scale, msz: im.msz,
		           disp: im.disp, amt: im.upd_amt, rt: in_uop[0].rt, sfc: im.mfc == MFC_SFC, dfc: im.mfc == MFC_DFC, slotk: im.dynk[2:0], lk: im.mlock, wi: im.mwi, l16: im.mlocke && !im.mlock,
		           v: in_uop[0].v, amt_h: in_uop[0].amt_h, late: in_uop[0].late, res: in_uop[0].late && (iu[0].d_v || iu[0].ccr_we != 5'd0), wst: in_uop[0].wst,
		           frd: in_uop[0].frd, wa: in_uop[0].wa, wb: in_uop[0].wb, wd: in_uop[0].wd,
		           fpu: in_uop[0].un == U_FP, fp: in_uop[0].fp};
		if (PIPES > 1) for (int p = 0; p < PIPES; p++) if (in_v[p] && in_uop[p].aq) begin in_g.a.idx_v = 1'b1; in_g.a.idx = iu[p].a_reg; end
		for (int p = 1; p < PIPES; p++) in_g.a.frd |= in_uop[p].frd & {2{in_v[p]}} & {1'b1, !(FUSE && iu[0].ccr_we[3:0] == 4'hF)};     // (slot 0's: no wait)
		for (int p = 0; p < PIPES; p++) begin
			in_g.x[p] = '{op: iu[p].op, sz: iu[p].sz, cond: iu[p].cond, ccr_we: iu[p].ccr_we,
			              a_src: iu[p].a_src, a_reg: iu[p].a_reg, a_sxw: iu[p].a_sxw, a_upd: iu[p].a_upd,
			              b_src: iu[p].b_src, b_reg: iu[p].b_reg, b_upd: iu[p].b_upd,
			              imm: iu[p].imm, imm_b: iu[p].imm_b, d_v: iu[p].d_v, d_reg: iu[p].d_reg,
			              br: iu[p].br, pred: iu[p].pred, alt: iu[p].target, fb: in_uop[p].fb, un: in_uop[p].un, n: in_uop[p].n,
			              late: in_uop[p].late, wst: in_uop[p].wst, swp: in_uop[p].swp, v: in_uop[p].v, last: iu[p].last,
			              lb: FUSE && p == 1 && in_uop[p].frd[0] && iu[0].ccr_we[3:0] != 4'd0};
		end
		in_g.pc   = iy.pc;
		in_g.ilen = iy.ilen;
		if (PIPES > 1 && in_v[PIPES-1] && iu[PIPES-1].br != BR_NONE) begin
			if (PAIR_V && (in_uop[0].un == ap68080_pkg::U_AM || in_uop[0].wst)) begin in_g.x[PIPES-1].v = 1'b1; in_g.x[PIPES-1].a_src = OS_IMM; in_g.x[PIPES-1].imm = iu[PIPES-1].target; end      // (`alt` has the AMMX instruction's words)
			else in_g.x[0].alt = iu[PIPES-1].target;
		end
	end

	//----------------------------------------------------------------------
	// the window, and RR's register in front of it
	//----------------------------------------------------------------------
	logic [QA:0] wp, rp, cp, wp_n, cp_n;
	logic        in_fire, rr_go, rr_take, rr_hold;
	logic        rr_v;
	grp_t        rr, win_q;
	localparam int SOLO = 3;
	logic [SOLO-2:0] al;                     // solo3: the group that runs alone has left RR 1, 2 ... clocks ago
	logic        first, alone;               // the next group to leave RR was replayed; it runs alone
	logic        lbh;                        // the group of the clock before has a late branch
	logic        blk;                        // the last group is in a unit, or on the way there
	logic  [2:0] bn;
	assign in_fire = in_v[0] && in_rdy && !(kill && redir);
	assign rr_go   = rr_v && go && !rr_hold && !alone && !blk && !kill;
	assign rr_take = !rr_v || rr_go;
	ap68080_lutram #(.AW(QA), .DW($bits(grp_t))) win (.clk, .we(in_fire), .wa(wp[QA-1:0]), .wd(in_g),
		.ra(rp[QA-1:0]), .q(win_q));
	grp_t rr_n;
	always_comb begin
		rr_n = rp != wp ? win_q : in_g;
		rr_n.x[0].fb = ap68080_pkg::fb_on(rr_n.x[0].fb, FPU_BANK);
		if (FPU_BANK == 0) begin rr_n.a.fp.s[4:3] = 2'd0; rr_n.a.fp.d[4:3] = 2'd0; end
		if (FPU_BANK != 2) rr_n.a.fp.t = rr_n.a.fp.d;
	end
	assign wp_n = wp + (QA+1)'(in_fire);
	assign cp_n = (kill && redir) ? wp : cp + (QA+1)'(commit);
	always_ff @(posedge clk) begin
		if (rst) begin
			wp <= '0; rp <= '0; cp <= '0;
			rr_v <= 1'b0; first <= 1'b0; alone <= 1'b0; al <= '0; blk <= 1'b0; lbh <= 1'b0; bad <= 1'b0; empty <= 1'b0; clear <= 1'b0; in_rdy <= 1'b0; in_room <= 1'b0;
		end
		else begin
			wp <= wp_n;
			cp <= cp_n;
			empty   <= wp_n == cp_n;
			clear   <= !rr_go && !kill && (QA+1)'(rp - cp) == (QA+1)'(rr_v);
			in_rdy  <= (QA+1)'(wp_n - cp_n) != (QA+1)'(QD);
			in_room <= (QA+1)'(wp_n - cp_n) <= (QA+1)'(QD - 3);
			if (kill) begin
				rr_v <= 1'b0;
				rp   <= redir ? wp : cp;
			end
			else if (rr_take) begin
				rr_v <= rp != wp || in_fire;
				if (rp != wp || in_fire) rp <= rp + 1'b1;
			end
			if (kill) first <= !redir;
			else if (rr_go) first <= 1'b0;
			al <= (SOLO-1)'({al, rr_go && first && solo && solo3}) & {(SOLO-1){!kill}};
			if (kill || commit || al[SOLO-2]) alone <= 1'b0;
			else if (rr_go && first) alone <= solo;
			if (kill || u_fin || u_wake) blk <= 1'b0;
			else if (rr_go) blk <= rr.a.late ? rr.x[0].n == N_ROX : rr.x[0].n != 3'd0 && !f_left;
			else if (bn == 3'd1) blk <= 1'b0;
			lbh <= FUSE && rr_go && rr.x[PIPES-1].lb;
			// an exception from the front end: the uop stops here and is taken once all in front of it have committed
			bad <= rr_v && rr.bad && !kill && (QA+1)'(rp - cp) == (QA+1)'(1);
		end
		if (rr_go) bn <= rr.a.late ? 3'd1 : rr.x[0].n;      // (a rotate through X needs its unit for one clock more)
		else if (bn != N_WAIT) bn <= bn - 3'd1;
		if (rr_take) begin
			rr <= rr_n;
			if (PIPES > 1) rr.x[PIPES-1] <= slot1(rr_n.v[PIPES-1], rr_n.x[PIPES-1]);
		end
	end

	//----------------------------------------------------------------------
	// RR: late results.  A uop that leaves RR in clock r is in EX in r+5; its result is written in w = r+5+n, and is in time
	//   for EX     of a uop that leaves RR in r+n: it reads the registers in w, or takes the result itself in w (FW = 0)
	//   for AG     r+n+4, the same way
	//   for flags  r+n+1
	// The registers are D0-D7 and the microcode's T0: bit 3 of the number is 0 (ap68080_issue.sv), so 16 busy bits do.
	// A kill leaves those alone whose uop may have been in EX before it; for the rest nothing is so late that it matters.
	//----------------------------------------------------------------------
	localparam int FW = PIPES == 1 ? 0 : 1;      // for AG: two pipes have no free input there, it is one clock later (EX: into the operand register, `n_res`)
	logic [6:0]       lv;                        // [s]: issued s+1 clocks ago, with a late register
	logic [6:0][3:0]  lr;
	logic [6:0][2:0]  ln;
	logic [15:0]      bx, ba;                    // not yet for EX; not yet for AG
	logic [3:0]       wr;                        // [k]: the clock in which a uop that leaves RR k clocks from now commits has a late result
	logic             far;                       // ... for k = 1 or more
	logic [2:0]       cn, cx;                    // clocks until NZVC, X can be read
	logic [3:0]       hv;                        // the AMMX registers written by the last uops: [0] the last clock's
	logic [3:0][5:0]  hr;
	logic             l_hold;
	wire logic [1:0][4:0] rrn = {rr.a.idx, rr.a.base};
	wire logic [1:0]  rrv = {rr.a.idx_v, rr.a.base_v};
	wire logic        l_new = rr_go && rr.a.late && rr.x[0].d_v;
	wire logic [3:0]  l_ix  = {rr.x[0].d_reg[4], rr.x[0].d_reg[2:0]};
	// LSW=16: a store of D0-D7 takes the lower half from the AMMX unit, too, if the last AMMX step but one or two has made it.  Nothing else can have written Dn
	// since then: it waits here for its late register (d_v).  Only then: the data register of a 128-bit STOREMask is its mask, and the unit does not give that
	logic             own_am;
	always_comb begin
		own_am = 1'b0;
		if (LSW == 16) for (int s = 1; s < 3; s++)
			if (rr.a.wst && rr.a.wb.v && (rr.a.wb.r >> 3) == '0 && hv[s] && hr[s] == rr.a.wb.r) own_am = 1'b1;
	end
	// LSW=16: two waits that save an access from being issued again (8 clocks or more).  They change nothing but the time, and end by themselves: both only look at stores that have left RR in the last clocks.
	// d_hold: a load that was too close behind a store that it needs (dep_cf) waits the next time until the cache can forward: 3 clocks behind a store of 4 bytes or less, 5 behind a wider one.
	// The addresses of the last DN such loads; one that overlaps no store any more is forgotten.
	// b_hold: a load takes the ports that stores of 16 bytes leave the buffer by.  It waits while those under way would not find room behind it.
	localparam int DN = 2, DT = 12;
	logic             d_hold, b_hold;
	generate if (LSW == 16) begin : g_wait
		logic [DN-1:0][DT:0] dep;             // valid, the PC's low bits
		logic [DN-1:0]       dm;
		logic                dr;              // the group in RR is one of them
		logic [6:0]          s_, sw, s16;     // [k]: a store, one of 8 or 16 bytes, one of 16 has left RR k + 1 clocks ago; 5: it enters the buffer now; 6: the data of a wide one come now
		logic [6:0]          sx;              // ... one over a line's end, in the pass that stores: it takes two entries, and the second one enters now (6): st_cnt has it a clock later
		logic [1:0]          l_;              // ... a load: 1: it has the ports now
		logic [2:0]          nf;              // stores under way: the last one of them in EX when this load would have the ports or one clock later
		logic                p0, p1;          // one leaves the buffer now, in the next clock
		wire logic           st = rr_go && rr.a.wr;
		always_comb begin
			for (int i = 0; i < DN; i++) dm[i] = dep[i] == {1'b1, rr_n.pc[DT:1]};
			nf = 3'(sx[6]);                   // (counting it in the clocks before, too, changed none of 1,086 loops)
			for (int k = 1; k < 6; k++) nf += 3'(s_[k]);
			p0 = st_cnt != 3'(sw[6]) && !l_[1];
			p1 = st_cnt != 3'(p0) && !l_[0];
		end
		assign d_hold = dr && rr.a.rd && (s_[1:0] != '0 || sw[3:0] != '0);
		assign b_hold = rr.a.rd && s16 != '0 && 4'(st_cnt) + 4'(nf) - 4'(p0) - 4'(p1) > 4'd4;
		always_ff @(posedge clk) begin
			if (rr_take) dr <= dm != '0;
			s_  <= {s_[5:0], st};
			sw  <= {sw[5:0], st && rr.a.msz == 2'd3};
			s16 <= {s16[5:0], st && rr.a.msz == 2'd3 && rr.a.v};
			sx  <= {sx[5:0], st && first && solo3};
			l_  <= {l_[0], rr_go && rr.a.rd};
			if (kill) {s_, sw, s16, sx, l_} <= '0;
			if (kill && !redir && dep_cf) dep <= (DN*(DT+1))'({dep, 1'b1, cp_pc[DT:1]});
			else if (commit && !dep_ov) for (int i = 0; i < DN; i++) if (dep[i][DT-1:0] == cp_pc[DT:1]) dep[i][DT] <= 1'b0;
			if (rst) begin dep <= '0; dr <= 1'b0; end
`ifdef DEPRAND
			dr <= $urandom_range(1) == 1;
`endif
		end
`ifndef SYNTHESIS
		int held;
		always_ff @(posedge clk) begin
			held <= d_hold || b_hold ? held + 1 : 0;
			if (!rst && held > 7) begin $display("FAIL: agen: a load waits for stores that are long gone, pc %08x", rr.pc); $finish; end
		end
`endif
	end
	else begin : g_nowait
		assign {d_hold, b_hold} = '0;
	end endgenerate
	always_comb begin
		l_hold = (rr.a.frd[0] && cn != 3'd0) || (rr.a.frd[1] && cx != 3'd0) ||
		         ((rr.a.upd_v || rr.x[0].swp) && wr[0]) || (rr.a.res && ((rr.x[0].n == N_SH && wr[1]) || (rr.x[0].n == N_ROX && wr[2]))) ||
		         (rr.x[0].n != 3'd0 && !rr.a.late && !f_left && far);               // a unit that stays in EX has the result bus alone
		for (int p = 0; p < PIPES; p++)
			if (rr.v[p] &&
			   ((rr.x[p].a_src == OS_REG && !rr.x[p].a_reg[3] && bx[{rr.x[p].a_reg[4], rr.x[p].a_reg[2:0]}] && !(p == 0 && own_am)) ||
			    (rr.x[p].b_src == OS_REG && !rr.x[p].b_reg[3] && bx[{rr.x[p].b_reg[4], rr.x[p].b_reg[2:0]}]) ||
			    (rr.x[p].d_v             && !rr.x[p].d_reg[3] && bx[{rr.x[p].d_reg[4], rr.x[p].d_reg[2:0]}]))) l_hold = 1'b1;
		for (int k = 0; k < 2; k++) if (rrv[k] && !rrn[k][3] && ba[{rrn[k][4], rrn[k][2:0]}]) l_hold = 1'b1;
		if (hv[0] && ((rr.a.wa.v && hr[0] == rr.a.wa.r) || (rr.a.wb.v && hr[0] == rr.a.wb.r))) l_hold = 1'b1;
		if (LSW == 4) for (int s = 1; s < 4; s++) if (rr.a.wst && hv[s] && hr[s] == rr.a.wb.r) l_hold = 1'b1;
	end
`ifndef SYNTHESIS
	always_ff @(posedge clk) if (!rst && rr_go && own_am && !(rr.x[0].a_src == OS_REG && rr.x[0].a_reg == 5'(rr.a.wb.r))) begin $display("FAIL: agen: own_am without the register that is stored, pc %08x", rr.pc); $finish; end
`endif
	always_ff @(posedge clk) begin
		logic [3:0] wn;
		lv <= {lv[5], lv[4:0] & {5{!kill}}, l_new};
		lr <= {lr[5:0], l_ix};
		ln <= {ln[5:0], rr.x[0].n};
		for (int q = 0; q < 16; q++) begin
			bx[q] <= l_new && l_ix == 4'(q);
			ba[q] <= l_new && l_ix == 4'(q);
			for (int s = 0; s < 7; s++) if (lv[s] && lr[s] == 4'(q)) begin
				if (s + 2 < int'(ln[s]))          bx[q] <= 1'b1;
				if (s + 2 < int'(ln[s]) + 4 + FW) ba[q] <= 1'b1;
			end
		end
		wn = {1'b0, wr[3:1]};
		if (rr_go && rr.a.res) wn[2'(rr.x[0].n - 3'd2)] = 1'b1;
		wr <= wn; far <= wn[3:1] != 3'd0;
		if (cn != 3'd0) cn <= cn - 3'd1;
		if (cx != 3'd0) cx <= cx - 3'd1;
		for (int p = 0; p < PIPES; p++) if (rr_go && rr.v[p]) begin
			if (rr.x[p].ccr_we[3:0] == 4'hF) cn <= rr.x[p].late ? rr.x[p].n : 3'd0;
			if (rr.x[p].ccr_we[4])           cx <= rr.x[p].late ? rr.x[p].n : 3'd0;
		end
		hv <= {hv[2:0], rr_go && rr.a.wd.v};
		hr <= {hr[2:0], rr.a.wd.r};
		if (rst || kill) begin wr <= '0; far <= 1'b0; cn <= '0; cx <= '0; hv <= '0; end
		if (rst) begin lv <= '0; bx <= '0; ba <= '0; end
	end

	//----------------------------------------------------------------------
	// RR: the FPU.  An operation that cannot trap, for all that is known here, leaves EX at once (f_left; ap68040_fpif.sv).  What it
	// writes can be read by one that leaves RR 5 clocks later.  Nothing of the FPU follows one for its state machine (fp.lng) before
	// that is nearly done (fp_jam), or one that will go there because the last ones did
	// (fp_odd): fl has it until fp_jam does.  Arithmetic with an integer (fp.ni) starts 5 clocks later than others: nothing leaves RR for so long (fl), and
	// what it writes is new to fv then (fn).  fc: what the last uop has written is not in fp_slow yet; or only (!fcs), a value for FPCR that has left EX
	// is not there yet, and an operation behind it finds it in time, but not what reads FPCR beside the pipeline (fp.rc).  FPSR waits for all in front of it: fs, then fp_stsy.
	// frq: the replayed group must wait in EX
	//----------------------------------------------------------------------
	// A store of an FP register: DC2 reads it (r+3), so what writes it left RR 12 clocks earlier (FMOVEM's: 3, its END takes longer); fv knows 6 of them, then fp_bsy does.
	// Then it needs no unit, and what follows its CHK does not either (f_way; bit 0 of the CHK's constant).  Not for a register
	// that is not ordinary: that one was rejected (frq), or the last operations had such numbers.  f_way needs no copy for a kill: a store that
	// waits lets no CHK pass before its last long word is in EX, and what turns the way of the next one (frq, fp_odd, fp_slow) comes with a kill.  But beside unusual operands (fp_odd) an
	// integer's store goes this way and another one behind it does not: if the integer's is issued again then, it takes the unit, which makes the same number and status once more.
	//----------------------------------------------------------------------
	// FBcc (fp.bc) leaves EX as a Bcc does.  bsr: where it finds the condition codes, which depends on the last FPU uop.  Behind a compare whose registers are in the
	// register file (as for a store) it waits for nothing: DC2 reads them, and the answer is in EX with FBcc.  Behind another one it leaves RR in r+4, for P2 (an integer
	// operand: r+9, bct begins behind fl); behind anything else, and after a kill, as soon as FPSR will have them: fs, then fp_ccb.
	//----------------------------------------------------------------------
	logic            frq, f_left, f_hold, f_way, way_n;
	logic [5:0]      fv;                         // [s]: issued s+1 clocks ago, writes an FP register
	logic [5:0][4:0] fd;
	logic [1:0]      fw;                         // ... that may get a denormal
	logic [6:0]      fl;
	logic [2:0]      fc, fs;
	logic            fn, fcs;
	logic [1:0]      bsr, bct;
	logic            s_in, d_in;                 // fp.s, fp.d are in the register file (when DC2 reads them)
	logic [4:0]      fnd;
	wire logic       f_lng = rr.a.fp.lng || (fp_odd && rr.a.fp.w);
	assign f_left = (rr.a.fp.ov && !fp_slow && !(first && frq && !rr.a.fp.st)) || (rr.a.fp.sd && f_way);
	assign way_n  = rr.a.fp.st && !fp_slow && !(first && frq) && !(fp_odd && !rr.a.fp.si);
	always_comb begin
		f_hold = (rr.a.fpu && (fp_jam || fl != 7'd0)) || (rr.a.fp.ov && fc != 3'd0 && (fcs || rr.a.fp.rc)) || (rr.a.fp.sr && (fs != 3'd0 || fp_stsy)) ||
		         (rr.a.fp.bc && ((bsr == CC_P2 && bct != 2'd0) || (bsr == CC_SR && (fs != 3'd0 || fp_ccb))));
		for (int s = 0; s < 4; s++)
			if (fv[s] && ((rr.a.fp.s_v && fd[s] == rr.a.fp.s) || (rr.a.fp.d_v && fd[s] == rr.a.fp.d))) f_hold = 1'b1;
		// the second pass of ni would read d in time, but EX has to know whether d traps: 3 clocks behind what writes it `jam` says if that takes longer
		for (int s = 0; s < 2; s++) if (fw[s] && rr.a.fp.ni && fd[s] == rr.a.fp.d) f_hold = 1'b1;
		// shortcut: fp_bsy knows the low three bits of a number, so FP9 waits for a write of FP1 (as it leaves RR 7 to 12 clocks before a store or a compare); 32 flags if that is seen to cost time
		s_in = !fp_bsy[rr.a.fp.s[2:0]]; d_in = !fp_bsy[rr.a.fp.d[2:0]];
		for (int s = 0; s < 6; s++) begin
			if (fv[s] && fd[s] == rr.a.fp.s) s_in = 1'b0;
			if (fv[s] && fd[s] == rr.a.fp.d) d_in = 1'b0;
		end
		if (rr.a.fp.r && (way_n || !rr.a.fp.st) && !s_in) f_hold = 1'b1;
	end
	always_ff @(posedge clk) begin
		fv <= {fv[4:0], (rr_go && rr.a.fp.w && f_left) || (fl[6] && fn)};
		fw <= {fw[0], rr_go && rr.a.fp.u && f_left};
		fd <= {fd[4:0], fl[6] ? fnd : rr.a.fp.t};
		if (rr_go && rr.a.fp.st) f_way <= way_n;
		fl <= {fl[5], fl[4:0] & {5{!kill}}, rr_go && ((f_lng && f_left) || (rr.a.fp.si && way_n))} | {4'd0, rr_go && rr.a.fp.ni && !f_lng && f_left, 2'd0};
		if (rr_go && rr.a.fpu) begin fn <= rr.a.fp.ni && rr.a.fp.w && !f_lng && f_left; fnd <= rr.a.fp.t; end
		if (rr_go && (rr.a.fp.sys || rr.a.fp.cw)) begin fc <= rr.a.fp.cw ? 3'd6 : 3'd5; fcs <= !f_left; end
		else if (!blk && fc != 3'd0) fc <= fc - 3'd1;
		if (rr_go && rr.a.fpu && !rr.a.fp.cr && !rr.a.fp.bc) fs <= 3'd6;
		else if (fs != 3'd0) fs <= fs - 3'd1;
		if (rr_go && rr.a.fpu && !rr.a.fp.bc) begin
			bsr <= !rr.a.fp.cp || !f_left || fp_odd ? CC_SR : rr.a.fp.s_v && s_in && (d_in || !rr.a.fp.d_v) ? CC_E : CC_P2;
			bct <= 2'd3;
		end
		else if (fl == 7'd0 && bct != 2'd0) bct <= bct - 2'd1;
		if (rst || kill) bsr <= CC_SR;
		if (kill && !redir) frq <= frq || frej;
		else if (kill || commit) frq <= 1'b0;
		if (rst || kill) begin fv <= '0; fw <= '0; end
		if (rst) begin fl <= '0; fc <= 3'd0; fs <= 3'd0; frq <= 1'b0; end
	end

	//----------------------------------------------------------------------
	// RR: registers still to be written by EX, and where base and index come from
	//----------------------------------------------------------------------
	localparam logic [1:0] F_OWN = 2'd0, F_UPD = 2'd1, F_WB0 = 2'd2, F_WB1 = 2'd3;
	logic [4:0][1:0]      pv;                // AG, DC1, DC2, DC3, EX: slot 0, 1 writes a register from EX ...
	logic [4:0][1:0][4:0] pr;                // ... this one.  EXG, which comes alone: [1] is its second one,
	logic [4:0]       sw;                    // ... and that is not in wb_res: AG has it a clock later, through the write bypass
	logic [1:0]       wv;                    // the same for the group in RR (late results too)
	logic [1:0][4:0]  wd;
	logic [1:0]       waq;                   // rr_aq, below
	logic [31:0]      spec;
	logic [1:0][31:0] front, rrd;
	logic [1:0][1:0]  rrs;
	logic             ag_upd_v;
	logic [4:0]       ag_upd_reg;
	logic [PIPES-1:0] rr_aq;                 // g_aq, below: this uop is one
	logic [1:0]       aq_b, aq_h;            // ... the newest value of base, index is in its bank; will be in the next clock
	logic [1:0][31:0] aq_q;
	assign ra  = rrn;
	assign wv  = {rr.x[0].swp || (PIPES > 1 && rr.v[PIPES-1] && rr.x[PIPES-1].d_v), rr.v[0] && rr.x[0].d_v};
	assign waq = 2'(rr_aq);
	assign wd  = {PIPES == 1 || rr.x[0].swp ? rr.x[0].a_reg : rr.x[PIPES-1].d_reg, rr.x[0].d_reg};
	genvar g;
	generate for (g = 0; g < 2; g++) begin : g_front
		ap68080_lutram #(.AW(5), .DW(32)) ff (.clk, .we(d1_v && d1.upd_v), .wa(d1.upd_reg), .wd(d1.upd_val),
			.ra(rrn[g]), .q(front[g]));
	end endgenerate
	always_comb begin
		rr_hold = rr.bad || d_hold || b_hold || l_hold || f_hold || (lbh && rr.x[0].un != ap68080_pkg::U_NONE);
		for (int k = 0; k < 2; k++) begin
			if (rrv[k] && aq_h[k]) rr_hold = 1'b1;
			for (int s = 0; s < 4; s++) for (int p = 0; p < 2; p++)
				if (rrv[k] && pv[s][p] && pr[s][p] == rrn[k]) rr_hold = 1'b1;
			rrs[k] = F_OWN;
			if (rrv[k]) begin
				if (spec[rrn[k]]) begin
					if (ag_upd_v && ag_upd_reg == rrn[k]) rrs[k] = F_UPD;
				end
				else for (int p = 0; p < PIPES; p++)
					if (pv[4][p] && pr[4][p] == rrn[k]) rrs[k] = p == 0 ? F_WB0 : F_WB1;
				if (sw[4] && pv[4][1] && pr[4][1] == rrn[k]) rr_hold = 1'b1;
				if (PIPES == 1 && ln_v && ln_d == rrn[k]) rrs[k] = F_WB1;
			end
			rrd[k] = !rrv[k] ? 32'd0 : !spec[rrn[k]] ? rd[k] : aq_b[k] ? aq_q[k] :
			         (d1_v && d1.upd_v && d1.upd_reg == rrn[k]) ? d1.upd_val : front[k];
		end
	end
	wire logic [31:0] disp4 = rr.a.disp + 32'd4;
	// the byte behind a bit field's word is at 2, not at 4
	wire logic        tail2 = rr.a.rt == RT_TAIL && bf_nb == 3'd3;
	logic             none;                  // no transfer, and no step to the next one
	always_comb case (rr.a.rt)
		RT_TAIL:  none = bf_nb != 3'd3 && bf_nb != 3'd5;
		RT_CAS2:  none = !cas2_eq;
		RT_FMV:   none = !fp_slots[rr.a.slotk];
		RT_FLONG: none = !fp_frame[1];
		RT_FBUSY: none = fp_frame != 2'd3;
		default:  none = 1'b0;
	endcase

	//----------------------------------------------------------------------
	// AG
	//----------------------------------------------------------------------
	logic [1:0][31:0] ag_o;
	logic [1:0][1:0]  ag_s;
	logic [31:0]      ag_disp, ag_udisp;
	logic [13:0]      ag_d8, ag_d16;         // LSW=16: disp + 8, + 16; the same in the pass over the second line, whose bytes lie there behind the end of the first
	logic  [5:0]      ag_de;
	logic  [1:0]      ag_scale;
	logic             ag_idx_l;
	ag_t              ag;                    // all but the sums
	function automatic logic [31:0] fwd(input logic [1:0] s, input logic [31:0] own, input logic [31:0] upd,
	                                    input logic [PIPES-1:0][31:0] wb, input logic [31:0] late);
		case (s)
			F_OWN:   fwd = own;
			F_UPD:   fwd = upd;
			F_WB0:   fwd = wb[0];
			default: fwd = PIPES == 1 ? late : wb[PIPES-1];
		endcase
	endfunction
	logic [31:0] b, i, si, ea, upd;
	logic  [5:0] e4;
	logic [13:0] e8, e16;
	always_comb begin
		b   = fwd(ag_s[0], ag_o[0], d1.upd_val, wb_res, u_res);
		i   = fwd(ag_s[1], ag_o[1], d1.upd_val, wb_res, u_res);
		si  = {ag_idx_l ? i[31:16] : {16{i[15]}}, i[15:0]} << ag_scale;
		ea  = b + si + ag_disp;
		upd = b + si + ag_udisp;
		e4  = b[5:0] + si[5:0] + ag_de;
		e8  = b[13:0] + si[13:0] + ag_d8;
		e16 = b[13:0] + si[13:0] + ag_d16;
	end
	always_ff @(posedge clk) begin
		if (rst || kill) begin
			ag_v <= '0; ag_upd_v <= 1'b0; d1_v <= 1'b0; pv <= '0; spec <= '0;
		end
		else begin
			ag_v     <= rr_go ? rr.v : '0;
			ag_upd_v <= rr_go && rr.a.upd_v;
			d1_v     <= ag_v[0];
			// (behind a unit's uop nothing moves up: its entry waits here, not in EX)
			pv       <= {pv[3:0], 2'b00};
			if (u_fin)    pv <= {pv[0] & {2{!u_dk}}, 8'd0};
			else if (blk) pv <= {pv[3:1], 2'b00, pv[0]};
			if (u_no)     pv[4] <= '0;
			if (rr_go) begin
				pv[0] <= wv & ~waq & {1'b1, !rr.x[0].late};
				if (rr.a.upd_v) spec[rr.a.upd_reg] <= 1'b1;
				for (int p = 0; p < 2; p++) if (wv[p]) spec[wd[p]] <= waq[p];
			end
		end
		pr <= {pr[3:0], pr[0]};
		if (u_fin) pr[4] <= pr[0];
		if (rr_go) pr[0] <= wd;
		sw <= {sw[3:0], rr_go && rr.x[0].swp};
		ag_x <= rr.x;
		if (PIPES == 1) ag_x[0].lb <= 1'b0;
		if (f_left) ag_x[0].n <= 3'd0;
		if (rr.a.fp.st) ag_x[0].imm[0] <= way_n;
		if (rr.a.fp.bc) ag_x[0].imm_b[1:0] <= bsr;
		if (f_left && ((rr.a.fp.sd && !rr.a.fp.se) || rr.a.fp.cr)) begin ag_x[0].un <= ap68080_pkg::U_NONE; ag_x[0].wst <= 1'b1; end
		for (int p = 0; p < PIPES; p++)
			if (rr.x[p].br == BR_COND && rr.x[p].pred) begin
				if (PAIR_V && p != 0 && rr.x[p].v) ag_x[p].imm <= rr.pc + {27'd0, rr.ilen, 1'b0};
				else ag_x[0].alt <= rr.pc + {27'd0, rr.ilen, 1'b0};
			end
		ag_o <= rrd; ag_s <= rrs;
		if (rr_aq != '0) begin ag_o[1] <= '0; ag_s[1] <= F_OWN; end
		ag_scale <= rr.a.scale; ag_idx_l <= rr.a.idx_l;
		ag_disp  <= (first && part_next) ? (LSW == 16 ? rr.a.disp + 32'd64 : disp4) : rr.a.disp ^ {29'd0, {2{tail2}}, 1'b0};
		ag_de    <= disp4[5:0] ^ {2'd0, {3{tail2}}, 1'b0};
		ag_d8    <= (mnt ? {mnt_a[13:2], 2'b00} : rr.a.disp[13:0]) + 14'd8;       // (a bit field's byte, tail2, is in the first row)
		ag_d16   <= (mnt ? {mnt_a[13:2], 2'b00} : rr.a.disp[13:0]) + 14'd16;
		ag_udisp <= none ? 32'd0 : rr.a.pinc ? {AMMX128 ? {{21{rr.a.amt_h[2]}}, rr.a.amt_h} : {24{rr.a.amt[7]}}, rr.a.amt} : rr.a.disp;
		ag_upd_reg <= rr.a.upd_reg;
		ag <= '{ea: '0, ie: '0, row1: '0, row2: '0, size: LSW == 16 && rr.a.msz == 2'd3 ? SZ_L : rr.a.rt != RT_HEAD ? rr.a.msz : bf_nb == 3'd1 ? SZ_B : bf_nb[2] ? SZ_L : SZ_W, wide: LSW == 16 && rr.a.msz == 2'd3 && (rr.a.rd || rr.a.wr) ? (rr.a.v ? 2'd2 : 2'd1) : 2'd0,
		        rd: rr.a.rd && !none, wr: rr.a.wr && !none, su: rr.a.sfc ? sfc2 : rr.a.dfc ? dfc2 : smode, lk: rr.a.lk, wi: rr.a.wi, l16: rr.a.l16, sxw: rr.a.sxw, nofw: rr.a.nofw, slot: rr.a.slot,
		        part: first && part_next, hold: first, upd_v: rr.a.upd_v, upd_reg: rr.a.upd_reg, upd_val: '0};
		if (mnt) begin
			ag_o <= '0; ag_s <= '0; ag_disp <= {mnt_a, 2'b00}; ag_de <= {mnt_a[5:2], 2'b00};
			ag.size <= SZ_L; ag.wide <= 2'd0; ag.part <= 1'b0; ag.hold <= 1'b0;
		end
		d1 <= ag; d1.ea <= ea; d1.ie <= e4[5:3]; d1.upd_val <= upd;
		if (LSW == 16) begin d1.row1 <= e8[13:3]; d1.row2 <= e16[13:3]; end
	end

	//----------------------------------------------------------------------
	// ADDQ and SUBQ to An, and MOVEA.L Rn,An, beside a uop that has AG (uop_t.aq): the ALU makes the result, and a small adder in AG makes it once more, for
	// the addresses that follow.  An, or Rn, comes through the index's read port and forwarding: the other uop has no index.  The sum goes
	// to a bank of its own beside `front`, where RR finds it: the next group waits one clock for it, a later one does not
	//----------------------------------------------------------------------
	generate if (PIPES > 1) begin : g_aq
		typedef struct packed { logic [PIPES-1:0] v; logic [2:0] d; logic [4:0] imm; } aq_t;
		aq_t         ai, aw, ar;
		logic [7:0]  bk;                     // `spec` means this bank
		logic        av;                     // AG
		logic [2:0]  an;
		logic [4:0]  am;
		logic [31:0] ao;
		logic [1:0]  as;
		always_comb begin
			ai = '0;
			for (int p = 0; p < PIPES; p++) if (in_v[p] && in_uop[p].aq) begin ai.v[p] = 1'b1; ai.d = iu[p].d_reg[2:0]; ai.imm = iu[p].imm[4:0]; end
		end
		ap68080_lutram #(.AW(QA), .DW($bits(aq_t))) awin (.clk, .we(in_fire), .wa(wp[QA-1:0]), .wd(ai), .ra(rp[QA-1:0]), .q(aw));
		assign rr_aq = ar.v;
		wire logic [31:0] sum = fwd(as, ao, d1.upd_val, wb_res, u_res) + {{27{am[4]}}, am};
		for (g = 0; g < 2; g++) begin : g_bank
			ap68080_lutram #(.AW(3), .DW(32)) m (.clk, .we(av), .wa(an), .wd(sum), .ra(rrn[g][2:0]), .q(aq_q[g]));
			assign aq_b[g] = rrn[g][4:3] == 2'b01 && bk[rrn[g][2:0]];
			assign aq_h[g] = rrn[g][4:3] == 2'b01 && av && an == rrn[g][2:0];
		end
		always_ff @(posedge clk) begin
			if (rr_take) ar <= rp != wp ? aw : ai;
			av <= rr_go && ar.v != '0 && !rst;
			an <= ar.d; am <= ar.imm; ao <= rrd[1]; as <= rrs[1];
			if (rr_go) begin
				if (rr.a.upd_v && rr.a.upd_reg[4:3] == 2'b01) bk[rr.a.upd_reg[2:0]] <= 1'b0;
				if (ar.v != '0) bk[ar.d] <= 1'b1;
			end
		end
	end
	else begin : g_no_aq
		assign rr_aq = '0;
		assign aq_b = '0;
		assign aq_h = '0;
		assign aq_q = '0;
	end endgenerate

	//----------------------------------------------------------------------
	// beside the window: what the oldest group's branch tells the fetch unit, its address, and what an exception needs
	//----------------------------------------------------------------------
	localparam int SDW = $bits(cp_bs) + 45;
	logic [SDW-1:0] sq;
	wire logic bs1 = PIPES > 1 && in_v[PIPES-1] && in_uop[PIPES-1].bs.v;
	ap68080_lutram #(.AW(QA), .DW(SDW)) side (.clk, .we(in_fire), .wa(wp[QA-1:0]),
		.wd({in_uop[bs1 ? PIPES-1 : 0].bs, iy.pc, iy.ilen, iy.exc, iy.t0cof}), .ra(cp_n[QA-1:0]), .q(sq));
	// the branch's last word is not in the table: the one in front of what follows it, and that is slot 1's instruction if it is slot 0's
	logic               sb0;                 // slot 0's, of two
	wire logic [31:1]   spc = sq[44:14];     // `pc`, `ilen`
	wire logic  [3:0]   sil = sq[12:9];
	always_ff @(posedge clk) begin
		{cp_bs, cp_pc, cp_ilen, cp_exc, cp_t0} <= sq;
		cp_bs.last <= spc + {27'd0, sb0 ? 4'd0 : sil} - 31'd1;
	end
	generate if (PIPES > 1) begin : g_side1
		logic [33:0] sq1;
		ap68080_lutram #(.AW(QA), .DW(34)) side1 (.clk, .we(in_fire), .wa(wp[QA-1:0]), .wd({in_v[PIPES-1] && !bs1, bs1, iu[0].pc}), .ra(cp_n[QA-1:0]), .q(sq1));
		assign sb0 = sq1[33];
		always_ff @(posedge clk) {cp_bs1, cp_pc0} <= sq1[32:0];
	end
	else begin : g_noside1
		assign sb0 = 1'b0;
		assign cp_bs1 = 1'b0;
		assign cp_pc0 = cp_pc;
	end endgenerate

`ifndef SYNTHESIS
	// +pairlog: what RR does in every clock, for tb/tools/pairs.py: a group of one, of two; a kill or the data cache, nothing came, a unit, the sum of an aq, a late result, a result that is an address
	bit lg;
	initial lg = $test$plusargs("pairlog") != 0;
	always_ff @(posedge clk) if (lg && !rst)
		$display("R %s", rr_go ? (PIPES > 1 && rr.v[PIPES-1] ? "2" : "1") : kill || !go || alone ? "K" : !rr_v ? "E" : blk ? "U" : (rrv[0] && aq_h[0]) || (rrv[1] && aq_h[1]) ? "Q" : l_hold || f_hold ? "L" : "A");
	logic [PIPES-1:0][49:0] sim [QD];
	always_ff @(posedge clk) if (in_fire) for (int p = 0; p < PIPES; p++)
		sim[wp[QA-1:0]][p] <= {iu[p].last, |in_uop[p].fuse_kind, in_uop[p].opw, iu[p].pc};
	always_comb for (int p = 0; p < PIPES; p++) {cp_last[p], cp_fused[p], cp_opw[p], cp_pcs[p]} = sim[cp[QA-1:0]][p];
	// what the back end asks of a group of two
	/* verilator lint_off UNUSEDSIGNAL */
	/* verilator lint_off BLKSEQ */
	always_ff @(posedge clk) if (!rst && in_fire) for (int p = 0; p < PIPES; p++)
		if (in_v[p] && in_uop[p].bs.v && in_uop[p].bs.last != iu[p].pc[31:1] + {27'd0, iu[p].ilen} - 31'd1) begin $display("FAIL: agen: the branch at %08x does not end where its length says", iu[p].pc); $finish; end
	generate if (PIPES > 1) begin : g_rules
		function automatic logic adr(input uop_t u); adr = u.ag || u.upd_v || u.mem != M_NONE; endfunction
		function automatic logic hit(input logic v, input logic [4:0] r, input uop_t u);     // a register that u reads
			hit = v && ((u.base_v && u.base == r) || (u.idx_v && u.idx == r) || (u.a_src == OS_REG && !u.a_upd && u.a_reg == r) || (u.b_src == OS_REG && !u.b_upd && u.b_reg == r));
		endfunction
		string bad_pair;
		always_ff @(posedge clk) if (!rst && in_fire && !in_v[PIPES-1] && in_uop[0].aq) begin $display("FAIL: agen: aq alone, pc %08x", iu[0].pc); $finish; end
		always_ff @(posedge clk) if (!rst && in_fire && in_v[PIPES-1]) begin
			uop_t x, y;
			x = iu[0]; y = iu[PIPES-1];
			bad_pair = "";
			for (int p = 0; p < PIPES; p++)
				if (!iu[p].last || iu[p].exc != 8'd0 || in_uop[p].swp || ((in_uop[p].un != ap68080_pkg::U_NONE || in_uop[p].n != 3'd0 || in_uop[p].late || in_uop[p].wst) &&
				     !(PAIR_V && p == 0 && (in_uop[0].un == ap68080_pkg::U_AM || (in_uop[0].wst && in_uop[0].un == ap68080_pkg::U_NONE)) && !x.d_v && y.mem == M_NONE)) ||
				    iu[p].op == OP_CHK || iu[p].op == OP_TRAPCC) bad_pair = "a uop that has to come alone";
			if (!(y.op inside {OP_MOV, OP_ADD, OP_SUB, OP_CMP, OP_AND, OP_OR, OP_EOR, OP_NOT, OP_NEG, OP_CLR, OP_EXT, OP_EXTB, OP_SWAP, OP_BCC, OP_DBCC}) || y.a_sxw || y.a_upd || y.imm_b != '0 ||
			    y.b_src == OS_IMM || y.br == BR_B || !(y.ccr_we inside {5'd0, 5'h0F, 5'h1F})) bad_pair = "a uop that slot 1 cannot do";
			if (x.pc + {27'd0, x.ilen, 1'b0} != y.pc) bad_pair = "a gap";
			if (adr(x) && adr(y)) bad_pair = "two addresses";
			if ((x.br != BR_NONE || in_uop[0].bs.v) && (y.br != BR_NONE || in_uop[PIPES-1].bs.v)) bad_pair = "two branches";
			if (x.br != BR_NONE && x.pred) bad_pair = "a taken branch in slot 0";
			for (int p = 0; p < PIPES; p++) if (in_uop[p].aq) begin
				if ((iu[p].op == OP_MOV ? iu[p].a_src != OS_REG : iu[p].op != OP_ADD || iu[p].a_src != OS_IMM || iu[p].b_src != OS_REG || iu[p].b_reg != iu[p].d_reg || iu[p].a_reg != iu[p].d_reg) || iu[p].sz != SZ_L || iu[p].d_reg[4:3] != 2'b01 ||
				    !iu[p].d_v || iu[p].ccr_we != 5'd0 || adr(iu[p]) || iu[p].br != BR_NONE || iu[p].imm != {{27{iu[p].imm[4]}}, iu[p].imm[4:0]}) bad_pair = "aq in a uop that is no ADDQ to An, no MOVEA";
				if (iu[1-p].idx_v || in_uop[1-p].aq) bad_pair = "aq beside an index, or another aq";
			end
			if (hit(x.d_v, x.d_reg, y) || hit(x.upd_v, x.upd_reg, y) ||
			    (x.d_v && y.d_v && x.d_reg == y.d_reg) || (x.upd_v && y.d_v && x.upd_reg == y.d_reg) || (y.upd_v && x.d_v && y.upd_reg == x.d_reg)) bad_pair = "a register of both";
			if ((x.ccr_we[4] && in_uop[PIPES-1].frd[1]) || (x.ccr_we[3:0] != 4'd0 && in_uop[PIPES-1].frd[0] && !(FUSE && y.op == OP_BCC && y.br == BR_COND && !y.d_v))) bad_pair = "a flag of slot 0 read in slot 1";
			if (bad_pair != "") begin $display("FAIL: agen: a group of two with %s, pc %08x, %08x", bad_pair, x.pc, y.pc); $finish; end
		end
	end endgenerate
	/* verilator lint_on BLKSEQ */
	/* verilator lint_on UNUSEDSIGNAL */
`endif
endmodule
`default_nettype wire
