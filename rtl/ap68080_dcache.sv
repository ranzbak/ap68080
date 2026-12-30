// SPDX-License-Identifier: GPL-2.0-only
// DC1 to DC3 and the store buffer (doc/MEMORY.md sections 2 and 3): DC_KB Kbytes, 4 ways, 64-byte lines, write-through or
// copyback with a dirty bit for each 16 bytes.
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
//   miss             the line is filled, again              (every store in the buffer goes first, then the victim's dirty blocks);
//                    a store in copyback mode misses too.  A load goes on when its 16 bytes are in; the rest of the line follows
//   line on its way  again when the 16 bytes are in: loads and write-through stores use what is there (got).  A store in copyback mode
//                    and a noncachable access wait for the whole line: it may still turn out not to be kept
//   noncachable, but the line is here: it is written back if it is dirty, and invalidated, again
//   noncachable load (and a miss without DE)
//                    single reads into the hold register, again                             (the same)
//   line crossing    a pass over the second line (`part`: address + 4) that notes its bytes and its way, then the access;
//                    in front of all that a noncachable load reads its bytes of the first line: addresses go up on the bus
//   overlap          again at once: by then the store is in the store buffer, or gone
//   buffer full      again when at most one store is left
//   no reason here   again at once (rej, rej_d in ap68080_units.sv)
//
// An access that DTT0 or DTT1 forbids is no replay: its group is killed for good (ex_flt, ap68080_commit.sv).  So is one whose read
// had a bus error, when it comes again (aerr); an error in another long word of a line only means that the line is not kept: the
// access that wanted it goes to the bus alone (nofill).  A store has left its instruction when its error comes: ap68080_werr.sv.
//
// An instruction line is fetched from memory, so the dirty blocks of a line in copyback mode go there first (`is`).  The stores that
// wait leave, then the dirty bits of the set are looked at: nearly always there are none.  If there are, issue stops and `ks` looks
// for the line.  A store that commits after that finds the fill under way (ap68080_fetch.sv) and has the line fetched once more.
//
// The lines that CINV, CPUSH, an eviction or the reset name are dealt with one by one (`ks`) while nothing is under way: agen sends
// the addresses through DC1 to DC3 as those of long word loads, so the RAMs, the tag compare and ld_q are the ordinary ones.
//
// CPUSHA and CPUSHP go once round from the set (the line of the page) `rp` and its ways `rm`.  An interrupt ends them (cm_cut) behind the 16 bytes in
// progress, when they have written at least that much or have come to a multiple of 32 sets, or 8 lines of a page (kmay); the next run begins with the way behind that,
// and comes to this set again at its end.  So a run that is not cut has seen everything, and those that are cut do not begin for ever with
// the same lines, which the handler dirties.
//
// EXT_WRITER: a unit reads and writes memory behind this cache.  While it is in use (wt) every store is write-through, and what it writes (ext_stb) is dropped here.  A store
// into its registers is the first sign of it: if memory is not up to date for certain (xok) it is issued again, behind a push of all dirty lines that keeps them (xrun).  So the
// push is done, and every older store is on the port, before the unit gets the first word.  An interrupt ends the push like that of a CPUSHA, and is taken in front of the store
// (ex_ag).  2**EXT_IDLE clocks after the last such store, or after ext_busy, stores are copyback again.
`default_nettype none
module ap68080_dcache
	import ap68040_pkg::*;
	import ap68080_pkg::ag_t, ap68080_pkg::acc_t, ap68080_pkg::dcop_t;
#(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter int DC_KB = ap68080_pkg::DC_KB,
	parameter int SB_N  = ap68080_pkg::SB_N,      // a power of two
	parameter bit EXT_WRITER = ap68080_pkg::EXT_WRITER,
	parameter int EXT_IDLE = ap68080_pkg::EXT_IDLE
)(
	input  wire logic                  clk, rst,
	input  wire logic                  de,         // a miss fills a line (CACR.DE); lines that are there serve and take stores without it
	input  wire logic                  cm,         // do cm_op at cm_addr: a pulse, with nothing under way here
	input  wire dcop_t                 cm_op,
	input  wire logic [31:4]           cm_addr,
	output logic                       rdy,        // ... done; the last write may still be on the bus
	input  wire logic                  cm_int,     // an interrupt waits: CPUSHA and CPUSHP end behind the 16 bytes in progress ...
	output logic                       cm_cut,     // ... with rdy: they have not done everything
	output logic                       cm_wrap,    // ... and have gone past the last set, or line of the page
	output logic                       mnt,        // agen: the long word at mnt_a through DC1 to DC3
	output logic [31:2]                mnt_a,
	// DC1
	input  wire logic                  d1_v,
	input  wire ag_t                   d1,
	input  wire logic                  d1_cach,    // valid in DC2, of the address d1.ea of the clock before: may be cached (high with mnt),
	input  wire logic                  d1_cb, d1_wp, // copyback, write protected
	// EXT_WRITER
	input  wire logic                  irq,        // an interrupt above the mask waits
	input  wire logic                  dw_busy,    // a store is here or on the bus
	input  wire logic                  ext_stb,    // the unit has written into this line; every second clock at most
	input  wire logic [21:6]           ext_ln,     // ... its address modulo 4 MB
	input  wire logic                  ext_busy,   // ... it has work
	output logic                       wt,         // d1_cb must be low
	output logic                       ex_ag,      // with ex_flt: no fault, the interrupt goes first
	// DC3: load data comes from a store's result (ap68080_exec.sv)
	output logic                       ld_ex, ld_wb,
	output logic                       wb_slot,
	output logic [31:0]                ld_q,       // EX
	// EX
	input  wire logic                  ex_w,       // the group stays in EX
	output logic                       ex_rd,
	output logic                       ex_slow, ex_st, ex_slot,
	output logic                       ex_flt,     // (also ex_slow) the access is forbidden
	output logic [31:0]                ex_ea,
	output logic  [1:0]                ex_size,
	// WB
	input  wire logic                  kill, redir,
	input  wire logic                  we_ld,      // a store had a bus error: a load that has waited for it is not to complete
	input  wire logic                  st_push,
	input  wire logic [PIPES-1:0][31:0] wb_res,
	output logic [31:0]                wb_ea,      // for the frame of a forbidden access: address, and SSW
	output logic [11:0]                wb_ssw,     // ... MA, ATC, LK, RW, 0, SIZE, TT, TM
	// issue
	output logic                       go, part_next, solo,
	input  wire logic                  clear,      // two clocks after go has fallen or later: nothing is between RR and WB
	// stores into code (ap68080_fetch.sv): the line in DC2, the answer in DC3
	output logic [31:6]                st_ln,
	input  wire logic                  st_hit, st_new,
	output logic                       ex_code,
	input  wire logic                  st_code,    // WB: ... and its line, or two, for the invalidation
	output logic                       xi_v,
	output logic [31:6]                xi_ln,
	// an instruction line is wanted (a level): if_ok when memory has all that was stored there
	input  wire logic                  if_v, if_dc,
	input  wire logic [31:6]           if_ln,
	output logic                       if_ok,
	// a level: write all dirty lines and empty the cache; nothing is issued until it falls
	input  wire logic                  flush,
	output logic                       flushed,
	// bus unit: write (taken when dw_rdy), read (level until dr_done)
	output logic                       dw_pend,    // a store is here that memory or the cache does not have yet
	output logic                       dw_v,
	output acc_t                       dw,
	output logic [31:0]                dw_data,    // lanes 0-3, the same on lanes 4-7
	output ap68080_pkg::winfo_t        dw_i,       // what the frame of a bus error needs
	input  wire logic                  dw_rdy,
	output logic                       dr_v, dr_fill,
	output acc_t                       dr,
	input  wire logic                  dr_beat,
	input  wire logic  [3:0]           dr_word,    // fill: long word of the line
	input  wire logic  [0:7]           dr_be,      // single: lanes
	input  wire logic [31:0]           dr_data,
	input  wire logic                  dr_done, dr_err,       // dr_err: any beat had an error, dr_bad: this one
	input  wire logic                  dr_bad
`ifdef H02_EXP
	, output logic [3:0]               dw_blk       // EXPERIMENT, see ap68080_biu.sv: `ks` writes these blocks with one request
	, output logic [15:0][31:0]        dw_lw
	, output logic [0:15]              dw_gbe       // the bytes of each of these blocks that are written
