// SPDX-License-Identifier: GPL-2.0-only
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
// that long, so nothing has to stop behind it: for uop.n clocks, or until u_fin if the number is not known.
`default_nettype none
module ap68080_agen
	import ap68040_pkg::*;
	import ap68080_pkg::ex_t, ap68080_pkg::ag_t, ap68080_pkg::rt_t, ap68080_pkg::U_FP, ap68080_pkg::N_WAIT;
	import ap68080_pkg::RT_HEAD, ap68080_pkg::RT_TAIL, ap68080_pkg::RT_CAS2;
#(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter int QD    = 16
)(
	input  wire logic                          clk, rst,
	input  wire logic              [PIPES-1:0] in_v,        // slot 0 first
	input  wire ap68080_pkg::uop_t [PIPES-1:0] in_uop,
	output logic                               in_rdy,
	output logic                               in_room,     // ... and for the uops of the next two clocks as well
	output logic                               empty,       // every group has committed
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
	input  wire logic                          mnt,         // nothing is under way: the long word at mnt_a goes through DC1 to DC3
	input  wire logic      [31:2]              mnt_a,
	input  wire logic                          u_fin, u_dk, // a unit's last clock; its uop does not write its register
	input  wire logic      [2:0]               bf_nb,       // rt_t: bytes that hold the bit field; CAS2 found its operands equal
	input  wire logic                          cas2_eq,
	input  wire logic                          smode, sfc2, dfc2,   // FC2 of the accesses; MOVES: of SFC, DFC
	// the oldest group: in the clock it is in WB
	output ap68080_pkg::bside_t                cp_bs,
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
		logic        lk, wi;
	} adr_t;
	typedef struct packed {
		logic [PIPES-1:0]       v;
		logic                   bad;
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
		in_g.bad = iu[0].exc != 8'd0;
		in_g.a = '{base_v: im.base_v, idx_v: im.idx_v, idx_l: im.idx_l, pinc: im.pinc, upd_v: im.upd_v,
		           rd: im.mem[0], wr: im.mem[1], sxw: im.a_sxw && im.a_src == OS_MEM, slot: islot,
		           nofw: !(im.msz == SZ_L || im.msz == im.sz || (im.a_sxw && im.a_src == OS_MEM)) ||
		                 (in_uop[0].un == U_FP && im.a_src != OS_MEM && im.b_src != OS_MEM),
		           base: im.base, idx: im.idx, upd_reg: im.upd_reg, scale: im.scale, msz: im.msz,
		           disp: im.disp, amt: im.upd_amt, rt: in_uop[0].rt, sfc: im.mfc == MFC_SFC, dfc: im.mfc == MFC_DFC, lk: im.mlock, wi: im.mwi};
		for (int p = 0; p < PIPES; p++) begin
			in_g.x[p] = '{op: iu[p].op, sz: iu[p].sz, cond: iu[p].cond, ccr_we: iu[p].ccr_we,
			              a_src: iu[p].a_src, a_reg: iu[p].a_reg, a_sxw: iu[p].a_sxw, a_upd: iu[p].a_upd,
			              b_src: iu[p].b_src, b_reg: iu[p].b_reg, b_upd: iu[p].b_upd,
			              imm: iu[p].imm, imm_b: iu[p].imm_b, d_v: iu[p].d_v, d_reg: iu[p].d_reg,
			              br: iu[p].br, pred: iu[p].pred, alt: iu[p].target, un: in_uop[p].un, n: in_uop[p].n, last: iu[p].last};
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
	logic        blk;                        // the last group is in a unit, or on the way there
	logic  [2:0] bn;
	assign in_fire = in_v[0] && in_rdy && !(kill && redir);
	assign rr_go   = rr_v && go && !rr_hold && !alone && !blk && !kill;
	assign rr_take = !rr_v || rr_go;
	ap68080_lutram #(.AW(QA), .DW($bits(grp_t))) win (.clk, .we(in_fire), .wa(wp[QA-1:0]), .wd(in_g),
		.ra(rp[QA-1:0]), .q(win_q));
	assign wp_n = wp + (QA+1)'(in_fire);
	assign cp_n = (kill && redir) ? wp : cp + (QA+1)'(commit);
	always_ff @(posedge clk) begin
		if (rst) begin
			wp <= '0; rp <= '0; cp <= '0;
			rr_v <= 1'b0; first <= 1'b0; alone <= 1'b0; blk <= 1'b0; bad <= 1'b0; empty <= 1'b0; in_rdy <= 1'b0; in_room <= 1'b0;
		end
		else begin
			wp <= wp_n;
			cp <= cp_n;
			empty   <= wp_n == cp_n;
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
			if (kill || commit) alone <= 1'b0;
			else if (rr_go && first) alone <= solo;
			if (kill || u_fin) blk <= 1'b0;
			else if (rr_go) blk <= rr.x[0].n != 3'd0;
			else if (bn == 3'd1) blk <= 1'b0;
			// an exception from the front end: the uop stops here and is taken once all in front of it have committed
			bad <= rr_v && rr.bad && !kill && (QA+1)'(rp - cp) == (QA+1)'(1);
		end
		if (rr_go) bn <= rr.x[0].n;
		else if (bn != N_WAIT) bn <= bn - 3'd1;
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
		rr_hold = rr.bad;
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
	// the byte behind a bit field's word is at 2, not at 4
	wire logic        tail2 = rr.a.rt == RT_TAIL && bf_nb == 3'd3;
	wire logic        none  = (rr.a.rt == RT_TAIL && bf_nb != 3'd3 && bf_nb != 3'd5) || (rr.a.rt == RT_CAS2 && !cas2_eq);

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
	                                    input logic [PIPES-1:0][31:0] wb);
		case (s)
			F_OWN:   fwd = own;
			F_UPD:   fwd = upd;
			F_WB0:   fwd = wb[0];
			default: fwd = wb[PIPES-1];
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
			// (behind a unit's uop nothing moves up: its entry waits here, not in EX)
			pv       <= {pv[3:0], {PIPES{1'b0}}};
			if (u_fin)    pv <= {pv[0] & {PIPES{!u_dk}}, {(4*PIPES){1'b0}}};
			else if (blk) pv <= {pv[3:1], {PIPES{1'b0}}, pv[0]};
			for (int p = 0; p < PIPES; p++) if (rr_go) pv[0][p] <= rr.v[p] && rr.x[p].d_v;
			if (rr_go) begin
				if (rr.a.upd_v) spec[rr.a.upd_reg] <= 1'b1;
				for (int p = 0; p < PIPES; p++) if (rr.v[p] && rr.x[p].d_v) spec[rr.x[p].d_reg] <= 1'b0;
			end
		end
		pr <= {pr[3:0], pr[0]};
		if (u_fin) pr[4] <= pr[0];
		for (int p = 0; p < PIPES; p++) if (rr_go) pr[0][p] <= rr.x[p].d_reg;
		ag_x <= rr.x;
		for (int p = 0; p < PIPES; p++)
			if (rr.x[p].br == BR_COND && rr.x[p].pred) ag_x[p].alt <= rr.pc[p] + {27'd0, rr.ilen[p], 1'b0};
		ag_o <= rrd; ag_s <= rrs;
		ag_scale <= rr.a.scale; ag_idx_l <= rr.a.idx_l;
		ag_disp  <= (first && part_next) ? disp4 : rr.a.disp ^ {29'd0, {2{tail2}}, 1'b0};
		ag_de    <= disp4[5:0] ^ {2'd0, {3{tail2}}, 1'b0};
		ag_udisp <= rr.a.pinc ? {{24{rr.a.amt[7]}}, rr.a.amt} : rr.a.disp;
		ag_upd_reg <= rr.a.upd_reg;
		ag <= '{ea: '0, ie: '0, size: rr.a.rt != RT_HEAD ? rr.a.msz : bf_nb == 3'd1 ? SZ_B : bf_nb[2] ? SZ_L : SZ_W,
		        rd: rr.a.rd && !none, wr: rr.a.wr && !none, su: rr.a.sfc ? sfc2 : rr.a.dfc ? dfc2 : smode, lk: rr.a.lk, wi: rr.a.wi, sxw: rr.a.sxw, nofw: rr.a.nofw, slot: rr.a.slot,
		        part: first && part_next, hold: first, upd_v: rr.a.upd_v, upd_reg: rr.a.upd_reg, upd_val: '0};
		if (mnt) begin
			ag_o <= '0; ag_s <= '0; ag_disp <= {mnt_a, 2'b00}; ag_de <= {mnt_a[5:2], 2'b00};
			ag.size <= SZ_L; ag.part <= 1'b0; ag.hold <= 1'b0;
		end
		d1 <= ag; d1.ea <= ea; d1.ie <= e4[5:3]; d1.upd_val <= upd;
	end

	//----------------------------------------------------------------------
	// beside the window: what the oldest group's branch tells the fetch unit, its address, and what an exception needs
	//----------------------------------------------------------------------
	logic [$bits(cp_bs)+44:0] sq;
	/* verilator lint_off UNUSEDSIGNAL */
	wire uop_t iy = PIPES > 1 && in_v[PIPES-1] ? iu[PIPES-1] : iu[0];
	/* verilator lint_on UNUSEDSIGNAL */
	ap68080_lutram #(.AW(QA), .DW($bits(cp_bs) + 45)) side (.clk, .we(in_fire), .wa(wp[QA-1:0]),
		.wd({in_uop[0].bs, iy.pc, iy.ilen, iy.exc, iy.t0cof}), .ra(cp_n[QA-1:0]), .q(sq));
	always_ff @(posedge clk) {cp_bs, cp_pc, cp_ilen, cp_exc, cp_t0} <= sq;

`ifndef SYNTHESIS
	logic [PIPES-1:0][49:0] sim [QD];
	always_ff @(posedge clk) if (in_fire) for (int p = 0; p < PIPES; p++)
		sim[wp[QA-1:0]][p] <= {iu[p].last, |in_uop[p].fuse_kind, in_uop[p].opw, iu[p].pc};
	always_comb for (int p = 0; p < PIPES; p++) {cp_last[p], cp_fused[p], cp_opw[p], cp_pcs[p]} = sim[cp[QA-1:0]][p];
`endif
endmodule
`default_nettype wire
