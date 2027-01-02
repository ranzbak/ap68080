// SPDX-License-Identifier: GPL-2.0-or-later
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
// LINE_WB: in K_WR the bus unit takes all dirty blocks of the way at once (kon).  The memory says when it has room for a block; its four long words go down the load pipe then, one a clock, and the bus
// unit takes them from ld_q.  A memory that does not do that says so before anything is written (kref): then every long word is a store, as without it.
//
// BLOCK_ST (with LSW=16 and LINE_WB): a store of 16 bytes at a multiple of 16, or two of 8 that fill such a block one behind the other, leaves as one block of a job like that, and up to four blocks that follow on each
// other in a line leave in one.  The entries go as their long words are read (jon), for a memory that has room for a block has accepted it; one that refuses says so before, and the same entries go as long words.
// Only what the data RAMs do not have, where d1_blk allows it, and with every byte written.  Nothing waits for a second half or a next block: what is not here in time is another job.
//
// EXT_WRITER: a unit reads and writes memory behind this cache.  While it is in use (wt) every store is write-through, and what it writes (ext_stb) is dropped here.  A store
// into its registers is the first sign of it: if memory is not up to date for certain (xok) it is issued again, behind a push of all dirty lines that keeps them (xrun).  So the
// push is done, and every older store is on the port, before the unit gets the first word.  An interrupt ends the push like that of a CPUSHA, and is taken in front of the store
// (ex_ag).  2**EXT_IDLE clocks after the last such store, or after ext_busy, stores are copyback again.
//
// EXT_SCREEN: the same for a store that names a picture for the screen, but there the value decides, and that is known in WB only.  So the store is issued again once in any case, and WB looks at it:
// push, or let it pass when it comes back (xp).
`default_nettype none
module ap68080_dcache
	import ap68040_pkg::*;
	import ap68080_pkg::ag_t, ap68080_pkg::acc_t, ap68080_pkg::dcop_t;
#(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter int DC_KB = ap68080_pkg::DC_KB,
	parameter int SB_N  = ap68080_pkg::SB_N,      // a power of two
	parameter bit EXT_WRITER = ap68080_pkg::EXT_WRITER,
	parameter bit EXT_SCREEN = ap68080_pkg::EXT_SCREEN,
	parameter bit EXT_MAP = ap68080_pkg::EXT_MAP,
	parameter bit EXT_SOUND = ap68080_pkg::EXT_SOUND,
	parameter bit LINE_WB = ap68080_pkg::LINE_WB,
	parameter int EXT_IDLE = ap68080_pkg::EXT_IDLE,
	parameter int LSW = ap68080_pkg::LSW,
	parameter bit TWO_LN = ap68080_pkg::TWO_LN,
	parameter bit BLOCK_ST = ap68080_pkg::BLOCK_ST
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
	input  wire logic                  d1_blk,     // BLOCK_ST: stores may go 16 bytes at a time: memory, and not serialized
	// EXT_WRITER
	input  wire logic                  irq,        // an interrupt above the mask waits
	input  wire logic                  dw_busy,    // a store is here or on the bus
	input  wire logic                  dw_bus,     // a write is on the bus
	input  wire logic                  ext_stb,    // the unit has written into this line; every second clock at most
	input  wire logic [21:6]           ext_ln,     // ... its address modulo 4 MB
	input  wire logic                  ext_busy,   // ... it has work; or the screen's registers name a picture that lies here
	input  wire logic                  ext_scr,    // EXT_SCREEN: a mode is on, so the screen's address counts
	input  wire logic [5:0]            ext_wtb,    // ... {there is one, addr[31:27]}: the board that is always written through; a picture there needs no push
	input  wire logic                  ext_card,   // EXT_MAP: with ext_stb: into that board
	input  wire logic [6:0]            scr_n,      // ... the picture has so many blocks of 64 KB.  With scr_all bit 0 says that ext_busy is high for a picture
	input  wire logic                  scr_all,    // ... scr_n does not count, whether ext_busy names a picture or not
	input  wire logic                  snd_req,    // EXT_SOUND: a level: are these 64 bytes in memory?  Until snd_ok
	input  wire logic [31:6]           snd_ln,
	output logic                       snd_ok,
	output logic                       wt,         // d1_cb must be low
	output logic                       ex_ag,      // with ex_flt: no fault, the interrupt goes first
	// DC3: load data comes from a store's result (ap68080_exec.sv)
	output logic                       ld_ex, ld_wb,
	// LSW=16, WB, a hint about time only: the load is issued again for stores that could have served it from the store buffer; 0: a load goes that no store stood in front of
	output logic                       dep_cf, dep_ov,
	output logic [2:0]                 st_cnt,     // stores in the buffer
	output logic                       wb_slot,
	output logic [31:0]                ld_q,       // EX
	output logic [127:0]               ld_w,       // LSW=16: of a wide load (d1.wide); the first byte on top
	input  wire logic [127:0]          st_w,       // ... the data of a wide store, one clock behind st_push, from a register
	input  wire logic [15:0]           st_be,      // ... in the same clock, from a register: its bytes that are written, bit 15 the first: all of the operand, but for STOREMask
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
	output logic                       solo3,      // LSW=16, with solo: it is a store; what follows may leave RR 3 clocks after it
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
	output logic                       dw_ln, l_1, l_v, l_e,   // LINE_WB: see ap68080_biu.sv
	output logic [3:0]                 l_a,
	input  wire logic                  w_end, mem_lroom, mem_lno,
	output logic                       dr_v, dr_fill,
	output acc_t                       dr,
	input  wire logic                  dr_beat,
	input  wire logic  [3:0]           dr_word,    // fill: long word of the line
	input  wire logic  [0:7]           dr_be,      // single: lanes
	input  wire logic [31:0]           dr_data,
	input  wire logic                  dr_done, dr_err,       // dr_err: any beat had an error, dr_bad: this one
	input  wire logic                  dr_bad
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
		logic  [1:0] w;                      // LSW=16: ag_t.wide
		logic        blk;                    // BLOCK_ST, from DC3 on: d1_blk
	} mp_t;
	logic v2, v3, ve;
	mp_t  m1, m2, m3, me, mw;
	localparam bit W16 = LSW == 16;
	// LSW=16.  The bytes of an operand lie in each of the 8 lanes once or, of 16 bytes, twice, in two rows that follow each other.  "Slot" {row, lane}: 0 to 7 the first eight bytes of the
	// operand, which port A reads, 8 to 15 the others, port B.  A slot has the same bytes of the operand in both passes, whose addresses differ by 64
	function automatic logic [3:0] bytes1(input logic [1:0] size, w);      // bytes of the operand - 1
		bytes1 = w[1] ? 4'd15 : w[0] ? 4'd7 : size == SZ_B ? 4'd0 : size == SZ_W ? 4'd1 : 4'd3;
	endfunction
	function automatic logic [0:15] slots(input logic [5:0] o, input logic [1:0] size, w, input logic part);       // ... those in the first, the second line
		for (int l = 0; l < 8; l++) begin
			logic lt;
			lt = 3'(l) < o[2:0];
			slots[l]     = {1'b0, 3'(3'(l) - o[2:0])} <= bytes1(size, w) && (lt && o[5:3] == 3'd7) == part;
			slots[8 + l] = w[1] && (o[5:3] == 3'd7 || (lt && o[5:3] == 3'd6)) == part;
		end
	endfunction
	wire logic [6:0] last1 = {1'b0, d1.ea[5:0]} + {3'd0, bytes1(d1.size, d1.wide)};
	always_comb begin
		logic [2:0] n;                        // bytes - 1
		logic [3:0] top;                      // lane of the last byte, unwrapped
		n     = d1.size == SZ_B ? 3'd0 : d1.size == SZ_W ? 3'd1 : 3'd3;
		m1.rd = d1.rd; m1.wr = d1.wr; m1.sxw = d1.sxw; m1.slot = d1.slot; m1.part = d1.part; m1.hold = d1.hold;
		m1.nofw = d1.nofw; m1.lk = d1.lk; m1.wi = d1.wi; m1.l16 = d1.l16; m1.blk = 1'b0; m1.cb = 1'b0; m1.flt = 1'b0; m1.size = d1.size; m1.ea = d1.ea;
		// in the pass over the second line the address is 4 up: its first byte is lane ea + 4 of the double word before (LSW=16: it is 64 up)
		top      = {1'b0, d1.ea[2] ^ (d1.part && !W16), d1.ea[1:0]} + {1'b0, n};
		m1.xline = !d1.part && (W16 ? last1[6] : d1.ea[5:3] == 3'd7 && top[3]);
		for (int l = 0; l < 8; l++) begin
			logic lo, hi;
			lo = 4'(l) >= {1'b0, d1.ea[2:0]} && 4'(l) <= top;
			hi = top[3] && 3'(l) <= top[2:0];
			m1.a.be[l] = d1.part ? hi : lo || (hi && !m1.xline);
		end
		m1.a.ln = d1.ea[31:6]; m1.a.io = d1.ea[5:3]; m1.a.ie = W16 ? d1.ea[5:3] + {2'd0, d1.ea[2]} : d1.ie; m1.a.su = d1.su; m1.a.cach = 1'b0;
		m1.w = 2'd0; {m1.a.o, m1.a.t, m1.a.sec, m1.a.pm} = '0;
		if (W16) begin
			if (d1.wide != 2'd0) m1.a.be = '0;       // (for what looks at the registers of other units, EXT_WRITER)
			m1.w = d1.wide; m1.a.sec = d1.part;
			m1.a.o = d1.ea[5:0]; m1.a.t = last1[5:0] | {6{m1.xline}};
			for (int k = 0; k < 4; k++) begin
				logic [4:0] s;
				s = {1'b0, d1.ea[5:2]} + 5'(k);
				m1.a.pm[k] = 4'(4 * k) <= bytes1(d1.size, d1.wide) && (d1.part ? s[4] || (s[3:0] == '1 && d1.ea[1:0] != 2'd0) : !s[4]);
			end
		end
	end

	// a load against one older store: any byte the same; every byte there; the same bytes
	typedef struct packed { logic any, all, same, eh, el; } ov_t;      // eh, el, LSW=16: begins, ends with the same byte
	// LSW=16: by first and last byte, whatever bytes between them a store leaves out.  x: a load that reads both lines at once, the second one in `set`, up to byte t2:
	// there any store is a conflict, and nothing is forwarded to it
	function automatic ov_t overlap(input acc_t l, input acc_t s, input logic x, input logic [IW-1:0] set, input logic [3:0] t2);
		logic ln, e, o;
		logic [0:7] m;
		ln = l.ln == s.ln; e = l.ie == s.ie; o = l.io == s.io;
		m = s.be & {{4{e}}, {4{o}}};
		if (W16) begin
			logic [5:0] lf, sf;
			lf = l.o & {6{!l.sec}}; sf = s.o & {6{!s.sec}};
			overlap.any  = (ln && lf <= s.t && sf <= l.t) || (x && s.ln == {l.ln[31:IW+6], set} && sf <= {2'd0, t2});
			overlap.all  = ln && sf <= lf && l.t <= s.t && !x;
			overlap.same = lf == sf && l.t == s.t;
			overlap.eh   = ln && lf == sf; overlap.el = ln && l.t == s.t;
		end
		else begin
			overlap.any  = ln && |(l.be & m);
			overlap.all  = ln && (l.be & ~m) == '0;
			overlap.same = l.be == s.be;
			{overlap.eh, overlap.el} = '0;
		end
	endfunction

	// store buffer
	typedef struct packed { acc_t a; logic [WAYS-1:0] way; logic loc; ap68080_pkg::winfo_t i; logic wide, dbl, l4; } se_t;    // loc: copyback, the bus does not see it.  LSW=16: 8 or 16 bytes, 16 bytes; a long word in one line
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
	logic [SB_N-1:0] ch, cl;                  // LSW=16: has all bytes of the load's first four, of its last four (of a load of up to 4: both, all)
	logic [2:0]      pg;                      // ... pa's: would have, once in the buffer
	logic            px;                      // LSW=16: the line is the second one of the store in EX or WB, whose entry for it is not there yet
	logic            qh4, ql4, ld8;           // ... the store in EX has them; a load of 8 bytes
	logic [SB_N-1:0] sl;                      // EXT_SOUND: in the store buffer: any byte of this line
	logic [SW-1:0]   sw2;
	logic [IW-1:0]   set1;                    // LSW=16: the set behind that of m1
	logic [SB_N-1:0] shol;                    // LSW=16: this entry does not write all its bytes
	logic            hole;                    // ... that of late_i, whose data comes now and can be read a clock later
	logic            late, late_x;            // LSW=16: the data of entry late_i comes now (and that of the next one, its second line)
	logic [SW-1:0]   late_i;
	wire logic       x_2 = W16 && TWO_LN && m1.xline;
	always_comb begin
		o2 = overlap(m1.a, m2.a, x_2, set1, last1[3:0]); o3 = overlap(m1.a, m3.a, x_2, set1, last1[3:0]); oe = overlap(m1.a, me.a, x_2, set1, last1[3:0]); ow = overlap(m1.a, push_e.a, x_2, set1, last1[3:0]);
		for (int i = 0; i < SB_N; i++) os[i] = overlap(m1.a, sb[i].a, x_2, set1, last1[3:0]);
	end
	// LSW=16: the halves of a load that a store has: all of it, or of a load of 8 bytes in one line the 4 that a long word is
	function automatic logic [1:0] half(input logic l4, input ov_t o);
		half = {2{W16 && !m1.w[1] && o.all}} | {2{W16 && m1.w == 2'd1 && !m1.xline && !m1.part && l4}} & {o.eh, o.el};
	endfunction
	function automatic logic is_l4(input mp_t m); is_l4 = W16 && m.w == 2'd0 && m.size == SZ_L && !m.xline && !m.part; endfunction
	always_ff @(posedge clk) begin
		ld8 <= m1.w == 2'd1;
		px  <= W16 && ((ve && me.wr && me.hold && me.xline) || (st_push && mw.xline)) && m1.a.ln[IW+5:6] == ha.ln[IW+5:6];      // (a load that crosses there too overlaps the first line)
		{qh4, ql4} <= half(is_l4(me), oe) & {2{ve && me.wr && me.w == 2'd0 && oe.any}};
		pg  <= {half(is_l4(me), oe) != '0, half(is_l4(m3), o3) != '0, half(is_l4(m2), o2) != '0};
		for (int i = 0; i < SB_N; i++) {ch[i], cl[i]} <= sbv[i] ? half(sb[i].l4, os[i]) & {2{os[i].any}} : half(push_e.l4, ow) & {2{push && sw == SW'(i) && ow.any}};
		pa  <= {ve && me.wr && oe.any, v3 && m3.wr && o3.any, v2 && m2.wr && o2.any};
		pc_ <= {oe.all && me.w == 2'd0, o3.all && o3.same && !m1.nofw && m3.w == 2'd0, o2.all && o2.same && !m1.nofw && m2.w == 2'd0};     // (LSW=16: a wide store forwards from the buffer only)
		for (int i = 0; i < SB_N; i++) begin
			sa[i] <= (sbv[i] && os[i].any) || (push && sw == SW'(i) && ow.any);
			sc[i] <= (sbv[i] ? os[i].all && !(sb[i].wide && (late && late_i == SW'(i) ? hole : shol[i])) : ow.all && !push_e.wide) && !m1.w[1];
			sl[i] <= EXT_SOUND && sbv[i] && sb[i].a.ln == m1.a.ln;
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
	logic                   kon, kref;        // LINE_WB: the bus unit has the blocks kd; the memory has refused them
	acc_t                   ra_q;             // the access being filled or read
	logic                   ra_part;          // ... by the pass over the second line
	logic                   filling;          // a line comes in, into way vic:
	logic [31:6]            fl_ln;
	logic [3:0]             got;              // ... its 16-byte blocks that are here
	logic                   aerr, nofill;     // of the group that waits: its read had a bus error; take no line for it
	logic                   ra_rd;
	logic                   xrun, xok;        // EXT_WRITER: the push is wanted; memory has everything
	logic                   xt2, xte, xtw;    // ... a store into the unit's registers that came too early: DC2, EX, WB
	logic                   mark;             // ... the block of m2.a is marked
	wire logic              cb = d1_cb && !mark;
	logic                   fl_kill;          // ... the unit has written into the line on its way: it is not kept
	logic [WAYS-1:0]        dp;               // ... the ways to drop
	logic [IW-1:0]          dp_set;
	wire logic dp_go = dp != '0 && !k_end && !(filling && dr_done);
	wire logic fbeat = dr_beat && filling;
	logic                   shut;             // EXT_SOUND: the sound unit's line overtakes the stores that wait here: they stay
	logic                   st_free;          // the first store of the buffer can write the data RAMs in this clock
	logic [3:0]             st_blk;           // ... the 16-byte blocks it writes into
	// LSW=16: the long words of a fill are collected to pairs, for one write of 8 lanes.  The last of a block sets `got`
	logic                   fp_v, fp_w, fp_ok;        // a pair waits; is written now; had no error
	logic [2:0]             fp_a;
	logic [1:0]             rk;                       // the long word of the operand that is being read into the hold register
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
`ifndef SYNTHESIS
	// +unsafe: a program that breaks the rules of the unit on purpose (MinimigAGA_TC64, sim/kick/cophcrit.c) runs on, and the lines are counted
	logic unsafe; int n_dd = 0;
	logic [WAYS-1:0][3:0] dd;
	initial unsafe = $test$plusargs("unsafe") != 0;
	/* verilator lint_off BLKSEQ */
	always_ff @(posedge clk) if (!rst && dp_go) for (int w = 0; w < WAYS; w++) if (dp[w] && dd[w] != '0) begin
		if (!unsafe) begin $display("FAIL: dcache: a line with dirty blocks is dropped"); $finish; end
		n_dd = n_dd + 1;
	end
	/* verilator lint_on BLKSEQ */
	final if (n_dd != 0) $display("dcache: %0d lines with dirty blocks were dropped", n_dd);
`endif
	// LSW=16: the data RAMs by lanes, each with its own address on both ports
	logic [7:0][IW+2:0]     raa, rab;
	logic [0:7][7:0]        rda, rdb;
	logic [WAYS-1:0][7:0]   wea, web;
	logic [WAYS-1:0][0:7][7:0] qa, qb;        // DC3
	logic [WAYS-1:0][TW:0]  tq2;              // DC2
	genvar g, h;
	generate for (g = 0; g < WAYS; g++) begin : g_way
		for (h = 0; h < (W16 ? 0 : 2); h++) begin : g_bank
			ap68080_bram #(.AW(IW + 3), .DW(32), .NP(4), .OREG(1)) data (.clk, .we(dwe[g][h]), .wa(dwa[h]), .wd(dwd),
				.ra(dra[h]), .q(dq[g][h]));
		end
		ap68080_bram #(.AW(IW), .DW(TW + 1), .OREG(0)) tag (.clk, .we(twe[g]), .wa(twa), .wd(twd),
			.ra(m1.a.ln[IW+5:6]), .q(tq[g]));
		if (W16) begin : g_lanes
			for (h = 0; h < 8; h++) begin : g_lane
				ap68080_dpram #(.AW(IW + 3), .DW(8)) data (.clk, .aa(raa[h]), .wea(wea[g][h]), .da(rda[h]), .qa(qa[g][h]), .ab(rab[h]), .web(web[g][h]), .db(rdb[h]), .qb(qb[g][h]));
			end
			assign dq[g] = '0;
		end
		else begin : g_lanes
			assign {qa[g], qb[g]} = '0;
		end
		if (W16 && TWO_LN) begin : g_two           // a second copy of the tags, for the line behind
			ap68080_bram #(.AW(IW), .DW(TW + 1), .OREG(0)) tag2 (.clk, .we(twe[g]), .wa(twa), .wd(twd), .ra(set1), .q(tq2[g]));
`ifndef SYNTHESIS
			always_ff @(posedge clk) if (tag2.mem[kln[IW+5:6]] != tag.mem[kln[IW+5:6]]) begin $display("FAIL: dcache: the two copies of the tags differ"); $finish; end
`endif
		end
		else begin : g_two
			assign tq2[g] = '0;
		end
		for (h = 0; h < 4; h++) begin : g_dirty
			wire logic st = dw_pend && !shut && st_free && sb[sr].loc && sb[sr].way[g] && st_blk[h];      // (pop, of a copyback store)
			ap68080_lutram #(.AW(IW), .DW(1)) d (.clk, .we(st || (k_end && (kw[g] || (kcut && kc[g] && !kd[h])))), .wa(k_end ? kln[IW+5:6] : sb[sr].a.ln[IW+5:6]),
				.wd(!k_end), .ra(kln[IW+5:6]), .q(dirty[g][h]));
`ifndef SYNTHESIS
			assign dd[g][h] = d.mem[dp_set];
`endif
		end
`ifndef SYNTHESIS
		// What the way holds, from its fills alone: no drop can change it.  A dirty line goes to this address and no other, and a store goes into no other line, and into none that is on its way:
		// so a line with dirty blocks has a valid tag until it is pushed, and a fill meets none
		logic [31:IW+6] own [1 << IW];
		wire logic      sloc = pop && sb[sr].loc && sb[sr].way[g];
		wire logic [IW-1:0] sset = sb[sr].a.ln[IW+5:6];
		always_ff @(posedge clk) if (!rst) begin
			if (twe[g] && !k_end && !dp_go) own[twa] <= fl_ln[31:IW+6];
			if (ks == K_RD && kc[g] && kln[31:IW+6] != own[kln[IW+5:6]]) begin $display("FAIL: dcache: a line is pushed to a wrong address"); $finish; end
			if (filling && vic[g] && {g_dirty[3].d.mem[fl_ln[IW+5:6]], g_dirty[2].d.mem[fl_ln[IW+5:6]], g_dirty[1].d.mem[fl_ln[IW+5:6]], g_dirty[0].d.mem[fl_ln[IW+5:6]]} != '0) begin $display("FAIL: dcache: a fill into a way with dirty blocks"); $finish; end
			if (!unsafe && ks == K_SEL && ks_w[g] && dirty_q[g] != '0 && !tq[g][TW]) begin $display("FAIL: dcache: a line with dirty blocks has no valid tag"); $finish; end
			if (filling && !(ks inside {K_IDLE, K_LOOK, K_ANS})) begin $display("FAIL: dcache: a push beside a fill"); $finish; end
			if (push && tag.mem[push_e.a.ln[IW+5:6]] == {1'b1, push_e.a.ln[31:IW+6]} && !push_e.way[g] && !(twe[g] && twa == push_e.a.ln[IW+5:6])) begin $display("FAIL: dcache: a store does not know that its line is here"); $finish; end
			if (!unsafe && sloc && (sb[sr].a.ln[31:IW+6] != own[sset] || !tag.mem[sset][TW])) begin $display("FAIL: dcache: a copyback store into a line that is not there"); $finish; end
		end
`endif
	end endgenerate

	ap68080_lutram #(.AW(IW), .DW(2)) turns (.clk, .we(pick), .wa(kln[IW+5:6]), .wd(turn + 2'd1), .ra(mw.a.ln[IW+5:6]), .q(turn_d));

	//----------------------------------------------------------------------
	// DC2
	//----------------------------------------------------------------------
	logic [0:15]            hold_be;          // lanes of the hold register that are valid (LSW=16: slots)
	logic [0:15][7:0]       hold_d;
	logic                   part_ok;          // the pass over the second line is done; hln, hbe, hway, hwp belong to it
	logic                   hwp;              // ... which DTT0/1 protect: the operand faults as a whole, SSW.MA
	logic [WAYS-1:0]        raw, hit;         // the tag is the same; ... or the line is on its way; and the access may use it
	logic                   fl2, fok;         // the line is on its way; ... and what the access needs of it is here
	logic [1:0]             fg;               // ... the blocks of a.ie, a.io
	logic [WAYS-1:0]        fw;               // ... its way
	logic [0:7]             need, fbe;
	logic                   nd, nda;          // something of this line is needed; of this or the next one
	logic                   lost;             // LSW=16: the load had to give port B to a fill
	// LSW=16, TWO_LN: a store over the end of a line whose first pass has found the second line too (xs2, in DC3 xs3, in WB xsw) needs no pass over it: ways, set, last byte and long words there are kept
	logic                   xs2, xs3, xse, xsw, hx, hst;      // hx: the pass that is issued again has come this way; hst: it is a store
	wire logic              xk3 = xs3 && !kill && !(ve && (me.part || xse));      // ... that is kept, if no such pass in front of it, which is issued again, has its own there
	logic [WAYS-1:0]        xway;
	logic [IW-1:0]          xset;
	logic [3:0]             xt, xpm;
	logic                   cr3, h23;         // LSW=16, DC3: the access has a second line that is not in the hold register; but the load has found its bytes there
	logic [0:15]            s3;               // LSW=16: the slots that a pass over the second line reads
	logic [0:15][WAYS-1:0]  hs_n;             // ... way select of every slot
	logic [0:15][7:0]       fd_n;
	logic [0:7][7:0]        fd;
	logic                   fw_sb, conf, conf0, pair, dep2, dep3, depe, ov3, ove;      // pair: every store in front is a half of it
	logic                   fw_all;           // LSW=16: nothing of the load comes from the RAMs
	logic [31:0]            fw_d;
	logic [SB_N-1:0]        one;
	logic [2:0]             pf;
	wire logic              np = m2.part && d1_wp && (m2.wr || m2.wi);      // a second line that is protected is not touched
	always_comb begin
		for (int w = 0; w < WAYS; w++) raw[w] = tq[w] == {1'b1, m2.a.ln[31:IW+6]};
		fok  = fl2 && (fg[0] || (!W16 && m2.a.be[0:3] == '0)) && (fg[1] || (!W16 && m2.a.be[4:7] == '0));
		hit  = (raw | (fw & {WAYS{fok}})) & {WAYS{d1_cach}};
		need = m2.a.be & ~(m2.hold ? hold_be[0:7] : '0);
		// the youngest overlapping store
		pf[0] = pa[0]; pf[1] = pa[1] && !pa[0]; pf[2] = pa[2] && pa[1:0] == '0;
		for (int i = 0; i < SB_N; i++) begin
			one[i] = sa[i];
			for (int j = 1; j < SB_N; j++)    // i + j entered later than i: it lies between i and the next free one
				if (sa[(i+j) % SB_N] && SW'(SW'(i) - sw2) < SW'(SW'(i+j) - sw2)) one[i] = 1'b0;
			if (pa != '0) one[i] = 1'b0;
		end
		fw_sb = pf[2] || |one;
		conf0 = |(pf & ~pc_) || |(one & ~sc) || px;
		pair  = W16 && !px && pa[1:0] == '0 && (!pa[2] || qh4 || ql4) && (sa & ~(ch ^ cl)) == '0;
		conf  = (conf0 && !pair) || lost;
		dep2  = W16 && conf0 && !pair && (pa & ~pg) == '0 && (sa & ~(ch | cl)) == '0;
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
	logic [0:7][WAYS-1:0]   hsb;              // LSW=16: the same of port B
	logic [0:7][7:0]        fdb, lanb;
	logic [3:0][2:0]        ls;               // lane of each byte of the operand, bit 0 = the last byte
	logic [WAYS-1:0]        way3, waye, wayw;
	logic                   miss3, ev3, fl3, l1, l2, full;
	cause_t                 c3, ce, cw;
	logic [31:0]            r;
	always_comb begin
		for (int l = 0; l < 8; l++) begin
			lane[l] = fd3[l]; lanb[l] = fdb[l];
			for (int w = 0; w < WAYS; w++) begin
				if (hs[l][w])  lane[l] |= W16 ? qa[w][l] : dq[w][l/4][8*(3-l%4) +: 8];
				if (hsb[l][w]) lanb[l] |= qb[w][l];
			end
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
		fl2 <= filling && m1.a.ln == fl_ln; fw <= vic;
		fg  <= W16 ? {got[m1.a.t[5:4]], got[m1.a.o[5:4] & {2{!m1.a.sec}}]} : {got[m1.a.io[2:1]], got[m1.a.ie[2:1]]};
		if (!ex_w) me <= m3;
		m3.a.cach <= d1_cach; m3.cb <= cb; m3.blk <= BLOCK_ST && d1_blk;
		if (v2 && m2.part) hwp <= d1_wp && (m2.wr || m2.wi);
		else if (replay && xsw) hwp <= 1'b0;
		m3.flt    <= !m2.part && ((d1_wp && (m2.wr || m2.wi)) || (m2.hold && ((part_ok && hwp) || aerr || (we_ld && m2.rd))));
		sw2 <= sw + SW'(push);                // the free entry after the ones compared in DC1
		// DC2 -> DC3
		for (int l = 0; l < 8; l++) hs[l] <= W16 ? hs_n[l] : fbe[l] ? '0 : hit;
		fd3   <= W16 ? fd_n[0:7] : fd;
		way3  <= hit;
		miss3 <= hit == '0 && !np && ((m2.rd && nd && (W16 ? !fw_all && pa[1:0] == '0 : !fw_sb && pf == '0)) || (m2.wr && d1_cach && cb && de && !(nofill && m2.hold)));
		ev3   <= !np && !d1_cach && raw != '0 && (m2.rd || m2.wr);
		fl3   <= !np && fl2 && (m2.rd || m2.wr) && !(fok && d1_cach && !(m2.wr && cb));
		l1 <= m2.rd && pf[0]; l2 <= m2.rd && pf[1];
		for (int p = 0; p < 4; p++)
			ls[p] <= m2.ea[2:0] + (m2.size == SZ_B ? 3'd0 : m2.size == SZ_W ? 3'd1 : 3'd3) - 3'(p);
		// (an address without an access crosses nothing: the check of an FPU store that is rejected is issued again)
		c3 <= !W16 && m2.xline && (m2.rd || m2.wr) && !(m2.hold && part_ok) ? C_CROSS :
		      !m2.rd || !nda || np             ? (xt2 ? C_CONF : C_NONE) :
		      !d1_cach                         ? C_READ  :
		      conf                             ? C_CONF  : C_NONE;
		// DC3 -> EX
		ld_q <= r;
		if (!ex_w) begin
			waye <= way3;
			ce   <= fl3 ? C_FILL : ev3 ? C_EVICT : cr3 && !h23 ? C_CROSS : c3 == C_NONE && miss3 ? (de && !(nofill && m3.hold) ? C_MISS : C_READ) : c3;
		end
		// EX -> WB
		wayw <= waye;
		dep3 <= dep2 && m2.rd; ov3 <= W16 && m2.rd && (pa != '0 || sa != '0);
		if (!ex_w) begin depe <= dep3; ove <= ov3 || !(v3 && m3.rd); end
		dep_cf <= ve && depe && ce == C_CONF; dep_ov <= W16 && (ove || !ve || me.hold);
		cw   <= ce == C_NONE && full ? C_FULL : ce == C_NONE && !me.part ? C_CONF : ce;
	end

	//----------------------------------------------------------------------
	// EX: can the group complete?
	//----------------------------------------------------------------------
	// (a store that waits in EX for its data: what is fetched meanwhile may have been its line)
	logic          hcode;                     // ... of the second line
	assign st_ln   = {m2.a.ln[31:IW+6], W16 && hx && m2.hold ? ha.ln[IW+5:6] : m2.a.ln[IW+5:6]};
	always_ff @(posedge clk) begin
		ex_code <= ex_w ? ex_code || (me.wr && st_new) : v3 && m3.wr && (st_hit || (m3.xline && hcode));
		if (v3 && (m3.part || xk3)) hcode <= st_hit;      // (xs3: the first line's; that of the second is asked for in the last pass)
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
	wire logic berr = aerr && mw.hold;
	wire logic hwf  = mw.hold && part_ok && hwp;      // the second line is protected
	// LSW=16: the frame of a wide operand is that of its first long word that cannot be read or written, as if it were long words.  (Without a fault this must be the address: ap68080_commit.sv takes an old An from it)
	logic [1:0] ek;                           // ... the long word whose read had a bus error, the first if there are more
	wire logic [1:0] fk = berr ? ek : hwf && mw.w != 2'd0 ? 2'((7'd64 - {1'b0, mw.ea[5:0]}) >> 2) : 2'd0;
	wire logic [31:2] fa = W16 ? mw.ea[31:2] + 30'(fk) : mw.ea[31:2];
	assign wb_ea   = {fa[31:4], {fa[3:2], mw.ea[1:0]} & {4{!mw.l16}}};
	assign wb_ssw  = {!berr && hwf && !(mw.w != 2'd0 && mw.ea[1:0] == 2'd0), !berr, mw.lk, mw.rd && (mw.lk || berr), 1'b0, mw.size == SZ_W || mw.l16, mw.size == SZ_B || mw.l16, 1'b0, mw.l16, mw.a.su, 2'b01};

	//----------------------------------------------------------------------
	// WB: a store enters the buffer (one that crosses lines in two clocks: it runs alone)
	//----------------------------------------------------------------------
	logic        push2, code2;
	acc_t        ha;                          // second line of the crossing access
	logic [WAYS-1:0] hway;
	ap68080_pkg::winfo_t mw_i;                // ... what push2 needs of mw
	logic        hcb, kv;                     // kv: `ks` writes the long word at mnt_a, in ld_q
	logic [31:0] rot, rot_q;
	logic  [1:0] ww_i;                        // ... and se_t's wide, dbl
	acc_t        hd;                          // the first store of the buffer, LSW=16: its next piece, for the bus unit, or with an empty buffer that of ra_q
	logic [31:0] hd_d;
	logic        hd_ok, hd_last, hd_none, hd_sec;      // LSW=16: the data RAMs have it, or get it now; it is the last piece; there is nothing to write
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
		push_e = push2 ? {ha, hway, hcb && hway != '0, mw_i, ww_i, 1'b0} : {mw.a, wayw, mw.cb && wayw != '0, mw.lk, mw.size, 1'b0, mw.w != 2'd0, mw.w[1], is_l4(mw)};
		push_d = push2 ? rot_q : rot;
	end
	logic        jb, jon;                     // BLOCK_ST: the store buffer begins with a whole block; the bus unit has its blocks
	logic        j_1, j_v, j_e, j_pop;        // ... l_1, l_v, l_e; the entry's last long word is read
	logic  [3:0] j_a;
	logic [31:0] j_d;                         // ... the long word, when the bus unit wants it
	assign xi_v    = push && (push2 ? code2 : st_code);
	assign xi_ln   = push_e.a.ln;
	assign dw_pend = scnt != '0;
	assign pop     = jon ? j_pop : dw_pend && !shut && (sb[sr].loc || hd_none ? st_free : dw_rdy && hd_ok && hd_last);         // (one write port; dw_rdy never comes with a beat.  LSW=16: a load may have the ports, or a pair of a fill: hd_ok)
	assign dw_v    = !jon && ((kv && !kon) || (dw_pend && !shut && !sb[sr].loc && hd_ok && !hd_none));      // (kv: the buffer is empty, or shut)
	assign dw      = !kv ? hd : '{ln: mnt_a[31:6], ie: mnt_a[5:3], io: mnt_a[5:3], be: {{4{!mnt_a[2]}}, {4{mnt_a[2]}}}, su: 1'b1, cach: 1'b1, default: '0};
	assign dw_data = jon ? j_d : kv ? ld_q : hd_d;
	assign dw_i    = kv ? '{lk: 1'b0, size: 2'd3, sec: 1'b0} : '{lk: sb[sr].i.lk, size: sb[sr].i.size, sec: hd_sec};
	always_ff @(posedge clk) begin
		ww_i <= {mw.w != 2'd0, mw.w[1]};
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
	typedef enum logic [2:0] {K_IDLE, K_LOOK, K_SEL, K_RD, K_WR, K_END, K_ANS, K_PART} kst_t;
	localparam dcop_t K_ONE = '{all: 1'b0, page: 1'b0, push: 1'b1, vic: 1'b0, keep: 1'b1};      // one line, if it is here; it stays
	st_t   st;
	kst_t  ks;
	ist_t  is;
	dcop_t kop;
	logic  frun;                              // `ks` works for `flush`
	logic  snd;                               // `is` works for snd_req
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
	// EXT_MAP: a push that an interrupt has cut goes on where it was, or it might never end.  cov: sets that are done since the last thing that makes lines dirty that were none of its business (cov0)
	logic [IW-1:0] cov;
	logic       cov0;
	wire logic  kint  = (kcm && kop.push && kop.page && cm_int) || (kx && irq && !(EXT_SOUND && ins));
	always_comb begin
		kinc = kln[IW+5:6] + 1'b1;
		if (!kop.all) for (int i = 6; i < IW; i++) kinc[i] = kln[6+i];
	end
	assign mnt   = ks != K_IDLE;
	assign mnt_a = {kln, kb, kl};
	assign kv    = ks == K_WR;
	logic  krun;                              // LINE_WB: a block goes down the pipe
	wire logic k_1 = (kd & (kd - 4'd1)) == '0;
	wire logic k_v = LINE_WB && kon && (mem_lroom || krun);
	assign dw_ln = kv ? LINE_WB && !kref : jb;
	assign l_1   = jon ? j_1 : k_1;
	assign l_v   = jon ? j_v : k_v;
	assign l_e   = jon ? j_e : k_1 && kl == 2'd3;
	assign l_a   = jon ? j_a : {kb, kl};
	assign k_end = ks == K_END || (EXT_SOUND && (ks == K_ANS || ks == K_PART));
	assign k_tag = k_end && !kop.vic && !kop.keep;
	assign rdy   = ks == K_IDLE;
	assign shut  = EXT_SOUND && ins && ks != K_LOOK;
	// EXT_SOUND: `ks` takes the line of a question in between (ins) and writes it if it must be: in a long push at the start of a set (kn 0) or between two ways of one, and whenever the CPU is held (k_bus).  Then it goes on where it was
	// (ksv, kall).  Stores into that line go first, the others stay behind it.  A part of a set (K_PART) has written a way at least, which is clean then: a push ends, however fast the questions come.
	logic [IW-1:0] ksv;
	logic  kall, klong;
	logic  ins, sok;                          // klong: in a push; sok: the answer
	logic  want;
	assign kset  = kop.all && (!kop.push || dirty == '0);
	always_comb begin
		ks_w = kq & (~kq + 1'b1);
		ks_d = '0; ks_t = '0;      // (a line that was dropped although it was changed (a program that breaks the unit's rules) has no address any more: the tag is the last fill's.  Nothing is written for it)
		for (int w = 0; w < WAYS; w++) if (ks_w[w]) begin ks_d |= dirty_q[w] & {4{tq[w][TW]}}; ks_t |= tq[w][TW-1:0]; end
		if (!kop.push) ks_d &= kop.page || kop.all ? 4'd0 : ~(4'd1 << knm);
		kb = kd[0] ? 2'd0 : kd[1] ? 2'd1 : kd[2] ? 2'd2 : 2'd3;
	end
	always_ff @(posedge clk) begin
		klast   <= kop.vic || !kop.page || (!kop.all ? kinc[5:0] == rp[5:0] : rm == '1 ? kinc == rp : kln[IW+5:6] == rp && !kfst);
		kmark   <= kinc[2:0] == '0 && (!kop.all || kinc[4:3] == '0);
		dirty_q <= dirty;
		kn <= kn + 3'd1;
		case (ks)
			K_LOOK: if (EXT_SOUND && want && kop.page && kop.push && kn == '0) begin
					ins <= 1'b1; ksv <= kln[IW+5:6]; kall <= kop.all; klong <= 1'b1;
					kop <= K_ONE; kln <= snd_ln; kn <= 3'd0;
				end
				else if (filling || (EXT_SOUND && ins && sl != '0)) kn <= 3'd0;      // (its tag is not there yet; a store into it waits)
				else if (kset) begin kw <= '1; ks <= K_END; end
				else if (kn == 3'd3) begin                    // the tags are there
					kq <= kop.vic ? vic : kop.all ? {|dirty[3], |dirty[2], |dirty[1], |dirty[0]} & (kfst ? rm : '1) : raw;
					kw <= kop.vic ? vic : !kop.all ? raw : kfst ? rm : '1;
					if (EXT_SOUND) kc <= '0;
					ks <= K_SEL;
				end
			K_SEL: begin
				kl <= 2'd0; kn <= 3'd0;
				if (LINE_WB) kref <= 1'b0;
				if (kq == '0) begin
					if (!(EXT_SOUND && ins && dw_bus)) ks <= EXT_SOUND && ins ? K_ANS : K_END;      // (the answer: it is in memory)
					if (kcut) kw <= kw & ~kc;
				end
				else if (kcut || (kint && kmay)) begin
					ks <= K_END; kcut <= 1'b1; kpart <= 1'b1;
					kw <= kw & ~kq & ~(kc & {WAYS{kcut}});
					if (!kcut) kc <= '0;                      // nothing of this way has been written
					rp <= kln[IW+5:6]; rm <= ~(EXT_MAP && kx && kcut ? kc : ks_w) + 1'b1;      // (cut half way in a line: it comes again; not CPUSH's, which must end with an interrupt behind every 16 bytes too)
				end
				else if (EXT_SOUND && want && kop.all && kc != '0) begin ks <= K_PART; kw <= kw & ~kq; end
				else begin
					kq <= kq & ~ks_w; kc <= ks_w; kd <= ks_d;
					if (kop.vic || kop.all) kln[31:IW+6] <= ks_t;      // (found by its tag: kln has it, and a page goes on with it; a drop may have written the way's tag since)
					if (ks_d != '0) ks <= K_RD;
				end
			end
			K_RD: if (kn == 3'd5) begin
				ks <= K_WR;                                   // ld_q has it
				if (EXT_MAP && kx && !wt && !mark && !(EXT_SOUND && ins)) begin     // (DC2 has had this address for two clocks) a line that nobody else uses stays dirty
					ks <= K_SEL; kw <= kw & ~kc;
					if (EXT_SOUND) kc <= '0;                  // (nothing done: no K_PART for it)
				end
			end
			K_WR: if (jon) ;                                  // (the bus unit still has blocks of the store buffer)
			else if (dw_ln || kon) begin
				if (dw_rdy) kon <= 1'b1;
				if (k_v) begin
					kl <= kl + 2'd1; krun <= kl != 2'd3;
					if (kl == 2'd3) kd[kb] <= 1'b0;
				end
				if (mem_lno) kref <= 1'b1;
				if (kon && w_end) begin
					kon <= 1'b0;                              // (refused: ld_q still has the first long word)
					if (!kref) begin ks <= K_SEL; if (!(EXT_SOUND && ins)) kmay <= 1'b1; end
				end
			end
			else if (dw_rdy) begin
				kl <= kl + 2'd1; kn <= 3'd0;
				if (kl == 2'd3) begin kd[kb] <= 1'b0; if (!(EXT_SOUND && ins)) kmay <= 1'b1; end
				ks <= kl == 2'd3 && ((kd & (kd - 4'd1)) == '0 || kint) ? K_SEL : K_RD;
				if (kl == 2'd3 && (kd & (kd - 4'd1)) != '0 && kint) kcut <= 1'b1;
			end
			K_END: begin
				kn <= 3'd0; ks <= K_LOOK;
				kln[IW+5:6] <= kinc;
				kfst <= 1'b0;
				if (kmark) kmay <= 1'b1;
				if (kinc[5:0] == '0 && (!kop.all || kinc == '0)) cm_wrap <= 1'b1;
				if (kx && !kcut && !(kfst && rm != '1 && cov == '0)) cov <= cov + 1'b1;      // (0 again behind the last)
				if ((EXT_MAP && kx ? cov == '1 : klast) && !kcut) ks <= K_IDLE;
				else if (kcut || (kint && (kmay || kmark))) begin
					ks <= K_IDLE; cm_cut <= 1'b1;
					if (!kpart) begin rp <= EXT_MAP && kx && kcut ? kln[IW+5:6] : kinc; rm <= '1; end
				end
			end
			K_ANS: if (EXT_SOUND) begin                       // K_END of the sound unit's line
				ins <= 1'b0; kn <= 3'd0; ks <= klong ? K_LOOK : K_IDLE;
				kop <= '{all: klong && kall, page: klong, push: 1'b1, vic: !klong && wf, keep: klong && kx}; kln <= {cm_addr[31:IW+6], ksv};      // (the page of a CPUSHP; with a push of everything, or in front of a fill, these bits say nothing)
			end
			K_PART: if (EXT_SOUND) begin kn <= 3'd0; ks <= K_LOOK; end      // K_END of the ways that are done: the set comes again
			default: ;
		endcase
		if (replay) begin kop <= '{all: 1'b0, page: 1'b0, push: 1'b1, vic: cw == C_MISS, keep: 1'b0}; kln <= mw.a.ln; end
		if (cm) begin
			kop <= cm_op; kln <= cm_addr[31:6]; knm <= cm_addr[5:4];
			if (cm_op.page) kln[11:6] <= rp[5:0];
			if (cm_op.all)  kln[IW+5:6] <= rp;
		end
		if (k_if || k_look) kln <= k_look && s_ask ? snd_ln : if_ln;
		if (k_if) kop <= K_ONE;
		if (k_fl) begin kop <= '{all: 1'b1, page: 1'b1, push: 1'b1, vic: 1'b0, keep: k_x}; kln[IW+5:6] <= rp; end
		if (EXT_SOUND && k_bus) begin ins <= 1'b1; ksv <= kln[IW+5:6]; kop <= K_ONE; klong <= 1'b0; kln <= snd_ln; ks <= K_LOOK; kn <= 3'd0; kcut <= 1'b0; end
		if (cm || k_go || k_if || k_fl) begin
			ks <= K_LOOK; kn <= 3'd0;
			kcm <= cm; kfst <= 1'b1; kmay <= 1'b0; kcut <= 1'b0; kpart <= 1'b0; cm_wrap <= 1'b0;
			if (cm || k_x) cm_cut <= 1'b0;
			kx <= k_x;
		end
		if (cov0 || rst || (cm && cm_op.page)) cov <= '0;      // (a CPUSHA or CPUSHP may move rp)
		if (rst) begin
			kcm <= 1'b0; kx <= 1'b0; kfst <= 1'b1; kmay <= 1'b0; kcut <= 1'b0; kpart <= 1'b0; cm_wrap <= 1'b0; cm_cut <= 1'b0; rp <= '0; rm <= '1;
			ks <= K_LOOK; kop <= '{all: 1'b1, page: 1'b1, push: 1'b0, vic: 1'b0, keep: 1'b0}; kln <= '0;
			ins <= 1'b0;
		end
		if (rst || !LINE_WB) begin kon <= 1'b0; krun <= 1'b0; kref <= 1'b0; end
	end
`ifndef SYNTHESIS
	always_ff @(posedge clk) if (!rst && ks == K_END && kcm && !(EXT_SOUND && ins) && kop.page && !kop.all && kln[31:12] != cm_addr[31:12]) begin
		$display("FAIL: dcache: a push of one page has gone on in another"); $finish;
	end
`endif
	// a fill, when the stores have left: at once if the victim has nothing to write
	logic wf, ra_end;                         // the access that waits: wants a line; needs all of it
	// EXT_SOUND: the CPU is held: it waits for a read, for room in the store buffer, for a miss (not for a line that must leave: `ks` has only the set of kln again then), or stands still.  Nothing enters the store buffer
	wire logic cpu_w = (st == W_BUS && !dr_done) || st == W_FULL || (wf && (st == W_VIC || st == W_LINE)) || (st == W_STOP && clear);
	wire logic k_bus = EXT_SOUND && want && cpu_w && rdy;
	wire logic s_in  = EXT_SOUND && (ins || k_bus);                 // what the CPU waits for waits
	wire logic v_go = st == W_VIC && !dw_pend && !filling && !s_in;      // (kln: the line that is wanted, or in the way)
	wire logic k_go = v_go && (!wf || dirty[turn] != '0);
	assign pick = v_go && wf;
	wire logic f_rdy = wf && ((v_go && !k_go) || (st == W_LINE && rdy));
	logic      f_go;                          // the fill starts
	wire logic replay = kill && !redir;
	wire logic stop   = flush || xrun || is == I_STOP || is == I_RUN;
	wire logic still  = st == W_STOP && clear && !dw_pend;          // nothing is under way here, and nothing comes
	logic iok;                                // EXT_SOUND: the fetch has its answer; it may wait long for the bus, and the sound unit is not kept by that
	wire logic ifq    = if_v && !(EXT_SOUND && iok);
	wire logic s_ask  = EXT_SOUND && snd_req && !sok;     // it goes first, and a fetch that waits for the stores makes room: a stream of them could keep both waiting
	wire logic k_look = is == I_IDLE && (ifq || s_ask) && st == W_GO && rdy && !replay && !cm;     // ... only the dirty bits
	wire logic k_if   = is == I_STOP && still && !s_in && !(EXT_SOUND && snd);
	assign want = EXT_SOUND && snd_req && !sok && !ins && is != I_CHK && !(is == I_OK && snd);
	wire logic k_fl   = ((flush && !flushed) || xrun) && !frun && still && rdy && !s_in && is != I_STOP;
	assign k_x        = k_fl && !(flush && !flushed);
	wire logic if_now = is == I_CHK && !dw_pend && (!(if_dc || snd) || dirty == '0) && !(snd && dw_busy);      // (what reads an instruction line comes behind a store on the bus; the sound unit has a way of its own)
	assign if_ok = ((if_now || is == I_OK) && !snd) || (EXT_SOUND && iok);
	always_ff @(posedge clk) begin
		case (is)
			I_IDLE:  if ((ifq && !if_dc) || k_look) is <= I_CHK;     // (a store that leaves EX with the fill's start is in the buffer then)
			I_CHK:   if (if_now) is <= I_OK;
			         else if (((if_dc || snd) && (replay || cm || k_fl)) || (s_ask && !snd)) is <= I_IDLE;     // kln is taken
			         else if (!dw_pend || snd) is <= I_STOP;
			I_STOP:  if (k_if) is <= I_RUN;
			I_RUN:   if (rdy) is <= I_OK;                      // (a fetch's)
			default: if (snd ? !snd_req : !if_v || EXT_SOUND) is <= I_IDLE;
		endcase
		if (EXT_SOUND && is == I_IDLE) snd <= s_ask && k_look;
		if (k_fl) frun <= 1'b1;
		else if (frun && rdy) begin frun <= 1'b0; if (!kx) flushed <= 1'b1; end
		if (!flush) flushed <= 1'b0;
		if (EXT_SOUND) begin
			if (!snd_req) sok <= 1'b0;
			if (!if_v) iok <= 1'b0; else if (is == I_OK && !snd) iok <= 1'b1;
			if (ks == K_ANS) begin sok <= 1'b1; if (snd) is <= I_IDLE; end      // (it was in I_STOP, or nowhere)
		end
		if (rst) begin is <= I_IDLE; frun <= 1'b0; flushed <= 1'b0; snd <= 1'b0; sok <= 1'b0; iok <= 1'b0; end
	end
	assign snd_ok = (is == I_OK && snd) || (EXT_SOUND && sok);
	assign solo    = part_ok;
	assign solo3   = W16 && part_ok && hst;
	assign st_cnt  = 3'(scnt);
	assign dr_v    = (filling || st == W_BUS) && !dw_pend;     // (nothing else comes before the bus unit has taken a fill)
	assign f_go = f_rdy && !s_in;
	assign dr_fill = filling;
	// what the access that waits still needs.  LSW=4: all of it at once; LSW=16: its long words (rk), lowest address first, each once
	logic        ra_here, ra_want, rlast;     // ... its bytes of the line on its way are here; the long word that comes is one of them; this is the last read for it
	logic [0:15] ra_s, mw_s;                  // ... its lanes (slots) in this line; those of the group in WB
	always_ff @(posedge clk) begin
		if (rst) begin
			st <= W_LINE; go <= 1'b0; part_next <= 1'b0; part_ok <= 1'b0; hold_be <= '0; hx <= 1'b0;
			filling <= 1'b0; wf <= 1'b0; got <= '0; aerr <= 1'b0; nofill <= 1'b0;
		end
		else begin
			if (pick) vic <= WAYS'(1) << turn;
			if (f_go) begin filling <= 1'b1; wf <= 1'b0; got <= '0; end
			if (!W16 && fbeat && dr_word[1:0] == 2'd3 && !dr_err && !dr_bad) got[dr_word[3:2]] <= 1'b1;
			if (W16 && fp_w && fp_a[0] && fp_ok) got[fp_a[2:1]] <= 1'b1;
			if (filling && dr_done) filling <= 1'b0;
			case (st)
				W_GO:    if (stop && go) begin st <= W_STOP; go <= 1'b0; end
				W_STOP:  if (!stop && !s_in) begin st <= W_GO; go <= 1'b1; end
				W_VIC:   if (k_go) st <= W_LINE; else if (f_go) st <= W_FILL;
				W_LINE:  if (f_go) st <= W_FILL;
				         else if (rdy && !s_in) begin st <= W_GO; go <= 1'b1; end
				W_FILL:  if (!filling || (!ra_end && ra_here)) begin
					st <= W_GO; go <= 1'b1;
				end
				W_FULL:  if (scnt <= (SW+1)'(1) && !s_in) begin st <= W_GO; go <= 1'b1; end
				W_BUS:   if (dr_done && !filling && rlast) begin
					if (EXT_SOUND && !rdy) st <= W_LINE;            // (`ks` is at the sound unit's line)
					else begin st <= W_GO; go <= 1'b1; end
					hold_be <= hold_be | ra_s;
					if (ra_part) begin part_next <= 1'b0; part_ok <= 1'b1; end
				end
				default: ;
			endcase
			// an error in what the operand needs; the group then comes for its address, not for another pass
			if (dr_beat && dr_bad && (!filling || (st == W_FILL && ra_rd && ra_want))) begin
				aerr <= 1'b1; part_next <= 1'b0;
			end
			if (dr_done && filling && dr_err) nofill <= 1'b1;
			if (replay) begin
				if (!mw.hold) begin hold_be <= '0; part_ok <= 1'b0; hx <= 1'b0; part_next <= 1'b0; aerr <= 1'b0; nofill <= 1'b0; end
				case (cw)
					C_NONE: begin             // the pass over the second line has what it needs
						part_next <= 1'b0; part_ok <= 1'b1;
						if (mw.rd) hold_be <= (mw.hold ? hold_be : '0) | mw_s;
					end
					C_CROSS: begin
						part_next <= !xsw; part_ok <= xsw; hx <= xsw;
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
		if (replay) hst <= mw.wr && !mw.rd;
		if (replay) begin ra_q <= mw.a; turn <= turn_d; ra_part <= mw.part; ra_rd <= mw.rd; ra_end <= (mw.wr && mw.cb) || !mw.a.cach; end
		if (f_go) fl_ln <= ra_q.ln;
		if (v3 && (m3.part || xk3)) begin
			ha <= m3.a; hway <= xs3 ? xway : way3; hcb <= m3.cb;
			if (xs3) begin ha.ln[IW+5:6] <= xset; ha.t <= {2'd0, xt}; ha.pm <= xpm; ha.sec <= 1'b1; end
		end
		if (EXT_MAP && xrun) hcb <= 1'b0;                     // (the push came between the two halves of a store: what cb was then no longer holds)
		for (int l = 0; l < 8; l++)
			if (!W16) begin
				if (v3 && m3.part && m3.a.be[l])                 hold_d[l] <= lane[l];
				else if (dr_beat && !filling && dr_be[l])        hold_d[l] <= dr_data[8*(3-l%4) +: 8];
			end
			else for (int k = 0; k < 2; k++)
				if (v3 && m3.part && s3[8 * k + l])                               hold_d[8 * k + l] <= k == 0 ? lane[l] : lanb[l];
				else if (dr_beat && !filling && dr_be[l] && rk[1] == 1'(k))       hold_d[8 * k + l] <= dr_data[8*(3-l%4) +: 8];
		if (!W16) hold_d[8:15] <= '0;
	end

	//----------------------------------------------------------------------
	// what depends on the width of the path
	//----------------------------------------------------------------------
	generate if (!W16) begin : g_w4
		assign nd = need != '0;
		assign nda = nd;
		assign {cr3, h23, lost, set1, fw_all, xs2, xs3, xse, xsw, xway, xset, xt, xpm} = '0;
		assign {raa, rab, rda, rdb, wea, web} = '0;
		assign {hs_n, fd_n, hsb, fdb, s3} = '0;
		assign {fp_v, fp_w, fp_ok, fp_a, rk, ek} = '0;
		assign {shol, hole, late, late_i, late_x} = '0;
		assign ld_w = '0;
		assign st_free = !fbeat;
		always_comb for (int b = 0; b < 4; b++)
			st_blk[b] = (sb[sr].a.ie[2:1] == 2'(b) && sb[sr].a.be[0:3] != '0) || (sb[sr].a.io[2:1] == 2'(b) && sb[sr].a.be[4:7] != '0);
		assign hd = sb[sr].a;
		assign hd_d = sbd[sr];
		assign {hd_ok, hd_last, hd_none, hd_sec} = {3'b110, sb[sr].i.sec};
		assign ra_here = (got[ra_q.ie[2:1]] || ra_q.be[0:3] == '0) && (got[ra_q.io[2:1]] || ra_q.be[4:7] == '0);
		assign ra_want = (dr_word == {ra_q.ie, 1'b0} && ra_q.be[0:3] != '0) || (dr_word == {ra_q.io, 1'b1} && ra_q.be[4:7] != '0);
		assign rlast = 1'b1;
		assign ra_s = {ra_q.be, 8'd0};
		assign mw_s = {mw.a.be, 8'd0};
		assign dr = ra_q;
		assign {jb, jon, j_1, j_v, j_e, j_pop, j_a, j_d} = '0;
	end
	else begin : g_w16
		// the long word k of an operand, as far as it lies in the line of `a`, for the bus unit.  b: the bytes that count, by address modulo 16
		function automatic acc_t piece(input acc_t a, input logic [1:0] k, input logic [0:15] b);
			logic [5:0] s, p, q;
			s = a.o + {2'd0, k, 2'b00};
			p = a.sec && s[5] ? 6'd0 : s;                                       // (it begins in the line before)
			q = 6'(a.t - s) < 6'd4 ? a.t : s + 6'd3;
			piece = a;
			piece.io = p[5:3]; piece.ie = q[5:3];
			for (int l = 0; l < 8; l++)
				if (q[5:3] == p[5:3]) piece.be[l] = 3'(l) >= p[2:0] && 3'(l) <= q[2:0] && b[{p[3], 3'(l)}];
				else                  piece.be[l] = 3'(l) >= p[2:0] ? b[{p[3], 3'(l)}] : 3'(l) <= q[2:0] && b[{q[3], 3'(l)}];
		endfunction
		// the bytes of an operand in the line of `a`, by address modulo 16
		function automatic logic [0:15] span(input acc_t a);
			logic [5:0] f;
			f = a.o & {6{!a.sec}};
			for (int i = 0; i < 16; i++)
				span[i] = 4'(i) < f[3:0] ? a.t[5:4] != f[5:4] && 4'(i) <= a.t[3:0] : a.t[5:4] != f[5:4] || 4'(i) <= a.t[3:0];
		endfunction
		function automatic logic [1:0] lowest(input logic [3:0] m);
			lowest = m[0] ? 2'd0 : m[1] ? 2'd1 : m[2] ? 2'd2 : 2'd3;
		endfunction

		// WB: line, last byte and ways of a wide store enter at once, its data and which bytes of it (st_w, st_be) a clock later.  Until then the entry does not leave and counts as
		// written from the first to the last byte, and a load that needs one of them comes again
		// by address modulo 16, in two copies: for the store that leaves, for forwarding.  A store that crosses lines has its data once, where its second entry is (sx)
		logic [SB_N-1:0]   sx;
		logic [0:15][7:0]  h_w, f_w;
		logic [SB_N-1:0][0:15] sbm;               // every store: the bytes to write, in its line
		logic [SB_N-1:0][3:0]  spm;               // ... the long words of the operand with such a byte; none: the entry goes without a request
		logic [SB_N-1:0][3:0]  sbk;               // ... the 16-byte blocks with such a byte: no other may be marked dirty, for memory may be newer there
		logic [5:0]        lo;
		logic [0:15][7:0]  sw_x, sw_r;            // turned by the lower two bits of the address, by all four
		logic [0:15]       be_x, be_r;
		logic [1:0][3:0]   wr_r, pm_r;            // ... up to the next multiple of 16, behind it; in the first, the second line
		logic [1:0][3:0]   bk_r;                  // the blocks in the first, the second line
		logic [15:0]       nb;
		logic              l8;
		assign nb = {8'hFF, {8{!l8}}};
		assign hole = (st_be | ~nb) != '1;
		// (the youngest store that a load overlaps, as in `one`, but for those in EX: then this does not count)
		logic [SW-1:0]     fi, fh, fl_;           // fh, fl_: that has the first, the last half
		wire logic         fwh = qh4 || ch != '0, fwlo = ql4 || cl != '0;
		assign fw_all = fwh && (fwlo || !ld8);
		always_comb begin
			fi = sw2; fh = sw2; fl_ = sw2;
			for (int k = SB_N; k > 0; k--) begin
				if (sa[SW'(int'(sw2) - k)]) fi  = SW'(int'(sw2) - k);
				if (ch[SW'(int'(sw2) - k)]) fh  = SW'(int'(sw2) - k);
				if (cl[SW'(int'(sw2) - k)]) fl_ = SW'(int'(sw2) - k);
			end
		end
		wire logic [SW-1:0] sw_a = late_i + SW'(late_x), h_a = sr + SW'(sx[sr]), f_a = fi + SW'(sx[fi]);
		ap68080_lutram #(.AW(SW), .DW(128)) data_h (.clk, .we(late), .wa(sw_a), .wd(sw_r), .ra(h_a), .q(h_w));
		ap68080_lutram #(.AW(SW), .DW(128)) data_f (.clk, .we(late), .wa(sw_a), .wd(sw_r), .ra(f_a), .q(f_w));
		always_comb begin
			for (int a = 0; a < 16; a++) begin
				sw_x[a] = '0; be_x[a] = 1'b0;
				for (int k = 0; k < 4; k++) if (lo[1:0] == 2'(k)) begin sw_x[a] = st_w[8 * ((15 - a + k) % 16) +: 8]; be_x[a] = st_be[(15 - a + k) % 16] && nb[(15 - a + k) % 16]; end
			end
			for (int a = 0; a < 16; a++) begin
				sw_r[a] = '0; be_r[a] = 1'b0;
				for (int k = 0; k < 4; k++) if (lo[3:2] == 2'(k)) begin sw_r[a] = sw_x[(a + 16 - 4 * k) % 16]; be_r[a] = be_x[(a + 16 - 4 * k) % 16]; end
			end
			wr_r = '0;
			for (int i = 0; i < 16; i++) if (st_be[15 - i] && nb[15 - i]) wr_r[{1'b0, lo[3:0]} + 5'(i) > 5'd15][i / 4] = 1'b1;
			pm_r = {wr_r[1], wr_r[0] | (wr_r[1] & {4{!late_x}})};
			bk_r[0] = 4'(wr_r[0] != '0) << lo[5:4] | 4'(wr_r[1] != '0 && !late_x) << 2'(lo[5:4] + 2'd1);
			bk_r[1] = 4'(wr_r[1] != '0);
		end
		always_ff @(posedge clk) begin
			late <= st_push && mw.w != 2'd0 && !rst; late_i <= sw; late_x <= mw.xline; lo <= mw.a.o; l8 <= !mw.w[1];
			if (push) sx[sw] <= !push2 && mw.xline;
			for (int i = 0; i < SB_N; i++) begin
				logic one_, two_;
				one_ = late && late_i == SW'(i); two_ = late && late_x && SW'(late_i + 1'b1) == SW'(i);
				if (one_ || two_) shol[i] <= hole;
				sbm[i] <= (push && sw == SW'(i) ? span(push_e.a) : sbm[i]) & (one_ || two_ ? be_r : '1);
				if (one_ || two_) spm[i] <= pm_r[two_]; else if (push && sw == SW'(i)) spm[i] <= push_e.a.pm;
				if (one_ || two_) sbk[i] <= bk_r[two_]; else if (push && sw == SW'(i)) sbk[i] <= 4'd1 << push_e.a.t[5:4] | 4'd1 << (push_e.a.o[5:4] & {2{!push_e.a.sec}});
			end
		end

		// DC1: who gets the ports of the data RAMs.  A: a load, else a store of 16 bytes, which takes both.  B: the second half of a load of 16 bytes, a fill, a store of up to 8 bytes.
		// A pair of a fill goes first when the next one is here, or when the line gets its tag: so neither tag nor `got` is ever ahead of the data.  Then the load is issued again (lost)
		wire se_t  he     = sb[sr];                       // the first store
		logic      rdone;                         // the first store has written the RAMs already; the bus unit does not have all of it
		wire logic ld1    = d1_v && d1.rd;
		wire logic ldw    = ld1 && d1.wide[1];
		wire logic fp_must = fp_v && ((fbeat && dr_word[0]) || (filling && dr_done));
		wire logic ld_b   = ldw && !fp_must;
		assign     fp_w   = fp_v && !ld_b;
		wire logic wait_d = late && late_i == sr;
		assign     st_blk  = sbk[sr];
		assign     st_free = !fp_v && !(he.dbl ? ld1 : ldw) && !wait_d;
		wire logic st_wr  = dw_pend && !shut && !rdone && st_free;            // it writes
		assign     set1   = d1.row2[IW+5:6];      // (counts only if the operand crosses, and then ea + 16 is in the next line)
		wire logic [2:0][IW+2:0] row = {d1.row2[IW+5:3], d1.row1[IW+5:3], d1.ea[IW+5:3]};
		logic [31:0] fp_lo;
		logic [0:7][7:0] fp_d;
		wire logic [0:15] h_be = sbm[sr];
		logic [0:15] h_lt;                        // the byte lies in the next 16
		logic [0:15][7:0] h_d;
		logic [5:0]  h_f;                         // its first byte
		always_comb begin
			h_d = he.wide ? h_w : {4{sbd[sr]}};
			h_f = he.a.o & {6{!he.a.sec}};
			for (int a = 0; a < 16; a++) h_lt[a] = 4'(a) < h_f[3:0];
			for (int l = 0; l < 8; l++) begin
				logic lt, p;
				lt = 3'(l) < d1.ea[2:0];
				p  = he.dbl || (h_f[3] ^ (3'(l) < h_f[2:0]));      // the half of 16 that a store of up to 8 bytes has in this lane
				raa[l] = ld1 || !he.dbl || !dw_pend || shut ? (lt ? row[1] : row[0]) : {he.a.ln[IW+5:6], 2'(h_f[5:4] + 2'(h_lt[l])), 1'b0};
				rda[l] = h_w[l];
				rab[l] = ld_b ? (lt ? row[2] : row[1]) : fp_v ? {fl_ln[IW+5:6], fp_a} : {he.a.ln[IW+5:6], 2'(h_f[5:4] + 2'(h_lt[{p, 3'(l)}])), p};
				rdb[l] = fp_v ? fp_d[l] : h_d[{p, 3'(l)}];
				for (int w = 0; w < WAYS; w++) begin
					wea[w][l] = st_wr && he.dbl && he.way[w] && h_be[l];
					web[w][l] = fp_v ? fp_w && vic[w] : st_wr && he.way[w] && h_be[{p, 3'(l)}];
				end
			end
		end
		always_ff @(posedge clk) begin
			if (fbeat && !dr_word[0]) fp_lo <= dr_data;
			if (fp_w) fp_v <= 1'b0;
			if (fbeat && dr_word[0]) begin fp_v <= 1'b1; fp_a <= dr_word[3:1]; fp_d <= {fp_lo, dr_data}; fp_ok <= !dr_err && !dr_bad; end
			rdone <= !pop && (rdone || st_wr);
			lost  <= ldw && fp_must;
			if (rst) begin fp_v <= 1'b0; rdone <= 1'b0; end
		end

		// DC2: each slot's line is known in registers.  s1: of the line of m2.a; s2: of the next one (TWO_LN)
		logic [0:15]     s1, s2, n1, se;
		logic            xl2;                     // both lines are looked up
		logic [WAYS-1:0] raw2;
		logic [IW-1:0]   xset2;
		logic [3:0]      xt2_, xpm2;
		logic            flx;
		// (one 16 KB block: protection, mode and marks are those of the first line.  Write-through: it need not be here, but must not have been on its way when the tags were read)
		assign xs2 = m2.wr && !m2.rd && xl2 && !(m2.hold && part_ok) && d1_cach && (raw2 != '0 || (!cb && !flx));
		logic [7:0]      qh, ql;                  // the half of 16 in which this lane's byte of the first eight lies; it is one of the last four
		logic [0:7][7:0] fwl;
		wire logic [31:0] fdh = qh4 ? push_d : sbd[fh], fdl = ql4 ? push_d : sbd[fl_];
		wire logic       fww = sb[fi].wide && !pa[2];
		wire logic [0:15] held = hold_be & {16{m2.hold}};
		assign nd  = (s1 & ~held) != '0;
		assign nda = nd || (s2 & ~held) != '0;
		always_ff @(posedge clk) begin
			s1  <= slots(d1.ea[5:0], d1.size, d1.wide, d1.part);
			s2  <= slots(d1.ea[5:0], d1.size, d1.wide, 1'b1) & {16{m1.xline}};
			xl2 <= TWO_LN && m1.xline && set1 != '0;
			for (int l = 0; l < 8; l++) begin qh[l] <= d1.ea[3] ^ (3'(l) < d1.ea[2:0]); ql[l] <= d1.wide[0] && 3'(3'(l) - d1.ea[2:0]) > 3'd3; end
			flx <= filling; xset2 <= set1; xt2_ <= last1[3:0];
			for (int k = 0; k < 4; k++) xpm2[k] <= 4'(4 * k) <= bytes1(d1.size, d1.wide) && (5'({1'b0, d1.ea[5:2]} + 5'(k)) > 5'd15 || ({1'b0, d1.ea[5:2]} + 5'(k) == 5'd15 && d1.ea[1:0] != 2'd0));
			xs3 <= xs2; xway <= raw2; xset <= xset2; xt <= xt2_; xpm <= xpm2;
			if (!ex_w) xse <= xs3;
			xsw <= xse;
			cr3 <= m2.xline && (m2.rd || m2.wr) && !(m2.hold && part_ok);
			h23 <= m2.rd && !m2.wr && xl2 && d1_cach && raw2 != '0;      // (what it writes there needs the pass over the second line: way, protection)
			s3  <= s1;
			if (!ex_w) se <= s3;
			mw_s <= se;
		end
		always_comb begin
			for (int w = 0; w < WAYS; w++) raw2[w] = tq2[w] == {1'b1, m2.a.ln[31:IW+6]};
			n1 = s1 & ~held;
			for (int l = 0; l < 8; l++) if (ql[l] ? fwlo : fwh) n1[l] = 1'b0;
			for (int s = 0; s < 16; s++) for (int w = 0; w < WAYS; w++)
				hs_n[s][w] = d1_cach && ((n1[s] && (raw[w] || (fw[w] && fok))) || (s2[s] && !held[s] && raw2[w]));
			for (int l = 0; l < 8; l++) begin
				fwl[l] = fww ? f_w[{qh[l], 3'(l)}] : ql[l] ? fdl[8*(3-l%4) +: 8] : fdh[8*(3-l%4) +: 8];
				fd_n[l]     = held[l] ? hold_d[l] : (ql[l] ? fwlo : fwh) ? fwl[l] : 8'd0;
				fd_n[8 + l] = held[8 + l] ? hold_d[8 + l] : 8'd0;
			end
		end

		// DC3
		logic [95:0] ldr;
		wire logic [2:0] e3 = m3.ea[2:0];
		always_ff @(posedge clk) begin
			for (int l = 0; l < 8; l++) begin hsb[l] <= hs_n[8 + l]; fdb[l] <= fd_n[8 + l]; end
			for (int i = 0; i < 4; i++) ldr[8*(11-i) +: 8] <= lane[3'(e3 + 3'd4 + 3'(i))];
			for (int i = 0; i < 8; i++) ldr[8*(7-i) +: 8]  <= lanb[3'(e3 + 3'(i))];
		end
		assign ld_w = {ld_q, ldr};

		// the first store to the bus: its long words, lowest address first, those without a byte left out.  It stays until the last one is taken and the RAMs have it
		logic [3:0]  pdone;
		wire logic [3:0] hm = spm[sr] & ~pdone;
		wire logic [1:0] hk = lowest(hm);
		wire logic [5:0] hs_ = he.a.o + {2'd0, hk, 2'b00};
		assign hd      = piece(dw_pend ? he.a : ra_q, dw_pend ? hk : rk, h_be | {16{!dw_pend}});      // (a read is not taken while a store is here)
		assign dr      = hd;
		assign hd_none = hm == '0;
		assign hd_last = (hm & (hm - 4'd1)) == '0;
		assign hd_ok   = (rdone || st_free || he.way == '0) && !wait_d;
		assign hd_sec  = he.a.sec && hs_[5];                                    // (its long word began in the line before)
		always_comb for (int b = 0; b < 4; b++) hd_d[8*(3-b) +: 8] = h_d[{2'(hs_[3:2] + 2'(2'(b) < hs_[1:0])), 2'(b)}];
		always_ff @(posedge clk)
			if (rst || pop) pdone <= '0;
			else if (jon ? j_v : dw_v && !kv && dw_rdy && !dw_ln) pdone <= pdone | (hm & ~(hm - 4'd1));

		// blocks to the bus.  A block that begins in entry i: that one alone (16 bytes), or it and the next one (8 each)
		if (BLOCK_ST && LINE_WB) begin : g_blk
			logic [SB_N-1:0] bk, cn, bh, be_;         // entry: may be (part of) a block; begins where the one before it ends, in its line; ... is here, with every byte; a block begins here and is whole
			logic [31:6]     e_ln;                    // the last one that has entered: line, double word behind it (8: the next line)
			logic  [3:0]     e_n;
			// (a job has the function code of its first store: only memory that has no use for it takes blocks)
			logic            more, jl, jr, jref;      // a next block for the job; this is the last one; its first long word has gone; refused
			logic [4:0][31:0] jd;                     // the long words on their way.  (No reset: a shift register in LUTs)
			wire logic [SW-1:0] nx = sr + (he.dbl ? SW'(1) : SW'(2));
			always_comb for (int i = 0; i < SB_N; i++) begin
				logic [SW-1:0] k;
				k = SW'(i) + 1'b1;
				bh[i]  = sbv[i] && bk[i] && !shol[i] && !(late && late_i == SW'(i));
				be_[i] = bh[i] && !sb[i].a.o[3] && (sb[i].dbl || (sbv[k] && bk[k] && cn[k] && !sb[k].dbl && !shol[k] && !(late && late_i == k)));
			end
			assign jb    = be_[sr] && pdone == '0 && !jref;
			assign j_1   = !more || shut;
			assign j_v   = jon && (mem_lroom || jr);
			assign j_a   = hs_[5:2];
			assign j_e   = jl && hs_[3:2] == 2'd3;
			assign j_pop = jr && hd_last;             // (never in the first clock of a block)
			assign j_d   = jd[4];
			always_ff @(posedge clk) begin
				if (push) begin
					bk[sw] <= !push2 && mw.w != 2'd0 && mw.blk && mw.a.o[2:0] == 3'd0 && wayw == '0;     // (push2: mw is the next one already)
					cn[sw] <= mw.a.ln == e_ln && {1'b0, mw.a.o[5:3]} == e_n;
					e_ln <= push_e.a.ln; e_n <= {1'b0, push_e.a.o[5:3]} + (push_e.dbl ? 4'd2 : 4'd1);
				end
				more <= be_[nx] && cn[nx] && !pop;    // (behind a pop `nx` is another one: a clock without)
				jd   <= {jd[3:0], hd_d};
				if (w_end) jon <= 1'b0;               // (the store before this job may end in the clock in which the bus unit takes it)
				if (dw_v && !kv && dw_ln && dw_rdy) jon <= 1'b1;
				if (mem_lroom) jl <= j_1;
				if (j_v) jr <= hs_[3:2] != 2'd3;
				if (pop) jref <= 1'b0;
				if (jon && mem_lno) jref <= 1'b1;
				if (rst) begin jon <= 1'b0; jr <= 1'b0; jref <= 1'b0; more <= 1'b0; end
			end
`ifndef SYNTHESIS
			always_ff @(posedge clk) if (!rst && jon && mem_lroom && !be_[sr]) begin $display("FAIL: dcache: room for a block that is not here"); $finish; end
`endif
		end
		else begin : g_noblk
			assign {jb, jon, j_1, j_v, j_e, j_pop, j_a, j_d} = '0;
		end

		// reads
		logic [3:0]  rm_;
		wire logic [5:0] rf = ra_q.o & {6{!ra_q.sec}};
		assign ra_here = got[rf[5:4]] && got[ra_q.t[5:4]];
		assign ra_want = dr_word >= rf[5:2] && dr_word <= ra_q.t[5:2];
		assign rk      = lowest(rm_);
		assign rlast   = (rm_ & (rm_ - 4'd1)) == '0 || aerr;
		wire logic [1:0] fk_ = !ra_q.sec && {dr_word, 2'b00} < ra_q.o ? 2'd0 : 2'(4'({dr_word[1:0], 2'b00} - ra_q.o[3:0]) >> 2);      // of a fill: the long word of the operand whose bytes are bad
		always_ff @(posedge clk) begin
			if (st == W_BUS && dr_done && !filling) rm_ <= rm_ & (rm_ - 4'd1);
			if (dr_beat && dr_bad) begin
				if (!filling) begin if (!aerr) ek <= rk; end
				else if (ra_want && (!aerr || fk_ < ek)) ek <= fk_;
			end
			if (replay) begin ra_s <= mw_s; rm_ <= mw.a.pm; end
		end
`ifndef SYNTHESIS
		// no store leaves while `ks` reads a line, for it may take the ports
		always_ff @(posedge clk) if (!rst) begin
			if (pop && !jon && ks inside {K_RD, K_WR}) begin $display("FAIL: dcache: a store leaves while a line is read for a push"); $finish; end
			if (filling && dr_done && fp_v && !fp_w) begin $display("FAIL: dcache: the tag is ahead of the data"); $finish; end
			if (fbeat && dr_word[0] && fp_v && !fp_w) begin $display("FAIL: dcache: a pair of a fill is lost"); $finish; end
			if (pop && he.loc) begin
				logic [3:0] bw;
				bw = '0;
				for (int a = 0; a < 16; a++) if (h_be[a]) bw[2'(h_f[5:4] + 2'(h_lt[a]))] = 1'b1;
				if (bw != st_blk) begin $display("FAIL: dcache: blocks %b are marked changed, a store writes into %b", st_blk, bw); $finish; end
			end
			if (dw_v && !kv && dw.be == '0) begin $display("FAIL: dcache: nothing to send"); $finish; end
		end
`endif
	end endgenerate

	//----------------------------------------------------------------------
	// EXT_WRITER
	//----------------------------------------------------------------------
	generate if (EXT_WRITER) begin : g_ext
		// the unit's registers.  (A store that crosses into the page from $DFF1FF hits none of them)
		logic              xt3, xsb;                // xsb: such a store may still be on its way
		logic [EXT_IDLE:0] cnt;
		wire logic win = m2.wr && !m2.part && m2.a.ln[31:8] == 24'h00DFF2;
		// LSW=16: a store of 8 or 16 bytes into the 64 bytes of the registers that name something, or of the screen's.  Nobody takes it apart: it is "everything", whatever it names
		wire logic wreg = W16 && m2.w != 2'd0 && ((win && m2.a.ln[7:6] == 2'b01) || (EXT_SCREEN && m2.wr && !m2.part && m2.a.ln[31:6] == 26'(32'h00DFF1C0 >> 6)));
		// the screen's: the mode ($DFF1F4), the address ($DFF1EC to $1EF)
		logic              nam, names, xp;          // names: the value of the store in WB counts
		localparam logic [15:0] FORMATS = 16'h4F7E;          // 1 to 6, 8 to B, E
		if (!EXT_MAP) begin : g_all
			assign mark = '0;
			assign cov0 = 1'b0;
			assign xt2 = (win && !xok) || (nam && !xok && !xp);
			if (EXT_SCREEN) begin : g_scr
				logic exw;                              // no value yet: the unit that makes it had only begun
				logic [3:0] nz;
				always_ff @(posedge clk) exw <= ex_w;
				always_comb begin
					nam = (wreg && !win) || (m2.wr && !m2.part && m2.a.ln[31:6] == 26'(32'h00DFF1C0 >> 6) && ((m2.a.io == 3'd6 && m2.a.be[4:5] != '0) || (ext_scr && m2.a.io == 3'd5 && m2.a.be[4:7] != '0)));
					for (int i = 0; i < 4; i++) nz[i] = mw.a.be[7-i] && rot[8*i +: 8] != 8'd0;
					// a size of 1 to 21, or 0 (the driver's) with a screen on, and a format of the list; of a store of one byte only that one
					names = mw.a.ln[9] || exw || mw.w != 2'd0 || (!mw.a.io[1] ? nz != '0 && !(mw.a.be[4] && {1'b1, rot[31:27]} == ext_wtb) :
					        (!mw.a.be[4] || (rot[31:24] <= 8'd21 && (rot[31:24] != 8'd0 || (ext_scr && mw.a.be[5])))) &&
					        (!mw.a.be[5] || (rot[23:20] == 4'd0 && FORMATS[rot[19:16]])));
				end
				always_ff @(posedge clk) begin
					if (v2) xp <= 1'b0;                             // (the asked store is the next access of all, whatever the screen is then)
					if (replay && xtw && cw == C_CONF && !names) xp <= 1'b1;
					if (rst) xp <= 1'b0;
				end
			end
			else begin : g_noscr
				assign {nam, xp} = '0;
				assign names = 1'b1;
			end
			always_ff @(posedge clk) begin
				xt3 <= xt2; xtw <= xte;
				if (!ex_w) xte <= xt3;
				if (v2 && (win || nam)) begin cnt <= '0; xsb <= 1'b1; end
				else if (ext_busy || !wt || xrun) cnt <= '0;
				else if (!(xsb && cnt[8])) cnt <= cnt + 1'b1;          // (256 clocks: longer than a store waits in EX)
				else if (!dw_busy) xsb <= 1'b0;
				if (cnt[EXT_IDLE] && !(v2 && (win || nam))) begin wt <= 1'b0; xok <= 1'b0; end
				if (frun && rdy && kx) begin xrun <= 1'b0; xok <= !cm_cut; end
				if (replay && xtw && cw == C_CONF && names) begin wt <= 1'b1; xrun <= 1'b1; end
				if (rst) begin wt <= 1'b0; xok <= 1'b0; xrun <= 1'b0; xsb <= 1'b0; end
			end
		end
		else begin : g_map
			// Only stores into marked blocks are write-through; wt (every store) is for what the map cannot hold, and for a picture until the CPU flips.
			//   names    $DFF250 tex, $254 dst, $258 zdst: the upper halves are kept, with the class of the size and whether the step is 0 to 4.  They go to the unit freely
			//   walker   marks the blocks of a name as soon as it has been written (f), one a clock.  A block that had no mark: pend, its dirty lines are to be pushed
			//   start    $DFF25E: issued again until all names are marked and nothing is to be pushed.  A job reaches less than 64 KB from dst and zdst as long as the pixels
			//            since the last job that did not continue (acc, in units of 32) are fewer than 2**14, with three such stores on their way
			// A marked block has no dirty line, or pend is up.  The marks go when nothing has been used for 2**EXT_IDLE clocks; then the kept names need a walk again.
			localparam int MW = 14;                 // blocks of 64 KB: 1 GB
			// DC3, EX, WB: the start; a name; the screen's
			logic [2:0]  s_p, n_p, c_p, w_p;        // ... w_p: wreg
			logic        nm3;                       // the last kind, whether it names something now or not: the address is kept
			wire logic   w40  = win && m2.a.ln[7:6] == 2'b01;
			wire logic   st2  = w40 && m2.a.io == 3'd3 && m2.a.be[6:7] != '0;
			wire logic   nm2  = w40 && ((m2.a.be[0:1] != '0 && (m2.a.ie[2:1] == 2'b01 || m2.a.ie == 3'd4)) || (m2.a.be[4:5] != '0 && m2.a.io == 3'd2) || (m2.a.be[6:7] != '0 && m2.a.io == 3'd4));
			// names
			logic [3:0]  f;                         // to be walked: tex, dst, zdst, the screen's address
			logic [31:16] kept_q, cur;
			logic [1:0]  fsel, fsel_q;
			logic [6:0]  n;                         // blocks behind cur
			logic        wk, ck, ck_t, first;       // walking; ... the old bits of the block before are here
			logic        ctg;                       // ... a target
			logic        sweep, act, pend;          // the map is being cleared; in use
			logic        tw, sw_;                   // the unit's reach is not known: size, step
			logic [3:0]  bad;                       // ... tex, dst, zdst, the screen's: one byte of an upper half was written, and kept is not what the unit has.  Until it is written as a whole
			logic [1:0]  ts;                        // blocks for the size: 2, 4, 12
			logic        hw, ask, asked;            // the unit needs wt; the next start is looked at: it may continue; ... has been looked at, and is on its way
			logic [8:0]  acc;
			initial begin tw = 1'b0; sw_ = 1'b0; ts = 2'd0; bad = '0; end      // (the unit's registers survive a reset, and so do these)
			// a picture.  A mode or modulo that is new makes every store write-through, for the length is not known before it has arrived, and the Copper may flip from now on.  That ends when
			// the CPU flips: a store of the address (upper half) with the mode on and the length known
			logic        scd, sq, sp, flp;           // the address needs no marks; the store in question has been walked; a mode is on its way, or has just arrived; the CPU has flipped
			logic [3:0]  spn;
			logic        spw, nk;                   // sp: ... that names something: the address counts before ext_scr has come; as the walk began scr_n did not count, or the mode is one that no address has followed yet
			wire logic   on = ext_scr || (sp && spw);
			logic        on_q;
			always_ff @(posedge clk) on_q <= on;
			logic [16:0] md;                        // valid, the last mode; not after the screen has been off (a RESET clears the unit's)
			wire logic   busyw  = f != '0 || wk || ck;
			wire logic   all_ok = wt && xok;
			wire logic   far    = tw || sw_ || bad[2:0] != '0;
			wire logic   askn   = ask || acc[8];
			assign xt2 = (wreg && !all_ok) || (st2 && (n_p != '0 || w_p != '0 || busyw || pend || askn || !act || (wt ? !xok : far))) || (nam && !(xp || all_ok));
			// WB
			wire logic   hi0   = mw.a.be[0:1] != '0, hi4 = mw.a.be[4:5] != '0, lo4 = mw.a.be[6:7] != '0;
			wire logic   q_v   = replay && xtw && cw == C_CONF;
			wire logic   n_adr = n_p[2] && ((hi0 && mw.a.ie[2:1] == 2'b01) || (hi4 && mw.a.io == 3'd2));
			wire logic   s_adr = c_p[2] && hi4 && mw.a.io == 3'd5;
			wire logic   keep  = (st_push && (n_adr || s_adr)) || (q_v && s_adr && !sq);
			wire logic [1:0] k_a = s_adr ? 2'd3 : hi4 && mw.a.io == 3'd2 ? 2'd1 : {mw.a.ie[0], 1'b0};
			wire logic   same  = mw.a.io[1] && mw.a.be[4:5] == '1 && md == {1'b1, rot[31:16]};      // (RiVA writes the mode with every picture)
			logic        exw;                       // no value yet: the unit that makes it had only begun
			always_ff @(posedge clk) exw <= ex_w;
			ap68080_lutram #(.AW(2), .DW(16)) kept (.clk, .we(keep), .wa(k_a), .wd(rot[31:16]), .ra(fsel), .q(kept_q));
			if (EXT_SCREEN) begin : g_scr
				// with a mode on $1E6 too, the modulo.  (A size of 1 to 21, or 0 with a screen on, and a format of the list; of a store of one byte only that one)
				wire logic s40 = m2.wr && !m2.part && m2.a.ln[31:6] == 26'(32'h00DFF1C0 >> 6);
				wire logic s_m = m2.a.io == 3'd6 && m2.a.be[4:5] != '0;
				assign nm3 = s40 && (s_m || (m2.a.io == 3'd5 && m2.a.be[4:7] != '0) || (m2.a.io == 3'd4 && m2.a.be[6:7] != '0));
				assign nam = nm3 && (s_m || on || c_p != '0);           // (a mode in front of it may be on its way to WB)
				assign names = !mw.a.io[1] ? on : exw || ((!mw.a.be[4] || (rot[31:24] <= 8'd21 && (rot[31:24] != 8'd0 || (ext_scr && mw.a.be[5])))) &&
				               (!mw.a.be[5] || (rot[23:20] == 4'd0 && FORMATS[rot[19:16]])));
			end
			else begin : g_noscr
				assign {nm3, nam} = '0;
				assign names = 1'b1;
			end
			// the map: port ra beside the tags, port a marks and clears.  tm: modulo 4 MB, the blocks that the unit may write outside of the write-through board
			logic        mq, ma, tm_d, tm_q, tm_o, tm_oq;
			wire logic   skip = cur[31:28] == 4'd0 || {1'b1, cur[31:27]} == ext_wtb;     // no memory of the unit's; never dirty
			wire logic   mwe  = sweep || (wk && !skip);
			wire logic   twe_ = sweep || (wk && !skip && ctg);
			ap68080_tdp #(.AW(MW), .DW(1)) map (.clk, .ra(d1.ea[MW+15:16]), .q(mq), .we(mwe), .a(cur[MW+15:16]), .d(wk), .qa(ma));
			ap68080_lutram #(.AW(6), .DW(1)) tm  (.clk, .we(twe_), .wa(cur[21:16]), .wd(wk), .ra(cur[21:16]), .q(tm_o));
			ap68080_lutram #(.AW(6), .DW(1)) tm2 (.clk, .we(twe_), .wa(cur[21:16]), .wd(wk), .ra(d1.ea[21:16]), .q(tm_d));
			assign mark = mq || tm_q;
			logic        wt_q;
			always_ff @(posedge clk) wt_q <= wt;
			assign cov0 = (ck && !(ma && (tm_oq || !ck_t))) || (wt && !wt_q);      // (a block more, or all of them)
			assign fsel = f[0] ? 2'd0 : f[1] ? 2'd1 : f[2] ? 2'd2 : 2'd3;
			wire logic   load  = f != '0 && (act || f[3]) && !wk;
			wire logic   lapse = cnt[EXT_IDLE] && !(v2 && (win || nam || wreg)) && !busyw;
			// a picture that no store has named here (a Copper's), or that lost its push to an interrupt, or whose length has changed behind the last look at the store of its address: then
			// scr_all falls as that arrives, a clock after ext_busy has risen for it.  So it is remembered (lag)
			logic        lag;
			wire logic   alien = scr_all && scr_n[0] && ext_busy;
			wire logic   async = (lag || alien) && !all_ok && !xrun && !irq && !(act && busyw);
			always_ff @(posedge clk) begin
				tm_q <= tm_d; tm_oq <= tm_o;
				xt3 <= xt2; xtw <= xte;
				s_p[0] <= st2 && v2; n_p[0] <= nm2 && v2; c_p[0] <= nm3 && v2; w_p[0] <= wreg && v2;
				s_p[2] <= s_p[1]; n_p[2] <= n_p[1]; c_p[2] <= c_p[1]; w_p[2] <= w_p[1];
				if (!ex_w) begin xte <= xt3; s_p[1] <= s_p[0]; n_p[1] <= n_p[0]; c_p[1] <= c_p[0]; w_p[1] <= w_p[0]; end
				// the push has ended
				if (frun && rdy && kx) begin
					xrun <= 1'b0;
					if (!cm_cut) begin pend <= 1'b0; xok <= wt; end
				end
				// the walker
				ck <= wk && !skip; ck_t <= ctg; first <= load;
				if (ck && !(ma && (tm_oq || !ck_t)) && !all_ok) pend <= 1'b1;
				if (first && fsel_q == 2'd3) scd <= skip;
				if (wk || sweep) cur <= cur + 16'd1;
				if (cur[MW+15:16] == '1) sweep <= 1'b0;
				n <= n - 7'd1;
				if (n == '0) wk <= 1'b0;
				if (load) begin
					if (fsel == 2'd3) nk <= !flp;
					cur <= kept_q; wk <= 1'b1; sweep <= 1'b0; f[fsel] <= 1'b0; fsel_q <= fsel;
					ctg <= fsel == 2'd1 || fsel == 2'd2;
					n <= fsel == 2'd3 ? scr_n : fsel != 2'd0 || ts == 2'd0 ? 7'd1 : ts == 2'd1 ? 7'd3 : 7'd11;
				end
				if (scr_all) nk <= 1'b1;                        // (the length does not count, or has changed while the store waited for its push)
				// what commits
				if (keep && (!s_adr || ext_scr)) f[k_a] <= 1'b1;
				if (st_push && n_p[2]) begin
					if (hi0 && mw.a.ie == 3'd4) begin       // 3, 4 and 11 to 15 are no sizes: the unit takes three bits, and might read a texture of 4096 x 4096
						f[0] <= 1'b1;
						ts <= rot[18] ? 2'd0 : rot[17:16];
						tw <= mw.a.be[0:1] != '1 || rot[18:16] == 3'd3 || rot[18:16] == 3'd4 || (rot[19] && rot[18:16] > 3'd2);
					end
					if (lo4 && mw.a.io == 3'd4) sw_ <= mw.a.be[6:7] != '1 || rot[15:3] != '0 || (rot[2] && rot[1:0] != '0);
				end
				if (st_push && (n_adr || s_adr)) bad[k_a] <= (n_adr && hi0 ? mw.a.be[0:1] : mw.a.be[4:5]) != '1;
				if (st_push && s_p[2]) begin
					acc <= (rot[15] ? acc : 9'd0) + {3'd0, rot[10:5]} + 9'(rot[4:0] != '0);
					if (mw.a.be[6:7] != '1) acc[8] <= 1'b1;
					if (far) hw <= 1'b1;        // (it went because every store is write-through: that must stay)
				end
				if (!ext_scr && !sp) md[16] <= 1'b0;            // (in front of the store: the mode that switches the screen on counts)
				if (st_push && c_p[2]) begin
					sq <= 1'b0;
					if (s_adr) flp <= ext_scr && !scr_all && !sp;
					else begin
						if (mw.a.io[1]) md <= {mw.a.be[4:5] == '1, rot[31:16]};
						if (!same) begin sp <= 1'b1; spw <= names; flp <= 1'b0; end
					end
				end
				if (st_push && w_p[2]) begin                    // (what the units have now is not known)
					bad <= '1; tw <= 1'b1; sw_ <= 1'b1; acc[8] <= 1'b1;
					sp <= 1'b1; spw <= 1'b1; flp <= 1'b0; md[16] <= 1'b0;
				end
				// (the asked store is the next access of all.  But the sound or a fetch may stop the CPU in front of it, and then the length may change, or the screen go on
				// (an address right behind a mode is asked with the screen off too, and gets a permission without a walk): it is asked again.
				// Once: what comes of it is "everything", and that holds)
				if (v2 || (nk && sq && !scd) || (on && !on_q)) xp <= 1'b0;
				// what is issued again
				if (q_v && s_p[2]) begin
					act <= 1'b1; ask <= 1'b0; asked <= askn || asked;
					if (acc[8]) acc <= '0;
					if (far || (askn && (exw || rot[15] || mw.a.be[6:7] != '1))) begin hw <= 1'b1; wt <= 1'b1; xrun <= !all_ok; end
					else if (!busyw && (pend || (wt && !xok))) xrun <= 1'b1;
				end
				if (q_v && w_p[2]) begin act <= 1'b1; hw <= 1'b1; wt <= 1'b1; xrun <= !all_ok; flp <= 1'b0; end
				if (q_v && c_p[2]) begin
					if (!names) begin xp <= 1'b1; sq <= 1'b0; end
					else begin
						act <= 1'b1; sq <= 1'b1;
						if (exw || (sq && !busyw && ((bad[3] && !(s_adr && mw.a.be[4:5] == '1)) || (!scd && (nk || (!mw.a.io[0] && !same)))))) begin wt <= 1'b1; xrun <= !all_ok; flp <= 1'b0; end
						else if (!sq) f[3] <= 1'b1;
						else if (!busyw) begin
							if (pend || (wt && !xok)) xrun <= 1'b1; else xp <= 1'b1;
						end
					end
				end
				if (st_push && s_p[2]) asked <= 1'b0;
				if (irq) begin ask <= ask || asked; sq <= 1'b0; xp <= 1'b0; end       // (between two questions its handler goes first, or another task, and may use the units itself)
				spn <= sp && !dw_busy ? spn + 4'd1 : 4'd0;
				if (spn == '1) sp <= 1'b0;                      // (it has arrived, and scr_all is up if the length has to be worked out)
				if (all_ok && flp && !hw && !bad[3] && !sq && !busyw && !scr_all && s_p == '0 && c_p == '0 && w_p == '0 && !(v2 && (win || nm3 || wreg))) begin wt <= 1'b0; xok <= 1'b0; end      // (its blocks are marked, and nothing is dirty)
				if (all_ok || !ext_scr) lag <= 1'b0; else if (alien) lag <= 1'b1;
				if (alien) flp <= 1'b0;
				if (async) begin act <= 1'b1; wt <= 1'b1; xrun <= 1'b1; flp <= 1'b0; end
				// the end
				if (v2 && (win || nam || wreg)) begin cnt <= '0; xsb <= 1'b1; end
				else if (ext_busy || !(wt || act) || xrun) cnt <= '0;
				else if (!(xsb && cnt[8])) cnt <= cnt + 1'b1;          // (256 clocks: longer than a store waits in EX)
				else if (!dw_busy) xsb <= 1'b0;
				if (lapse) begin
					act <= 1'b0; wt <= 1'b0; xok <= 1'b0; hw <= 1'b0;
					f[2:0] <= '1; ask <= 1'b1; sweep <= 1'b1; cur <= '0;
				end
				if (rst) begin
					{wk, ck, act, pend, wt, xok, xrun, xsb, hw, asked, sq, sp, flp, xp, lag} <= '0;
					f <= 4'b0111; ask <= 1'b1; acc <= '0; sweep <= 1'b1; cur <= '0; cnt <= '0;
				end
			end
`ifndef SYNTHESIS
			always_ff @(posedge clk) if (!rst && !pend && !xrun && !wk && !ck && !sweep && pop && sb[sr].loc && (map.mem[{sb[sr].a.ln[MW+15:16]}] || tm.mem[sb[sr].a.ln[21:16]])) begin
				$display("FAIL: dcache: a copyback store into a marked block"); $finish;
			end
`endif
		end
		// The unit's writes.  The tags have no port for them, so there is a copy, of 8 bits of each (4 MB): now and then a line is dropped that has just the same 8 bits, which costs its
		// fill.  None is dirty then.  The line on its way is compared too, and for a clock more: its tag is written in the last one, the copy may have been read before it
		logic              x0, x1, fl_q;
		logic [21:6]       ln0, ln1;
		logic [WAYS-1:0][16-IW:0] cq;
		// EXT_MAP: lines may be dirty, but none that a write can match.  A line of the write-through board matches only the unit's writes there: 01 and one bit of the tag less.  Any other
		// line matches only its other writes, and those blocks are marked modulo 4 MB (tm)
		logic              card0, card1;
		logic [16-IW:0]    wc, rc;
		always_comb begin
			wc = {twd[TW], twd[15-IW:0]}; rc = {1'b1, ln1[21:IW+6]};
			if (EXT_MAP) begin
				if (ext_wtb[5] && fl_ln[31:24] == {ext_wtb[4:0], 3'd0}) wc[16-IW -: 2] = 2'b01;
				if (!twd[TW]) wc = '0;
				if (card1) rc[16-IW -: 2] = 2'b01;
			end
		end
		ap68080_bram #(.AW(IW), .DW((17 - IW) * WAYS), .NP(WAYS), .OREG(0)) copy (.clk, .we(twe), .wa(twa), .wd({WAYS{wc}}), .ra(ln0[IW+5:6]), .q(cq));
		wire logic fhit = x1 && (filling || fl_q) && fl_ln[21:6] == ln1;
		always_ff @(posedge clk) begin
			x0 <= ext_stb && (EXT_MAP || xok); ln0 <= ext_ln;
			card0 <= EXT_MAP && ext_card; card1 <= card0;
			x1 <= x0;             ln1 <= ln0;
			fl_q <= filling;
			if (x1) dp_set <= ln1[IW+5:6];
			for (int w = 0; w < WAYS; w++) dp[w] <= (x1 && cq[w] == rc) || (fhit && vic[w]) || (dp[w] && !dp_go);
			fl_kill <= !f_go && (fl_kill || fhit);
			if (rst) begin x0 <= 1'b0; x1 <= 1'b0; dp <= '0; end
		end
`ifndef SYNTHESIS
		// a drop goes after one clock at most, for nothing else holds the tags' port twice running; so the unit's writes may come every second clock (doc/MEMORY.md section 4)
		wire logic held = k_end || (filling && dr_done);
		logic      held_q = 1'b0, stb_q = 1'b0;
		always_ff @(posedge clk) begin held_q <= held; stb_q <= ext_stb; end
		always_ff @(posedge clk) if (!rst) begin
			if (stb_q && ext_stb) begin $display("FAIL: dcache: ext_stb in two clocks running"); $finish; end
			if (held_q && held) begin $display("FAIL: dcache: the tags' port held in two clocks running"); $finish; end
			if (dp != '0 && !dp_go && x1) begin $display("FAIL: dcache: the unit's writes come too fast"); $finish; end
			if (xok && pop && sb[sr].loc) begin $display("FAIL: dcache: a copyback store beside the unit"); $finish; end
		end
`endif
	end
	else begin : g_noext
		assign {cov0, mark, xt2, xte, xtw, xrun, xok, wt, fl_kill, dp, dp_set} = '0;
	end endgenerate
endmodule
`default_nettype wire
