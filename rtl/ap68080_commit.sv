// SPDX-License-Identifier: GPL-2.0-or-later
// WB: a group commits here, or everything from it on is killed; and everything that is not the next instruction starts
// here: exceptions, trace, interrupts, STOP, RESET (doc/ARCHITECTURE.md sections 3 and 6).
//
// kill is a register: it is high in the clock its cause is in WB.  Without redir the group has not committed and is issued
// again.  With redir the window is emptied, and uops offered in that clock are dropped:
//   jump   the cause (a wrongly predicted branch) commits, the front end continues at `target`
//   att    the state machine below takes over.  The front end stays empty (`hold`) until the last uop of a routine jumps
//
// att comes with the last clock of a group that commits, if
//   - it ends an instruction and x_any is set (a register): an interrupt above the mask, T1 or T0 in force, a trace that is due, a
//     store into code, a chipset write into code: then there may be nothing to do but to fetch again
//   - it brings an exception of its own, or is STOP, RESET or the RTE of a throwaway frame or an access error's
// and for the oldest uop with an exception from the front end (`bad`), one whose access is forbidden or had a bus error (ex_flt), and an
// instruction that could not be fetched (fe_v): these do not commit.
//
//   S_RUN    the clock of att (X): cause, address, base of the next PC into registers
//   S_NEXT   X+1: the PC to stack, once the units have written the results of what has committed, and the instruction cache has
//            dropped the lines that were stored into
//   S_PICK   X+2: what comes first of the instruction's exception, RESET, trace, a store's bus error, interrupt, STOP, nothing
//            (UM table 8-4); SR
//   S_FRAME  X+3 on: the routine starts (ap68080_issue.sv); T8 vector's address, T9 PC, T10 old SR, T11 address, T12 format word,
//            T13 SSW are written as address register updates; an access error: also T7 WB1S and T0 to T3 (PD0 = WB1D, to PD3)
//   S_BUSY, S_RST   RESET: the data cache writes its dirty lines, the bus unit finishes, then nresetout is low
//
// Two slots.  Slot 1 commits only if slot 0 does, and has no effect (`cut`) when something comes between the two: a wrong prediction of
// slot 0, a trace, a store of slot 0 into code, an access error of slot 1.  Slot 0 commits then, and slot 1's instruction is fetched
// again: it is in slot 0 after that.  All but the first are an `att` without an exception, whose next PC is slot 1's.  An access of
// slot 1 that is cut has not reached the bus, but for the read whose bus error is the reason.
//
// A late branch (ex_t.lb, slot 1's) is resolved in WB, in `v`'s clock.  If its prediction was wrong (`lmis`) the group in EX has no effect, and
// the redirect is in the next clock.  With x_any set it is cut off: so an `att` never meets one.
//
// CPUSHA and CPUSHP can be ended early by an interrupt (X_AGAIN, from ap68080_units.sv).  They have not been done then: no trace,
// and the PC to stack is their own.  A store that waits for the data cache's push (ex_ag) ends in the same way.  If the request has gone by S_PICK, the instruction is fetched again at once.
//
// So nothing is recognised in two places, and an interrupt waits for one thing only: the end of the instruction (its routine's
// last uop, if that was an exception: then it comes before the handler's first instruction).
//
// Access errors.  A load or a fetch never commits, and its instruction starts again from its beginning after RTE; the one thing that
// must be put back is the (An)+ or -(An) of an earlier uop (un_*).  A store commits before its bus error is known: the error is an
// exception of the next boundary, with that PC (ap68080_werr.sv); a load that has waited for that store must not see the
// old memory, so it ends there too (we_ld).  The core halts (UM 8.1.3) on an error in the routine of an access
// error, an address error or the reset, or in the fetch of the handler's first instruction: such a routine ends here (vx), after its
// last store is done.
`default_nettype none
module ap68080_commit
	import ap68080_pkg::*;
	import ap68040_upkg::UA_EXC_FMT0, ap68040_upkg::UA_EXC_FMT2, ap68040_upkg::UA_EXC_FMT7, ap68040_upkg::UA_EXC_IRQ, ap68040_upkg::UA_EXC_IRQM;
	import ap68040_upkg::UA_EXC_RESUME, ap68040_upkg::UA_RTE, ap68040_upkg::UA_RTE7;
#(
	parameter int PIPES = ap68080_pkg::PIPES
)(
	input  wire logic                          clk, rst,
	// EX
	input  wire logic      [PIPES-1:0]         ex_v,
	input  wire logic      [PIPES-1:0]         ex_d_v,
	input  wire logic      [PIPES-1:0][4:0]    ex_d_reg,
	input  wire logic                          ex_upd_v,
	input  wire logic [4:0]                    ex_upd_reg,
	input  wire logic [31:0]                   ex_upd_val,
	input  wire logic      [PIPES-1:0]         ex_mis,
	input  wire logic      [PIPES-1:0][31:0]   ex_tgt,
	input  wire logic                          ex_w,        // not the last clock of the group in EX
	input  wire logic                          ex_rejd,     // the units want the group again; late in the clock, and it has no store and no exception
	input  wire logic                          ex_taken,
	input  wire logic                          ex_slow,     // the memory access cannot complete now
	input  wire logic                          ex_flt,      // ... and never will: an access error; its address and SSW are there in WB
	input  wire logic                          ex_ag,       // ... no error: an interrupt comes before this instruction (X_AGAIN)
	input  wire logic      [31:0]              wb_ea,
	input  wire logic      [11:0]              wb_ssw,
	input  wire logic                          fe_v,        // the next instruction cannot be fetched, and nothing is left in front of it
	input  wire logic      [31:1]              fe_pc, fe_fa,
	input  wire logic                          st_busy,     // stores are on their way
	input  wire logic                          we_v, we_st, we_push, we_over,      // ap68080_werr.sv
	input  wire logic      [31:0]              we_fa, we_data,
	input  wire logic      [9:0]               we_ssw,
	output logic                               we_pop, we_frz,      // frz: no store may begin, the newest entry stays the newest
	output logic                               we_ld,               // a load that has waited for the stores does not commit: ex_flt
	input  wire logic                          ex_st, ex_slot,
	input  wire logic                          ex_lb, w_lb, w_tk, w_wrong,
	input  wire logic                          ex_last, ex_u, ex_trap, ex_chk,
	input  wire logic      [PIPES-1:0]         ex_odd,
	input  wire uexc_t                         ux,          // with ex_u
	input  wire logic      [PIPES-1:0][31:0]   wb_res,
	input  wire logic      [4:0]               ccr,
	// the oldest group: in WB, or waiting with an exception
	input  wire bside_t                        cp_bs,
	input  wire logic                          cp_bs1,
	input  wire logic      [31:0]              cp_pc0,
	input  wire logic      [31:0]              cp_pc,
	input  wire logic      [3:0]               cp_ilen,
	input  wire logic      [7:0]               cp_exc,
	input  wire logic                          cp_t0,
	input  wire logic                          bad,
	// WB
	output logic                               kill, redir, jump, hold,
	output logic      [31:0]                   target,
	output bres_t                              res,         // to the fetch unit
	output logic                               commit, commit_f,      // ... and its flags count for ccr_arch
	output logic                               cut,         // EX: slot 0 commits without slot 1, for another reason than a wrong prediction
	output logic                               st_push,     // the group's store goes into the store buffer
	input  wire logic                          ex_code,     // ... and may be one into code that is cached or on its way: its line is
	output logic                               st_code,     // invalidated, and what follows the instruction is fetched again after that
	input  wire logic                          xi_busy,     // ... under way
	input  wire logic                          refetch,     // the chipset has written into code that may be on its way, until redir
	input  wire logic                          flushed,     // RESET: the data cache is empty
	output logic                               ccr_load,
	output logic      [4:0]                    ccr_arch,
	input  wire logic      [4:0]               l_arch, l_f, // these flags come from a unit now, late
	input  wire logic                          u_late,      // a late result is still to come
	// register file: result per slot above the address-register update, so the result wins
	output logic      [PIPES:0]                rf_we,
	output logic      [PIPES:0][4:0]           rf_wa,
	output logic      [PIPES:0][31:0]          rf_wd,
	// exceptions
	input  wire logic      [2:0]               ipl_n,       // one register behind the pins, at least
	input  wire logic                          ipl_v20,     // ... and with ipl_n: its level 4 goes to vector 20
	output logic                               x_irq,       // an interrupt above the mask waits
	input  wire logic      [15:8]              sr,
	input  wire logic      [31:0]              vbr,
	output logic                               sr_we,
	output logic      [15:8]                   sr_d,
	output logic                               x_v,         // to ap68080_issue: a routine and its instruction
	output logic      [9:0]                    x_rt,
	output logic      [31:0]                   x_rpc,
	output logic                               quiet, nresetout,
	input  wire logic                          idle,
	output logic                               halted,      // a double fault, or something the core cannot do yet
	output logic      [31:0]                   x_ipc        // the instruction it was
`ifndef SYNTHESIS
	,
	input  wire logic [4:0]                    ccr_s0,
	input  wire logic [31:0]                   ex_ea,
	input  wire logic [1:0]                    ex_size,
	input  wire logic      [PIPES-1:0][31:0]   cp_pcs,
	input  wire logic      [PIPES-1:0][15:0]   cp_opw,
	input  wire logic      [PIPES-1:0]         cp_fused, cp_last,
	output ap68080_pkg::commit_t [1:0]         cmt
