// SPDX-License-Identifier: GPL-2.0-or-later
// DC1 to EX of the slots: operand read in DC3, one ALU per slot, flags, branch resolution.
//
// Operands a and b are read in DC3, three clocks before the write back of the group in front of the one in EX: every
// older result is then in the register file, on its write ports, or in EX.  So EX has one forwarding source per slot,
// the result of the clock before, beside the operand register and the load data.
// An address-register update of the group in EX is known since AG and goes into the operand register in DC3.
// EXG (`swp`) is a MOVE of a whose b goes the way of such an update from here on: to register a_reg.
//
// A uop of a unit (one slot only) stays in EX while `ex_w`: nothing is behind it (ap68080_agen.sv).  In its last clock
// the unit's result stands in for both operands and the uop is a MOVE, or a Bcc whose condition is the unit's.
// With one slot the result has slot 1's input of the operand multiplexers; with two it goes into the operand registers instead of `u_res`.
//
// An FBcc that does not wait (n = 0) is a Bcc whose condition the FPU has, in the same clock.  For that a compare reads its FP registers in DC2 and
// DC3, FPn first, by the port of the stores; no uop that uses it can come right behind a compare.
//
// Slot 1's Bcc on flags of slot 0 (ex_t.lb) is no branch here: `w_wrong`, in WB, looks at the CCR.
//
// A uop with a late result passes EX like one that writes nothing.  Per flag the CCR knows which one owes it: `owe`, and `owt`,
// the clock (modulo 8) in which that uop was here.  A younger writer of the flag ends that; so does the late value.
`default_nettype none
module ap68080_exec
	import ap68040_pkg::*;
	import ap68080_pkg::ex_t, ap68080_pkg::ee_t, ap68080_pkg::ag_t, ap68080_pkg::late_t, ap68080_pkg::U_FP;
#(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter bit PAIR_V = ap68080_pkg::PAIR_V,
	parameter int LSW   = ap68080_pkg::LSW
)(
	input  wire logic                          clk, rst, kill,
	input  wire logic      [PIPES-1:0]         ag_v,
	input  wire ex_t       [PIPES-1:0]         ag_x,
	input  wire ag_t                           d1,
	// register file, DC3: {b, a} per slot
	output logic      [PIPES-1:0][1:0][4:0]    ra,
	output logic      [PIPES-1:0][1:0]         rfv,         // not the register, but one of the words that the file's multiplexer
	output logic      [PIPES-1:0][1:0][2:0]    rfs,         // has beside it: result of slot 0, 1 in WB, ex_upd_val, n_res (RF_*)
	input  wire logic [PIPES-1:0][1:0][31:0]   rd,
	// data cache: load data at the start of EX; or DC3: the load takes the data of the store in EX (ld_ex) or in WB
	input  wire logic [31:0]                   ld_q,
	input  wire logic                          ld_ex, ld_wb, st_ex_slot, st_wb_slot,
	input  wire logic [31:0]                   ex_ea,
	// units
	output logic                               ex_w,        // EX holds a unit's uop, and this is not its last clock
	output logic                               ex_first,    // the first clock of the uop in EX
	output ee_t                                ux,
	output logic      [31:0]                   ua, ub,
	input  wire logic                          u_fin, u_dk, u_tk,
	input  wire logic [31:0]                   u_res,
	input  wire logic [31:0]                   n_res,       // used with two slots only
	input  wire logic [4:0]                    u_fl, u_fm,
	input  wire late_t                         lw,          // a late result: its value is in u_res
	input  wire logic                          ln_v,        // ... in the next clock (used with one slot only)
	input  wire logic [4:0]                    ln_d,
	output logic      [2:0]                    now,         // the tag of a uop that is in EX
	output logic      [5:0]                    wst_ra,      // DC2: an AMMX register to store; LSW=16: WB
	output logic                               wst_pk,      // ... (WB) not the register, but what PACK has left
	output logic      [1:0]                    wst_k,       // ... (WB) what the long word of wb_res is followed by: WS_*
	input  wire logic [63:0]                   wst_rd,      // (LSW=4)
	output logic      [9:0]                    fst_ra,      // ... an FP register: format, register, long word
	input  wire logic [31:0]                   fst_rd,
	input  wire logic [31:0]                   fst_r2,      // ... LSW=16: a double's second long word; and that of the store in WB
	output logic      [31:0]                   wst_f2,
	output logic      [4:0]                    fst_rn,      // DC3: this one, for the CHK of its store
	output logic                               ex_fcp,      // EX has an FCMP or FTST
	output logic                               ex_fbc,      // ... an FBcc that does not wait
	input  wire logic                          fbc_tk,      // ... and its condition
	// EX
	output logic      [PIPES-1:0]              ex_v,
	output logic      [PIPES-1:0]              ex_d_v,
	output logic      [PIPES-1:0][4:0]         ex_d_reg,
	output logic                               ex_upd_v,
	output logic      [4:0]                    ex_upd_reg,
	output logic      [31:0]                   ex_upd_val,
	output logic      [PIPES-1:0]              ex_mis,      // the prediction was wrong
	output logic      [PIPES-1:0][31:0]        ex_tgt,      // ... continue here
	output logic                               ex_taken,    // the group's branch
	output logic                               ex_u,        // the last clock of a unit's uop
	output logic                               ex_trap, ex_chk, // CHK, TRAPcc takes its exception; CHK it is
	output logic      [PIPES-1:0]              ex_odd,      // a jump through a register or memory, to an odd address
	output logic                               ex_last,     // the group ends an instruction
	output logic                               ex_lb,       // slot 1's branch is resolved in WB:
	output logic                               w_lb, w_tk, w_wrong,    // ... it is one, taken, and predicted wrongly
	// WB
	output logic      [PIPES-1:0][31:0]        wb_res,
	output logic      [4:0]                    ccr,         // after the group in WB
	input  wire logic                          ccr_load,
	input  wire logic [4:0]                    ccr_arch,
	input  wire logic                          cut,         // slot 1 has no effect (behind a wrong prediction it has none either, without this)
	input  wire logic                          commit,      // ... for ccr_arch
	output logic      [4:0]                    l_arch       // these bits of ccr_arch take their late value
`ifndef SYNTHESIS
	,
	output logic      [4:0]                    ccr_s0,      // after slot 0 of the group in WB
	output ap68080_pkg::late_t                 wl,          // the group in WB: its result is still to come
	output logic      [4:0]                    owe,         // and which flags, from whom
	output logic      [4:0]                    owe_s0,      // ... after slot 0
	output logic      [4:0][2:0]               owt
