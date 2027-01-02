// SPDX-License-Identifier: GPL-2.0-or-later
// The units beside the ALU: shifts and BCD, multiply and divide, bit fields, the compare of CAS, CAS2 and CHK2, FPU, AMMX, control registers.
//
//   T        the uop's first clock in EX: its operands go into u_*.  `go` says that no kill can come any more: from the
//            next clock on the uop is the oldest one and commits
//   T+1 ...  the unit works; state is written here directly
//   fin      last clock: u_res, u_fl, ... are valid from the next clock on, in which the uop is in EX again and
//            passes through the ALU as a MOVE of u_res (ap68080_exec.sv)
//
// With uop.n = n clocks fin comes in T+n-1.  N_WAIT: RR waits for fin_wait.  n = 0: no result, the uop does not wait.
// A divide has N_WAIT, for it may trap in T+1, but else its last clock is known: wake, in T+9, lets RR go on as uop.n = 14 would.
//
// Shift and BCD, multiply and AMMX take a uop every clock (ROXL and ROXR every second) if its result may come `late`: it has
// left EX, there is no fin.  `lc` counts down to its last clock; in T+n u_res has the result, which backend writes into the
// register file, and lw the flags.  RR sees to it that no two results meet there, a blocking unit's included.
`default_nettype none
module ap68080_units
	import ap68040_pkg::*, ap68080_pkg::*;
#(
	parameter bit FPU_ON  = ap68080_pkg::FPU,
	parameter bit X080_ON = ap68080_pkg::X080,
	parameter bit FINT_ON = ap68080_pkg::FINT_HW,
	parameter bit FTRANS_ON = ap68080_pkg::FTRANS_HW,
	parameter int FPU_BANK = ap68080_pkg::FPU_BANK,
	parameter int PCR_M   = ap68080_pkg::PCR_MODE,
	parameter int LSW     = ap68080_pkg::LSW,
	parameter bit AMMX128 = ap68080_pkg::AMMX128
)(
	input  wire logic        clk, rst,
	// EX, first clock
	input  wire logic        go,                    // ... of any uop, and it will commit
	input  wire ee_t         x,
	input  wire logic  [2:0] now,                   // the tag of its flags
	input  wire logic        rd,                    // it loads
	input  wire logic [31:0] a, b, ld, ea,
	input  wire logic [127:0] ld_w,                 // LSW=16: what a wide load has read, its first byte on top
	// from T+1 on
	input  wire logic [31:0] pc,
	input  wire logic [4:0]  ccr,
	input  wire logic        st_busy,               // stores wait in the store buffer
	input  wire logic        we_v,                  // ... one had a bus error: a STOP does nothing yet, it comes again
	output logic             fin, fin_wait,
	output logic             wake, no,              // fin comes in 4 clocks; ... is now, and there is no result
	output logic [31:0]      u_res,
	output logic [31:0]      n_res,                 // ... a clock before, for two slots
	output logic [4:0]       u_fl, u_fm,            // flags, and which of them do not come from the ALU's MOVE
	output late_t            lw,                    // a late result, in u_res
	output logic             ln_v,                  // ... in the next clock, for register ln_d
	output logic  [4:0]      ln_d,
	output logic             u_late,                // one comes in a later clock than this: exceptions wait
	input  wire logic  [5:0] wst_ra,                // an AMMX register to store
	input  wire logic        wst_pk,                // ... or PACK's result
	input  wire logic [31:0] wst_lo,                // ... the lower half that the integer file has, for D0-D7
	output logic     [127:0] wst_rd,                // its first byte on top
	output logic      [15:0] wst_be,                // ... one clock behind it: the bytes that are written
	input  wire logic  [9:0] fst_ra,                // an FP register to store: format, register, long word
	output logic      [31:0] fst_rd, fst_r2, fget_r2,   // ... a double's second one, and that of the last one the state machine has made
	input  wire logic  [4:0] fst_rn,                // the CHK of a store of this register is in EX next clock
	input  wire logic        ex_fcp, ex_fbc,        // EX has an FCMP or FTST; an FBcc that does not wait, which
	output logic             fbc_tk,                // is taken
	output logic       [7:0] fp_bsy,                // as in ap68040_fpif.sv
	output logic             ix_v,                  // LOADI, STOREI: the register's number is in ix
	output logic       [5:0] ix,
	output logic             dk, tk,                // with fin: no register write; the branch is taken
	output logic  [2:0]      bf_nb,                 // for transfers that depend on a unit (rt_t)
	output logic             cas2_eq,
	output logic  [7:0]      fp_slots,
	output logic  [1:0]      fp_frame,
	// FPU operations that do not wait in EX: jam, slow as in ap68040_fpif.sv; rej: the one in EX has to be issued again,
	// rej_x: ... and must wait then, for its operands may trap; rej_d: the same for an operand that comes with the uop, known late
	// in the clock (all only with a uop in EX; rej_d without rej, which wins)
	output logic             fp_jam, fp_piped, fp_slow, fp_stsy, fp_ccb, rej, rej_x, rej_d,
	// control registers
	output logic             smode, master, sfc2, dfc2,   // the last two: FC2 of MOVES
	output logic [31:0]      cacr, vbr,
	output logic [15:8]      sr,
	output uexc_t            ux,                    // with u_res
	input  wire logic        sr_we,                 // an exception's (ap68080_commit.sv); no unit is at work then
	input  wire logic [15:8] sr_d,
	// instruction cache invalidation: held until taken, then until done
	output logic             inv_v, inv_all,
	output logic [31:6]      inv_addr,
	input  wire logic        inv_rdy, inv_done,
	output logic [31:4]      cm_addr,               // the address of CINV, CPUSH
	output logic             dc_do,                 // the data cache does dc_op at cm_addr (a pulse); from the next clock on dc_rdy says when
	output dcop_t            dc_op,                 // that is done
	input  wire logic        dc_rdy,
	input  wire logic        irq,                   // an interrupt above the mask waits
	output logic             dc_int,                // ... and may end what the data cache does
	input  wire logic        dc_cut, dc_wrap,       // with dc_rdy: it has; ... after the last set, or line of the page
	output logic [3:0][31:0] tt                     // ITT0, ITT1, DTT0, DTT1
);
	ux_t         u;
	logic        u1;                                // T+1
	logic        u_rd, w;
	logic  [2:0] c;
	logic [31:0] ua, ub, uld, uea;
	logic [127:0] uldw;
	// LSW=16: a double comes from memory with the uop that starts the operation
	wire logic   fp_ldw = LSW == 16 && x.un == U_FP && x.cond == FC_CHK && x.sz == SZ_W && rd && x.alt[28:26] == 3'd5;
	always_ff @(posedge clk) begin
		u1 <= go && !rst;
		if (go) begin
			u.un <= x.un; u.op <= x.op; u.sz <= x.sz; u.cond <= x.cond; u.imm <= x.imm; u.imm_b <= x.imm_b; u.w <= x.alt; u.fb <= x.fb;
			u_rd <= rd;
			ua <= a; ub <= fp_ldw ? ld_w[95:64] : b; uld <= ld; uea <= ea; uldw <= ld_w;
		end
		u.ea_we <= go && ((x.op == OP_MOV && x.cond == 4'hA && rd) || fp_ldw);
		if (go) begin
			w <= x.n == N_WAIT;
			case (x.un)
				U_SH:    c <= x.op == OP_ROXL || x.op == OP_ROXR ? N_ROX - 3'd1 : N_SH - 3'd1;
				U_AM:    c <= N_AM - 3'd1;
				U_BF:    c <= x.op == OP_BFSET ? 3'd1 : x.cond[2:0] == 3'd7 ? 3'd4 : 3'd3;
				U_CM:    c <= x.op == OP_CAS2W || x.op == OP_CAS2R ? 3'd1 : 3'd2;
				U_CT:    c <= x.n == N_ACC ? N_ACC - 3'd1 : x.op == OP_SPR || x.op == OP_RTEF ? 3'd1 : x.op == OP_SRLOG || x.op == OP_RTE ? 3'd5 : 3'd0;
				default: c <= 3'd0;
			endcase
			if (x.late || (AMMX128 && x.n == 3'd0)) c <= 3'd0;       // (STOREMask's step is not waited for)
		end
		else if (c != 3'd0 && !(srs && c == 3'd5 && st_busy)) c <= c - 3'd1;
		if (rst) begin c <= 3'd0; u.ea_we <= 1'b0; end
	end

	//----------------------------------------------------------------------
	// the late results by the clocks they still need.  What goes to u_res: by lc[1]; else by the uop that blocks
	//----------------------------------------------------------------------
	typedef struct packed {
		logic        d_v;
		logic  [4:0] d, we;
		logic  [2:0] tag;
		logic  [1:0] sz;
	} lc_t;
	typedef enum logic [2:0] {S_BCD, S_DIV, S_MUL, S_FP, S_AM, S_BF, S_CM, S_CT} usel_t;
	logic [3:0]  lv;
	lc_t  [3:0]  lc;
	logic [3:0][2:0] ls;
	logic  [2:0] us;                                // usel_t
	logic        us_sh;
	logic        md_done, md_ovf;                   // the divide's last clock; its quotient does not fit
	wire logic   l_new = go && x.late && (x.l_d || x.l_we != 5'd0);
	wire logic   mul   = !(x.op == OP_DIV || (x.op == OP_MDRES && x.cond[1]));    // of U_MD: from the multiplier
	function automatic logic [2:0] usel(input unit_t un, input logic m);
		case (un)
			U_SH:    usel = S_BCD;
			U_MD:    usel = m ? S_MUL : S_DIV;
			U_FP:    usel = S_FP;
			U_AM:    usel = S_AM;
			U_BF:    usel = S_BF;
			U_CM:    usel = S_CM;
			default: usel = S_CT;
		endcase
	endfunction
	always_ff @(posedge clk) begin
		lv <= lv >> 1;
		lc <= lc >> $bits(lc_t);
		ls <= ls >> 3;
		for (int k = 0; k < 4; k++) if (l_new && x.n == 3'(k + 1)) begin
			lv[k] <= 1'b1;
			lc[k] <= '{d_v: x.l_d && !(x.op == OP_MDRES && x.cond[1] && md_ovf), d: x.d_reg, we: x.l_we, tag: now, sz: x.un == U_MD ? SZ_L : x.sz};
			ls[k] <= usel(x.un, mul);
		end
		if (rst) lv <= '0;
		if (lv[2]) begin us <= ls[2]; us_sh <= ls[2] == S_BCD; end           // of the shifter only ROXL and ROXR come through lc[2]
		else if (go && (!x.late || x.n == N_SH)) begin
			us    <= usel(x.un, mul);
			us_sh <= x.op inside {OP_ASL, OP_LSL, OP_ASR, OP_LSR, OP_ROL, OP_ROR, OP_ROXL, OP_ROXR};
		end
	end
	assign ln_v   = lv[1] && lc[1].d_v;
	assign ln_d   = lc[1].d;
	assign u_late = |lv[3:1];
	always_comb begin
		lw = '{v: lv[0], d_v: lv[0] && lc[0].d_v, d: lc[0].d, we: lc[0].we, tag: lc[0].tag, f: u_fl};
		// N and Z of the result, unless the unit has them
		if (!u_fm[3]) lw.f[3] = lc[0].sz == SZ_B ? u_res[7] : lc[0].sz == SZ_W ? u_res[15] : u_res[31];
		if (!u_fm[2]) lw.f[2] = u_res[7:0] == 8'd0 && (lc[0].sz == SZ_B || u_res[15:8] == 8'd0) && (lc[0].sz != SZ_L || u_res[31:16] == 16'd0);
	end

	//----------------------------------------------------------------------
	// shifts, rotates, BCD, PACK
	//----------------------------------------------------------------------
	// X may be that of the shift right before, whose flags are on their way to the CCR.  Only for shifts and rotates: ABCD, SBCD, NBCD have waited in RR
	wire logic x_n = lw.v && lw.we[4] ? lw.f[4] : ccr[4];
`ifndef SYNTHESIS
	logic go_q; always_ff @(posedge clk) go_q <= go && !rst;
	always_ff @(posedge clk) if (go_q && u.op inside {OP_ABCD, OP_SBCD, OP_NBCD} && x_n != ccr[4]) begin $display("FAIL: units: a BCD operation before its X"); $finish; end