`endif
);
	localparam int WAYS = 4;
	localparam int IW = $clog2(DC_KB * 1024 / WAYS / 64);      // set index
	localparam int TW = 26 - IW;                                // tag
	localparam int SW = $clog2(SB_N);
	typedef enum logic [2:0] {C_NONE, C_FULL, C_CROSS, C_READ, C_CONF, C_MISS, C_EVICT, C_FILL} cause_t;

	//----------------------------------------------------------------------
	// DC1: lanes, and the compare with older stores
	//----------------------------------------------------------------------
	typedef struct packed {
		logic        rd, wr, sxw, slot, part, hold, nofw, lk, wi, l16;
		logic        cb, flt;                // from DC3 on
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
		m1.nofw = d1.nofw; m1.lk = d1.lk; m1.wi = d1.wi; m1.l16 = d1.l16; m1.cb = 1'b0; m1.flt = 1'b0; m1.size = d1.size; m1.ea = d1.ea;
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
	typedef struct packed { acc_t a; logic [WAYS-1:0] way; logic loc; ap68080_pkg::winfo_t i; } se_t;    // loc: copyback, the bus does not see it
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
	// the RAMs: read in DC1; written by a store leaving the buffer and a fill; the tags by a fill and `ks`
	//----------------------------------------------------------------------
	logic [WAYS-1:0]        vic;              // the way that the fill takes, one-hot: from the victim's push to the last beat
	logic [1:0]             turn, turn_d;     // ... the next one, of the set of the access that waits; every set counts on its own, from anywhere
	logic                   pick;             // vic takes it
	logic [WAYS-1:0][1:0][3:0] dwe;           // [way][bank][byte]; bank 0: lanes 0-3, byte 3: the first
	logic [1:0][3:0]        dbe;
	logic [1:0][IW+2:0]     dwa, dra;
	logic [31:0]            dwd;
	logic [WAYS-1:0]        twe;
	logic [IW-1:0]          twa;
	logic [TW:0]            twd;
	logic [WAYS-1:0][1:0][31:0] dq;           // DC3
	logic [WAYS-1:0][TW:0]      tq;           // DC2
	logic [WAYS-1:0][3:0]   dirty;            // of the set of kln: 16-byte blocks that memory does not have
	logic [31:6]            kln;              // the line that `ks` is at
	logic [WAYS-1:0]        kw;               // ways of its set that K_END clears
	logic                   k_end, k_tag;     // K_END; ... and the tags too
	logic [WAYS-1:0]        kc;               // the way that `ks` writes; with kcut it stops in the middle of it, kd: the blocks left
	logic                   kcut;
	logic [3:0]             kd;
	acc_t                   ra_q;             // the access being filled or read
	logic                   ra_part;          // ... by the pass over the second line
	logic                   filling;          // a line comes in, into way vic:
	logic [31:6]            fl_ln;
	logic [3:0]             got;              // ... its 16-byte blocks that are here
	logic                   aerr, nofill;     // of the group that waits: its read had a bus error; take no line for it
	logic                   ra_rd;
	logic                   xrun, xok;        // EXT_WRITER: the push is wanted; memory has everything
	logic                   xt2, xte, xtw;    // ... a store into the unit's registers that came too early: DC2, EX, WB
	logic                   fl_kill;          // ... the unit has written into the line on its way: it is not kept
	logic [WAYS-1:0]        dp;               // ... the ways to drop
	logic [IW-1:0]          dp_set;
	wire logic dp_go = dp != '0 && !k_end && !(filling && dr_done);
	wire logic fbeat = dr_beat && filling;
	always_comb begin
		dra[0] = {m1.a.ln[IW+5:6], m1.a.ie};
		dra[1] = {m1.a.ln[IW+5:6], m1.a.io};
		dwa[0] = fbeat ? {fl_ln[IW+5:6], dr_word[3:1]} : {sb[sr].a.ln[IW+5:6], sb[sr].a.ie};
		dwa[1] = fbeat ? {fl_ln[IW+5:6], dr_word[3:1]} : {sb[sr].a.ln[IW+5:6], sb[sr].a.io};
		dwd    = fbeat ? dr_data : sbd[sr];
		dbe    = fbeat ? {{4{dr_word[0]}}, {4{!dr_word[0]}}} : {sb[sr].a.be[4:7], sb[sr].a.be[0:3]};
		for (int w = 0; w < WAYS; w++) for (int k = 0; k < 2; k++)
			dwe[w][k] = dbe[k] & {4{fbeat ? vic[w] : pop && sb[sr].way[w]}};
		twe = k_tag ? kw : dp_go ? dp : (filling && (dr_done || got == '0)) ? vic : '0;      // (the victim's goes first, in more clocks than dp can take)
		twa = k_end ? kln[IW+5:6] : dp_go ? dp_set : fl_ln[IW+5:6];
		twd = {!k_end && !dp_go && dr_done && !dr_err && !fl_kill, fl_ln[31:IW+6]};
	end
	genvar g, h;
	generate for (g = 0; g < WAYS; g++) begin : g_way
		for (h = 0; h < 2; h++) begin : g_bank
			ap68080_bram #(.AW(IW + 3), .DW(32), .NP(4), .OREG(1)) data (.clk, .we(dwe[g][h]), .wa(dwa[h]), .wd(dwd),
				.ra(dra[h]), .q(dq[g][h]));
		end
		ap68080_bram #(.AW(IW), .DW(TW + 1), .OREG(0)) tag (.clk, .we(twe[g]), .wa(twa), .wd(twd),
			.ra(m1.a.ln[IW+5:6]), .q(tq[g]));
		for (h = 0; h < 4; h++) begin : g_dirty
			wire logic st = pop && sb[sr].loc && sb[sr].way[g] &&
			                ((sb[sr].a.ie[2:1] == 2'(h) && sb[sr].a.be[0:3] != '0) || (sb[sr].a.io[2:1] == 2'(h) && sb[sr].a.be[4:7] != '0));
			ap68080_lutram #(.AW(IW), .DW(1)) d (.clk, .we(st || (k_end && (kw[g] || (kcut && kc[g] && !kd[h])))), .wa(k_end ? kln[IW+5:6] : sb[sr].a.ln[IW+5:6]),
				.wd(!k_end), .ra(kln[IW+5:6]), .q(dirty[g][h]));
		end
	end endgenerate

	ap68080_lutram #(.AW(IW), .DW(2)) turns (.clk, .we(pick), .wa(kln[IW+5:6]), .wd(turn + 2'd1), .ra(mw.a.ln[IW+5:6]), .q(turn_d));

	//----------------------------------------------------------------------
	// DC2
	//----------------------------------------------------------------------
	logic [0:7]             hold_be;          // lanes of the hold register that are valid
	logic [0:7][7:0]        hold_d;
	logic                   part_ok;          // the pass over the second line is done; hln, hbe, hway, hwp belong to it
	logic                   hwp;              // ... which DTT0/1 protect: the operand faults as a whole, SSW.MA
	logic [WAYS-1:0]        raw, hit;         // the tag is the same; ... or the line is on its way; and the access may use it
	logic                   fl2, fok;         // the line is on its way; ... and what the access needs of it is here
	logic [1:0]             fg;               // ... the blocks of a.ie, a.io
	logic [WAYS-1:0]        fw;               // ... its way
	logic [0:7]             need, fbe;
	logic [0:7][7:0]        fd;
	logic                   fw_sb, conf;
	logic [31:0]            fw_d;
	logic [SB_N-1:0]        one;
	logic [2:0]             pf;
	wire logic              np = m2.part && d1_wp && (m2.wr || m2.wi);      // a second line that is protected is not touched
	always_comb begin
		for (int w = 0; w < WAYS; w++) raw[w] = tq[w] == {1'b1, m2.a.ln[31:IW+6]};
		fok  = fl2 && (fg[0] || m2.a.be[0:3] == '0) && (fg[1] || m2.a.be[4:7] == '0);
		hit  = (raw | (fw & {WAYS{fok}})) & {WAYS{d1_cach}};
		need = m2.a.be & ~(m2.hold ? hold_be : '0);
		// the youngest overlapping store
		pf[0] = pa[0]; pf[1] = pa[1] && !pa[0]; pf[2] = pa[2] && pa[1:0] == '0;
		for (int i = 0; i < SB_N; i++) begin
			one[i] = sa[i];
			for (int j = 1; j < SB_N; j++)    // i + j entered later than i: it lies between i and the next free one
				if (sa[(i+j) % SB_N] && SW'(SW'(i) - sw2) < SW'(SW'(i+j) - sw2)) one[i] = 1'b0;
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
	logic                   miss3, ev3, fl3, l1, l2, full;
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
		fl2 <= filling && m1.a.ln == fl_ln; fg <= {got[m1.a.io[2:1]], got[m1.a.ie[2:1]]}; fw <= vic;
		if (!ex_w) me <= m3;
		m3.a.cach <= d1_cach; m3.cb <= d1_cb;
		if (v2 && m2.part) hwp <= d1_wp && (m2.wr || m2.wi);
		m3.flt    <= !m2.part && ((d1_wp && (m2.wr || m2.wi)) || (m2.hold && ((part_ok && hwp) || aerr || (we_ld && m2.rd))));
		sw2 <= sw + SW'(push);                // the free entry after the ones compared in DC1
		// DC2 -> DC3
		for (int l = 0; l < 8; l++) hs[l] <= fbe[l] ? '0 : hit;
		fd3   <= fd;
		way3  <= hit;
		miss3 <= hit == '0 && !np && ((m2.rd && need != '0 && !fw_sb && pf == '0) || (m2.wr && d1_cach && d1_cb && de && !(nofill && m2.hold)));
		ev3   <= !np && !d1_cach && raw != '0 && (m2.rd || m2.wr);
		fl3   <= !np && fl2 && (m2.rd || m2.wr) && !(fok && d1_cach && !(m2.wr && d1_cb));
		l1 <= m2.rd && pf[0]; l2 <= m2.rd && pf[1];
		for (int p = 0; p < 4; p++)
			ls[p] <= m2.ea[2:0] + (m2.size == SZ_B ? 3'd0 : m2.size == SZ_W ? 3'd1 : 3'd3) - 3'(p);
		// (an address without an access crosses nothing: the check of an FPU store that is rejected is issued again)
		c3 <= m2.xline && (m2.rd || m2.wr) && !(m2.hold && part_ok) ? C_CROSS :
		      !m2.rd || need == '0 || np       ? (xt2 ? C_CONF : C_NONE) :
		      !d1_cach                         ? C_READ  :
		      conf                             ? C_CONF  : C_NONE;
		// DC3 -> EX
		ld_q <= r;
		if (!ex_w) begin
			waye <= way3;
			ce   <= fl3 ? C_FILL : ev3 ? C_EVICT : c3 == C_NONE && miss3 ? (de && !(nofill && m3.hold) ? C_MISS : C_READ) : c3;
		end
		// EX -> WB
		wayw <= waye;
		cw   <= ce == C_NONE && full ? C_FULL : ce == C_NONE && !me.part ? C_CONF : ce;
	end

	//----------------------------------------------------------------------
	// EX: can the group complete?
	//----------------------------------------------------------------------
	// (a store that waits in EX for its data: what is fetched meanwhile may have been its line)
	logic          hcode;                     // ... of the second line
	assign st_ln   = m2.a.ln;
	always_ff @(posedge clk) begin
		ex_code <= ex_w ? ex_code || (me.wr && st_new) : v3 && m3.wr && (st_hit || (m3.xline && hcode));
		if (v3 && m3.part) hcode <= st_hit;
		else if (st_new) hcode <= 1'b1;
	end
	assign full    = me.wr && !me.part && scnt + (SW+1)'(push) >= (SW+1)'(me.xline ? SB_N - 1 : SB_N);
	assign ex_slow = ve && (me.part || ce != C_NONE || full || me.flt);
	assign ex_ag   = xte && irq;
	assign ex_flt  = ve && (me.flt || ex_ag);
	assign ex_st   = ve && me.wr;
	assign ex_rd   = ve && me.rd;
	assign ex_slot = me.slot;
	assign ex_ea   = me.ea;
	assign ex_size = me.size;
	assign wb_ea   = {mw.ea[31:4], mw.ea[3:0] & {4{!mw.l16}}};
	wire logic berr = aerr && mw.hold;
	assign wb_ssw  = {!berr && mw.hold && part_ok && hwp, !berr, mw.lk, mw.rd && (mw.lk || berr), 1'b0, mw.size == SZ_W || mw.l16, mw.size == SZ_B || mw.l16, 1'b0, mw.l16, mw.a.su, 2'b01};

	//----------------------------------------------------------------------
	// WB: a store enters the buffer (one that crosses lines in two clocks: it runs alone)
	//----------------------------------------------------------------------
	logic        push2, code2;
	acc_t        ha;                          // second line of the crossing access
	logic [WAYS-1:0] hway;
	ap68080_pkg::winfo_t mw_i;                // ... what push2 needs of mw
	logic        hcb, kv;                     // kv: `ks` writes the long word at mnt_a, in ld_q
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
		push_e = push2 ? {ha, hway, hcb && hway != '0, mw_i} : {mw.a, wayw, mw.cb && wayw != '0, mw.lk, mw.size, 1'b0};
		push_d = push2 ? rot_q : rot;
	end
	assign xi_v    = push && (push2 ? code2 : st_code);
	assign xi_ln   = push_e.a.ln;
	assign dw_pend = scnt != '0;
`ifdef H02_EXP
	// EXPERIMENT, simulation only: a gather register of 16 bytes between the store buffer and the bus unit.  +h02gw=1: for stores to memory that is not
	// cached (the card), 2: for written-through ones too.  It goes out when it is full, before any other write, before a read that is not cached or of its line,
	// and 32 clocks after the last store into it.  (The bench's registers, 4 KB at $xxxxF000, are left out.)  dw_pend does not know of it, dw_busy does.
	int                h02gw;
	initial if (!$value$plusargs("h02gw=%d", h02gw)) h02gw = 0;
	logic              gv, gsel;                // it holds something; the bus unit has its data in `go_d`
	logic [31:4]       ga;
	logic [0:15]       gb, go_b;
	logic [3:0][31:0]  gd, go_d;
	logic              gsu, gc;
	logic [4:0]        gage;
	acc_t              ha0;
	logic [0:15]       hb;                      // the bytes of sb[sr]
	logic              gable, gsame, gtake, gsend;
	assign ha0 = sb[sr].a;
	always_comb begin
		hb = '0;
		for (int l = 0; l < 8; l++) if (ha0.be[l]) hb[{l < 4 ? ha0.ie[0] : ha0.io[0], 3'(l)}] = 1'b1;
		gable = h02gw != 0 && dw_pend && !sb[sr].loc && (!ha0.cach || h02gw == 2) && !sb[sr].i.lk && ha0.ln[15:12] != 4'hF
			&& (ha0.be[0:3] == '0 || ha0.be[4:7] == '0 || ha0.ie[2:1] == ha0.io[2:1]);
		gsame = ga == {ha0.ln, ha0.be[0:3] != '0 ? ha0.ie[2:1] : ha0.io[2:1]} && gsu == ha0.su && gc == ha0.cach;
		gsend = gv && !kv && (gb == '1 || gage == '1 || (dw_pend && !sb[sr].loc && !(gable && gsame)) || (dr_v && (!dr.cach || dr.ln == ga[31:6])));
		gtake = gable && !gsend && (!gv || gsame);
	end
	always_ff @(posedge clk) begin
		gage <= gage + 1'b1;
		if (gtake) begin
			gv <= 1'b1; gage <= '0; gsu <= ha0.su; gc <= ha0.cach;
			ga <= {ha0.ln, ha0.be[0:3] != '0 ? ha0.ie[2:1] : ha0.io[2:1]};
			gb <= (gv ? gb : '0) | hb;
			for (int b = 0; b < 16; b++) if (hb[b]) gd[b / 4][8*(3 - b%4) +: 8] <= sbd[sr][8*(3 - b%4) +: 8];
		end
		if (gsend && dw_rdy) begin gv <= 1'b0; go_d <= gd; go_b <= gb; end
		if (dw_v && dw_rdy) gsel <= gsend;
		if (rst) begin gv <= 1'b0; gsel <= 1'b0; end
	end
	assign pop     = dw_pend && (sb[sr].loc ? !fbeat : gtake || (dw_rdy && !gable && !gsend));
	assign dw_v    = kv || gsend || (dw_pend && !sb[sr].loc && !gable);
	assign dw      = gsend ? '{ln: ga[31:6], ie: '0, io: '0, be: '0, su: gsu, cach: gc} :
	                 !kv ? sb[sr].a : '{ln: mnt_a[31:6], ie: mnt_a[5:3], io: mnt_a[5:3], be: {{4{!mnt_a[2]}}, {4{mnt_a[2]}}}, su: 1'b1, cach: 1'b1};
	assign dw_i    = kv || gsend ? '{lk: 1'b0, size: 2'd3, sec: 1'b0} : sb[sr].i;
`else
	assign pop     = dw_pend && (sb[sr].loc ? !fbeat : dw_rdy);         // (one write port; dw_rdy never comes with a beat)
	assign dw_v    = kv || (dw_pend && !sb[sr].loc);      // (kv: the buffer is empty)
	assign dw      = !kv ? sb[sr].a : '{ln: mnt_a[31:6], ie: mnt_a[5:3], io: mnt_a[5:3], be: {{4{!mnt_a[2]}}, {4{mnt_a[2]}}}, su: 1'b1, cach: 1'b1};
	assign dw_i    = kv ? '{lk: 1'b0, size: 2'd3, sec: 1'b0} : sb[sr].i;
`endif
	assign dw_data = kv ? ld_q : sbd[sr];
	always_ff @(posedge clk) begin
		rot_q <= rot; code2 <= st_code; mw_i <= '{lk: mw.lk, size: mw.size, sec: 1'b1};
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
	typedef enum logic [2:0] {W_GO, W_FULL, W_VIC, W_LINE, W_FILL, W_BUS, W_STOP} st_t;
	typedef enum logic [2:0] {I_IDLE, I_CHK, I_STOP, I_RUN, I_OK} ist_t;
	typedef enum logic [2:0] {K_IDLE, K_LOOK, K_SEL, K_RD, K_WR, K_END} kst_t;
	st_t   st;
	kst_t  ks;
	ist_t  is;
	dcop_t kop;
	logic  frun;                              // `ks` works for `flush`
	logic [1:0] knm, kl, kb;                  // the 16 bytes named; long word and block that go to the bus now
	logic [2:0] kn;                           // clocks since the address in mnt_a has changed
	logic [WAYS-1:0] kq, ks_w;                // ways still to look at; the next of them
	logic [3:0] ks_d;                         // ... its dirty blocks, those to write
	logic [TW-1:0] ks_t;                      // ... its tag
	logic       kset;                         // all, and nothing in this set to write
	logic [IW-1:0] rp, kinc;                  // kinc: the next set, or line of the page
	logic [WAYS-1:0] rm;
	logic       kcm, kfst, kmay, kpart;       // kcm: `ks` works for the units; kfst: the first set; kpart: cut, with ways of this set left
	logic       klast, kmark;                 // K_END: that was all; ... enough to be cut
	logic [WAYS-1:0][3:0] dirty_q;            // these three are a clock old: in K_END and K_SEL what they come from has stood since K_LOOK
	logic       kx, k_x;                      // `ks` works for xrun; ... begins to
	wire logic  kint  = (kcm && kop.push && kop.page && cm_int) || (kx && irq);
	always_comb begin
		kinc = kln[IW+5:6] + 1'b1;
		if (!kop.all) for (int i = 6; i < IW; i++) kinc[i] = kln[6+i];
	end
	assign mnt   = ks != K_IDLE;
`ifdef H02_EXP
	// EXPERIMENT (T045, H02), simulation only.  +h02wr=0: as without it; 1: one request for each dirty block; 2: one for all dirty blocks of the line.
	// The long words are read one a clock, and the bus unit starts when the first has come.  A bus error of such a write is reported once, for the line.
	int   h02wr;
	initial if (!$value$plusargs("h02wr=%d", h02wr)) h02wr = 0;
	logic [1:0][15:0][31:0] lw;              // two buffers: one fills while the bus unit empties the other
	logic [1:0][15:0]       lwv;
	logic                   lb, lb_bus;      // the one that fills; the one on the bus
	logic [3:0]             xb;              // blocks of this request
	logic [15:0]            xl;              // long words whose address has not been sent
	logic                   xs;              // the bus unit has the request
	logic [31:2]            mea;             // of what ld_q holds
	logic                   mev;
	logic [2:0]             xk;              // clocks since the first address of this request; before 5 ld_q holds something older, perhaps of this very line but of another way
	logic [3:0]             xa;
	function automatic logic [15:0] words(input logic [3:0] b);
		return {{4{b[3]}}, {4{b[2]}}, {4{b[1]}}, {4{b[0]}}};
	endfunction
	wire logic              xm    = h02wr != 0;
	wire logic              xrd   = xm && (ks == K_RD || ks == K_WR);
	wire logic              xfull = lwv[lb] == words(xb);
	wire logic              xend  = xm && ks == K_WR && (xs || dw_rdy) && xfull;
	wire logic [3:0]        kd_n  = kd & ~xb;                   // the blocks left when this request has all its data
	always_comb begin
		xa = 4'd15;
		for (int i = 15; i >= 0; i--) if (xl[i]) xa = 4'(i);
	end
	assign mnt_a = xrd ? {kln, xa} : {kln, kb, kl};
	assign kv    = ks == K_WR && !(xm && xs);
	assign dw_blk = gsend ? 4'd1 << ga[5:4] : xm && kv ? xb : 4'd0;
	assign dw_lw  = gsel ? {4{go_d}} : lw[lb_bus];
	assign dw_gbe = gsel ? go_b : '1;
	always_ff @(posedge clk) begin
		mea <= m3.ea[31:2]; mev <= xrd && m3.ea[31:6] == kln;
		xk <= ks == K_SEL || xend ? 3'd0 : xk == 3'd5 ? xk : xk + 3'd1;
		if (mev && xk == 3'd5 && xrd && xb[mea[5:4]]) begin lw[lb][mea[5:2]] <= ld_q; lwv[lb][mea[5:2]] <= 1'b1; end
		if (ks == K_SEL) lwv[lb] <= '0;
		if (xend) begin lwv[!lb] <= '0; lb <= !lb; end
		if (xm && ks == K_WR && dw_rdy && !xs) lb_bus <= lb;
		if (rst) begin lb <= 1'b0; lwv <= '0; end
	end
`else
	assign mnt_a = {kln, kb, kl};
	assign kv    = ks == K_WR;
`endif
	assign k_end = ks == K_END;
	assign k_tag = k_end && !kop.vic && !kop.keep;
	assign rdy   = ks == K_IDLE;
	assign kset  = kop.all && (!kop.push || dirty == '0);
	always_comb begin
		ks_w = kq & (~kq + 1'b1);
		ks_d = '0; ks_t = '0;
		for (int w = 0; w < WAYS; w++) if (ks_w[w]) begin ks_d |= dirty_q[w]; ks_t |= tq[w][TW-1:0]; end
		if (!kop.push) ks_d &= kop.page || kop.all ? 4'd0 : ~(4'd1 << knm);
		kb = kd[0] ? 2'd0 : kd[1] ? 2'd1 : kd[2] ? 2'd2 : 2'd3;
	end
	always_ff @(posedge clk) begin
		klast   <= kop.vic || !kop.page || (!kop.all ? kinc[5:0] == rp[5:0] : rm == '1 ? kinc == rp : kln[IW+5:6] == rp && !kfst);
		kmark   <= kinc[2:0] == '0 && (!kop.all || kinc[4:3] == '0);
		dirty_q <= dirty;
		kn <= kn + 3'd1;
		case (ks)
			K_LOOK: if (filling) kn <= 3'd0;                  // (its tag is not there yet)
				else if (kset) begin kw <= '1; ks <= K_END; end
				else if (kn == 3'd3) begin                    // the tags are there
					kq <= kop.vic ? vic : kop.all ? {|dirty[3], |dirty[2], |dirty[1], |dirty[0]} & (kfst ? rm : '1) : raw;
					kw <= kop.vic ? vic : !kop.all ? raw : kfst ? rm : '1;
					ks <= K_SEL;
				end
			K_SEL: begin
				kl <= 2'd0; kn <= 3'd0;
				if (kq == '0) begin
					ks <= K_END;
					if (kcut) kw <= kw & ~kc;
				end
				else if (kcut || (kint && kmay)) begin
					ks <= K_END; kcut <= 1'b1; kpart <= 1'b1;
					kw <= kw & ~kq & ~(kc & {WAYS{kcut}});
					if (!kcut) kc <= '0;                      // nothing of this way has been written
					rp <= kln[IW+5:6]; rm <= ~ks_w + 1'b1;
				end
				else begin
					kq <= kq & ~ks_w; kc <= ks_w; kd <= ks_d;
					kln[31:IW+6] <= ks_t;
					if (ks_d != '0) ks <= K_RD;
`ifdef H02_EXP
					xb <= h02wr == 2 ? ks_d : ks_d & (~ks_d + 4'd1);
					xl <= words(h02wr == 2 ? ks_d : ks_d & (~ks_d + 4'd1));
					xs <= 1'b0;
`endif
				end
			end
`ifdef H02_EXP
			K_RD: begin
				if (xm) xl[xa] <= 1'b0;
				if (xm ? lwv[lb] != '0 : kn == 3'd5) ks <= K_WR;
			end
			K_WR: if (xm) begin
				xl[xa] <= 1'b0;
				if (dw_rdy) xs <= 1'b1;
				if (xend) begin
					kd <= kd_n; kmay <= 1'b1; xs <= 1'b0;
					ks <= kd_n == '0 || kint ? K_SEL : K_RD;
					if (kd_n != '0 && kint) kcut <= 1'b1;
					xb <= kd_n & (~kd_n + 4'd1); xl <= words(kd_n & (~kd_n + 4'd1));
				end
			end
			else if (dw_rdy) begin
`else
			K_RD: if (kn == 3'd5) ks <= K_WR;                     // ld_q has it
			K_WR: if (dw_rdy) begin
`endif
				kl <= kl + 2'd1; kn <= 3'd0;
				if (kl == 2'd3) begin kd[kb] <= 1'b0; kmay <= 1'b1; end
				ks <= kl == 2'd3 && ((kd & (kd - 4'd1)) == '0 || kint) ? K_SEL : K_RD;
				if (kl == 2'd3 && (kd & (kd - 4'd1)) != '0 && kint) kcut <= 1'b1;
			end
			K_END: begin
				kn <= 3'd0; ks <= K_LOOK;
				kln[IW+5:6] <= kinc;
				kfst <= 1'b0;
				if (kmark) kmay <= 1'b1;
				if (kinc[5:0] == '0 && (!kop.all || kinc == '0)) cm_wrap <= 1'b1;
				if (klast && !kcut) ks <= K_IDLE;
				else if (kcut || (kint && (kmay || kmark))) begin
					ks <= K_IDLE; cm_cut <= 1'b1;
					if (!kpart) begin rp <= kinc; rm <= '1; end
				end
			end
			default: ;
		endcase
		if (replay) begin kop <= '{all: 1'b0, page: 1'b0, push: 1'b1, vic: cw == C_MISS, keep: 1'b0}; kln <= mw.a.ln; end
		if (cm) begin
			kop <= cm_op; kln <= cm_addr[31:6]; knm <= cm_addr[5:4];
			if (cm_op.page) kln[11:6] <= rp[5:0];
			if (cm_op.all)  kln[IW+5:6] <= rp;
		end
		if (k_if || k_look) kln <= if_ln;
		if (k_if) kop <= '{all: 1'b0, page: 1'b0, push: 1'b1, vic: 1'b0, keep: 1'b1};
		if (k_fl) begin kop <= '{all: 1'b1, page: 1'b1, push: 1'b1, vic: 1'b0, keep: k_x}; kln[IW+5:6] <= rp; end
		if (cm || k_go || k_if || k_fl) begin
			ks <= K_LOOK; kn <= 3'd0;
			kcm <= cm; kfst <= 1'b1; kmay <= 1'b0; kcut <= 1'b0; kpart <= 1'b0; cm_wrap <= 1'b0;
			if (cm || k_x) cm_cut <= 1'b0;
			kx <= k_x;
		end
		if (rst) begin
			kcm <= 1'b0; kx <= 1'b0; kfst <= 1'b1; kmay <= 1'b0; kcut <= 1'b0; kpart <= 1'b0; cm_wrap <= 1'b0; cm_cut <= 1'b0; rp <= '0; rm <= '1;
			ks <= K_LOOK; kop <= '{all: 1'b1, page: 1'b1, push: 1'b0, vic: 1'b0, keep: 1'b0}; kln <= '0;
		end
	end
	// a fill, when the stores have left: at once if the victim has nothing to write
	logic wf, ra_end;                         // the access that waits: wants a line; needs all of it
	wire logic v_go = st == W_VIC && !dw_pend && !filling;          // (kln: the line that is wanted, or in the way)
	wire logic k_go = v_go && (!wf || dirty[turn] != '0);
	assign pick = v_go && wf;
	wire logic replay = kill && !redir;
	wire logic stop   = flush || xrun || is == I_STOP || is == I_RUN;
	wire logic still  = st == W_STOP && clear && !dw_pend;          // nothing is under way here, and nothing comes
	wire logic k_look = is == I_IDLE && if_v && st == W_GO && rdy && !replay && !cm;     // ... only the dirty bits
	wire logic k_if   = is == I_STOP && still;
	wire logic k_fl   = ((flush && !flushed) || xrun) && !frun && still && rdy && is != I_STOP;
	assign k_x        = k_fl && !(flush && !flushed);
	wire logic if_now = is == I_CHK && !dw_pend && (!if_dc || dirty == '0);
	assign if_ok = if_now || is == I_OK;
	always_ff @(posedge clk) begin
		case (is)
			I_IDLE:  if ((if_v && !if_dc) || k_look) is <= I_CHK;     // (a store that leaves EX with the fill's start is in the buffer then)
			I_CHK:   if (if_now) is <= I_OK;
			         else if (if_dc && (replay || cm || k_fl)) is <= I_IDLE;     // kln is taken
			         else if (!dw_pend) is <= I_STOP;
			I_STOP:  if (k_if) is <= I_RUN;
			I_RUN:   if (rdy) is <= I_OK;
			default: if (!if_v) is <= I_IDLE;
		endcase
		if (k_fl) frun <= 1'b1;
		else if (frun && rdy) begin frun <= 1'b0; if (!kx) flushed <= 1'b1; end
		if (!flush) flushed <= 1'b0;
		if (rst) begin is <= I_IDLE; frun <= 1'b0; flushed <= 1'b0; end
	end
	assign solo    = part_ok;
	assign dr_v    = (filling || st == W_BUS) && !dw_pend;     // (nothing else comes before the bus unit has taken a fill)
	wire logic f_go = wf && ((v_go && !k_go) || (st == W_LINE && rdy));
	assign dr_fill = filling;
	assign dr      = ra_q;
	always_ff @(posedge clk) begin
		if (rst) begin
			st <= W_LINE; go <= 1'b0; part_next <= 1'b0; part_ok <= 1'b0; hold_be <= '0;
			filling <= 1'b0; wf <= 1'b0; got <= '0; aerr <= 1'b0; nofill <= 1'b0;
		end
		else begin
			if (pick) vic <= WAYS'(1) << turn;
			if (f_go) begin filling <= 1'b1; wf <= 1'b0; got <= '0; end
			if (fbeat && dr_word[1:0] == 2'd3 && !dr_err && !dr_bad) got[dr_word[3:2]] <= 1'b1;
			if (filling && dr_done) filling <= 1'b0;
			case (st)
				W_GO:    if (stop && go) begin st <= W_STOP; go <= 1'b0; end
				W_STOP:  if (!stop) begin st <= W_GO; go <= 1'b1; end
				W_VIC:   if (k_go) st <= W_LINE; else if (f_go) st <= W_FILL;
				W_LINE:  if (f_go) st <= W_FILL;
				         else if (rdy) begin st <= W_GO; go <= 1'b1; end
				W_FILL:  if (!filling || (!ra_end && (got[ra_q.ie[2:1]] || ra_q.be[0:3] == '0) && (got[ra_q.io[2:1]] || ra_q.be[4:7] == '0))) begin
					st <= W_GO; go <= 1'b1;
				end
				W_FULL:  if (scnt <= (SW+1)'(1)) begin st <= W_GO; go <= 1'b1; end
				W_BUS:   if (dr_done && !filling) begin
					st <= W_GO; go <= 1'b1;
					hold_be <= hold_be | ra_q.be;
					if (ra_part) begin part_next <= 1'b0; part_ok <= 1'b1; end
				end
				default: ;
			endcase
			// an error in what the operand needs; the group then comes for its address, not for another pass
			if (dr_beat && dr_bad && (!filling || (st == W_FILL && ra_rd && ((dr_word == {ra_q.ie, 1'b0} && ra_q.be[0:3] != '0) || (dr_word == {ra_q.io, 1'b1} && ra_q.be[4:7] != '0))))) begin
				aerr <= 1'b1; part_next <= 1'b0;
			end
			if (dr_done && filling && dr_err) nofill <= 1'b1;
			if (replay) begin
				if (!mw.hold) begin hold_be <= '0; part_ok <= 1'b0; part_next <= 1'b0; aerr <= 1'b0; nofill <= 1'b0; end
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
					C_MISS:  begin st <= W_VIC;  go <= 1'b0; wf <= 1'b1; end
					C_EVICT: begin st <= W_VIC;  go <= 1'b0; end
					C_FILL:  begin st <= W_FILL; go <= 1'b0; end
					default: ;                // C_CONF
				endcase
			end
		end
		if (replay) begin ra_q <= mw.a; turn <= turn_d; ra_part <= mw.part; ra_rd <= mw.rd; ra_end <= (mw.wr && mw.cb) || !mw.a.cach; end
		if (f_go) fl_ln <= ra_q.ln;
		if (v3 && m3.part) begin ha <= m3.a; hway <= way3; hcb <= m3.cb; end
		for (int l = 0; l < 8; l++)
			if (v3 && m3.part && m3.a.be[l])                 hold_d[l] <= lane[l];
			else if (dr_beat && !filling && dr_be[l])        hold_d[l] <= dr_data[8*(3-l%4) +: 8];
	end

	//----------------------------------------------------------------------
	// EXT_WRITER
	//----------------------------------------------------------------------
	generate if (EXT_WRITER) begin : g_ext
		// the unit's registers.  (A store that crosses into the page from $DFF1FF hits none of them)
		logic              xt3, xsb;                // xsb: such a store may still be on its way
		logic [EXT_IDLE:0] cnt;
		wire logic win = m2.wr && !m2.part && m2.a.ln[31:8] == 24'h00DFF2;
		assign xt2 = win && !xok;
		always_ff @(posedge clk) begin
			xt3 <= xt2; xtw <= xte;
			if (!ex_w) xte <= xt3;
			if (v2 && win) begin cnt <= '0; xsb <= 1'b1; end
			else if (ext_busy || !wt || xrun) cnt <= '0;
			else if (!(xsb && cnt[8])) cnt <= cnt + 1'b1;          // (256 clocks: longer than a store waits in EX)
			else if (!dw_busy) xsb <= 1'b0;
			if (cnt[EXT_IDLE] && !(v2 && win)) begin wt <= 1'b0; xok <= 1'b0; end
			if (frun && rdy && kx) begin xrun <= 1'b0; xok <= !cm_cut; end
			if (replay && xtw && cw == C_CONF) begin wt <= 1'b1; xrun <= 1'b1; end
			if (rst) begin wt <= 1'b0; xok <= 1'b0; xrun <= 1'b0; xsb <= 1'b0; end
		end
		// The unit's writes.  The tags have no port for them, so there is a copy, of 8 bits of each (4 MB): now and then a line is dropped that has just the same 8 bits, which costs its
		// fill.  None is dirty then.  The line on its way is compared too, and for a clock more: its tag is written in the last one, the copy may have been read before it
		logic              x0, x1, fl_q;
		logic [21:6]       ln0, ln1;
		logic [WAYS-1:0][16-IW:0] cq;
		ap68080_bram #(.AW(IW), .DW((17 - IW) * WAYS), .NP(WAYS), .OREG(0)) copy (.clk, .we(twe), .wa(twa), .wd({WAYS{twd[TW], twd[15-IW:0]}}), .ra(ln0[IW+5:6]), .q(cq));
		wire logic fhit = x1 && (filling || fl_q) && fl_ln[21:6] == ln1;
		always_ff @(posedge clk) begin
			x0 <= ext_stb && xok; ln0 <= ext_ln;
			x1 <= x0;             ln1 <= ln0;
			fl_q <= filling;
			if (x1) dp_set <= ln1[IW+5:6];
			for (int w = 0; w < WAYS; w++) dp[w] <= (x1 && cq[w] == {1'b1, ln1[21:IW+6]}) || (fhit && vic[w]) || (dp[w] && !dp_go);
			fl_kill <= !f_go && (fl_kill || fhit);
			if (rst) begin x0 <= 1'b0; x1 <= 1'b0; dp <= '0; end
		end
`ifndef SYNTHESIS
		always_ff @(posedge clk) if (!rst) begin
			if (dp != '0 && !dp_go && x1) begin $display("FAIL: dcache: the unit's writes come too fast"); $finish; end
			if (xok && pop && sb[sr].loc) begin $display("FAIL: dcache: a copyback store beside the unit"); $finish; end
		end
`endif
	end
	else begin : g_noext
		assign {xt2, xte, xtw, xrun, xok, wt, fl_kill, dp, dp_set} = '0;
	end endgenerate
endmodule
`default_nettype wire
