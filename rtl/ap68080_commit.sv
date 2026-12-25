// SPDX-License-Identifier: GPL-2.0-only
// WB: a group commits here, or everything from it on is killed (doc/ARCHITECTURE.md sections 3 and 6).
// kill is a register: it is high in the clock its cause is in WB.  With redir the cause (a wrongly predicted branch)
// commits and the front end continues at `target`; uops offered in that clock are dropped.  Without redir the group
// has not committed and is issued again.  Exceptions, interrupts and control registers: T017.
`default_nettype none
module ap68080_commit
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
	input  wire logic                          ex_taken, ex_trap,
	input  wire logic                          ex_slow,     // the memory access cannot complete now
	input  wire logic                          ex_st, ex_slot,
	input  wire logic      [PIPES-1:0][31:0]   wb_res,
	input  wire logic      [4:0]               ccr,
	// WB
	output logic                               kill, redir,
	output logic      [31:0]                   target,
	input  wire ap68080_pkg::bside_t           cp_bs,       // of the group in WB
	output ap68080_pkg::bres_t                 res,         // to the fetch unit
	output logic                               trap,        // CHK, TRAPcc: T017
	output logic                               commit,
	output logic                               st_push,     // the group's store goes into the store buffer
	output logic                               ccr_load,
	output logic      [4:0]                    ccr_arch,
	input  wire logic      [4:0]               l_arch, l_f, // these flags come from a unit now, late
	// register file: result per slot above the address-register update, so the result wins
	output logic      [PIPES:0]                rf_we,
	output logic      [PIPES:0][4:0]           rf_wa,
	output logic      [PIPES:0][31:0]          rf_wd
`ifndef SYNTHESIS
	,
	input  wire logic [4:0]                    ccr_s0,
	input  wire logic [31:0]                   ex_ea,
	input  wire logic [1:0]                    ex_size,
	input  wire logic      [PIPES-1:0][31:0]   cp_pc,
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
	wire logic mis0   = ex_mis[0];
	wire logic replay = ex_slow && !(PIPES > 1 && ex_slot && mis0);
	if (PIPES > 1) begin : g_drop
		always_ff @(posedge clk) drop1 <= mis0 && ex_v[PIPES-1];
	end
	else begin : g_nodrop
		assign drop1 = 1'b0;
	end
	always_ff @(posedge clk) begin
		kill   <= !rst && !kill && ex_v[0] && (ex_slow || (!ex_w && |(ex_v & ex_mis)));
		redir  <= !replay;
		taken  <= ex_taken;
		trap   <= !rst && !kill && ex_v[0] && !ex_slow && !ex_w && ex_trap;
		target <= mis0 ? ex_tgt[0] : ex_tgt[PIPES-1];
		for (int p = 0; p < PIPES; p++) begin
			v[p]     <= !rst && !kill && ex_v[p] && !ex_w && !replay && !(p > 0 && mis0);
			d_v[p]   <= ex_d_v[p];
			d_reg[p] <= ex_d_reg[p];
		end
		// the access belongs to ex_slot
		st    <= !rst && !kill && ex_v[0] && !ex_w && !ex_slow && ex_st    && !(PIPES > 1 && ex_slot && mis0);
		upd_v <= !rst && !kill && ex_v[0] && !ex_w && !ex_slow && ex_upd_v && !(PIPES > 1 && ex_slot && mis0);
		upd_reg <= ex_upd_reg; upd_val <= ex_upd_val;
		ccr_load <= kill || rst;
		if (rst) ccr_arch <= '0;
		else begin
			if (v[0] && !drop1) ccr_arch <= ccr;       // also of a uop that redirects: MOVE to SR writes the flags
			for (int f = 0; f < 5; f++) if (l_arch[f]) ccr_arch[f] <= l_f[f];
		end
	end
	assign commit  = v[0];
	assign res     = '{v: v[0] && cp_bs.v, kind: cp_bs.kind, taken: taken, known: cp_bs.known, way: cp_bs.way,
	                   retarget: cp_bs.wrong || (kill && cp_bs.pred && taken), last: cp_bs.last,
	                   target: kill ? target[31:1] : cp_bs.target};
	assign st_push = st;
	always_comb begin
		rf_we[0] = upd_v; rf_wa[0] = upd_reg; rf_wd[0] = upd_val;
		for (int p = 0; p < PIPES; p++) begin
			rf_we[1+p] = v[p] && d_v[p]; rf_wa[1+p] = d_reg[p]; rf_wd[1+p] = wb_res[p];
		end
	end
`ifndef SYNTHESIS
	logic [31:0] s_ea; logic [1:0] s_sz; logic s_slot;
	always_ff @(posedge clk) begin s_ea <= ex_ea; s_sz <= ex_size; s_slot <= ex_slot; end
	always_comb begin
		cmt = '0;
		for (int p = 0; p < PIPES; p++) begin
			cmt[p].valid = v[p]; cmt[p].pc = cp_pc[p]; cmt[p].opw = cp_opw[p]; cmt[p].fused = cp_fused[p]; cmt[p].last = cp_last[p];
			cmt[p].reg_we = v[p] && d_v[p]; cmt[p].rnum = {1'b0, d_reg[p]}; cmt[p].val = {32'd0, wb_res[p]};
			cmt[p].sr = {11'd0, p == 0 ? ccr_s0 : ccr};
			if (32'(s_slot) == p) begin
				cmt[p].upd_we = upd_v; cmt[p].upd_reg = {1'b0, upd_reg}; cmt[p].upd_val = upd_val;
				cmt[p].store = st; cmt[p].st_addr = s_ea; cmt[p].st_size = s_sz; cmt[p].st_data = {32'd0, wb_res[p]};
			end
		end
	end
`endif
endmodule
`default_nettype wire
