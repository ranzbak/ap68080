// SPDX-License-Identifier: GPL-2.0-only
// DC1 to EX of the slots: operand read in DC3, one ALU per slot, flags, branch resolution.
//
// Operands a and b are read in DC3, three clocks before the write back of the group in front of the one in EX: every
// older result is then in the register file, on its write ports, or in EX.  So EX has one forwarding source per slot,
// the result of the clock before, beside the operand register and the load data.
// An address-register update of the group in EX is known since AG and goes into the operand register in DC3.
//
// A uop of a unit (one slot only) stays in EX while `ex_w`: nothing is behind it (ap68080_agen.sv).  In its last clock
// the unit's result stands in for both operands and the uop is a MOVE, or a Bcc whose condition is the unit's.
`default_nettype none
module ap68080_exec
	import ap68040_pkg::*;
	import ap68080_pkg::ex_t, ap68080_pkg::ee_t, ap68080_pkg::ag_t;
#(
	parameter int PIPES = ap68080_pkg::PIPES
)(
	input  wire logic                          clk, rst, kill,
	input  wire logic      [PIPES-1:0]         ag_v,
	input  wire ex_t       [PIPES-1:0]         ag_x,
	input  wire ag_t                           d1,
	// register file, DC3: {b, a} per slot
	output logic      [PIPES-1:0][1:0][4:0]    ra,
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
	input  wire logic [4:0]                    u_fl, u_fm,
	// EX
	output logic      [PIPES-1:0]              ex_v,
	output logic      [PIPES-1:0]              ex_d_v,
	output logic      [PIPES-1:0][4:0]         ex_d_reg,
	output logic                               ex_upd_v,
	output logic      [4:0]                    ex_upd_reg,
	output logic      [31:0]                   ex_upd_val,
	output logic      [PIPES-1:0]              ex_mis,      // the prediction was wrong
	output logic      [PIPES-1:0][31:0]        ex_tgt,      // ... continue here
	output logic                               ex_taken,    // slot 0
	output logic                               ex_u,        // the last clock of a unit's uop
	output logic                               ex_trap, ex_chk, // CHK, TRAPcc takes its exception; CHK it is
	output logic      [PIPES-1:0]              ex_odd,      // a jump through a register or memory, to an odd address
	output logic                               ex_last,     // the group ends an instruction
	// WB
	output logic      [PIPES-1:0][31:0]        wb_res,
	output logic      [4:0]                    ccr,         // after the group in WB
	input  wire logic                          ccr_load,
	input  wire logic [4:0]                    ccr_arch
`ifndef SYNTHESIS
	,
	output logic      [4:0]                    ccr_s0       // after slot 0 of the group in WB
