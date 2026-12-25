// SPDX-License-Identifier: GPL-2.0-only
// DC1 to DC3 and the store buffer (doc/MEMORY.md sections 2 and 3): DC_KB Kbytes, 4 ways, 64-byte lines,
// write-through (copyback, DTT and CACR: T020).
//
//   DC1  tag and data RAMs take the address; the access is compared with every older store that is not in the RAMs
//   DC2  tag compare; the store to forward from is chosen, its data read
//   DC3  way select, byte alignment
//
// The data RAM is two banks of 32 bits with their own addresses, so every access of up to 4 bytes inside a line is one
// read.  An access that crosses a line, a miss, a noncachable load, an overlap that cannot be forwarded and a full store
// buffer are `slow`: the group is killed in WB (kill && !redir), this module does what is missing, and the group is
// issued again.  What was read outside the RAMs waits in the hold register, which only that group uses.  So nothing
// reaches the bus for a group that is not the oldest, and a noncachable load reads the bus exactly once.
//
//   miss             the line is filled, again              (the bus unit takes every store in the buffer first)
//   noncachable load (and a miss without DE)
//                    single reads into the hold register, again                             (the same)
//   line crossing    a pass over the second line (`part`: address + 4) that notes its bytes and its way, then the access;
//                    in front of all that a noncachable load reads its bytes of the first line: addresses go up on the bus
//   overlap          again at once: by then the store is in the store buffer, or gone
//   buffer full      again when at most one store is left
`default_nettype none
module ap68080_dcache
	import ap68040_pkg::*;
	import ap68080_pkg::ag_t, ap68080_pkg::acc_t;
#(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter int DC_KB = ap68080_pkg::DC_KB,
	parameter int SB_N  = ap68080_pkg::SB_N       // a power of two
)(
	input  wire logic                  clk, rst,
	input  wire logic                  de,         // a miss fills a line (CACR.DE); lines that are there serve and take stores without it
	input  wire logic                  inv,        // empty it: a pulse, with nothing under way here
	output logic                       rdy,        // ... done
	// DC1
	input  wire logic                  d1_v,
	input  wire ag_t                   d1,
	input  wire logic                  d1_cach,    // valid in DC2: the address d1.ea of the clock before may be cached
	// DC3: load data comes from a store's result (ap68080_exec.sv)
	output logic                       ld_ex, ld_wb,
	output logic                       wb_slot,
	output logic [31:0]                ld_q,       // EX
	// EX
	input  wire logic                  ex_w,       // the group stays in EX
	output logic                       ex_rd,
	output logic                       ex_slow, ex_st, ex_slot,
	output logic [31:0]                ex_ea,
	output logic  [1:0]                ex_size,
	// WB
	input  wire logic                  kill, redir,
	input  wire logic                  st_push,
	input  wire logic [PIPES-1:0][31:0] wb_res,
	// issue
	output logic                       go, part_next, solo,
	// bus unit: write (taken when dw_rdy), read (level until dr_done)
	output logic                       dw_v,
	output acc_t                       dw,
	output logic [31:0]                dw_data,    // lanes 0-3, the same on lanes 4-7
	input  wire logic                  dw_rdy,
	output logic                       dr_v, dr_fill,
	output acc_t                       dr,
	input  wire logic                  dr_beat,
	input  wire logic  [3:0]           dr_word,    // fill: long word of the line
	input  wire logic  [0:7]           dr_be,      // single: lanes
	input  wire logic [31:0]           dr_data,
	input  wire logic                  dr_done, dr_err
);
	localparam int WAYS = 4;
	localparam int IW = $clog2(DC_KB * 1024 / WAYS / 64);      // set index
	localparam int TW = 26 - IW;                                // tag
	localparam int SW = $clog2(SB_N);
	typedef enum logic [2:0] {C_NONE, C_FULL, C_CROSS, C_READ, C_CONF, C_MISS} cause_t;

	//----------------------------------------------------------------------
	// DC1: lanes, and the compare with older stores
	//----------------------------------------------------------------------
	typedef struct packed {
		logic        rd, wr, sxw, slot, part, hold, nofw;
		logic  [1:0] size;
		logic [31:0] ea;
		acc_t        a;                       // ln, ie, io repeat ea
		logic        xline;                  // crosses into the next line
	} mp_t;
	logic v2, v3, ve;
	mp_t  m1, m2, m3, me, mw;
	always_comb begin
		logic [2:0] n;                        // bytes - 1
		logic [3:0] top;                      // lane of the last byte, unwrapped
		n     = d1.size == SZ_B ? 3'd0 : d1.size == SZ_W ? 3'd1 : 3'd3;
		m1.rd = d1.rd; m1.wr = d1.wr; m1.sxw = d1.sxw; m1.slot = d1.slot; m1.part = d1.part; m1.hold = d1.hold;
		m1.nofw = d1.nofw; m1.size = d1.size; m1.ea = d1.ea;
		// in the pass over the second line the address is 4 up: its first byte is lane ea + 4 of the double word before
		top      = {1'b0, d1.ea[2] ^ d1.part, d1.ea[1:0]} + {1'b0, n};
		m1.xline = !d1.part && d1.ea[5:3] == 3'd7 && top[3];
		for (int l = 0; l < 8; l++) begin
			logic lo, hi;
			lo = 4'(l) >= {1'b0, d1.ea[2:0]} && 4'(l) <= top;
			hi = top[3] && 3'(l) <= top[2:0];
			m1.a.be[l] = d1.part ? hi : lo || (hi && !m1.xline);
		end
		m1.a.ln = d1.ea[31:6]; m1.a.io = d1.ea[5:3]; m1.a.ie = d1.ie; m1.a.su = d1.su; m1.a.cach = 1'b0;
	end

	// a load against one older store: any byte the same; every byte there; the same bytes
	typedef struct packed { logic any, all, same; } ov_t;
	function automatic ov_t overlap(input acc_t l, input acc_t s);
		logic ln, e, o;
		logic [0:7] m;
		ln = l.ln == s.ln; e = l.ie == s.ie; o = l.io == s.io;
		m = s.be & {{4{e}}, {4{o}}};
		overlap.any  = ln && |(l.be & m);
		overlap.all  = ln && (l.be & ~m) == '0;
		overlap.same = l.be == s.be;
	endfunction

	// store buffer
	typedef struct packed { acc_t a; logic [WAYS-1:0] way; } se_t;
	se_t  [SB_N-1:0]       sb;
	logic [SB_N-1:0][31:0] sbd;
	logic [SB_N-1:0]       sbv;
	logic [SW-1:0]         sw, sr;
	logic [SW:0]           scnt;
	logic                  push, pop;
	se_t                   push_e;
	logic [31:0]           push_d;

	ov_t             o2, o3, oe, ow;
	ov_t [SB_N-1:0]  os;
	logic [2:0]      pa, pc_;                 // older stores in DC2, DC3, EX: overlap; can be forwarded
	logic [SB_N-1:0] sa, sc;                  // in the store buffer (or going there from WB): overlap; covers
	logic [SW-1:0]   sw2;
	always_comb begin
		o2 = overlap(m1.a, m2.a); o3 = overlap(m1.a, m3.a); oe = overlap(m1.a, me.a); ow = overlap(m1.a, push_e.a);
		for (int i = 0; i < SB_N; i++) os[i] = overlap(m1.a, sb[i].a);
	end
	always_ff @(posedge clk) begin
		pa  <= {ve && me.wr && oe.any, v3 && m3.wr && o3.any, v2 && m2.wr && o2.any};
		pc_ <= {oe.all, o3.all && o3.same && !m1.nofw, o2.all && o2.same && !m1.nofw};
		for (int i = 0; i < SB_N; i++) begin
			sa[i] <= (sbv[i] && os[i].any) || (push && sw == SW'(i) && ow.any);
			sc[i] <= sbv[i] ? os[i].all : ow.all;
		end
	end

	//----------------------------------------------------------------------
	// the RAMs: read in DC1; written by a store leaving the buffer, a fill, the sweep (after reset, and `inv`)
	//----------------------------------------------------------------------
	logic [WAYS-1:0]        vic;              // the way the next fill takes, one-hot, in turn
	logic [WAYS-1:0][1:0][3:0] dwe;           // [way][bank][byte]; bank 0: lanes 0-3, byte 3: the first
	logic [1:0][3:0]        dbe;
	logic [1:0][IW+2:0]     dwa, dra;
	logic [31:0]            dwd;
	logic [WAYS-1:0]        twe;
	logic [IW-1:0]          twa;
	logic [TW:0]            twd;
	logic [WAYS-1:0][1:0][31:0] dq;           // DC3
	logic [WAYS-1:0][TW:0]      tq;           // DC2
	logic [IW:0]            sweep;
	acc_t                   ra_q;             // the access being filled or read
	logic                   ra_part;          // ... by the pass over the second line
	logic                   filling;
	wire logic fbeat = dr_beat && filling;
	always_comb begin
		dra[0] = {m1.a.ln[IW+5:6], m1.a.ie};
		dra[1] = {m1.a.ln[IW+5:6], m1.a.io};
		dwa[0] = fbeat ? {ra_q.ln[IW+5:6], dr_word[3:1]} : {sb[sr].a.ln[IW+5:6], sb[sr].a.ie};
		dwa[1] = fbeat ? {ra_q.ln[IW+5:6], dr_word[3:1]} : {sb[sr].a.ln[IW+5:6], sb[sr].a.io};
		dwd    = fbeat ? dr_data : sbd[sr];
		dbe    = fbeat ? {{4{dr_word[0]}}, {4{!dr_word[0]}}} : {sb[sr].a.be[4:7], sb[sr].a.be[0:3]};
		for (int w = 0; w < WAYS; w++) for (int k = 0; k < 2; k++)
			dwe[w][k] = dbe[k] & {4{fbeat ? vic[w] : pop && sb[sr].way[w]}};
		twe = !sweep[IW] ? '1 : (filling && dr_done) ? vic : '0;
		twa = !sweep[IW] ? sweep[IW-1:0] : ra_q.ln[IW+5:6];
		twd = {sweep[IW] && !dr_err, ra_q.ln[31:IW+6]};
	end
	genvar g, h;
	generate for (g = 0; g < WAYS; g++) begin : g_way
		for (h = 0; h < 2; h++) begin : g_bank
			ap68080_bram #(.AW(IW + 3), .DW(32), .NP(4), .OREG(1)) data (.clk, .we(dwe[g][h]), .wa(dwa[h]), .wd(dwd),
				.ra(dra[h]), .q(dq[g][h]));
		end
		ap68080_bram #(.AW(IW), .DW(TW + 1), .OREG(0)) tag (.clk, .we(twe[g]), .wa(twa), .wd(twd),
			.ra(m1.a.ln[IW+5:6]), .q(tq[g]));
	end endgenerate

	//----------------------------------------------------------------------
	// DC2
	//----------------------------------------------------------------------
	logic [0:7]             hold_be;          // lanes of the hold register that are valid
	logic [0:7][7:0]        hold_d;
	logic                   part_ok;          // the pass over the second line is done; hln, hbe, hway belong to it
	logic [WAYS-1:0]        hit;
	logic [0:7]             need, fbe;
	logic [0:7][7:0]        fd;
	logic                   fw_sb, conf;
	logic [31:0]            fw_d;
	logic [SB_N-1:0]        one;
	logic [2:0]             pf;
	always_comb begin
		for (int w = 0; w < WAYS; w++) hit[w] = d1_cach && tq[w] == {1'b1, m2.a.ln[31:IW+6]};
		need = m2.a.be & ~(m2.hold ? hold_be : '0);
		// the youngest overlapping store
		pf[0] = pa[0]; pf[1] = pa[1] && !pa[0]; pf[2] = pa[2] && pa[1:0] == '0;
		for (int i = 0; i < SB_N; i++) begin
			one[i] = sa[i];
			for (int j = 1; j < SB_N; j++)    // i + j entered later than i: it lies between i and the next free one
				if (sa[SW'(i+j)] && SW'(SW'(i) - sw2) < SW'(SW'(i+j) - sw2)) one[i] = 1'b0;
			if (pa != '0) one[i] = 1'b0;
		end
		fw_sb = pf[2] || |one;
		conf  = |(pf & ~pc_) || |(one & ~sc);
		fw_d  = pf[2] ? push_d : '0;
		for (int i = 0; i < SB_N; i++) if (one[i]) fw_d |= sbd[i];
		for (int l = 0; l < 8; l++) begin
			fbe[l] = fw_sb || !need[l];
			fd[l]  = (m2.hold && hold_be[l]) ? hold_d[l] : fw_sb ? fw_d[8*(3-l%4) +: 8] : 8'd0;
		end
	end

	//----------------------------------------------------------------------
	// DC3
	//----------------------------------------------------------------------
	logic [0:7][WAYS-1:0]   hs;               // way select per lane, zero for a lane that is forwarded
	logic [0:7][7:0]        fd3, lane;
	logic [3:0][2:0]        ls;               // lane of each byte of the operand, bit 0 = the last byte
	logic [WAYS-1:0]        way3, waye, wayw;
	logic                   miss3, l1, l2, full;
	cause_t                 c3, ce, cw;
	logic [31:0]            r;
	always_comb begin
		for (int l = 0; l < 8; l++) begin
			lane[l] = fd3[l];
			for (int w = 0; w < WAYS; w++) if (hs[l][w]) lane[l] |= dq[w][l/4][8*(3-l%4) +: 8];
		end
		for (int p = 0; p < 4; p++) r[8*p +: 8] = lane[ls[p]];
		if (m3.size == SZ_B) r[15:8]  = 8'd0;
		if (m3.size != SZ_L) r[31:16] = m3.sxw ? {16{r[15]}} : 16'd0;
	end
	assign ld_ex   = l1;
	assign ld_wb   = l2;
	assign wb_slot = mw.slot;

	always_ff @(posedge clk) begin
		if (rst || kill) begin
			v2 <= 1'b0; v3 <= 1'b0; ve <= 1'b0;
		end
		else begin
			v2 <= d1_v && (d1.rd || d1.wr); v3 <= v2;
			if (!ex_w) ve <= v3;
		end
		m2 <= m1; m3 <= m2; mw <= me;
		if (!ex_w) me <= m3;
		m3.a.cach <= d1_cach;
		sw2 <= sw + SW'(push);                // the free entry after the ones compared in DC1
		// DC2 -> DC3
		for (int l = 0; l < 8; l++) hs[l] <= fbe[l] ? '0 : hit;
		fd3   <= fd;
		way3  <= hit;
		miss3 <= m2.rd && need != '0 && !fw_sb && pf == '0 && hit == '0;
		l1 <= m2.rd && pf[0]; l2 <= m2.rd && pf[1];
		for (int p = 0; p < 4; p++)
			ls[p] <= m2.ea[2:0] + (m2.size == SZ_B ? 3'd0 : m2.size == SZ_W ? 3'd1 : 3'd3) - 3'(p);
		c3 <= m2.xline && !(m2.hold && part_ok) ? C_CROSS :
		      !m2.rd || need == '0             ? C_NONE  :
		      !d1_cach                         ? C_READ  :
		      conf                             ? C_CONF  : C_NONE;
		// DC3 -> EX
		ld_q <= r;
		if (!ex_w) begin
			waye <= way3;
			ce   <= c3 == C_NONE && miss3 ? (de ? C_MISS : C_READ) : c3;
		end
		// EX -> WB
		wayw <= waye;
		cw   <= ce == C_NONE && full ? C_FULL : ce;
	end

	//----------------------------------------------------------------------
	// EX: can the group complete?
	//----------------------------------------------------------------------
	assign full    = me.wr && !me.part && scnt + (SW+1)'(push) >= (SW+1)'(me.xline ? SB_N - 1 : SB_N);
	assign ex_slow = ve && (me.part || ce != C_NONE || full);
	assign ex_st   = ve && me.wr;
	assign ex_rd   = ve && me.rd;
	assign ex_slot = me.slot;
	assign ex_ea   = me.ea;
	assign ex_size = me.size;

	//----------------------------------------------------------------------
	// WB: a store enters the buffer (one that crosses lines in two clocks: it runs alone)
	//----------------------------------------------------------------------
	logic        push2;
	acc_t        ha;                          // second line of the crossing access
	logic [WAYS-1:0] hway;
	logic [31:0] rot, rot_q;
	always_comb begin
		logic [31:0] d;
		logic  [1:0] k;                       // lane (mod 4) of the first byte
		d = wb_res[PIPES > 1 && mw.slot ? PIPES-1 : 0];
		k = mw.ea[1:0] + (mw.size == SZ_B ? 2'd1 : mw.size == SZ_W ? 2'd2 : 2'd0);     // left-aligned operand: turn right by
		case (k)
			2'd0:    rot = d;
			2'd1:    rot = {d[7:0], d[31:8]};
			2'd2:    rot = {d[15:0], d[31:16]};
			default: rot = {d[23:0], d[31:24]};
		endcase
		push   = st_push || push2;
		push_e = push2 ? {ha, hway} : {mw.a, wayw};
		push_d = push2 ? rot_q : rot;
	end
	assign pop     = dw_v && dw_rdy;
	assign dw_v    = scnt != '0;
	assign dw      = sb[sr].a;
	assign dw_data = sbd[sr];
	always_ff @(posedge clk) begin
		rot_q <= rot;
		if (rst) begin
			push2 <= 1'b0; sw <= '0; sr <= '0; scnt <= '0; sbv <= '0;
		end
		else begin
			push2 <= st_push && mw.xline;
			if (push) begin sw <= sw + 1'b1; sbv[sw] <= 1'b1; end
			if (pop)  begin sr <= sr + 1'b1; sbv[sr] <= 1'b0; end
			scnt <= scnt + (SW+1)'(push) - (SW+1)'(pop);
		end
		if (push) begin sb[sw] <= push_e; sbd[sw] <= push_d; end
	end

	//----------------------------------------------------------------------
	// what a killed group waits for
	//----------------------------------------------------------------------
	typedef enum logic [1:0] {W_SWEEP, W_GO, W_FULL, W_BUS} st_t;
	st_t  st;
	wire logic replay = kill && !redir;
	assign solo    = part_ok;
	assign rdy     = sweep[IW];
	assign dr_v    = st == W_BUS;
	assign dr_fill = filling;
	assign dr      = ra_q;
	always_ff @(posedge clk) begin
		if (rst) begin
			st <= W_SWEEP; sweep <= '0; go <= 1'b0; part_next <= 1'b0; part_ok <= 1'b0; hold_be <= '0;
			vic <= WAYS'(1); filling <= 1'b0;
		end
		else begin
			if (inv) sweep <= '0;
			else if (!sweep[IW]) sweep <= sweep + 1'b1;
			case (st)
				W_SWEEP: if (sweep[IW]) begin st <= W_GO; go <= 1'b1; end
				W_FULL:  if (scnt <= (SW+1)'(1)) begin st <= W_GO; go <= 1'b1; end
				W_BUS:   if (dr_done) begin
					st <= W_GO; go <= 1'b1;
					filling <= 1'b0;
					if (filling) vic <= {vic[WAYS-2:0], vic[WAYS-1]};
					else begin
						hold_be <= hold_be | ra_q.be;
						if (ra_part) begin part_next <= 1'b0; part_ok <= 1'b1; end
					end
				end
				default: ;
			endcase
			if (replay) begin
				if (!mw.hold) begin hold_be <= '0; part_ok <= 1'b0; part_next <= 1'b0; end
				case (cw)
					C_NONE: begin             // the pass over the second line has what it needs
						part_next <= 1'b0; part_ok <= 1'b1;
						if (mw.rd) hold_be <= (mw.hold ? hold_be : '0) | mw.a.be;
					end
					C_CROSS: begin
						part_next <= 1'b1;
						if (mw.rd && !mw.a.cach) begin st <= W_BUS; go <= 1'b0; end
					end
					C_FULL:  begin st <= W_FULL;  go <= 1'b0; end
					C_READ:  begin st <= W_BUS;  go <= 1'b0; end
					C_MISS:  begin st <= W_BUS;  go <= 1'b0; filling <= 1'b1; end
					default: ;                // C_CONF
				endcase
			end
		end
		if (replay) begin ra_q <= mw.a; ra_part <= mw.part; end
		if (v3 && m3.part) begin ha <= m3.a; hway <= way3; end
		for (int l = 0; l < 8; l++)
			if (v3 && m3.part && m3.a.be[l])                 hold_d[l] <= lane[l];
			else if (dr_beat && !filling && dr_be[l])        hold_d[l] <= dr_data[8*(3-l%4) +: 8];
	end
endmodule
`default_nettype wire
