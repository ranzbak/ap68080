// SPDX-License-Identifier: GPL-2.0-only
// RR and AG: the replay window, the wait for address operands, the address add (doc/ARCHITECTURE.md section 3).
//
// Micro-operations enter a window of QD groups and leave it only when they have committed.  Behind RR nothing ever
// waits: a group that cannot complete (cache miss, full store buffer, ...) reaches WB, is killed there with everything
// younger, and is issued again from the window when `go` returns.  So the only wait in the back end is RR's own.
//
// Base and index are read here; an address register changed by an update ((An)+, -(An), LEA) that has not committed is
// in the front file, marked in `spec`.  A kill clears the marks: the register file has the committed values.
`default_nettype none
module ap68080_agen
	import ap68040_pkg::*;
	import ap68080_pkg::ex_t, ap68080_pkg::ag_t;
#(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter int QD    = 16
)(
	input  wire logic                          clk, rst,
	input  wire logic              [PIPES-1:0] in_v,        // slot 0 first
	input  wire ap68080_pkg::uop_t [PIPES-1:0] in_uop,
	output logic                               in_rdy,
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
	// AG: to EX's pipeline; DC1: address
	output logic      [PIPES-1:0]              ag_v,
	output ex_t       [PIPES-1:0]              ag_x,
	output logic                               d1_v,
	output ag_t                                d1
`ifndef SYNTHESIS
	,
	output logic      [PIPES-1:0][31:0]        cp_pc,       // the oldest group's, for the commit port
	output logic      [PIPES-1:0][15:0]        cp_opw,
	output logic      [PIPES-1:0]              cp_fused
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
	} adr_t;
	typedef struct packed {
		logic [PIPES-1:0]       v;
		adr_t                   a;
		ex_t  [PIPES-1:0]       x;
		logic [PIPES-1:0][31:0] pc;
		logic [PIPES-1:0][3:0]  ilen;
	} grp_t;

	//----------------------------------------------------------------------
	// a group as it enters
	//----------------------------------------------------------------------
	grp_t in_g;
	uop_t [PIPES-1:0] iu;
	uop_t im;
	logic islot;
	always_comb begin
		for (int p = 0; p < PIPES; p++) iu[p] = in_uop[p].u;
		islot = PIPES > 1 && in_v[PIPES-1] && (iu[PIPES-1].ag || iu[PIPES-1].upd_v);
		im    = islot ? iu[PIPES-1] : iu[0];
		in_g.v = in_v;
		in_g.a = '{base_v: im.base_v, idx_v: im.idx_v, idx_l: im.idx_l, pinc: im.pinc, upd_v: im.upd_v,
		           rd: im.mem[0], wr: im.mem[1], sxw: im.a_sxw && im.a_src == OS_MEM, slot: islot,
		           nofw: !(im.msz == SZ_L || im.msz == im.sz || (im.a_sxw && im.a_src == OS_MEM)),
		           base: im.base, idx: im.idx, upd_reg: im.upd_reg, scale: im.scale, msz: im.msz,
		           disp: im.pinc ? 32'd0 : im.disp, amt: im.upd_amt};
		for (int p = 0; p < PIPES; p++) begin
			in_g.x[p] = '{op: iu[p].op, sz: iu[p].sz, cond: iu[p].cond, ccr_we: iu[p].ccr_we,
			              a_src: iu[p].a_src, a_reg: iu[p].a_reg, a_sxw: iu[p].a_sxw, a_upd: iu[p].a_upd,
			              b_src: iu[p].b_src, b_reg: iu[p].b_reg, b_upd: iu[p].b_upd,
			              imm: iu[p].imm, imm_b: iu[p].imm_b, d_v: iu[p].d_v, d_reg: iu[p].d_reg,
			              br: iu[p].br, pred: iu[p].pred, alt: iu[p].target};
			in_g.pc[p]   = iu[p].pc;
			in_g.ilen[p] = iu[p].ilen;
		end
	end

	//----------------------------------------------------------------------
	// the window, and RR's register in front of it
	//----------------------------------------------------------------------
	logic [QA:0] wp, rp, cp, wp_n, cp_n;
	logic        in_fire, rr_go, rr_take, rr_hold;
	logic        rr_v;
	grp_t        rr, win_q;
	logic        first, alone;               // the next group to leave RR was replayed; it runs alone
	assign in_fire = in_v[0] && in_rdy && !(kill && redir);
	assign rr_go   = rr_v && go && !rr_hold && !alone && !kill;
	assign rr_take = !rr_v || rr_go;
	ap68080_lutram #(.AW(QA), .DW($bits(grp_t))) win (.clk, .we(in_fire), .wa(wp[QA-1:0]), .wd(in_g),
		.ra(rp[QA-1:0]), .q(win_q));
	assign wp_n = wp + (QA+1)'(in_fire);
	assign cp_n = (kill && redir) ? wp : cp + (QA+1)'(commit);
	always_ff @(posedge clk) begin
		if (rst) begin
			wp <= '0; rp <= '0; cp <= '0;
			rr_v <= 1'b0; first <= 1'b0; alone <= 1'b0; in_rdy <= 1'b0;
		end
		else begin
			wp <= wp_n;
			cp <= cp_n;
			in_rdy <= (QA+1)'(wp_n - cp_n) != (QA+1)'(QD);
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
			if (kill || commit) alone <= 1'b0;
			else if (rr_go && first) alone <= solo;
		end
		if (rr_take) rr <= rp != wp ? win_q : in_g;
	end

	//----------------------------------------------------------------------
	// RR: registers still to be written by EX, and where base and index come from
	//----------------------------------------------------------------------
	localparam logic [1:0] F_OWN = 2'd0, F_UPD = 2'd1, F_WB0 = 2'd2, F_WB1 = 2'd3;
	logic [4:0][PIPES-1:0]      pv;          // AG, DC1, DC2, DC3, EX: writes a register from EX ...
	logic [4:0][PIPES-1:0][4:0] pr;          // ... this one
	logic [31:0]      spec;
	logic [1:0][4:0]  rrn;
	logic [1:0]       rrv;
	logic [1:0][31:0] front, rrd;
	logic [1:0][1:0]  rrs;
	logic             ag_upd_v;
	logic [4:0]       ag_upd_reg;
	assign rrn = {rr.a.idx, rr.a.base};
	assign rrv = {rr.a.idx_v, rr.a.base_v};
	assign ra  = rrn;
	genvar g;
	generate for (g = 0; g < 2; g++) begin : g_front
		ap68080_lutram #(.AW(5), .DW(32)) ff (.clk, .we(d1_v && d1.upd_v), .wa(d1.upd_reg), .wd(d1.upd_val),
			.ra(rrn[g]), .q(front[g]));
	end endgenerate
	always_comb begin
		rr_hold = 1'b0;
		for (int k = 0; k < 2; k++) begin
			for (int s = 0; s < 4; s++) for (int p = 0; p < PIPES; p++)
				if (rrv[k] && pv[s][p] && pr[s][p] == rrn[k]) rr_hold = 1'b1;
			rrs[k] = F_OWN;
			if (rrv[k]) begin
				if (spec[rrn[k]]) begin
					if (ag_upd_v && ag_upd_reg == rrn[k]) rrs[k] = F_UPD;
				end
				else for (int p = 0; p < PIPES; p++)
					if (pv[4][p] && pr[4][p] == rrn[k]) rrs[k] = p == 0 ? F_WB0 : F_WB1;
			end
			rrd[k] = !rrv[k] ? 32'd0 : !spec[rrn[k]] ? rd[k] :
			         (d1_v && d1.upd_v && d1.upd_reg == rrn[k]) ? d1.upd_val : front[k];
		end
	end
	wire logic [31:0] disp4 = rr.a.disp + 32'd4;

	//----------------------------------------------------------------------
	// AG
	//----------------------------------------------------------------------
	logic [1:0][31:0] ag_o;
	logic [1:0][1:0]  ag_s;
	logic [31:0]      ag_disp, ag_udisp;
	logic  [5:0]      ag_de;
	logic  [1:0]      ag_scale;
	logic             ag_idx_l;
	ag_t              ag;                    // all but the sums
	function automatic logic [31:0] fwd(input logic [1:0] s, input logic [31:0] own, input logic [31:0] upd,
	                                    input logic [PIPES-1:0][31:0] res);
		case (s)
			F_OWN:   fwd = own;
			F_UPD:   fwd = upd;
			F_WB0:   fwd = res[0];
			default: fwd = res[PIPES-1];
		endcase
	endfunction
	logic [31:0] b, i, si, ea, upd;
	logic  [5:0] e4;
	always_comb begin
		b   = fwd(ag_s[0], ag_o[0], d1.upd_val, wb_res);
		i   = fwd(ag_s[1], ag_o[1], d1.upd_val, wb_res);
		si  = {ag_idx_l ? i[31:16] : {16{i[15]}}, i[15:0]} << ag_scale;
		ea  = b + si + ag_disp;
		upd = b + si + ag_udisp;
		e4  = b[5:0] + si[5:0] + ag_de;
	end
	always_ff @(posedge clk) begin
		if (rst || kill) begin
			ag_v <= '0; ag_upd_v <= 1'b0; d1_v <= 1'b0; pv <= '0; spec <= '0;
		end
		else begin
			ag_v     <= rr_go ? rr.v : '0;
			ag_upd_v <= rr_go && rr.a.upd_v;
			d1_v     <= ag_v[0];
			pv       <= {pv[3:0], {PIPES{1'b0}}};
			for (int p = 0; p < PIPES; p++) pv[0][p] <= rr_go && rr.v[p] && rr.x[p].d_v;
			if (rr_go) begin
				if (rr.a.upd_v) spec[rr.a.upd_reg] <= 1'b1;
				for (int p = 0; p < PIPES; p++) if (rr.v[p] && rr.x[p].d_v) spec[rr.x[p].d_reg] <= 1'b0;
			end
		end
		pr <= {pr[3:0], {(5*PIPES){1'b0}}};
		for (int p = 0; p < PIPES; p++) pr[0][p] <= rr.x[p].d_reg;
		ag_x <= rr.x;
		for (int p = 0; p < PIPES; p++)
			if (rr.x[p].br == BR_COND && rr.x[p].pred) ag_x[p].alt <= rr.pc[p] + {27'd0, rr.ilen[p], 1'b0};
		ag_o <= rrd; ag_s <= rrs;
		ag_scale <= rr.a.scale; ag_idx_l <= rr.a.idx_l;
		ag_disp  <= (first && part_next) ? disp4 : rr.a.disp;
		ag_de    <= disp4[5:0];
		ag_udisp <= rr.a.pinc ? {{24{rr.a.amt[7]}}, rr.a.amt} : rr.a.disp;
		ag_upd_reg <= rr.a.upd_reg;
		ag <= '{ea: '0, ie: '0, size: rr.a.msz, rd: rr.a.rd, wr: rr.a.wr, sxw: rr.a.sxw, nofw: rr.a.nofw, slot: rr.a.slot,
		        part: first && part_next, hold: first, upd_v: rr.a.upd_v, upd_reg: rr.a.upd_reg, upd_val: '0};
		d1 <= ag; d1.ea <= ea; d1.ie <= e4[5:3]; d1.upd_val <= upd;
	end

`ifndef SYNTHESIS
	logic [PIPES-1:0][48:0] sim [QD];
	always_ff @(posedge clk) if (in_fire) for (int p = 0; p < PIPES; p++)
		sim[wp[QA-1:0]][p] <= {|in_uop[p].fuse_kind, in_uop[p].opw, iu[p].pc};
	always_comb for (int p = 0; p < PIPES; p++) {cp_fused[p], cp_opw[p], cp_pc[p]} = sim[cp[QA-1:0]][p];
`endif
endmodule
`default_nettype wire