`endif
);
	logic [PIPES-1:0] v1, v2, v3;
	ex_t  [PIPES-1:0] x1, x2, x3;
	ee_t  [PIPES-1:0] ex_x;
	ap68080_alu_pkg::actl_t [PIPES-1:0] ex_c;    // what the ALU has to do, decoded in DC3
	logic [PIPES-1:0] em2, em3, ex_em;           // jump to the effective address, and it is not the predicted one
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
				ex_v <= v3; ue.v <= u3.v && v3[0];
				ex_w <= PIPES == 1 && v3[0] && x3[0].n != 3'd0;
			end
		end
		x1 <= ag_x; x2 <= x1; x3 <= x2;
		if (!ex_w) for (int p = 0; p < PIPES; p++) begin
			ex_c[p] <= ap68080_alu_pkg::alu_ctl(x3[p].op, x3[p].sz);
			ex_x[p] <= '{op: x3[p].op, sz: x3[p].sz, cond: x3[p].cond, ccr_we: x3[p].ccr_we, imm: x3[p].imm[7:0], imm_b: x3[p].imm_b[7:0],
			             d_v: x3[p].d_v, d_reg: x3[p].d_reg, br: x3[p].br, pred: x3[p].pred, alt: x3[p].alt, un: x3[p].un, n: x3[p].n, last: x3[p].last};
		end
		else if (u_fin) begin
			if (ex_x[0].br == BR_COND) begin ex_x[0].op <= OP_BCC; ex_x[0].cond <= {3'd0, !u_tk}; end
			else ex_x[0].op <= OP_MOV;
			if (ex_x[0].op == OP_MUL) ex_x[0].sz <= SZ_L;
			ex_c[0] <= ap68080_alu_pkg::alu_ctl(ex_x[0].br == BR_COND ? OP_BCC : OP_MOV, ex_x[0].op == OP_MUL ? SZ_L : ex_x[0].sz);
			if (u_dk) ex_x[0].d_v <= 1'b0;
		end
		for (int p = 0; p < PIPES; p++) begin
			if (x1[p].br == BR_EA) x2[p].alt <= d1.ea;
			em2[p] <= x1[p].br == BR_EA && d1.ea != x1[p].alt;
		end
		em3 <= em2;
		u2 <= '{v: d1.upd_v, r: d1.upd_reg, d: d1.upd_val};
		u3 <= u2;
		if (!ex_w) begin ex_em <= em3; ue.r <= u3.r; ue.d <= u3.d; end
	end
	assign ux = ex_x[0];
	always_comb for (int p = 0; p < PIPES; p++) begin ex_d_v[p] = ex_x[p].d_v; ex_d_reg[p] = ex_x[p].d_reg; end
	assign {ex_upd_v, ex_upd_reg, ex_upd_val} = ue;

	//----------------------------------------------------------------------
	// DC3: operand registers and the selects of EX
	//----------------------------------------------------------------------
	localparam logic [1:0] S_OWN = 2'd0, S_LD = 2'd1, S_R0 = 2'd2, S_R1 = 2'd3;   // S_R1 with one slot: the unit's result
	logic [PIPES-1:0][1:0][31:0] own, own_q;
	logic [PIPES-1:0][1:0][1:0]  sel, sel_q;
	logic [PIPES-1:0]            sxw_q;
	always_comb for (int p = 0; p < PIPES; p++) ra[p] = {x3[p].b_reg, x3[p].a_reg};
	always_comb
		for (int p = 0; p < PIPES; p++) begin
			logic [1:0][4:0] rn;
			rn = {x3[p].b_reg, x3[p].a_reg};
			for (int k = 0; k < 2; k++) begin
				logic [1:0] src;
				src = k == 0 ? x3[p].a_src : x3[p].b_src;
				own[p][k] = rd[p][k];
				if (ue.v && ue.r == rn[k])                own[p][k] = ue.d;
				if (k == 0 ? x3[p].a_upd : x3[p].b_upd)      own[p][k] = u3.d;
				if (src == OS_MEM)                           own[p][k] = wb_res[PIPES > 1 && st_wb_slot ? PIPES-1 : 0];
				if (k == 0 && x3[p].a_sxw)                   own[p][k][31:16] = {16{own[p][k][15]}};
				if (src == OS_IMM)  own[p][k] = k == 0 ? x3[p].imm : {{15{x3[p].imm_b[16]}}, x3[p].imm_b};
				if (src == OS_ZERO) own[p][k] = '0;
				sel[p][k] = S_OWN;
				if (src == OS_MEM) begin
					if (ld_ex)       sel[p][k] = PIPES > 1 && st_ex_slot ? S_R1 : S_R0;
					else if (!ld_wb) sel[p][k] = S_LD;
				end
				else if (src == OS_REG && !(k == 0 ? x3[p].a_upd : x3[p].b_upd))
					for (int w = 0; w < PIPES; w++)
						if (ex_v[w] && ex_x[w].d_v && ex_x[w].d_reg == rn[k]) sel[p][k] = w == 0 ? S_R0 : S_R1;
			end
		end
	always_ff @(posedge clk) begin
		own_q <= own; sel_q <= u_fin ? {(2*PIPES){S_R1}} : sel;
		for (int p = 0; p < PIPES; p++) sxw_q[p] <= x3[p].a_sxw;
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
				default: a[g] = PIPES == 1 ? u_res : {sxw_q[g] ? {16{wb_res[PIPES-1][15]}} : wb_res[PIPES-1][31:16], wb_res[PIPES-1][15:0]};
			endcase
			case (sel_q[g][1])
				S_OWN:   b[g] = own_q[g][1];
				S_LD:    b[g] = ld_q;
				S_R0:    b[g] = wb_res[0];
				default: b[g] = PIPES == 1 ? u_res : wb_res[PIPES-1];
			endcase
			taken[g] = ex_x[g].br != BR_COND || (ex_c[g].dec ? !cc[g] && b[g][15:0] != 16'd0 : cc[g]);
			ex_mis[g] = ex_x[g].br != BR_NONE && (taken[g] != ex_x[g].pred || ex_em[g] ||
				(ex_x[g].br == BR_A && a[g] != ex_x[g].alt) || (ex_x[g].br == BR_B && b[g] != ex_x[g].alt));
			ex_odd[g] = (ex_x[g].br == BR_A && a[g][0]) || (ex_x[g].br == BR_B && b[g][0]) || (ex_x[g].br == BR_EA && ex_x[g].alt[0]);
			ex_tgt[g] = ex_x[g].br == BR_A ? a[g] : ex_x[g].br == BR_B ? b[g] : ex_x[g].alt;
		end
		// a DBcc whose condition holds leaves its register alone
		logic [31:0] r;
		assign res[g] = ex_c[g].dec && cc[g] ? b[g] : r;
		ap68080_alu alu (.ac(ex_c[g]), .cond(ex_x[g].cond), .a(a[g]), .b(b[g]), .ea(ex_ea),
			.flags_in(ccr), .res(r), .flags_out(fl[g]), .cc_true(cc[g]), .trap(tr[g]));
	end endgenerate
	assign ex_taken = taken[0];
	assign ua = a[0];
	assign ub = b[0];
	assign ex_trap  = tr[0];
	assign ex_chk   = ex_c[0].fchk;
	assign ex_last  = PIPES > 1 && ex_v[PIPES-1] ? ex_x[PIPES-1].last : ex_x[0].last;
	always_ff @(posedge clk) begin
		wb_res <= res;
		if (ccr_load) ccr <= ccr_arch;           // the clock after a kill: nothing is in EX
		else for (int p = 0; p < PIPES; p++) for (int f = 0; f < 5; f++)
			if (ex_v[p] && !ex_w && ex_x[p].ccr_we[f]) ccr[f] <= ex_u && u_fm[f] ? u_fl[f] : fl[p][f];
	end
`ifndef SYNTHESIS
	always_ff @(posedge clk) ccr_s0 <= ((ex_u ? (u_fl & u_fm) | (fl[0] & ~u_fm) : fl[0]) & ex_x[0].ccr_we) | (ccr & ~ex_x[0].ccr_we);
`endif
endmodule
`default_nettype wire