`endif
	logic [31:0] sh_res, bcd_res;
	logic  [4:0] sl_fl;
	logic        shift;
	ap68080_slow slow (.clk, .go, .op_n(x.op), .sz_n(x.sz), .cnt_n(a[5:0]), .op(u.op), .a(ua), .sel(u.w[27:16]), .pf({u.cond[0], u.w[7]}), .b(ub), .ccr, .x_n,
		.shift, .sh_res, .bcd_res, .fl(sl_fl));

	//----------------------------------------------------------------------
	// multiply, divide
	//----------------------------------------------------------------------
	wire logic   md_v = u.un == U_MD;
	wire logic   div  = u.op == OP_DIV;
	wire logic   sg   = u.cond[0];
	wire logic   wd   = u.sz == SZ_W;
	wire logic   div0 = u1 && md_v && div && (wd ? ua[15:0] == 16'd0 : ua == 32'd0);
	logic [31:0] md_hi, md_lo, hiin, md_res, mu_res;
	logic  [4:0] md_fl, md_fm, mu_fl, mu_fm;
	always_ff @(posedge clk) if (u1 && u.op == OP_MDHI) hiin <= ua;
	ap68080_div md (.clk, .rst, .start(u1 && md_v && div && !div0), .sg, .wd,
		.a(wd ? {{16{sg && ua[15]}}, ua[15:0]} : ua), .lo(ub), .hi(u.cond[1] ? hiin : {32{sg && ub[31]}}),
		.wake, .done(md_done), .r(md_hi), .q(md_lo), .ovf(md_ovf));
	always_comb begin
		md_res = u.op == OP_MDRES ? md_hi : {wd ? md_hi[15:0] : md_lo[31:16], md_lo[15:0]};
		md_fm  = md_ovf ? 5'b01111 : 5'd0;
		md_fl  = {1'b0, ccr[3:2], 2'b10};
		if (div0) begin md_fm = 5'b01111; md_fl = {1'b0, ccr[3:1], 1'b0}; end
	end
	// multiply: T+1 the operands get a 33rd bit, T+2 and T+3 are the product's two registers.  A 64-bit product waits in p64 for
	// the two OP_MDRES behind it, which come this way too
	typedef struct packed { logic res, hi, wd, l64, sg; } mk_t;
	mk_t         k1, k2, k3;
	logic        k2v, k3v;
	logic [63:0] p2, p3, p64;
	always_ff @(posedge clk) begin
		k2v <= u1 && u.un == U_MD && !rst; k2 <= k1;
		k3v <= k2v && !rst;                k3 <= k2;
		p2  <= 64'($signed({sg && (wd ? ua[15] : ua[31]), wd ? {16{sg && ua[15]}} : ua[31:16], ua[15:0]}) *
		           $signed({sg && (wd ? ub[15] : ub[31]), wd ? {16{sg && ub[15]}} : ub[31:16], ub[15:0]}));
		p3  <= p2;
		if (k3v && k3.l64 && !k3.res) p64 <= p3;
	end
	assign k1 = '{res: u.op == OP_MDRES, hi: !u.cond[0], wd: wd, l64: u.cond[1], sg: sg};
	always_comb begin
		mu_res = k3.res ? k3.hi ? p64[63:32] : p64[31:0] : p3[31:0];
		mu_fm  = 5'b00011;
		mu_fl  = 5'd0;
		if (!k3.wd && k3.l64) begin
			mu_fm = 5'b01111;
			mu_fl = {1'b0, p3[63], p3 == 64'd0, 2'b00};
		end
		else if (!k3.wd) mu_fl[1] = p3[63:32] != {32{k3.sg && p3[31]}};
	end
	// 68080, the MACL family: T+4 the scaled product, T+5 the accumulators.  An access by MOVEC (n = N_ACC) comes behind it
	typedef struct packed { logic v, as, bs, a, b; } mac_t;
	mac_t        g2, g3, g4;                        // valid; subtract from the first, the second; which ones
	logic  [1:0] gs2, gs3;                          // the scale
	logic        acw, acr;
	logic [39:0] mv;
	logic [1:0][39:0] acc;                          // bits 47-40 of the manual's 48 can not be read and change nothing
	assign acr = u.un == U_CT && c == 3'd1 && u.op == OP_SPR && u.imm[7:1]   == 7'h0E;
	assign acw = u.un == U_CT && c == 3'd1 && u.op == OP_SPW && u.imm_b[7:1] == 7'h0E;
	always_ff @(posedge clk) begin
		g2 <= '{v: X080_ON && u1 && u.op == OP_MUL && u.cond[2], as: u.w[27:26] == 2'd3, bs: u.w[27:26] != 2'd0, a: u.w[16], b: u.w[20]};
		g3 <= g2; g4 <= g3;
		gs2 <= u.w[19:18]; gs3 <= gs2;
		mv <= 40'($signed(p3) >>> (gs3 == 2'd1 ? 23 : gs3 == 2'd3 ? 25 : 24));
		for (int i = 0; i < 2; i++) begin
			logic fst;
			fst = g4.a == 1'(i);
			if (g4.v && (fst || g4.b == 1'(i))) acc[i] <= acc[i] + (mv ^ {40{fst ? g4.as : g4.bs}}) + 40'(fst ? g4.as : g4.bs);
			if (acr && u.imm[0]   == 1'(i)) acc[i] <= '0;
			if (acw && u.imm_b[0] == 1'(i)) acc[i] <= {ua, 8'd0};
		end
		if (rst) begin acc <= '0; {g2.v, g3.v, g4.v} <= 3'd0; end
	end

	//----------------------------------------------------------------------
	// bit fields
	//----------------------------------------------------------------------
	logic [31:0] latch, bf_res;
	logic  [3:0] bf_fl;
	always_ff @(posedge clk) begin
		if (u1 && u.op == OP_LATCH) latch <= ua;
		ix_v <= u1 && u.op == OP_LATCH && u.cond[0] && !rst;
	end
	assign ix = latch[5:0];
	ap68080_bf bf (.clk, .go, .cond_n(x.cond), .set_v(u1 && u.un == U_BF && u.op == OP_BFSET), .set(u.op == OP_BFSET), .cond(u.cond), .a(ua), .b(ub),
		.tail(latch[7:0]), .nb(bf_nb), .res(bf_res), .fl(bf_fl));

	//----------------------------------------------------------------------
	// CAS: the operand b against the latch; b is stored back if they differ, and goes to Dc.  CAS2: b against a.  CHK2, CMP2: b
	// against the bounds in latch and a.  T+1: compare, sign-extended: that keeps the order of unsigned numbers too
	//----------------------------------------------------------------------
	logic [31:0] cm_res;
	logic  [4:0] cm_fl;
	logic        eq, lt, equ, gtu, le, cy, cn, cm_dk, cm_trap;
	wire logic   chk2 = u.op == OP_CHK2B;
	wire logic   cm_r = u.un == U_CM && c == 3'd1;    // T+2
	function automatic logic [31:0] sx(input logic [31:0] v, input logic [1:0] sz);
		sx = sz == SZ_B ? {{24{v[7]}}, v[7:0]} : sz == SZ_W ? {{16{v[15]}}, v[15:0]} : v;
	endfunction
	function automatic logic [31:0] low(input logic [31:0] v, input logic [31:8] old, input logic [1:0] sz);
		low = {sz == SZ_L ? v[31:16] : old[31:16], sz != SZ_B ? v[15:8] : old[15:8], v[7:0]};
	endfunction
	always_ff @(posedge clk) begin
		logic [31:0] l, h, r;
		/* verilator lint_off UNUSEDSIGNAL */
		logic [32:0] d;                               // its signs and the borrow
		/* verilator lint_on UNUSEDSIGNAL */
		l   = sx(u.op == OP_CAS2C ? ua : latch, u.sz);
		h   = sx(ua, u.sz);
		r   = chk2 && !u.cond[1] ? ub : sx(ub, u.sz);     // CHK2 takes an address register as it is
		d   = {1'b0, r} - {1'b0, l};
		eq  <= r == l;
		cy  <= d[32];
		cn  <= u.sz == SZ_B ? d[7] : u.sz == SZ_W ? d[15] : d[31];
		lt  <= r[31] != l[31] ? r[31] : d[31];
		equ <= r == h;
		gtu <= $signed(r) > $signed(h);
		le  <= $signed(l) <= $signed(h);
		if (cm_r && u.op == OP_CAS2C) cas2_eq <= eq && (!u.cond[0] || cas2_eq);
	end
	always_comb begin
		logic z;
		z       = eq || (chk2 && equ);
		cm_fl   = {1'b0, cn, z, lt ^ cn, cy};
		if (chk2) cm_fl[0] = !z && (le ? lt || gtu : lt && gtu);
		if (u.op == OP_CAS2C && u.cond[0] && !cas2_eq) cm_fl = ccr;
		cm_trap = chk2 && u.cond[0] && cm_fl[0];
		cm_dk   = u.op == OP_CAS && eq;
		case (u.op)
			OP_CAS:   cm_res = eq ? ua : low(ub, latch[31:8], u.sz);
			OP_CAS2W: cm_res = cas2_eq ? ua : ub;
			default:  cm_res = low(ua, ub[31:8], u.sz);         // CAS2R: no change if the operands were equal
		endcase
	end

	//----------------------------------------------------------------------
	// FPU.  Its results are registered once more: they come late in the clock
	//----------------------------------------------------------------------
	logic        fp_v, fp_fin, fp_dk, fp_tk;
	uexc_t       fp_x;                              // with fp_fin
	logic [31:0] fp_res;
	generate if (FPU_ON) begin : g_fpu
		logic        hold, dkill, taken, xnext, xcommit, st_kill;
		logic [31:0] res, xaddr;
		logic  [7:0] xvec;
		logic  [3:0] xfmt;
		logic        n0;                            // the uop has left EX: no fin
		logic        jam;                           // as fp_jam, for EX
		logic  [7:0] ns;
		logic        st_ok;
		logic        xs;                            // the CHK of a store that needs no unit
		logic        bc_no, bc_un;                  // FBcc: the condition codes are not where it looks for them; it signals
		ap68040_fpif #(.FINT_HW(FINT_ON), .FTRANS_HW(FTRANS_ON), .X080(X080_ON), .FPU_BANK(FPU_BANK)) fpif (.clk, .nreset(!rst), .ex_v(fp_v), .sub(u.cond), .fuse(u.sz == SZ_W), .ea_we(u.ea_we), .lcnt(u.sz == SZ_L), .eal(u.sz == SZ_B),
			.imm(u.imm), .immb(u.imm_b), .av(ua), .bv(ub), .aw(u.w[31:16]), .bw(u.w[15:0]), .fb(ap68080_pkg::fb_on(u.fb, FPU_BANK)),
			.dw_a(x.alt[31:16]), .dw_b(x.alt[15:0]), .dw_ld(go), .left(n0), .jam, .jam_rr(fp_jam), .piped(fp_piped), .slow(fp_slow), .stsy(fp_stsy), .ccb(fp_ccb), .cp_v(ex_fcp), .cp_t(x.alt[17]), .bc_w(x.imm_b[1:0]), .bc_p(x.imm[5:0]), .bc_t(fbc_tk), .bc_un, .bc_no, .ns, .st_rn(fst_rn), .st_ok, .bsy(fp_bsy), .st_ra(fst_ra), .st_rd(fst_rd), .st_r2(fst_r2), .get_r2(fget_r2), .latch(u_rd ? uld : latch), .ea(uea), .pc,
			.safe(1'b1), .adv(!hold), .kill(1'b0), .hold, .res, .dkill, .taken, .xvec, .xfmt, .xnext, .xaddr, .xcommit, .st_kill,
			.mv_slots(fp_slots), .cr_slots(), .sv_words(), .rs_words(), .fr_kind(fp_frame));
		always_ff @(posedge clk) begin
			fp_v   <= !rst && (go ? x.un == U_FP && !rej_d && !ex_fbc : fp_v && hold);
			if (go) n0 <= x.n == 3'd0;
			fp_fin <= !rst && fp_v && !hold && !n0;
			fp_res <= res; fp_dk <= dkill; fp_tk <= taken;
			fp_x   <= '{v: fp_v && !hold && xvec != 8'd0, k: X_EXC, vec: xvec, fv: 1'b1, fmt: xfmt, next: xnext, keep: xcommit, addr: xaddr, nost: st_kill};
		end
		// EX: a memory operand that is denormal or unnormal; a register that may be
		always_comb begin
			logic [2:0]  f;
			logic        fz, bz, cz, dz, den, l, cw, si;
			f   = x.alt[28:26];
			fz  = a[19:0] == 20'd0;                       // the groups of bits beside each other, not one behind the other
			bz  = b[30:0] == 31'd0;
			dz  = LSW == 16 && rd ? ld_w[95:64] == 32'd0 : bz && !b[31];
			cz  = (rd ? ld : latch) == 32'd0;
			case (f)
				3'd1:    den = a[30:23] == 8'd0 && !(fz && a[22:20] == 3'd0);
				3'd5:    den = a[30:20] == 11'd0 && !(fz && dz);
				3'd2:    den = a[30:16] != 15'h7FFF && !b[31] && !(bz && cz);
				default: den = 1'b0;
			endcase
			l     = x.un == U_FP && x.cond == FC_CHK && x.sz == SZ_W && x.n == 3'd0;
			xs    = x.un == U_FP && x.cond == FC_CHK && x.sz != SZ_W && x.n == 3'd0 && x.imm[0];      // (n: the last clock of a uop that waited has another `cond`)
			si    = !f[0] && f != 3'd2;                   // (an integer: the state machine takes all but these)
			rej_x = (xs && (si ? ns[x.alt[25:23]] : !st_ok)) || l && ((x.alt[31:29] == 3'b000 && ns[f]) || (x.alt[21] && ns[x.alt[25:23]]));       // (opmode bit 5: two operands)
			cw    = x.un == U_FP && x.cond == FC_CRW && x.n == 3'd0 && x.imm_b[3];
			rej_d = (l && x.alt[31:29] != 3'b000 && den) || (cw && !x.imm_b[0] && a[15:8] != 8'd0) ||      // (an exception is switched on)
			        (ex_fbc && bc_un && !bc_no);                             // (BSUN)
			rej   = rej_x || ((l || xs || cw) && jam) || (ex_fbc && bc_no);
		end
`ifndef SYNTHESIS
		logic [2:0] sn, st;                         // the uop's n; clocks since T+1
		logic       way;                            // the last CHK of a store: it needs no unit
		logic       turn;                           // an integer's store may still turn to the unit when it is issued again, before its long word is written (f_way in ap68080_agen.sv)
		assign turn = way && x.cond == FC_DISP && !x.alt[26] && x.alt[28:26] != 3'd2;
		always_ff @(posedge clk) begin
			if (go && x.un == U_FP && x.cond == FC_CHK) way <= x.sz != SZ_W && x.imm[0];
			if (go && x.un == U_FP && x.cond inside {FC_DISP, FC_GET, FC_END} && x.alt[31:29] == 3'b011 && (x.n == 3'd0) != way) begin
				way <= 1'b0;
				if (!turn) begin $display("FAIL: units: a store of an FP register goes another way than its CHK"); $finish; end
			end
			if (go) sn <= x.n;
			st <= go ? 3'd0 : st + 3'(st != 3'd7);
			if (fp_v && n0 && hold) begin $display("FAIL: units: FPU uop %0d has left EX, but waits", u.cond); $finish; end
			if (fp_fin && !w && {1'b0, st} + 4'd2 != {1'b0, sn}) begin $display("FAIL: units: FPU uop %0d ends after %0d clocks, not %0d", u.cond, st + 2, sn); $finish; end
		end
`endif
	end
	else begin : g_nofpu
		assign {fp_v, fp_dk, fp_tk, fp_x, fp_res, fp_slots, fp_frame, fp_jam, fp_piped, fp_slow, fp_stsy, fp_ccb, fbc_tk, rej, rej_x, rej_d, fst_rd, fst_r2, fget_r2, fp_bsy} = '0;
		always_ff @(posedge clk) fp_fin <= u1 && u.un == U_FP;
	end endgenerate

	//----------------------------------------------------------------------
	// AMMX
	//----------------------------------------------------------------------
	logic [31:0] am_res;                            // in T+3
	generate if (AMMX128) begin : g_am
		ap68080_ammxv ammx (.clk, .rst, .sub_n(x.cond), .opw_n(x.alt[15:0]), .ext_n(x.alt[31:16]), .st_ra(wst_ra), .st_pk(wst_pk), .st_lo(wst_lo), .st_rd(wst_rd), .st_be(wst_be), .v_n(x.v), .ldw_n(rd), .ldw(uldw), .ex_v(u1 && u.un == U_AM), .sub(u.cond), .opw(u.w[15:0]), .ext(u.w[31:16]), .av(ua), .bv(ub), .res(am_res));
	end
	else begin : g_am
		ap68080_ammx #(.LSW(LSW)) ammx (.clk, .rst, .sub_n(x.cond), .opw_n(x.alt[15:0]), .ext_n(x.alt[31:16]), .st_ra(wst_ra), .st_pk(wst_pk), .st_lo(wst_lo), .st_rd(wst_rd), .st_be(wst_be), .v_n(1'b0), .ldw_n(rd), .ldw(uldw), .ex_v(u1 && u.un == U_AM), .sub(u.cond), .opw(u.w[15:0]), .ext(u.w[31:16]), .av(ua), .bv(ub), .res(am_res));
	end endgenerate

	//----------------------------------------------------------------------
	// control registers; NOP; cache maintenance.  The instruction cache is emptied when CACR.IE is cleared: no fetch hits while it
	// is off, and nothing old is in it when it is on again.  The data cache still serves and writes its lines without DE.
	// A MOVEC to ITT0 or ITT1 empties the instruction cache too: its lines were allowed by the old one
	//----------------------------------------------------------------------
	wire logic   ct_v = u.un == U_CT;
	// SR is written when the stores in front have reached the bus, and the instruction ends when the new mask has met the
	// interrupt level that they left: a handler may clear its request and return at once
	wire logic   srs  = ct_v && (u.op == OP_SRLOG || u.op == OP_RTE);
	wire logic   stop = ct_v && u.op == OP_MISC && u.cond == 4'd2;
	logic  [2:0] sfc, dfc;
	logic        fmt1;                              // RTE: a throwaway frame
	logic  [3:0] ffmt;
	logic        fbad;
	logic [15:0] sr_n;
	logic [31:0] spr;
	typedef enum logic [2:0] {M_IDLE, M_ST, M_DC, M_REQ, M_INV} mst_t;
	mst_t        ms;
	logic        m_fin, m_ic, m_dc;                 // the instruction cache, the data cache is to be invalidated
	assign smode    = sr[13];
	assign master   = sr[12];
	assign sfc2     = sfc[2];
	assign dfc2     = dfc[2];
	assign inv_v    = ms == M_REQ;
	assign inv_all  = u.op == OP_SPW || u.imm_b[4]; // all, or a page
	assign inv_addr = ua[31:6];
	assign cm_addr  = ua[31:4];
	assign dc_op    = '{all: u.imm_b[4] && u.imm_b[3], page: u.imm_b[4], push: u.imm_b[5], vic: 1'b0, keep: 1'b0};
	wire logic   m_dce  = ms == M_DC && dc_rdy && !dc_do && !st_busy;
	// An interrupt ends CPUSHA and CPUSHP early (X_AGAIN; the instruction cache is left alone then), and after RTE they start again, where the data
	// cache has stopped.  So that they end under any stream of interrupts, whatever its handlers store: after LAPS times past the last
	// set none ends them (each time at least one block of every line is written, of four).  cut_m is the lowest mask of those that have not been finished: a handler's own CPUSH does not count as their end
	localparam logic [2:0] LAPS = 3'd5;
	logic  [2:0] cut_m;
	logic  [2:0] laps;
	wire logic   base   = sr[10:8] <= cut_m;
	assign dc_int = irq && laps != LAPS;
	wire logic   m_cut  = dc_cut || (m_ic && u.imm_b[5] && u.imm_b[4] && dc_int);   // (the data cache is done, but the instruction cache would take 128 clocks)
	assign m_fin    = (ms == M_ST && !st_busy && !m_ic && !m_dc) || (m_dce && (!m_ic || m_cut)) || (ms == M_INV && inv_done);
	always_ff @(posedge clk) begin
		if (m_dce) begin
			if (base) cut_m <= m_cut ? sr[10:8] : 3'd7;
			if (!m_cut) begin if (base) laps <= 3'd0; end
			else if (dc_wrap) laps <= laps + 3'd1;
		end
		if (rst) begin cut_m <= 3'd7; laps <= 3'd0; end
	end
	// PCR ($808, doc/ISA.md C11): the 68080's identity, second pipe enabled (ESS, only stored).  Closed it is no register:
	// what reads or writes it is refused here, for the key is data
	localparam logic [31:0] PCR_KEY = 32'h0440_0101;
	logic        pcr_open, pcr_ess, pcr_no;         // pcr_no: the uop in the unit is refused
	wire logic   pcr_on  = PCR_M == 2 || pcr_open;
	wire logic   pcr_wr  = X080_ON && u1 && ct_v && u.op == OP_SPW && u.imm_b == 8'h18;
	wire logic   pcr_key = PCR_M == 1 && ua == PCR_KEY;
	always_ff @(posedge clk) begin
		if (go) pcr_no <= X080_ON && x.un == U_CT && x.op == OP_SPR && x.imm[7:0] == 8'h18 && !pcr_on;
		if (pcr_wr) begin
			if (pcr_on || pcr_key) pcr_ess <= ua[0];
			if (pcr_key) pcr_open <= 1'b1;
			pcr_no <= !(pcr_on || pcr_key);
		end
		// the RESET instruction too: after a reboot by software the operating system has to find a 68040 again
		if (m_fin && u.op == OP_MISC && u.cond == 4'd1) pcr_open <= 1'b0;
		if (rst) begin pcr_open <= 1'b0; pcr_ess <= 1'b1; pcr_no <= 1'b0; end
	end
	assign ffmt = ua[15:12];
	assign fbad = ffmt > 4'd3 && ffmt != 4'd7;
	always_comb begin
		case (u.op == OP_SRLOG ? u.cond[1:0] : 2'd3)
			2'd0:    sr_n = {sr, 3'd0, ccr} & ua[15:0];
			2'd1:    sr_n = {sr, 3'd0, ccr} | ua[15:0];
			2'd2:    sr_n = {sr, 3'd0, ccr} ^ ua[15:0];
			default: sr_n = ua[15:0];
		endcase
		sr_n = sr_n & (X080_ON ? 16'hFF1F : 16'hF71F);     // bit 11: the 68080's Apollo bit, only stored
		case (u.imm)
			8'h00:   spr = {29'd0, sfc};
			8'h01:   spr = {29'd0, dfc};
			8'h02:   spr = cacr;
			8'h04, 8'h05, 8'h06, 8'h07: spr = tt[u.imm[1:0]];
			8'h11:   spr = vbr;
			8'h20:   spr = {16'd0, sr, 3'd0, ccr};
			8'h21:   spr = {27'd0, ccr};
			8'h18:   spr = {PCR_KEY[31:1], pcr_ess};
			8'h1C, 8'h1D: spr = acc[u.imm[0]][39:8];          // it is cleared
			default: spr = 32'd0;
		endcase
		if (u.sz != SZ_L) spr[31:16] = ub[31:16];
		if (u.sz == SZ_B) spr[15:8]  = ub[15:8];
		if (u.op == OP_RTEF)  spr = ffmt[3:1] == 3'd0 ? 32'd8 : ffmt[2] ? 32'd60 : 32'd12;
		if (u.op == OP_RTE)   spr = ub;
	end
	always_ff @(posedge clk) begin
		case (ms)
			M_IDLE:  if (u1 && ct_v && (u.op == OP_MISC || (u.op == OP_SPW && u.imm_b[7:1] != 7'h0E))) ms <= M_ST;     // (an accumulator: by `c`)
			M_ST:    if (!st_busy) ms <= m_dc ? M_DC : m_ic ? M_REQ : M_IDLE;
			M_DC:    if (m_dce) ms <= m_ic && !m_cut ? M_REQ : M_IDLE;
			M_REQ:   if (inv_rdy) ms <= M_INV;
			default: if (inv_done) ms <= M_IDLE;
		endcase
		if (u1) begin
			m_ic <= u.op == OP_SPW ? (u.imm_b == 8'h02 && cacr[15] && !ua[15]) || u.imm_b[7:1] == 7'h02 : u.cond == 4'd3 && u.imm_b[7];
			m_dc <= u.op == OP_MISC && u.cond == 4'd3 && u.imm_b[6];
		end
		dc_do <= ms == M_ST && !st_busy && m_dc;
		if (u1 && ct_v && u.op == OP_SPW) case (u.imm_b)
			8'h00:   sfc  <= ua[2:0];
			8'h01:   dfc  <= ua[2:0];
			8'h02:   cacr <= ua & 32'h8000_8000;
			8'h04, 8'h05, 8'h06, 8'h07: tt[u.imm_b[1:0]] <= ua & 32'hFFFF_E364;
			8'h11:   vbr  <= ua;
			default: ;
		endcase
		if (u1 && ct_v && u.op == OP_RTEF) fmt1 <= ffmt == 4'd1;
		if ((srs && c == 3'd4) || (stop && m_fin && !we_v)) sr <= sr_n[15:8];
		if (sr_we) sr <= sr_d;
		if (rst) begin
			sr <= 8'h27; cacr <= '0; vbr <= '0; ms <= M_IDLE; dc_do <= 1'b0;
			for (int i = 0; i < 4; i++) tt[i][15] <= 1'b0;
		end
	end

	//----------------------------------------------------------------------
	// the result
	//----------------------------------------------------------------------
	assign fin      = c == 3'd1 || md_done || div0 || fp_fin || m_fin;
	assign fin_wait = fin && w && !md_done;
	assign no       = md_done && md_ovf;
	assign dk       = fp_fin ? fp_dk : u.un == U_CM ? cm_dk : (div && (md_ovf || div0)) || pcr_no;
	assign tk       = fp_fin && fp_tk;
	always_comb begin
		case (us)
			S_BCD:   n_res = bcd_res;
			S_DIV:   n_res = md_res;
			S_MUL:   n_res = mu_res;
			S_FP:    n_res = fp_res;
			S_AM:    n_res = am_res;
			S_BF:    n_res = bf_res;
			S_CM:    n_res = cm_res;
			default: n_res = spr;
		endcase
		if (us_sh) n_res = sh_res;                  // the last multiplexer: a shift is the longest way here
	end
	always_ff @(posedge clk) begin
		ux <= '{v: 1'b1, k: X_EXC, vec: 8'd5, fv: 1'b0, fmt: 4'd0, next: 1'b1, keep: 1'b1, addr: fp_x.addr, nost: 1'b0};
		if (fp_fin) ux <= fp_x;
		else if (u.un == U_CT && u.op == OP_RTEF) begin
			ux.v <= fbad || ffmt == 4'd7; ux.vec <= 8'd14; ux.next <= 1'b0;
			if (ffmt == 4'd7) begin ux.k <= X_RTE; ux.fmt <= 4'd7; end
		end
		else if (pcr_no)                          begin ux.vec <= sr[13] ? 8'd4 : 8'd8; ux.next <= 1'b0; end
		else if (u.un == U_CT && u.op == OP_RTE)  begin ux.v <= fmt1; ux.k <= X_RTE; end
		else if (m_dce && m_cut)                  ux.k <= X_AGAIN;
		else if (m_fin)                           begin ux.v <= u.op == OP_MISC && (u.cond == 4'd1 || u.cond == 4'd2); ux.k <= u.cond[0] ? X_RESET : X_STOP; end
		else if (u.un == U_CM)                    begin ux.v <= cm_trap; ux.vec <= 8'd6; end
		else if (!div0)                           ux.v <= 1'b0;
		if (rst || !fin) ux.v <= 1'b0;
		u_res <= n_res;
		case (us)
			S_BCD:   begin u_fl <= sl_fl; u_fm <= shift ? 5'b10011 : 5'b11111; end
			S_DIV:   begin u_fl <= md_fl; u_fm <= md_fm; end
			S_MUL:   begin u_fl <= mu_fl; u_fm <= mu_fm; end
			S_FP:    begin u_fl <= '0;    u_fm <= '0; end
			S_AM:    begin u_fl <= '0;    u_fm <= '0; end
			S_BF:    begin u_fl <= {1'b0, bf_fl}; u_fm <= 5'b01111; end
			S_CM:    begin u_fl <= cm_fl; u_fm <= 5'b01111; end
			default: begin u_fl <= sr_n[4:0]; u_fm <= {5{srs || u.op == OP_MISC}}; end
		endcase
	end
`ifndef SYNTHESIS
	always_ff @(posedge clk) if (!rst) begin
		if (u1 && fp_v && u.un != U_FP) begin $display("FAIL: units: a uop while another is under way"); $finish; end
		for (int k = 0; k < 3; k++) if (l_new && x.n == 3'(k + 1) && lv[k+1]) begin $display("FAIL: units: two late results at once"); $finish; end
		if ((fin && lv[1]) || (l_new && x.n < N_SH)) begin $display("FAIL: units: a late result while a unit that blocks ends"); $finish; end
	end
`endif
endmodule
`default_nettype wire