`endif
);
	logic [PIPES-1:0] v, d_v;
	logic [PIPES-1:0][4:0] d_reg;
	logic upd_v, st, taken;
	logic drop1;                                 // slot 1 was behind a wrongly predicted branch: ccr has its flags
	logic [4:0]  upd_reg;
	logic [31:0] upd_val;
	logic        was;                            // this kill is a late branch's
	logic        att, mis;                       // this kill is for the state machine; the target is not the predicted one
	logic        x_any, t_we, we_stp;
	logic        cs;                             // this instruction has stored into code
	logic [4:0]  t_reg;
	logic [31:0] t_val;
	logic        trc;                            // a trace may be due at the next boundary
	wire logic mis0   = ex_mis[0];
	wire logic two    = PIPES > 1 && ex_v[PIPES-1];
	wire logic lbw    = PIPES > 1 && v[PIPES-1] && w_lb;
	wire logic lmis   = PIPES > 1 && v[PIPES-1] && w_wrong;
	assign     cut    = two && (trc || (ex_lb && x_any) || (ex_slot ? ex_flt : ex_code));
	wire logic only0  = two && (cut || mis0);
	wire logic no_acc = only0 && ex_slot;                                     // the access is slot 1's
	wire logic flt    = ex_v[0] && ex_flt && !(two && ex_slot);
	wire logic replay = ex_slow && !flt && !no_acc;
	wire logic done   = !rst && !kill && !lmis && ex_v[0] && !ex_w && (!ex_slow || no_acc);          // the group commits
	wire logic uxv    = ex_u && ux.v;
	wire logic odd1   = two && !only0 && ex_odd[PIPES-1];
	wire logic odd    = ex_odd[0] || odd1;
	wire logic odd_a  = PIPES > 1 && ex_slot ? odd1 : ex_odd[0];              // ... in the slot with the address
	wire logic mis_n  = mis0 || (two && !cut && ex_mis[PIPES-1]);
	if (PIPES > 1) begin : g_drop
		always_ff @(posedge clk) drop1 <= mis0 && two;
	end
	else begin : g_nodrop
		assign drop1 = 1'b0;
	end
	always_ff @(posedge clk) begin
		kill   <= !rst && !kill && (lmis || bad || fe || (ex_v[0] && (ex_slow || (!ex_w && (|(ex_v & ex_mis) || ((x_any || ex_code) && ex_last) || uxv || ex_trap || odd)))));
		att    <= (!rst && !kill && !lmis && (bad || fe || flt)) || (done && (((x_any || ex_code) && ex_last) || uxv || ex_trap || odd || cut));
		redir  <= !replay || lmis;
		was    <= lmis;
		mis    <= ex_v[0] && mis_n;
		taken  <= ex_taken;
		if (!lmis) target <= two && !mis0 ? ex_tgt[PIPES-1] : ex_tgt[0];
		for (int p = 0; p < PIPES; p++) begin
			v[p]     <= !rst && !kill && !lmis && ex_v[p] && !ex_w && !replay && !flt && !(p > 0 && only0);
			d_v[p]   <= ex_d_v[p];
			d_reg[p] <= ex_d_reg[p];
		end
		// the access belongs to ex_slot.  A jump to an odd address leaves the stack pointer and pushes nothing; the FPU
		// may take its store back
		st    <= done && ex_st && !odd_a && !(ex_u && ux.nost) && !no_acc;
		st_code <= done && ex_code;
		upd_v <= (done && ex_upd_v && !odd_a && !(uxv && ux.k == X_EXC && !ux.keep) && !no_acc) || t_we;
		upd_reg <= t_we ? t_reg : ex_upd_reg;
		upd_val <= t_we ? t_val : ex_upd_val;
		if (ex_rejd && !kill) begin                            // (nothing is in EX while t_we is set)
			kill <= !rst; redir <= 1'b0; att <= 1'b0; v <= '0; upd_v <= 1'b0;
		end
		ccr_load <= kill || rst;
		if (rst) ccr_arch <= '0;
		else begin
			if (commit_f && !we_stp) ccr_arch <= ccr;       // also of a uop that redirects: MOVE to SR writes the flags
			for (int f = 0; f < 5; f++) if (l_arch[f]) ccr_arch[f] <= l_f[f];
		end
	end
	assign commit   = v[0];
	assign commit_f = v[0] && !drop1;
	// the address register that a uop before the last one has stepped: its value before that
	logic        l_last, un_v, x_un;
	logic  [4:0] un_r;
	logic [31:0] un_d;
	always_ff @(posedge clk) begin
		l_last <= ex_last;
		if (rst || (kill && redir) || (v[0] && l_last)) un_v <= 1'b0;
		else if (v[0] && upd_v && upd_reg < ap68040_pkg::R_T0 && rtn == R_NONE) begin
			un_v <= 1'b1; un_r <= upd_reg;
			un_d <= wb_ea + (upd_val[2:0] != wb_ea[2:0] ? 32'd0 : wb_ssw[6] ? 32'd2 : !wb_ssw[5] ? 32'd4 : upd_reg >= ap68040_pkg::R_USP ? 32'd2 : 32'd1);
		end
	end
	assign jump    = kill && redir && !att;
	wire logic res_t = lbw ? w_tk : taken, res_m = lbw ? w_wrong : mis;
	assign res     = '{v: (PIPES > 1 && cp_bs1 ? v[PIPES-1] : v[0]) && cp_bs.v, kind: cp_bs.kind, taken: res_t, known: cp_bs.known, way: cp_bs.way,
	                   retarget: cp_bs.wrong || (res_m && cp_bs.pred && res_t), last: cp_bs.last,
	                   target: res_m ? target[31:1] : cp_bs.target, tk_r: taken, was: was};
	assign st_push = st;
	always_comb begin
		rf_we[0] = upd_v; rf_wa[0] = upd_reg; rf_wd[0] = upd_val;
		for (int p = 0; p < PIPES; p++) begin
			rf_we[1+p] = v[p] && d_v[p]; rf_wa[1+p] = d_reg[p]; rf_wd[1+p] = wb_res[p];
		end
	end

	//----------------------------------------------------------------------
	// interrupt level: it counts when two samples in a row are the same (the pins do not all change in one clock).  Level 7
	// asks by its edge, at any mask, until it is taken, and like the others by its level (UM 8.2.9).  Every request must stay
	// until then: one that goes away is forgotten.  So nmi is set only while lvl is 7.  From a reset on lvl is 7: pins that
	// show 7 since the reset are no edge.  ipl_v20 is a fourth pin of the level: level and vector are of one sample, so no
	// step between two levels gives a wrong vector
	//----------------------------------------------------------------------
	logic [3:0] ipl_a, ipl_b;
	logic [2:0] lvl;
	logic       v20, nmi, take_irq;
	wire logic  irq = nmi || lvl > sr[10:8];
	always_ff @(posedge clk) begin
		ipl_a <= {ipl_v20, ~ipl_n}; ipl_b <= ipl_a;
		if (ipl_a == ipl_b) begin lvl <= ipl_b[2:0]; v20 <= ipl_b == 4'b1_100; end
		if (ipl_a == ipl_b && ipl_b[2:0] == 3'd7 && lvl != 3'd7) nmi <= 1'b1;
		else if (take_irq || (ipl_a == ipl_b && ipl_b[2:0] != 3'd7)) nmi <= 1'b0;
		if (rst) begin ipl_a <= 4'd7; ipl_b <= 4'd7; lvl <= '1; v20 <= 1'b0; nmi <= 1'b0; end
	end

	//----------------------------------------------------------------------
	// exceptions
	//----------------------------------------------------------------------
	typedef enum logic [2:0] {S_RUN, S_NEXT, S_PICK, S_FRAME, S_BUSY, S_RST, S_HALT} st_t;
	typedef enum logic [2:0] {R_NONE, R_EXC, R_RESET, R_RESUME, R_RTE} rtn_t;
	localparam logic [4:0] R_T8 = ap68040_pkg::R_T0 + 5'd8;
	st_t         sx;
	rtn_t        rtn;                            // the routine in the window; rvec: its vector
	logic  [7:0] rvec;
	logic  [1:0] tb;                             // T1 and T0 as the instructions now under way began with them
	logic        tr;                             // a trace is due behind the exception of the instruction at tr_pc
	logic [31:0] tr_pc;
	// the cause in the clock of att, all registers
	logic        c_bad, c_trap, c_chk, c_odd, c_flt, c_fe, c_ag;
	/* verilator lint_off UNUSEDSIGNAL */        // (keep has done its work in EX)
	uexc_t       c_ux;
	/* verilator lint_on UNUSEDSIGNAL */
	wire logic   c_exc = c_bad || c_trap || c_odd || c_flt || c_fe || (c_ux.v && c_ux.k == X_EXC);
	// ... and what is kept of it
	logic        x_e, x_we, x_ag, x_rst, x_stop, x_rte, x_flow, x_dbl, x_fv;
	logic  [7:0] x_vec, f_vec;
	logic  [3:0] x_fmt, f_fmt;
	logic  [9:0] x_add;
	logic [31:0] x_pc, x_adr, f_adr;
	logic [11:0] x_ssw;
	logic [15:0] osr;
	logic  [3:0] n;
	logic [12:0] rcnt;
	logic        vx, vbad;                       // the last routine is or was one of vector 2 or 3, the first or the reset's; a store of it failed
	logic        fresh;                          // ... and nothing has committed since
	logic        f_st;                           // the frame is a store's
	logic        c_s0, c_cut;                    // the cause is slot 0's, of two; slot 1 is cut off
	wire logic [31:0] c_pc = PIPES > 1 && c_s0 ? cp_pc0 : cp_pc;
	wire logic   fe     = fe_v && !hold;
	wire logic   is_tr  = !x_we && !x_ag && (tr || tb[1] || (tb[0] && x_flow));
	wire logic   is_f2  = x_vec == 8'd3 || x_vec == 8'd5 || x_vec == 8'd6 || x_vec == 8'd7;
	wire logic   direct = c_bad && cp_exc == 8'd3;          // a direct branch to an odd address
	wire logic   jsr    = (c_odd || direct) && cp_bs.jc == JC_JSR;
	wire logic   nest   = c_odd && (rtn == R_EXC || rtn == R_RESET);       // the handler's address is odd
	wire logic   nestf  = c_flt && (rtn == R_EXC || rtn == R_RESET);       // no frame can be written: the PC to stack is still that one
	wire logic   we_ldx = c_flt && we_v && !nestf;          // a store's error is older than this one, or its only reason
	wire logic   dbl    = ((nest || nestf) && (rtn == R_RESET || vx)) || (c_fe && fresh);
	wire logic   follow = c_trap || (c_bad && cp_exc[7:4] == 4'd2) || (c_ux.v && c_ux.k == X_EXC && c_ux.next);   // PC: the next instruction
	wire logic   ag     = (c_ux.v && c_ux.k == X_AGAIN) || c_ag;
	wire logic   own    = c_exc || ag;                      // PC: this instruction's
	assign we_stp   = c_ux.v && c_ux.k == X_STOP && we_v;          // the STOP has done nothing, it comes again after RTE
	assign take_irq = sx == S_PICK && !x_e && !x_rst && !x_rte && !is_tr && !we_v && irq;
	assign we_pop   = sx == S_FRAME && f_st && (we_push ? n >= 4'd7 : n == 4'd10);
	assign we_frz   = we_v && (sx == S_PICK || sx == S_FRAME);
	assign quiet    = sx == S_BUSY || sx == S_RST;
	wire logic   cs_n = !rst && (cs || (done && ex_code)) && !(kill && att);
	always_ff @(posedge clk) begin
		c_bad <= bad; c_trap <= done && ex_trap; c_chk <= ex_chk; c_odd <= done && odd; c_flt <= flt && !ex_ag; c_fe <= fe; c_ag <= flt && ex_ag;
		c_ux  <= ux; c_ux.v <= done && uxv;
		c_s0  <= two && (only0 || flt); c_cut <= only0;
		cs    <= cs_n;
		trc   <= tb != 2'd0 || tr;
		x_irq <= irq;
		x_any <= irq || tb != 2'd0 || tr || cs_n || we_v || vx || (refetch && rtn != R_RESUME);     // (one instruction at least between two)
		x_v   <= 1'b0; sr_we <= 1'b0; t_we <= 1'b0;
		vbad  <= vx && (vbad || we_st);
		we_ld <= we_v && rtn != R_EXC && rtn != R_RESET;
		if (v[0] && rtn == R_NONE) fresh <= 1'b0;
		if (kill && redir) begin
			hold <= att;
			rtn  <= R_NONE;
			if (rtn == R_EXC || rtn == R_RESET) fresh <= rtn == R_RESET || vx;
			if (!att) tb <= sr[15:14];                      // the instruction may have changed SR
		end
		if (kill && att) begin
			sx     <= S_NEXT;
			x_e    <= c_exc && !we_ldx;
			x_we   <= we_ldx || we_stp;
			x_ag   <= ag;
			x_rst  <= c_ux.v && c_ux.k == X_RESET;
			x_stop <= c_ux.v && c_ux.k == X_STOP;
			x_rte  <= c_ux.v && c_ux.k == X_RTE;
			x_flow <= (cp_t0 && !c_cut) || (cp_bs.v && taken) || rtn == R_RTE;
			x_dbl  <= dbl || (c_bad && cp_exc == EXC_MISS);
			x_vec  <= c_flt || c_fe ? 8'd2 : c_bad ? cp_exc : c_odd ? 8'd3 : c_trap ? (c_chk ? 8'd6 : 8'd7) : c_ux.vec;
			x_fv   <= c_flt || c_fe || (c_ux.v && c_ux.fv); x_fmt <= c_flt || c_fe ? 4'd7 : c_ux.fmt;
			x_ssw  <= c_fe ? {9'b0_001_0_00_00, sr[13], 2'b10} : wb_ssw;
			x_ipc  <= c_fe ? {fe_pc, 1'b0} : c_pc;
			x_un   <= (c_flt || c_ag) && un_v;
			x_adr  <= c_fe ? {fe_fa, 1'b0} : c_flt ? wb_ea : c_odd ? {target[31:1], 1'b0} : direct ? {cp_bs.target, 1'b0} : c_ux.v && c_ux.fv ? c_ux.addr : c_pc;
			// the PC to stack: this, and in the next clock x_add
			if (!nestf) x_pc <= nest ? 32'd0 : (!own && mis) || (jsr && !direct) ? target :
			          (!own && cp_bs.v && cp_bs.pred && taken) || (jsr && direct) ? {cp_bs.target, jsr} : c_fe ? {fe_pc, 1'b0} : own ? c_pc : cp_pc;     // (cut: slot 1's)
			x_add  <= nestf || c_fe ? 10'd0 : nest ? {rvec, 2'b00} : own ? follow ? {5'd0, cp_ilen, 1'b0} : !(c_odd || direct) || cp_bs.jc == JC_PC || jsr ? 10'd0 :
			          cp_bs.jc == JC_JMPX ? 10'd6 : 10'd2 : mis || c_cut || (cp_bs.v && cp_bs.pred && taken) ? 10'd0 : {5'd0, cp_ilen, 1'b0};
		end
		case (sx)
			// (a unit still has a result to write: CCR, port 0; what the stores bring must be known before an access or address
			// error's frame, behind it, and before a STOP)
			S_NEXT: if (!u_late && !xi_busy && !(st_busy && (vx || we_v || x_stop || (x_e && x_vec[7:1] == 7'd1)))) begin
				if (x_un) begin t_we <= 1'b1; t_reg <= un_r; t_val <= un_d; end
				x_pc <= x_pc + {22'd0, x_add};
				sx   <= x_dbl || vbad || (vx && we_st) || we_over ? S_HALT : S_PICK;
			end
			S_PICK: begin
				osr   <= {sr, 3'd0, ccr_arch};
				sr_d  <= {2'b00, 1'b1, sr[12:8]};
				x_rpc <= x_ipc;
				f_vec <= x_vec;
				f_fmt <= x_fv ? x_fmt : is_f2 ? 4'd2 : 4'd0;
				f_adr <= x_adr;
				n     <= 4'd0;
				sx    <= S_FRAME;
				vx    <= x_e && x_vec[7:1] == 7'd1;
				f_st  <= 1'b0;
				if (x_e) begin
					rtn   <= R_EXC; sr_we <= 1'b1; tb <= '0;
					x_rt  <= x_fv && x_fmt == 4'd7 ? UA_EXC_FMT7 : (x_fv ? x_fmt != 4'd0 : is_f2) ? UA_EXC_FMT2 : UA_EXC_FMT0;
					// the instruction that trapped is traced behind its exception (T1 only: cputest corpus)
					tr    <= tb[1] && ((x_vec >= 8'd5 && x_vec <= 8'd7) || x_vec == 8'd14 || x_vec[7:4] == 4'd2);
					tr_pc <= x_ipc;
				end
				else if (x_rte) begin rtn <= R_RTE; x_rt <= x_fmt == 4'd7 ? UA_RTE7 : UA_RTE; end
				else if (x_rst) begin sx <= S_BUSY; x_rst <= 1'b0; end
				else begin
					x_rpc <= x_pc;
					if (is_tr) begin
						rtn   <= R_EXC; sr_we <= 1'b1; tb <= '0; tr <= 1'b0;
						x_rt  <= UA_EXC_FMT2;
						f_vec <= 8'd9; f_fmt <= 4'd2; f_adr <= tr ? tr_pc : x_ipc;
					end
					// (its error came in the clock behind S_NEXT: the stores that are left may fail too, before the frame begins)
					else if (we_v && st_busy) begin sx <= S_NEXT; x_add <= '0; x_un <= 1'b0; end
					else if (we_v) begin
						rtn   <= R_EXC; sr_we <= 1'b1; tb <= '0; vx <= 1'b1; f_st <= 1'b1;
						x_rt  <= UA_EXC_FMT7;
						f_vec <= 8'd2; f_fmt <= 4'd7; f_adr <= we_fa; x_ssw <= {2'b00, we_ssw};
						if (x_stop) begin x_pc <= x_ipc; x_rpc <= x_ipc; end
					end
					else if (irq) begin
						rtn   <= R_EXC; sr_we <= 1'b1; tb <= '0;
						x_rt  <= sr[12] ? UA_EXC_IRQM : UA_EXC_IRQ;
						sr_d  <= {4'b0010, sr[11], lvl};
						f_vec <= {4'b0001, !v20, lvl}; f_fmt <= 4'd0;
					end
					else if (x_stop) sx <= S_PICK;
					else begin rtn <= R_RESUME; x_rt <= UA_EXC_RESUME; tb <= '0; end
				end
			end
			S_FRAME: begin
				x_v  <= n == (f_fmt == 4'd7 ? 4'd10 : 4'd0);
				rvec <= f_vec;
				t_we <= 1'b1;
				t_reg <= n < 4'd6 ? R_T8 + {1'b0, n} : n == 4'd6 ? R_T8 - 5'd1 : ap68040_pkg::R_T0 + 5'd10 - {1'b0, n};
				case (n)
					4'd0:    t_val <= vbr + {22'd0, f_vec, 2'b00};
					4'd1:    t_val <= x_pc;
					4'd2:    t_val <= {16'd0, osr};
					4'd3:    t_val <= f_adr;
					4'd4:    t_val <= {16'd0, f_fmt, 2'b00, f_vec, 2'b00};
					4'd5:    t_val <= {20'd0, x_ssw};
					4'd6:    t_val <= f_st && !we_push ? {24'd0, 1'b1, x_ssw[6:0]} : 32'd0;
					default: t_val <= we_data;                  // (no store's: the user's manual leaves PD0 to PD3 undefined)
				endcase
				n <= n + 1'b1;
				if (n == (f_fmt == 4'd7 ? 4'd10 : 4'd4)) sx <= S_RUN;
			end
			S_BUSY: if (idle && flushed) begin sx <= S_RST; nresetout <= 1'b0; rcnt <= 13'(512 * 4); end
			S_RST: begin
				rcnt <= rcnt - 1'b1;
				if (rcnt == 13'd1) begin sx <= S_PICK; nresetout <= 1'b1; end
			end
			S_HALT: halted <= 1'b1;
			default: ;
		endcase
		if (rst) begin
			sx <= S_RUN; rtn <= R_RESET; vx <= 1'b0; vbad <= 1'b0; fresh <= 1'b0; hold <= 1'b0; tb <= '0; tr <= 1'b0; x_any <= 1'b0; x_irq <= 1'b0;
			x_v <= 1'b0; sr_we <= 1'b0; t_we <= 1'b0; nresetout <= 1'b1; halted <= 1'b0;
		end
	end

`ifndef SYNTHESIS
	logic [31:0] s_ea; logic [1:0] s_sz; logic s_slot;
	always_ff @(posedge clk) if (ex_rejd && !kill && !rst && (ex_st || ex_code || ex_u || ex_trap || two || t_we)) begin
		$display("FAIL: commit: a uop with a store or an exception is rejected late"); $finish;
	end
	always_ff @(posedge clk) if (!rst && ((lbw && kill) || (lmis && ex_v[0] && (ex_u || ex_w)))) begin
		$display("FAIL: commit: a late branch in WB with a kill, or a unit behind it"); $finish;
	end
	always_ff @(posedge clk) begin s_ea <= ex_ea; s_sz <= ex_size; s_slot <= ex_slot; end
	always_comb begin
		cmt = '0;
		for (int p = 0; p < PIPES; p++) begin
			cmt[p].valid = v[p] && rtn != R_RESUME && !we_stp && !ag; cmt[p].pc = cp_pcs[p]; cmt[p].opw = cp_opw[p]; cmt[p].fused = cp_fused[p];
			// an exception's routine belongs to the instruction, and a throwaway frame's RTE goes on
			cmt[p].last = cp_last[p] && !(kill && att && p == (v[PIPES-1] ? PIPES-1 : 0) && (c_exc ? !dbl : c_ux.v && c_ux.k == X_RTE));
			cmt[p].exc = rtn == R_EXC; cmt[p].vec = dbl ? 8'd2 : rvec;
			cmt[p].reg_we = v[p] && d_v[p]; cmt[p].rnum = {1'b0, d_reg[p]}; cmt[p].val = 128'(wb_res[p]);
			cmt[p].sr = {sr, 3'd0, p == 0 ? ccr_s0 : ccr};
			if (32'(s_slot) == p) begin
				cmt[p].upd_we = upd_v; cmt[p].upd_reg = {1'b0, upd_reg}; cmt[p].upd_val = upd_val;
				cmt[p].store = st; cmt[p].st_addr = s_ea; cmt[p].st_size = {1'b0, s_sz}; cmt[p].st_be = '1; cmt[p].st_data = 128'(wb_res[p]);      // (a wide one: ap68080_backend.sv)
			end
		end
	end
`endif
endmodule
`default_nettype wire