`endif
);
	logic [PIPES-1:0] v1, v2, v3;
	ex_t  [PIPES-1:0] x1, x2, x3;
	ee_t  [PIPES-1:0] ex_x;
	ap68080_alu_pkg::actl_t [PIPES-1:0] ex_c;    // what the ALU has to do, decoded in DC3
	logic             ex_swp;
	logic [PIPES-1:0] em2, em3, ex_em;           // jump to the effective address, and it is not the predicted one
	wire logic d1_ne = d1.ea != x1[0].alt;       // (`alt` is slot 0's, for the group's branch in either slot)
	typedef struct packed { logic v; logic [4:0] r; logic [31:0] d; } upd_t;
	upd_t u2, u3, ue;
	always_ff @(posedge clk) begin
		if (rst || kill) begin
			v1 <= '0; v2 <= '0; v3 <= '0; ex_v <= '0; ue.v <= 1'b0; ex_w <= 1'b0; ex_first <= 1'b0; ex_u <= 1'b0;
		end
		else begin
			v1 <= ag_v; v2 <= v1; v3 <= v2;
			ex_first <= v3[0]; ex_u <= u_fin;
			if (u_fin) ex_w <= 1'b0;
			else if (!ex_w) begin
				ex_v <= v3; ue.v <= (u3.v || x3[0].swp) && v3[0];
				ex_w <= v3[0] && x3[0].n != 3'd0 && !x3[0].late;
			end
		end
		x1 <= ag_x; x2 <= x1; x3 <= x2;
		if (!ex_w) for (int p = 0; p < PIPES; p++) begin
			ex_c[p] <= p == 0 ? ap68080_alu_pkg::alu_ctl(x3[p].op, x3[p].sz) : ap68080_alu_pkg::alu_slot1(ap68080_alu_pkg::alu_ctl(x3[p].op, x3[p].sz));
			ex_x[p] <= '{op: x3[p].op, sz: x3[p].sz, cond: x3[p].cond, ccr_we: x3[p].late ? 5'd0 : x3[p].ccr_we, imm: x3[p].imm[7:0], imm_b: x3[p].imm_b[7:0],
			             d_v: x3[p].d_v && !x3[p].late, d_reg: x3[p].d_reg, br: x3[p].lb ? BR_NONE : x3[p].br, pred: x3[p].pred, alt: x3[p].alt, fb: x3[p].fb, un: x3[p].un, n: x3[p].n,
			             late: x3[p].late, l_d: x3[p].late && x3[p].d_v, l_we: x3[p].late ? x3[p].ccr_we : 5'd0, v: x3[p].v, last: x3[p].last, lb: x3[p].lb};
		end
		else if (u_fin) begin
			if (ex_x[0].br == BR_COND) begin ex_x[0].op <= OP_BCC; ex_x[0].cond <= {3'd0, !u_tk}; end
			else ex_x[0].op <= OP_MOV;
			ex_c[0] <= ap68080_alu_pkg::alu_ctl(ex_x[0].br == BR_COND ? OP_BCC : OP_MOV, ex_x[0].sz);
			if (u_dk) ex_x[0].d_v <= 1'b0;
		end
		for (int p = 0; p < PIPES; p++) begin
			if (x1[p].br == BR_EA) x2[0].alt <= d1.ea;
			em2[p] <= x1[p].br == BR_EA && d1_ne;
		end
		// the store of an AMMX register is a MOVE of a constant from here on; the low half of D0-D7 is in the register file
		if (x2[0].wst) begin
			x3[0].op <= OP_MOV;
			if (LSW == 4 || x2[0].op == OP_FPU) x3[0].imm <= x2[0].op == OP_FPU ? fst_rd : x2[0].cond == AM_STH ? wst_rd[63:32] : wst_rd[31:0];
			if (LSW == 4) begin x3[0].a_src <= x2[0].op == OP_FPU || x2[0].cond == AM_STH || wst_ra[4:3] != 2'd0 ? OS_IMM : OS_REG; x3[0].a_reg <= x2[0].b_reg; end
			else if (x2[0].op == OP_FPU) x3[0].a_src <= OS_IMM;
		end
		em3 <= em2;
		u2 <= '{v: d1.upd_v, r: d1.upd_reg, d: d1.upd_val};
		u3 <= u2;
		if (!ex_w) begin ex_em <= em3; ue.r <= x3[0].swp ? x3[0].a_reg : u3.r; ue.d <= u3.d; ex_swp <= x3[0].swp; end
	end
	assign ux = ex_x[0];
	// LSW=16: the register is read in WB, so a store may leave RR 2 clocks behind the step that makes its value.  Only its lower half, if that is in D0-D7,
	// comes through EX as the operand of the MOVE.  A double: its first long word comes as with LSW=4, the second one beside it
	generate if (LSW == 16) begin : g_wst
		logic        am3, amx, fp3, fpx;
		logic [2:0][31:0] f2;                    // (no enable: a store does not stay in EX)
		always_ff @(posedge clk) begin
			am3 <= x2[0].wst && x2[0].op == OP_AM; fp3 <= x2[0].wst && x2[0].op == OP_FPU;
			amx <= am3; fpx <= fp3;
			f2  <= {f2[1:0], fst_r2};
			wst_ra <= {ex_x[0].v, ex_x[0].alt[7], ex_x[0].alt[31:28]};
			wst_pk <= ex_x[0].alt[21:17] == 5'h03;
			wst_k  <= amx ? ap68080_pkg::WS_AM : fpx ? ap68080_pkg::WS_FR : ap68080_pkg::WS_FU;
		end
		assign wst_f2 = f2[2];
		wire unused = &{1'b0, wst_rd};
	end
	else begin : g_wst
		assign wst_ra = {1'b0, x2[0].alt[7], x2[0].alt[31:28]};
		assign {wst_pk, wst_k, wst_f2} = '0;
		wire unused = &{1'b0, fst_r2};
	end endgenerate
	logic cp2, cp3;                              // DC2, DC3: a compare
	always_ff @(posedge clk) begin
		cp2 <= v1[0] && x1[0].un == U_FP && x1[0].cond == FC_CHK && x1[0].sz == SZ_W && x1[0].alt[21:19] == 3'b111;
		cp3 <= cp2; ex_fcp <= cp3;
		if (!ex_w) ex_fbc <= x3[0].un == U_FP && x3[0].br == BR_COND && x3[0].n == 3'd0;
	end
	assign fst_ra = {x2[0].alt[28:26], cp3 && !cp2 ? {x3[0].fb.s, x3[0].alt[28:26]} : {x2[0].fb.b, x2[0].alt[25:23]}, x2[0].imm[3:2]};
	assign fst_rn = {x3[0].fb.b, x3[0].alt[25:23]};
`ifndef SYNTHESIS
	always_ff @(posedge clk) if (!rst && !kill && cp3 && v2[0] && x2[0].wst && x2[0].op == OP_FPU && x2[0].imm[3:2] != 2'd3) begin
		$display("FAIL: exec: a store of an FP register right behind a compare"); $finish;
	end
`endif
	always_comb for (int p = 0; p < PIPES; p++) begin ex_d_v[p] = ex_x[p].d_v; ex_d_reg[p] = ex_x[p].d_reg; end
	assign ex_upd_v = ue.v; assign ex_upd_reg = ue.r;

	//----------------------------------------------------------------------
	// DC3: operand registers and the selects of EX
	//----------------------------------------------------------------------
	localparam logic [1:0] S_OWN = 2'd0, S_LD = 2'd1, S_R0 = 2'd2, S_R1 = 2'd3;   // S_R1 with one slot: the unit's result
	logic [PIPES-1:0][1:0][31:0] own, own_q;
	logic [PIPES-1:0][1:0][1:0]  sel, sel_q;
	logic [PIPES-1:0]            sxw_q;
	localparam logic [2:0] RF_WB0 = 3'(PIPES + 2), RF_WB1 = 3'(PIPES + 3), RF_UE = 3'(2 * PIPES + 2), RF_N = 3'(2 * PIPES + 3);
	always_comb for (int p = 0; p < PIPES; p++) ra[p] = {x3[p].b_reg, x3[p].a_reg};
	always_comb for (int p = 0; p < PIPES; p++) for (int k = 0; k < 2; k++) begin
		rfv[p][k] = 1'b1;
		if ((k == 0 ? x3[p].a_src : x3[p].b_src) == OS_MEM) rfs[p][k] = PIPES > 1 && st_wb_slot ? RF_WB1 : RF_WB0;
		else if (PIPES > 1 && ln_v && ln_d == ra[p][k])     rfs[p][k] = RF_N;
		else begin
			rfv[p][k] = ue.v && ue.r == ra[p][k];
			rfs[p][k] = RF_UE;
		end
	end
	always_comb
		for (int p = 0; p < PIPES; p++) begin
			logic [1:0][4:0] rn;
			rn = {x3[p].b_reg, x3[p].a_reg};
			for (int k = 0; k < 2; k++) begin
				logic [1:0] src;
				src = k == 0 ? x3[p].a_src : x3[p].b_src;
				own[p][k] = (k == 0 ? x3[p].a_upd : x3[p].b_upd) ? u3.d : rd[p][k];
				if (k == 0 && x3[p].a_sxw) own[p][k][31:16] = {16{own[p][k][15]}};
				if (src == OS_IMM)  own[p][k] = k == 0 ? x3[p].imm : {{15{x3[p].imm_b[16]}}, x3[p].imm_b};      // (slot 1's b never is)
				if (src == OS_ZERO) own[p][k] = '0;
				sel[p][k] = S_OWN;
				if (src == OS_MEM) begin
					if (ld_ex)       sel[p][k] = PIPES > 1 && st_ex_slot ? S_R1 : S_R0;
					else if (!ld_wb) sel[p][k] = S_LD;
				end
				else if (src == OS_REG && !(k == 0 ? x3[p].a_upd : x3[p].b_upd))
					for (int w = 0; w < PIPES; w++)
						if (ex_v[w] && ex_x[w].d_v && ex_x[w].d_reg == rn[k]) sel[p][k] = w == 0 ? S_R0 : S_R1;
				if (PIPES == 1 && src == OS_REG && ln_v && ln_d == rn[k]) sel[p][k] = S_R1;
			end
		end
	always_ff @(posedge clk) begin
		own_q <= own; sel_q <= u_fin ? {(2*PIPES){PIPES == 1 ? S_R1 : S_OWN}} : sel;
		if (PIPES > 1 && ex_w) own_q[0] <= {2{n_res}};         // (nothing else is on its way)
		for (int p = 0; p < PIPES; p++) sxw_q[p] <= x3[p].a_sxw && !u_fin;
	end

	//----------------------------------------------------------------------
	// EX
	//----------------------------------------------------------------------
	logic [PIPES-1:0][31:0] a, b, res;
	logic [PIPES-1:0][4:0]  fl;
	logic [PIPES-1:0]       cc, taken, tr;
	genvar g;
	generate for (g = 0; g < PIPES; g++) begin : g_slot
		always_comb begin
			case (sel_q[g][0])
				S_OWN:   a[g] = own_q[g][0];
				S_LD:    a[g] = ld_q;
				S_R0:    a[g] = {sxw_q[g] ? {16{wb_res[0][15]}} : wb_res[0][31:16], wb_res[0][15:0]};
				default: a[g] = PIPES == 1 ? {sxw_q[g] ? {16{u_res[15]}} : u_res[31:16], u_res[15:0]} : {sxw_q[g] ? {16{wb_res[PIPES-1][15]}} : wb_res[PIPES-1][31:16], wb_res[PIPES-1][15:0]};
			endcase
			case (sel_q[g][1])
				S_OWN:   b[g] = own_q[g][1];
				S_LD:    b[g] = ld_q;
				S_R0:    b[g] = wb_res[0];
				default: b[g] = PIPES == 1 ? u_res : wb_res[PIPES-1];
			endcase
			taken[g] = ex_x[g].br != BR_COND || (ex_c[g].dec ? !cc[g] && (b[g][15:0] != 16'd0 || (!ex_c[g].wd && b[g][31:16] != 16'd0)) : g == 0 && ex_fbc ? fbc_tk : cc[g]);
			ex_mis[g] = ex_x[g].br != BR_NONE && (taken[g] != ex_x[g].pred || ex_em[g] ||
				(ex_x[g].br == BR_A && a[g] != ex_x[0].alt) || (g == 0 && ex_x[g].br == BR_B && b[g] != ex_x[0].alt));
			ex_odd[g] = (ex_x[g].br == BR_A && a[g][0]) || (g == 0 && ex_x[g].br == BR_B && b[g][0]) || (ex_x[g].br == BR_EA && ex_x[0].alt[0]);
			ex_tgt[g] = ex_x[g].br == BR_A || (PAIR_V && g != 0 && ex_x[g].v) ? a[g] : g == 0 && ex_x[g].br == BR_B ? b[g] : ex_x[0].alt;
		end
		// a DBcc whose condition holds leaves its register alone
		logic [31:0] r;
		assign res[g] = ex_c[g].dec && cc[g] ? b[g] : r;
		ap68080_alu alu (.ac(ex_c[g]), .cond(ex_x[g].cond), .a(a[g]), .b(b[g]), .ea(ex_ea),
			.flags_in(ccr), .res(r), .flags_out(fl[g]), .cc_true(cc[g]), .trap(tr[g]));
	end endgenerate
	assign ex_taken = PIPES > 1 && ex_v[PIPES-1] && (ex_x[PIPES-1].br != BR_NONE || ex_lb) ? taken[PIPES-1] && !cut : taken[0];
	assign ex_upd_val = ex_swp ? b[0] : ue.d;
	assign ua = a[0];
	assign ub = b[0];
	assign ex_trap  = tr[0];
	assign ex_chk   = ex_c[0].fchk;
	assign ex_last  = PIPES > 1 && ex_v[PIPES-1] ? ex_x[PIPES-1].last : ex_x[0].last;
	logic [3:0]      w_cond;
	logic            w_pred;
	assign ex_lb   = ex_x[PIPES-1].lb;
	assign w_tk    = ap68080_alu_pkg::cc(w_cond, ccr[3:0]);
	assign w_wrong = w_lb && w_tk != w_pred;
	always_ff @(posedge clk) begin w_lb <= ex_lb; w_cond <= ex_x[PIPES-1].cond; w_pred <= ex_x[PIPES-1].pred; end
	logic [4:0]      owe_a;                   // the same for the flags that have committed, in ccr_arch
	logic [4:0][2:0] owt_a;
`ifdef SYNTHESIS
	logic [4:0]      owe;
	logic [4:0][2:0] owt;
`endif
	logic [4:0]      s_own, a_own, l_spec;
	logic [4:0][2:0] s_ot, a_ot;
	logic [PIPES-1:0] fv;                    // the slots whose flags count
	always_comb for (int p = 0; p < PIPES; p++) fv[p] = ex_v[p] && !ex_w && !(p > 0 && cut);
	always_comb begin
		s_own = ccr_load ? owe_a : owe; s_ot = ccr_load ? owt_a : owt;
		a_own = commit ? owe : owe_a;   a_ot = commit ? owt : owt_a;
		for (int f = 0; f < 5; f++) begin
			l_spec[f] = lw.v && lw.we[f] && s_own[f] && s_ot[f] == lw.tag;
			l_arch[f] = lw.v && lw.we[f] && a_own[f] && a_ot[f] == lw.tag;
		end
	end
	always_ff @(posedge clk) begin
		wb_res <= res;
		now    <= rst ? 3'd0 : now + 3'd1;
		owe    <= s_own & ~l_spec; owt <= s_ot;
		owe_a  <= a_own & ~l_arch; owt_a <= a_ot;
		if (!ccr_load) for (int p = 0; p < PIPES; p++) for (int f = 0; f < 5; f++) if (fv[p]) begin
			if (ex_x[p].ccr_we[f]) owe[f] <= 1'b0;
			if (ex_x[p].l_we[f]) begin owe[f] <= 1'b1; owt[f] <= now; end
		end
		if (rst) begin owe <= '0; owe_a <= '0; end
		for (int f = 0; f < 5; f++) if (l_spec[f]) ccr[f] <= lw.f[f];
		if (ccr_load) begin                      // the clock after a kill: nothing is in EX
			for (int f = 0; f < 5; f++) if (!l_spec[f]) ccr[f] <= ccr_arch[f];
		end
		else for (int p = 0; p < PIPES; p++) for (int f = 0; f < 5; f++)
			if (fv[p] && ex_x[p].ccr_we[f]) ccr[f] <= ex_u && u_fm[f] ? u_fl[f] : fl[p][f];
	end
`ifndef SYNTHESIS
	always_ff @(posedge clk) owe_s0 <= ((s_own & ~l_spec & ~(ex_x[0].ccr_we & {5{fv[0]}})) | (ex_x[0].l_we & {5{fv[0]}})) & {5{!rst}};
	always_ff @(posedge clk) wl <= '{v: ex_x[0].l_d || ex_x[0].l_we != 5'd0, d_v: ex_x[0].l_d, d: ex_x[0].d_reg, we: ex_x[0].l_we, tag: now, f: 5'd0};
	always_ff @(posedge clk) ccr_s0 <= ((ex_u ? (u_fl & u_fm) | (fl[0] & ~u_fm) : fl[0]) & ex_x[0].ccr_we) | (((ccr & ~l_spec) | (lw.f & l_spec)) & ~ex_x[0].ccr_we);
`endif
endmodule
`default_nettype wire
