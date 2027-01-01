// SPDX-License-Identifier: GPL-2.0-only
// The fetch unit: stages F1 to F4 and D1 (doc/ARCHITECTURE.md sections 2, 3 and 7).
//
//   F1  the address chosen in the clock before is in the branch cache and direction RAMs; their outputs are compared
//   F2  the first branch predicted taken gives the next address; the instruction cache's tags are compared
//   F3  way select: a block of 16 bytes with its predecode bits (register r)
//   F4  into the window: rows a and b, or the queue (Q rows) behind them.  An empty window takes the block in F3 already
//   D1  the instruction at word rp of row a (with PIPES = 2 also the next one) goes out; rp moves on
//
// The window is not a shifter: blocks stay aligned as they are in memory, and rp points into row a.  A block that
// ends with a branch predicted taken says so (pred_taken, stop); the next row then starts at the target.
//
// Prediction: BTC_N entries in BTC_WAYS ways, indexed by block, each a branch that was taken (its last word's place in
// the block, kind, target).  Direction: two-bit counters, eight per row, the row the block's address against the
// history of taken branches.  The history a block uses leaves out the last taken branch before it, so that it is
// known in time.  Return stack: one that follows the fetch and one that follows the resolved branches (res); a
// redirect from EX copies pointer, top and history from the second.
//
// A miss holds its block in the F3 registers until the line is in, reads it again, and fetch goes on behind it.
// An address that may not be cached is filled as 16 bytes.  The last such block of each way serves until a redirect that no branch
// asks for (kv, ka), so a short loop runs without the bus.  A block outside of all memory (miss_dev) may be a device whose registers
// change when they are read: it is used once, and asked for only when the program is sure to get there: every instruction in front of
// it has committed, and D1 waits for this block (`sure`).
//
// A bus error in the 16 bytes that the held block wants, at its first word or behind it: they are asked for again when the program is
// sure to get there (it was already if D1 has issued nothing since a redirect from EX), and if that fails too the back end gets an
// exception (fe_v), until the redirect that it causes.  An error in the
// other blocks of the line only means that the line is not kept.
// shortcut: the instructions in front of the bad long word in its 16 bytes do not run before the exception; RTE starts them again
// anyway.  Needs a mark per long word in the row if memory ever ends inside 16 bytes.
//
// A store into code (doc/MEMORY.md section 4): what is on its way between the cache and WB came from a line that the tags name, so
// the store's line is looked up in a second copy of them.  Other lines may be on their way too: those the tags have lost (a fill
// takes their way, an invalidation), blocks of kv that a fill has replaced, and those used once.  They are noted by six bits of their address in a table (gn).  It is
// forgotten by counting on gn_ep, with a redirect, and when nothing is left in front of a miss.
`default_nettype none
module ap68080_fetch import ap68080_pkg::*; #(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter int IC_KB = ap68080_pkg::IC_KB,
	parameter int BTC_N = ap68080_pkg::BTC_N, parameter int BTC_WAYS = ap68080_pkg::BTC_WAYS,
	parameter int BHT_N = ap68080_pkg::BHT_N, parameter int RAS_N = ap68080_pkg::RAS_N,
	parameter bit X080 = ap68080_pkg::X080,
	parameter int FPU_BANK = ap68080_pkg::FPU_BANK,
	parameter bit AMMX128 = ap68080_pkg::AMMX128
) (
	input  wire logic        clk, rst_n,          // after a reset nothing is fetched before the first ex_v
	// D1 to D2: taken in every clock without stall; in order, slot 0 first
	output logic [PIPES-1:0] d1_v,
	output dslot_t           d1 [PIPES],
	input  wire logic        stall,               // a register of D3
	output logic [15:3]      d1_nop,              // what d1[0].opw[15:3] will be, if not stall: the address of D2's table
	// redirects, all registers; ex_v is the older one
	input  wire logic        ex_v,                // from EX or WB; res is the branch that causes it, if one does
	input  wire logic        exc,                 // an exception or the like is under way and ends with an ex_v: a line that is wanted now would only keep the bus from it
	input  wire logic [31:1] ex_pc,
	input  wire bres_t       res,
	input  wire logic        dec_v,               // D2 found a branch that fetch did not know
	input  wire brk_t        dec_kind,            // ... not BR_COND
	input  wire logic [31:1] dec_last,            // ... address of its last word
	input  wire logic [31:1] dec_target,          // ... not used for BR_RET: that goes to ras_top
	output logic [31:1]      ras_top,
	// the block that missed; one clock later whether that is a device; a register: nothing is left behind D1
	output logic [31:16]     miss_addr,
	input  wire logic        miss_dev,
	input  wire logic        empty,
	// line fill: fill_req holds until fill_last
	output logic             fill_req,
	output logic [31:4]      fill_addr,
	input  wire logic        fill_v,              // a long word: the 16 bytes at fill_addr first, then on, round the line
	input  wire logic [31:0] fill_data,
	input  wire logic        fill_last,           // the 16th, or the 4th if the address may not be cached
	input  wire logic        fill_keep,           // with fill_last: a whole line that may be kept
	input  wire logic        fill_bad,            // with fill_v: a bus error
	output logic             fe_v,                // the next instruction, at fe_pc, cannot be read: a bus error at fe_fa
	output logic [31:1]      fe_pc, fe_fa,
	// invalidation: one at a time, taken with inv_rdy.  A redirect after inv_done never sees the old words.
	input  wire logic        inv_v, inv_all,
	input  wire logic [31:6] inv_addr,
	output logic             inv_rdy, inv_done,
	output logic             inv_hit,             // with inv_done: the line was in the cache
	// stores: the line of the one in DC2; a clock later whether code of it is in the cache or on its way to EX; a fill has begun
	input  wire logic [31:6] st_ln,
	output logic             st_hit, st_new,
	// the chipset's writes (ap68080_snoop.sv): what its copy of the tags is written with; the line at fill_addr is on its way, but it
	// is lost already; whether a write to sn_ln may concern something that has left the tags
	output logic  [3:0]      tag_we,
	output logic             tag_wv,
	output logic [31:6]      tag_ln,
	output logic             fl_on, fl_kill,
	input  wire logic [11:6] sn_ln,
	output logic             sn_gone
);
localparam int QW  = 3;                              // log2 of the queue's rows
localparam int IW  = $clog2(IC_KB * 1024 / 4 / 64);  // log2 of the sets; four ways
localparam int TW  = 32 - 6 - IW;
localparam int BW  = $clog2(BTC_N / BTC_WAYS);
localparam int PT  = 14;                             // tag bits of the branch cache
localparam int HW  = $clog2(BHT_N / 8);
localparam int RW  = $clog2(RAS_N);
localparam int SWW = (HW > BW) ? HW : BW;            // the sweep after a reset (IW is less than both)

typedef struct packed { brk_t kind; logic [2:0] pos; logic [31:1] tgt; } bent_t;     // pos: the branch's last word
typedef struct packed { logic v; logic [PT-1:0] tag; bent_t b; } btc_t;

function automatic logic [HW-1:0] push(input logic [HW-3:0] h, input logic [HW:1] last);
	push = {h, 2'b00} ^ last;
endfunction

logic        flush;                               // everything in F1 to D1 goes
logic        bad_r;                               // D1 found a prediction that cannot be
logic [31:1] bad_pc;
logic [BW-1:0] bad_set;
logic [1:0]  bad_way;
logic        miss;
assign flush = ex_v || dec_v || bad_r;

// ---------------------------------------------------------------- sweep: reset clears all RAMs, inv_all the tags
logic             sweep, sweep_all;
logic [SWW-1:0]   sw;
logic             inv_pend, inv_c1, inv_c2;       // an invalidation: waiting for the tag port, compare, write
logic [31:6]      inv_a;
always_ff @(posedge clk) begin
	if (!rst_n) begin
		sweep <= 1'b1; sweep_all <= 1'b1; sw <= '0;
	end else if (sweep) begin
		sw <= sw + 1'b1;
		if (&sw) begin sweep <= 1'b0; sweep_all <= 1'b0; end
	end else if (inv_v && inv_rdy && inv_all) begin
		sweep <= 1'b1; sw <= '1 << IW;            // only as many rows as there are sets
	end
end

// ---------------------------------------------------------------- resolved branches: state that follows the program
logic [HW-1:0] c_gh, c_ghp, c_gh_n, c_ghp_n;      // history, and the same without the last taken branch
logic [RW-1:0] c_tp, c_tp_n;
logic [31:1]   c_top, res_seq;
assign res_seq = res.last + 31'd1;
always_comb begin
	c_gh_n = c_gh; c_ghp_n = c_ghp; c_tp_n = c_tp;
	if (res.v && res.taken) begin
		c_gh_n = push(c_gh[HW-3:0], res.last[HW:1]); c_ghp_n = c_gh;
		if (res.kind == BR_CALL) c_tp_n = c_tp + 1'b1;
		if (res.kind == BR_RET)  c_tp_n = c_tp - 1'b1;
	end
end
always_ff @(posedge clk)
	if (!rst_n) begin c_gh <= '0; c_ghp <= '0; c_tp <= '0; end
	else begin c_gh <= c_gh_n; c_ghp <= c_ghp_n; c_tp <= c_tp_n; end
ap68080_lutram #(.AW(RW), .DW(31)) u_cras (.clk, .we(res.v && res.taken && res.kind == BR_CALL),
	.wa(c_tp_n), .wd(res_seq), .ra(c_tp), .q(c_top));

// ---------------------------------------------------------------- fetch state
logic [HW-1:0] gh, ghp;
logic [RW-1:0] tp;
logic          psh_v, rep_v;                      // write the return stack's top: a new entry, or the repaired one
logic [31:1]   psh_last, ras_q, ras_d;
assign ras_d   = psh_v ? psh_last + 31'd1 : c_top;
assign ras_top = (psh_v || rep_v) ? ras_d : ras_q;
ap68080_lutram #(.AW(RW), .DW(31)) u_ras (.clk, .we(psh_v || rep_v), .wa(tp), .wd(ras_d), .ra(tp), .q(ras_q));

logic          run, go_r;
logic          redir_r;                           // a redirect that came through a register: D2, D1, end of a miss
logic          redir_f;                           // ... from D2 or D1: the queue is empty, go_r may not know yet
logic [31:1]   rpc_r;
logic [31:1]   f1_pc;                             // F1, or the address that waits if f1_v is 0
logic          f1_v;                              // F1 holds a block: f1_pc was issued
logic          f2_v;
logic [31:1]   f2_pc;
logic [BTC_WAYS-1:0]       f2_t, f2_m;            // F2: an entry that is taken; an entry of this block
bent_t                     f2_e [BTC_WAYS];       // tgt: for a return the return stack's top
logic [HW-1:0]             f2_h [BTC_WAYS];       // the target's direction row
logic [BTC_WAYS-1:0]       f2_lt [BTC_WAYS];      // f2_lt[i][j]: entry i lies before entry j
logic          x_wait;                            // F3 holds a block that missed

// F2: the first taken branch
logic [BTC_WAYS-1:0] sel;
logic                tkn, s_call, s_ret;
logic [31:1]         s_tgt, s_last;
logic [HW-1:0]       s_h;
logic [1:0]          s_way;
always_comb begin
	logic [2:0] pos;
	tkn = |f2_t; s_tgt = '0; s_h = '0; s_way = '0; pos = '0; s_call = 1'b0; s_ret = 1'b0;
	for (int j = 0; j < BTC_WAYS; j++) begin
		sel[j] = f2_t[j];
		for (int i = 0; i < BTC_WAYS; i++) if (i != j && f2_t[i] && f2_lt[i][j]) sel[j] = 1'b0;
	end
	for (int j = 0; j < BTC_WAYS; j++) if (sel[j]) begin
		s_tgt |= f2_e[j].tgt; s_h |= f2_h[j]; s_way |= 2'(j); pos |= f2_e[j].pos;
		s_call |= f2_e[j].kind == BR_CALL; s_ret |= f2_e[j].kind == BR_RET;
	end
	s_last = {f2_pc[31:4], pos};
end

// the next address
logic [31:1]   early, addr;
logic [HW-1:0] early_h, addr_h;
logic          issue;
always_comb begin
	logic [31:1] seq;
	seq     = {f1_pc[31:4] + 28'(f1_v), f1_v ? 3'd0 : f1_pc[3:1]};
	early   = ex_v ? ex_pc : redir_r ? rpc_r : seq;
	early_h = ex_v ? ex_pc[4 +: HW] ^ (res.v && res.tk_r ? c_gh : c_ghp) : (redir_r ? rpc_r[4 +: HW] : seq[4 +: HW]) ^ ghp;
	addr    = (tkn && !ex_v) ? s_tgt : early;
	addr_h  = (tkn && !ex_v) ? s_h : early_h;
	issue   = !sweep && (ex_v || (!dec_v && !bad_r && !miss && (redir_f || (go_r && !x_wait))));
end

// ---------------------------------------------------------------- F1: branch cache and direction table
logic [BTC_WAYS-1:0]    btc_we;
logic [BW-1:0]          btc_wa;
btc_t                   btc_wd;
btc_t                   f1_e [BTC_WAYS];
logic [HW-1:0]          bht_a;
logic                   bht_we;
logic [15:0]            bht_q, bht_d, bht_qa;
genvar g;
generate for (g = 0; g < BTC_WAYS; g++) begin : g_btc
	ap68080_bram #(.AW(BW), .DW($bits(btc_t)), .OREG(0)) u_btc (.clk, .we(btc_we[g]), .wa(btc_wa), .wd(btc_wd),
		.ra(addr[4 +: BW]), .q(f1_e[g]));
end endgenerate
ap68080_tdp #(.AW(HW), .DW(16)) u_bht (.clk, .ra(addr_h), .q(bht_q), .we(bht_we), .a(bht_a), .d(bht_d), .qa(bht_qa));

always_ff @(posedge clk) begin
	f1_pc <= addr;
	f1_v  <= issue;
	f2_v  <= f1_v && !tkn && !flush && !miss;
	f2_pc <= f1_pc;
	for (int i = 0; i < BTC_WAYS; i++) begin
		logic m;
		m = f1_e[i].v && f1_e[i].tag == f1_pc[4+BW +: PT] && f1_e[i].b.pos >= f1_pc[3:1] && f1_v && !tkn && !flush && !miss;
		f2_m[i] <= m;
		f2_t[i] <= m && (f1_e[i].b.kind != BR_COND || bht_q[{f1_e[i].b.pos, 1'b1}]);
		f2_e[i] <= f1_e[i].b;
		f2_e[i].tgt <= (f1_e[i].b.kind == BR_RET) ? ras_top : f1_e[i].b.tgt;
		f2_h[i] <= ((f1_e[i].b.kind == BR_RET) ? ras_top[4 +: HW] : f1_e[i].b.tgt[4 +: HW]) ^ gh;
		for (int j = 0; j < BTC_WAYS; j++)
			f2_lt[i][j] <= f1_e[i].b.pos < f1_e[j].b.pos || (f1_e[i].b.pos == f1_e[j].b.pos && i < j);
	end
	if (!rst_n) begin f1_v <= 1'b0; f2_v <= 1'b0; f2_m <= '0; f2_t <= '0; end
end

always_ff @(posedge clk) begin                    // history and return stack behind the fetch
	psh_v <= 1'b0; rep_v <= 1'b0;
	if (ex_v) begin
		gh <= c_gh_n; ghp <= c_ghp_n; tp <= c_tp_n; rep_v <= 1'b1;
	end else if (dec_v) begin
		gh <= push(gh[HW-3:0], dec_last[HW:1]); ghp <= gh; psh_last <= dec_last;
		if (dec_kind == BR_CALL) begin tp <= tp + 1'b1; psh_v <= 1'b1; end
		if (dec_kind == BR_RET)  tp <= tp - 1'b1;
	end else if (tkn && !bad_r && !miss) begin
		gh <= push(gh[HW-3:0], s_last[HW:1]); ghp <= gh; psh_last <= s_last;
		if (s_call) begin tp <= tp + 1'b1; psh_v <= 1'b1; end
		if (s_ret)  tp <= tp - 1'b1;
	end
	if (!rst_n) begin gh <= '0; ghp <= '0; tp <= '0; end
end

// ---------------------------------------------------------------- update of the branch cache and the direction table
logic [1:0]  rr, u_way;
logic        u_we;
logic [BW-1:0] u_set;
struct packed { logic [PT-1:0] tag; bent_t b; } u_e;
always_ff @(posedge clk) begin
	// a taken branch that is not there gets the next way in turn; a new target goes into its own way
	u_we  <= res.v && res.taken && (!res.known || (res.retarget && res.kind != BR_RET));
	u_way <= res.known ? res.way : rr;
	u_set <= res.last[4 +: BW];
	u_e   <= '{tag: res.last[4+BW +: PT], b: '{kind: res.kind, pos: res.last[3:1], tgt: res.target}};
	if (!rst_n) rr <= '0;
	else if (res.v && res.taken && !res.known) rr <= (rr == 2'(BTC_WAYS - 1)) ? 2'd0 : rr + 1'b1;
end
always_comb begin                                 // (bad_r wins: the entry must be gone before the block is fetched again)
	btc_wa = sweep ? sw[BW-1:0] : bad_r ? bad_set : u_set;
	btc_wd = {!sweep && !bad_r, u_e};
	for (int i = 0; i < BTC_WAYS; i++)
		btc_we[i] = sweep ? sweep_all : bad_r ? bad_way == 2'(i) : (u_we && u_way == 2'(i));
end
// read, write.  A branch resolved in the clock behind another one waits for it (h_n), whether it was predicted right or not: a late branch
// (bres_t.was) reports a clock before its redirect.  shortcut: one place, the newest gets it, so the third of four or more in a row does not
// train the table; one that was predicted wrong is always the last of them
typedef struct packed { logic [HW-1:0] a; logic [2:0] pos; logic tk; } bup_t;
logic [1:0]    h_st;
bup_t          h_q, h_n, h_new;
logic          h_nv, h_in;
assign h_in  = res.v && res.kind == BR_COND && (res.known || res.taken);
assign h_new = '{a: res.last[4 +: HW] ^ c_ghp, pos: res.last[3:1], tk: res.taken};
always_ff @(posedge clk) begin
	h_st <= {h_st[0], !h_st[0] && (h_nv || h_in)};
	if (!h_st[0]) h_q <= h_nv ? h_n : h_new;
	if (h_in) h_n <= h_new;
	h_nv <= (h_nv && h_st[0]) || (h_in && (h_nv || h_st[0]));
	if (!rst_n) begin h_st <= 2'b00; h_nv <= 1'b0; end
end
always_comb begin
	logic [1:0] c;
	c = bht_qa[{h_q.pos, 1'b0} +: 2];
	c = h_q.tk ? (c == 2'd3 ? c : c + 2'd1) : (c == 2'd0 ? c : c - 2'd1);
	bht_d = bht_qa;
	bht_d[{h_q.pos, 1'b0} +: 2] = c;
	bht_we = h_st[1];
	bht_a  = h_q.a;
	if (sweep) begin bht_we = sweep_all; bht_a = sw[HW-1:0]; bht_d = 16'h5555; end    // weakly not taken
end

// ---------------------------------------------------------------- instruction cache: tags in F2, data in F3
logic [31:1]     f3_pc;                           // F3, or the block that missed
logic            f3_v, f3_hit;
logic [1:0]      f3_way;
logic            f3_fb;                           // a fill ended or ran since the tags were read
logic            f3_pt;
logic [3:0]      f3_stop;
logic [31:1]     f3_tgt;
logic [1:0]      f3_bway;
logic [7:0]      f3_kn;
logic            rp1, rp2;                        // the held block's second read: address, compare
logic            f2_fb, inv_go;
logic            busy;                            // a fill is running
logic [2:0]      qc;                              // clocks without anything in front of the block that missed
logic [31:4]     fl_a;                            // ... its address, first block first
logic [1:0]      fl_way;
logic            force_x;                         // the held block is in fl_way, but not valid (may not be cached, or written meanwhile)
logic [TW-1:0]   cmp;
logic [IW-1:0]   tag_wa, tag_ra;
logic [TW-1:0]   tag_wt;
typedef struct packed { logic [25-TW:0] z; logic v; logic [TW-1:0] t; } tag_t;    // three times nine bits (V4)
tag_t [3:0]      tag_q;
logic [3:0]      hw;
logic [3:0]      kv, kh;                          // the block in this way that may not be cached is good; ... is the one in F2
logic [31:4]     ka [4];                          // its address
logic            fl_dev;                          // the fill reads a device
logic            kr;                              // the fill that begins replaces such a block
always_comb begin
	inv_go = inv_pend && !f1_v && !rp1 && !sweep;
	tag_ra = rp1 ? f3_pc[6 +: IW] : inv_go ? inv_a[6 +: IW] : f1_pc[6 +: IW];
	for (int i = 0; i < 4; i++) hw[i] = tag_q[i].v && tag_q[i].t == cmp;
end
tag_t tag_wd;
assign tag_wd = '{z: '0, v: tag_wv, t: tag_wt};
assign tag_ln = {tag_wt, tag_wa};
ap68080_bram #(.AW(IW), .DW(4 * 27), .NP(4), .OREG(0)) u_tag (.clk, .we(tag_we), .wa(tag_wa), .wd({4{tag_wd}}),
	.ra(tag_ra), .q(tag_q));

// data: 144 bits of each way (8 words and 16 predecode bits) in its own RAM, the other 16 predecode bits of all in one
logic [IW+1:0]   ic_ra, ic_wa;
logic            ic_we;
logic [3:0]      ic_ww;
logic [7:0][15:0] ic_w;
pd_t  [7:0]      ic_pd;
logic [143:0]    ic_q [4];
logic [71:0]     ic_qx;
assign ic_ra = rp1 ? f3_pc[4 +: IW+2] : f1_pc[4 +: IW+2];
generate for (g = 0; g < 4; g++) begin : g_ic
	ap68080_bram #(.AW(IW+2), .DW(144)) u_ic (.clk, .we(ic_ww[g]), .wa(ic_wa), .wd({ic_pd[3:0], ic_w}), .ra(ic_ra), .q(ic_q[g]));
end endgenerate
ap68080_bram #(.AW(IW+2), .DW(72), .NP(4)) u_icx (.clk, .we(ic_ww), .wa(ic_wa), .wd({4{2'b00, ic_pd[7:4]}}), .ra(ic_ra), .q(ic_qx));

assign miss = f3_v && !f3_hit;
logic r_v, byp;                                   // byp: into the empty window, not into r
logic bk_r;                                       // the block before it ended in what may be a BANK prefix: what follows one goes into lane 0
fq_t  r, rn;
always_comb begin
	rn.w           = ic_q[f3_way][127:0];
	for (int i = 0; i < 8; i++) begin
		logic [31:0] c;
		c = {ic_qx[f3_way * 18 +: 16], ic_q[f3_way][143:128]};
		rn.pd[i] = PIPES == 1 ? {2'd0, c[4*i +: 4]} : pd_dec(c[4*i +: 4]);
	end
	if (bk_r) rn.pd[0].len1 = 2'd0;
	rn.pc          = f3_pc[31:4];
	rn.start       = f3_pc[3:1];
	rn.pred_taken  = f3_pt;
	rn.stop        = f3_stop;
	rn.pred_target = f3_tgt;
	rn.way         = f3_bway;
	rn.known       = f3_kn;
end
// the copy for the stores, and the line that is being filled (its tag is written in the last clock of busy)
tag_t [3:0]      st_q;
logic [31:6]     st_a;
logic            d1_unk;                          // D1 waits with an instruction of unknown length, and what follows it
logic            busy_q, gn_we, gn_clr, gn_dn, gn_all;
logic [7:0]      gn_ep, gn_epn, gn_q, gn_sq;      // an entry counts if it has this number; after 256 numbers an old one counts by mistake
logic [11:6]     gn_a;
logic [3:0]      f3_tv;                           // which ways of F3's set have a line
logic            fl_vv;                           // ... the way that the fill takes had one
ap68080_bram #(.AW(IW), .DW(4 * 27), .NP(4), .OREG(0)) u_stag (.clk, .we(tag_we), .wa(tag_wa), .wd({4{tag_wd}}),
	.ra(st_ln[6 +: IW]), .q(st_q));
always_comb begin
	st_hit = ((busy || busy_q || force_x) && fl_a[31:6] == st_a) || gn_all || gn_q == gn_ep;
	for (int i = 0; i < 4; i++) st_hit |= (st_q[i].v && st_q[i].t == st_a[31 -: TW]) || (kv[i] && ka[i][31:6] == st_a);
	kr     = fl_inv && kv[fl_way];
	gn_we  = (inv_c2 && |hw_r) || (fl_inv && fl_vv) || kr || (rp2 && force_x);
	gn_a   = inv_c2 ? inv_a[11:6] : kr ? ka[fl_way][11:6] : fl_a[11:6];   // (a fill takes a line of its own set: IC_KB 16 or more)
	gn_clr = ex_v || (&qc && !d1_unk && !gn_dn);  // (once in a wait: it must not run through all numbers)
	gn_epn = gn_ep + 8'(gn_clr);
end
ap68080_lutram #(.AW(6), .DW(8)) u_gn (.clk, .we(gn_we), .wa(gn_a), .wd(gn_epn), .ra(st_a[11:6]), .q(gn_q));
ap68080_lutram #(.AW(6), .DW(8)) u_gns (.clk, .we(gn_we), .wa(gn_a), .wd(gn_epn), .ra(sn_ln), .q(gn_sq));
always_comb begin                                 // (six bits of a block in kv are enough: the redirect that follows drops it)
	sn_gone = gn_all || gn_sq == gn_ep;
	for (int i = 0; i < 4; i++) sn_gone |= kv[i] && ka[i][11:6] == sn_ln;
end
assign fl_on   = busy || force_x;
assign st_new = fl_inv;
always_ff @(posedge clk) begin
	st_a   <= st_ln;
	busy_q <= busy;
	if ((f2_v && !miss) || rp2) for (int i = 0; i < 4; i++) f3_tv[i] <= tag_q[i].v;
	gn_ep  <= gn_epn;
	gn_dn  <= &qc && (gn_dn || !d1_unk);
	gn_all <= (gn_all && !gn_clr) || (inv_c2 && rp2 && force_x) || (kr && fl_vv);
	if (sweep) gn_all <= 1'b1;
	if (!rst_n) begin gn_all <= 1'b0; gn_ep <= '0; end
end
always_ff @(posedge clk) begin
	cmp   <= rp1 ? f3_pc[31 -: TW] : inv_go ? inv_a[31 -: TW] : f1_pc[31 -: TW];
	for (int i = 0; i < 4; i++)
		kh[i] <= rp1 && force_x ? fl_way == 2'(i) : kv[i] && ka[i] == (rp1 ? f3_pc[31:4] : f1_pc[31:4]);
	f2_fb <= busy;
	if (f2_v || rp2) begin
		f3_hit <= |hw || |kh;
		f3_way <= |kh ? {kh[3] | kh[2], kh[3] | kh[1]} : {hw[3] | hw[2], hw[3] | hw[1]};
		f3_fb  <= f2_fb || busy;
	end
	if (f2_v && !miss) begin
		f3_pc   <= f2_pc;
		f3_pt   <= tkn;
		f3_stop <= {1'b0, s_last[3:1]} + 4'd1;
		f3_tgt  <= s_tgt;
		f3_bway <= s_way;
		f3_kn   <= '0;
		for (int i = 0; i < BTC_WAYS; i++) if (f2_m[i]) f3_kn[3'(f2_e[i].pos + 3'd1)] <= 1'b1;
	end
	f3_v <= ((f2_v && !miss) || rp2) && !flush;
	r_v  <= f3_v && f3_hit && !flush && !byp;
	r    <= rn;
	if (f3_v && f3_hit) bk_r <= PIPES > 1 && X080 && is_bank(rn.w[7], FPU_BANK == 2);
	if (!rst_n) begin f3_v <= 1'b0; r_v <= 1'b0; end
end

// ---------------------------------------------------------------- misses and fills
typedef enum logic [1:0] { X_IDLE, X_START, X_WAIT } xst_t;
xst_t        xs;
logic [3:0]  sl;                                  // D1's steps for a long instruction (below); 0 idle
logic        sl_act, sl_go;                       // ... it uses the predecoder
logic        sure, x_hold;                        // nothing older is left; the miss waits for that
logic        fl_own, fl_inv, fl_val, fl_past;     // (fl_kill: drop the line); it is the held block's; tag writes that wait
logic        fl_keep, fl_drain, fl_end;
logic        inv_same;
logic        fe_b, fe_1, none;                    // the fill for the held block had such an error; the program is sure to get
                                                  // there, or was not when it asked before; nothing issued since ex_v
logic        fl_bad;                              // the fill has had an error
logic [3:0]  hw_r;
// Every set takes its ways in turn, from any start; the turn moves on with the victim's tag.  After a fill that was not kept (caches off) the next way after the
// last one is taken instead: four such blocks in a loop, of any sets, then have four ways.  fl_way stays until the next fill.
logic [1:0]  turn, way_n;
ap68080_lutram #(.AW(IW), .DW(2)) turns (.clk, .we(fl_inv), .wa(fl_a[6 +: IW]), .wd(fl_way + 2'd1), .ra(f3_pc[6 +: IW]), .q(turn));
assign way_n    = fl_keep ? turn : fl_way + 2'd1;
assign x_wait   = xs != X_IDLE;
assign miss_addr = f3_pc[31:16];
assign x_hold   = ((miss_dev || fe_1) && !sure) || exc;
assign inv_same = (inv_pend || inv_c1 || inv_c2) && inv_a == fl_a[31:6];
always_comb begin
	tag_wa = sweep ? sw[IW-1:0] : inv_c2 ? inv_a[6 +: IW] : fl_a[6 +: IW];
	tag_wt = fl_a[31 -: TW];
	tag_wv = !sweep && !inv_c2 && !fl_inv;
	for (int i = 0; i < 4; i++)
		tag_we[i] = sweep || (inv_c2 ? hw_r[i] : (fl_way == 2'(i) && (fl_inv || (fl_val && !fl_kill && !inv_same))));
end
always_ff @(posedge clk) begin
	rp1 <= 1'b0; rp2 <= rp1 && !flush;
	if (miss) xs <= (busy || f3_fb) ? X_WAIT : X_START;
	else if (xs == X_START && !busy && !sl_act && !sweep && !x_hold) begin
		xs <= X_WAIT; busy <= 1'b1; fl_a <= f3_pc[31:4]; fl_way <= way_n; fl_vv <= f3_tv[way_n];
		fl_own <= 1'b1; fl_inv <= 1'b1; fl_kill <= 1'b0; fl_dev <= miss_dev; fl_bad <= 1'b0;
		if (none && !a_v && !r_v) fe_1 <= 1'b1;
	end else if (xs == X_WAIT && !busy && !sweep && !fe_v) begin
		xs <= X_IDLE; rp1 <= !flush;
	end
	// the victim's tag goes before the first word is asked for
	if (fl_inv && !inv_c2 && !sweep) begin fl_inv <= 1'b0; fill_req <= 1'b1; end
	if (fill_v && fill_last) begin fill_req <= 1'b0; fl_keep <= fill_keep; end
	if (busy && (inv_same || sweep)) fl_kill <= 1'b1;
	if (fl_end) fl_val <= fl_keep;
	// the held block goes on in any case but a bus error: whoever invalidates sees to it that what has been fetched is fetched again
	if (fl_end && !fl_keep) begin busy <= 1'b0; force_x <= fl_own && !fe_b; end
	if (fl_val && !inv_c2 && !sweep) begin fl_val <= 1'b0; busy <= 1'b0; force_x <= fl_own && (fl_kill || inv_same); end
	if (fl_inv && !inv_c2) kv[fl_way] <= 1'b0;
	if (fl_end && !fl_keep && !fl_kill && !inv_same && !fl_dev && !fl_bad) begin kv[fl_way] <= 1'b1; ka[fl_way] <= fl_a; end
	if (rp2) begin force_x <= 1'b0; fl_own <= 1'b0; end
	if (fill_v && fill_bad) fl_bad <= 1'b1;
	none <= ex_v || (none && !iv[0]);
	if (fl_inv) fe_b <= 1'b0;
	else if (fill_v && fill_bad && !fl_past && fl_ix[1:0] >= f3_pc[3:2] && !fe_b) begin
		fe_b <= 1'b1; fe_fa <= fl_ix[1:0] == f3_pc[3:2] ? f3_pc : {f3_pc[31:4], fl_ix[1:0], 1'b0};
	end
	if (fl_inv) fl_past <= 1'b0;
	else if (fill_v && fl_ix[1:0] == 2'd3) fl_past <= 1'b1;
	if (fl_end && fl_own) begin fe_1 <= fe_b; fe_v <= fe_b && fe_1; end
	if (flush) begin xs <= X_IDLE; fl_own <= 1'b0; force_x <= 1'b0; fe_1 <= 1'b0; fe_v <= 1'b0; end
	if ((ex_v && !res.v && !res.was) || sweep) kv <= '0;
	if (!rst_n) begin
		xs <= X_IDLE; rp1 <= 1'b0; rp2 <= 1'b0; busy <= 1'b0; fl_inv <= 1'b0; fl_val <= 1'b0; fill_req <= 1'b0;
		fl_keep <= 1'b1; force_x <= 1'b0; fl_own <= 1'b0; fl_kill <= 1'b0; kv <= '0; fe_1 <= 1'b0; fe_v <= 1'b0;
	end
end
assign fill_addr = fl_a;

always_ff @(posedge clk) begin                    // invalidation
	inv_done <= 1'b0;
	if (inv_v && inv_rdy) begin inv_a <= inv_addr; inv_pend <= !inv_all; inv_rdy <= 1'b0; end
	if (inv_go) inv_pend <= 1'b0;
	inv_c1 <= inv_go;
	inv_c2 <= inv_c1;
	hw_r   <= hw;
	if (inv_c2 || (sweep && &sw)) begin
		inv_done <= !sweep_all; inv_rdy <= 1'b1; inv_hit <= sweep || |hw_r || (busy && inv_same);
	end
	if (!rst_n) begin inv_rdy <= 1'b0; inv_pend <= 1'b0; inv_c1 <= 1'b0; inv_c2 <= 1'b0; end
end

// predecode: long words move through s[0], s[1], s[2] and into the row buffer; a word sees the three behind it
typedef struct packed { logic v; logic [3:0] ix; logic [31:0] d; } fl_t;
fl_t         s [3];
logic        k0, k1;                              // the words in front may look at s[0], s[1]
logic        sh;
logic [3:0]  fl_ix;
logic [31:0] sl_op;                               // the long instruction's operation word, for the predecoder
pdl_t        s_pd [2];
pd_t         s_len [2];
logic [2:0]  s_bk;                                // s[2]'s words, and the one in front of them, may be BANK prefixes
assign sh = fill_v || fl_drain || sl == 4'd1 || sl == 4'd2;
always_ff @(posedge clk) begin
	fl_end <= 1'b0;
	if (fl_inv) fl_ix <= {fl_a[5:4], 2'b00};
	else if (fill_v) fl_ix <= fl_ix + 1'b1;
	if (fill_v && fill_last) fl_drain <= 1'b1;
	if (sl_go) s[0] <= '{v: 1'b0, ix: '0, d: sl_op};
	else if (sh) s[0] <= '{v: fill_v, ix: fl_ix, d: fill_data};
	if (sh) begin
		s[1] <= s[0]; s[2] <= s[1];
		s_bk <= {s_bk[0], is_bank(s[1].d[31:16], FPU_BANK == 2), is_bank(s[1].d[15:0], FPU_BANK == 2)};
		// known unless it lies in another line, has not come, or came with a bus error (the words in front may be used all the same, and
		// it may be good when it is read again)
		k0 <= fill_v && !fill_bad && fl_ix != 4'd0; k1 <= k0;
	end
	ic_we <= 1'b0;
	if (sh && s[2].v) begin
		{ic_w[{s[2].ix[1:0], 1'b0}], ic_w[{s[2].ix[1:0], 1'b1}]}   <= s[2].d;
		{ic_pd[{s[2].ix[1:0], 1'b0}], ic_pd[{s[2].ix[1:0], 1'b1}]} <= {s_len[0], s_len[1]};
		ic_wa <= {fl_a[6 +: IW], s[2].ix[3:2]};
		ic_we <= &s[2].ix[1:0];
		if (fl_drain && !s[1].v && !s[0].v) begin fl_drain <= 1'b0; fl_end <= 1'b1; end
	end
	if (!rst_n) begin fl_drain <= 1'b0; ic_we <= 1'b0; fl_end <= 1'b0; s[0].v <= 1'b0; s[1].v <= 1'b0; s[2].v <= 1'b0; end
end
always_comb for (int i = 0; i < 4; i++) ic_ww[i] = ic_we && fl_way == 2'(i);
ap68080_predec #(.PIPES(PIPES), .X080(X080), .AMMX128(AMMX128)) u_pd0 (.clk, .en(sh), .iw(s[0].d[31:16]), .q(s_pd[0]));
ap68080_predec #(.PIPES(PIPES), .X080(X080), .AMMX128(AMMX128)) u_pd1 (.clk, .en(sh), .iw(s[0].d[15:0]),  .q(s_pd[1]));
ap68080_pdlen #(.PIPES(PIPES)) u_len0 (.d(s_pd[0]), .pre(X080 && s_bk[2]), .w({s[1].d[15:0], s[1].d[31:16], s[2].d[15:0]}),  .wv({k1, k1, 1'b1}), .pd(s_len[0]));
ap68080_pdlen #(.PIPES(PIPES)) u_len1 (.d(s_pd[1]), .pre(X080 && s_bk[1]), .w({s[0].d[31:16], s[1].d[15:0], s[1].d[31:16]}), .wv({k1 && k0, k1, k1}),   .pd(s_len[1]));

// ---------------------------------------------------------------- redirects that come through a register
always_ff @(posedge clk) begin
	run     <= rst_n && (run || ex_v);
	redir_f <= rst_n && !ex_v && (dec_v || bad_r);
	redir_r <= rst_n && !ex_v && (dec_v || bad_r || (xs == X_WAIT && !busy && !sweep && !fe_v));
	if (dec_v) rpc_r <= (dec_kind == BR_RET) ? ras_top : dec_target;
	else if (bad_r) rpc_r <= bad_pc;
	else rpc_r <= f3_pt ? f3_tgt : {f3_pc[31:4] + 28'd1, 3'd0};     // behind the held block
end

// ---------------------------------------------------------------- F4: queue and window
fq_t           a, b, qo, src, nxt;
logic          b_go;                              // what crosses out of row a need not wait: row b is there, or row a ends with
                                                  // a branch, which then is none
logic          a_v, b_v, src_v, a_free, adv, pop, q_ne, q_we;
logic [QW:0]   q_w, q_r;
logic [2:0]    rp;
(* keep = "true", preserve *) logic [2:0] rp_w;    // a copy of rp for the 80 multiplexers of slot 0's words: rp itself decides the lengths
logic          exh;                               // row a is used up (its last instruction ended in the next row's branch)
assign fe_pc = sl_cont ? sl_pc : a_v && !exh ? {a.pc, rp} : f3_pc;
assign q_ne  = q_w != q_r;
assign src   = q_ne ? qo : r;
assign src_v = q_ne || r_v;
assign byp   = !a_v && !b_v && !src_v && f3_v && f3_hit;      // (after a redirect: one clock less)
assign nxt   = byp ? rn : b_v ? b : src;
assign a_free = !a_v || adv;
assign pop   = src_v && (a_free || !b_v);
assign q_we  = r_v && (q_ne || !pop);
// (r_v and not q_we: a row that is not used is written with what goes past the empty queue.  q_we comes late.)
ap68080_lutram #(.AW(QW), .DW($bits(fq_t))) u_q (.clk, .we(r_v), .wa(q_w[QW-1:0]), .wd(r), .ra(q_r[QW-1:0]), .q(qo));
always_ff @(posedge clk) begin
	// up to six blocks are on the way when go_r falls: F1, F2, F3, r, and two more addresses
	go_r <= run && !inv_pend && !(inv_v && inv_rdy) && (q_w - q_r) <= (QW+1)'((1 << QW) - 6);
	if (q_we) q_w <= q_w + 1'b1;
	if (pop && q_ne) q_r <= q_r + 1'b1;
	if (flush || !rst_n) begin q_w <= '0; q_r <= '0; end
end

// ---------------------------------------------------------------- D1
// One instruction: from word p, ending before word e (of 16; 8 and up are row b).  In the shift loop: v, e, ep.
logic [15:0]      win [32];
logic [2:0]       wl [16];
logic [1:0]       wl1 [16];                       // ... of what lane 1 can do
logic [15:0]      wbr;
always_comb begin
	for (int i = 0; i < 8; i++) begin
		win[i] = a.w[i]; win[i+8] = b.w[i]; win[i+16] = '0; win[i+24] = '0;
		wl1[i] = a.pd[i].len1; wl1[i+8] = b.pd[i].len1;
		wl[i] = a.pd[i].len; wl[i+8] = b.pd[i].len; wbr[i] = a.pd[i].br; wbr[i+8] = b.pd[i].br;
	end
end
logic             hold;                           // the next part of a long instruction has no length yet
logic             sl_more, sl_cont;
logic [31:1]      sl_pc;
logic [PIPES-1:0] iv, ibad;                       // issued; its prediction cannot be
dslot_t           is [PIPES];
logic [3:0]       last_e;
logic             last_ep;
generate for (g = 0; g < PIPES; g++) begin : g_slot
	logic [3:0]  p;
	logic [2:0]  len;
	logic [4:0]  e5;
	logic [3:0]  e;
	logic        crs, ep, over, br, ok, v;
	logic [15:0] w [5];
	if (g == 0) begin : g_first
		assign p = {1'b0, rp};
		always_comb begin
			len = wl[{1'b0, rp}];
			br  = wbr[{1'b0, rp}];
			for (int k = 0; k < 5; k++) begin
				logic [15:0] c [8];
				for (int i = 0; i < 8; i++) c[i] = win[i+k];
				w[k] = c[rp_w];
			end
			ok = a_v && !exh && !hold && !stall && len != 3'd0;
		end
	end else begin : g_second
		assign p = g_slot[0].e;
		always_comb begin
			logic [1:0] cl [8];
			len = '0;
			for (int n = 1; n < 6; n++) begin     // slot 0's length only picks one of five
				for (int i = 0; i < 8; i++) cl[i] = wl1[i+n];
				if (g_slot[0].len == 3'(n)) len |= {1'b0, cl[rp]};
			end
			br = wbr[p];
			for (int k = 0; k < 5; k++) begin
				logic [15:0] c [16];
				for (int i = 0; i < 16; i++) c[i] = win[i+k];
				w[k] = k < 3 ? c[p] : 16'd0;
			end
			ok = g_slot[0].v && !g_slot[0].ep && !sl_more && !sl_cont && len != 3'd0;
		end
	end
	assign e5  = {1'b0, p} + {2'b0, len};
	assign e   = e5[3:0];
	assign crs = e5 > 5'd8;
	assign v   = ok && !e5[4] && !(crs && !b_go);
	assign iv[g] = v;
	always_comb begin
		logic [3:0] st;
		logic       pt, eq;
		st = crs ? b.stop : a.stop;
		pt = crs ? b.pred_taken : a.pred_taken;
		eq = (crs ? {1'b0, e[2:0]} : e) == st;
		ep   = pt && eq;
		over = (crs && a.pred_taken) || (pt && (crs ? {1'b0, e[2:0]} : e) > st) || (ep && !br);
		ibad[g] = v && over;
		is[g].opw  = w[0];
		is[g].ext  = {w[4], w[3], w[2], w[1]};
		is[g].pc   = (g == 0 && sl_cont) ? sl_pc : {p[3] ? b.pc : a.pc, p[2:0]};
		is[g].len  = len;
		is[g].more = g == 0 && sl_more;
		is[g].cont = g == 0 && sl_cont;
		is[g].pred = '{taken: ep, target: crs ? b.pred_target : a.pred_target,
		               known: crs ? b.known[e[2:0]] : a.known[e[2:0]], way: crs ? b.way : a.way};
	end
end endgenerate
generate if (PIPES == 1) begin : g_l1
	assign last_e = g_slot[0].e; assign last_ep = g_slot[0].ep;
end else begin : g_l2
	// iv[1] ? g_slot[1] : g_slot[0], but worked out for all eight places at once, so that rp picks at the end: the pointer's loop
	// is two LUT levels shorter than through the two slots one after the other
	logic [7:0][4:0] pe;
	always_comb for (int i = 0; i < 8; i++) begin
		logic [2:0] n0; logic [1:0] n1; logic [4:0] e0, e1; logic p0, p1;
		n0 = wl[i]; n1 = '0;
		for (int n = 1; n < 6; n++) if (n0 == 3'(n)) n1 |= wl1[i+n];
		e0 = 5'(i) + 5'(n0);
		e1 = e0 + 5'(n1);
		p0 = e0 > 5'd8 ? b.pred_taken && {1'b0, e0[2:0]} == b.stop : a.pred_taken && e0[3:0] == a.stop;
		p1 = e1 > 5'd8 ? b.pred_taken && {1'b0, e1[2:0]} == b.stop : a.pred_taken && e1[3:0] == a.stop;
		pe[i] = (p0 || sl_more || sl_cont || n1 == 2'd0 || e1[4] || (e1 > 5'd8 && !b_go)) ? {p0, e0[3:0]} : {p1, e1[3:0]};
	end
	assign {last_ep, last_e} = pe[rp];
end endgenerate

assign d1_nop = is[0].opw[15:3];

logic last_crs;
assign last_crs = last_e > 4'd8;
assign adv = exh || (iv[0] && (last_e[3] || last_ep));

logic [2:0] sl_n;                                 // the length D1 writes into the window
logic       sl_patch, sl_br;
always_ff @(posedge clk) begin
	if (a_free) begin
		a   <= nxt;
		{rp, rp_w} <= {2{(iv[0] && last_crs) ? last_e[2:0] : nxt.start}};
		exh <= iv[0] && last_crs && last_ep;
	end else if (iv[0]) {rp, rp_w} <= {2{last_e[2:0]}};
	if (sl_patch) a.pd[rp] <= '{len1: 2'd0, br: sl_br, len: sl_n};
	if (a_free || !b_v) b <= src;
	if (a_free) a_v <= b_v || src_v || byp;
	b_go <= a_free ? (b_v && src_v) || nxt.pred_taken : b_v || src_v || a.pred_taken;
	b_v <= a_free ? b_v && src_v : b_v || src_v;
	if (flush || !rst_n) begin a_v <= 1'b0; b_v <= 1'b0; exh <= 1'b0; end
end

always_ff @(posedge clk) begin
	bad_r <= |ibad && !flush && rst_n;
	if (!stall) begin
		for (int i = 0; i < PIPES; i++) d1[i] <= is[i];
		d1_v <= iv;
		if (ibad[0] || bad_r) d1_v <= '0;
		else if (|ibad) d1_v <= PIPES'(1);
	end
	if (ex_v || dec_v || !rst_n) d1_v <= '0;      // (what D1 gave out before bad_r stays, under a stall too)
	bad_pc <= ibad[0] ? is[0].pc : is[PIPES-1].pc;
	{bad_set, bad_way} <= a.pred_taken ? {a.pc[4 +: BW], a.way} : {b.pc[4 +: BW], b.way};
end

// D1 waits for the held block, and has for the time an instruction takes from D1 to the queue behind decode
always_ff @(posedge clk) begin
	d1_unk <= a_v && wl[{1'b0, rp}] == 3'd0;
	if (x_wait && empty && !stall && !iv[0] && !(|d1_v) && !src_v && !sl_act && !flush && rst_n) begin
		if (!(&qc)) qc <= qc + 1'b1;
		sure <= &qc;
	end
	else begin qc <= '0; sure <= 1'b0; end
end

// ---------------------------------------------------------------- D1: instructions of more than 5 words, or of unknown length
// One predecoder does the operation word again; then the words that decide are read one after the other.
// sl: 1..8 the steps (6..8: for the second address of a MOVE), 9 the length is known, 10 issue, 11 the next part
logic [3:0]  sl_ix, sl_tot;                       // sl_tot: words so far, then words that remain
logic [15:0] sl_w;
logic [2:0]  sl_ea0;
logic        sl_brr;
assign sl_act   = sl != 4'd0 && sl < 4'd9;
assign sl_go    = sl == 4'd0 && a_v && b_go && !exh && wl[{1'b0, rp}] == 3'd0 && !busy && !sh && (xs != X_START || x_hold);
assign sl_op    = {win[{2'b0, rp}], 16'd0};
assign sl_n     = (sl_tot > 4'd5) ? 3'd5 : sl_tot[2:0];
assign sl_br    = sl_brr && sl_tot <= 4'd5;
assign sl_patch = (sl == 4'd9 || sl == 4'd11) && a_v && !exh;
assign hold     = sl == 4'd11;
always_ff @(posedge clk) begin
	sl_w <= win[{1'b0, sl_ix}];
	case (sl)
		4'd0: if (sl_go) begin sl <= 4'd1; sl_pc <= {a.pc, rp}; end
		4'd1: sl <= 4'd2;
		4'd2: begin sl <= 4'd3; sl_ix <= {1'b0, rp} + 4'd1; end                           // the command word
		4'd3: begin sl <= 4'd4; sl_ix <= {1'b0, rp} + {1'b0, s_pd[0].b}; end              // EA0's extension
		4'd4: begin sl <= 4'd5; sl_ea0 <= pd_ea0(s_pd[0], sl_w); end
		4'd5: begin
			sl     <= s_pd[0].l1 == 2'd0 ? 4'd9 : 4'd6;                               // (no EA1: that was all)
			sl_brr <= s_pd[0].br;
			sl_tot <= {1'b0, s_pd[0].b} + {1'b0, sl_ea0} + ((s_pd[0].x0 && sl_ea0 != 3'd0) ? {1'b0, pd_full(sl_w)} : 4'd0);
		end
		4'd6: begin sl <= 4'd7; sl_ix <= {1'b0, rp} + sl_tot; end                         // EA1's extension
		4'd7: sl <= 4'd8;
		4'd8: begin
			sl     <= 4'd9;
			sl_tot <= sl_tot + {2'b0, s_pd[0].l1} + (s_pd[0].x1 ? {1'b0, pd_full(sl_w)} : 4'd0);
		end
		4'd9, 4'd11: if (sl_patch) begin
			sl <= 4'd10; sl_more <= sl_tot > 4'd5; sl_tot <= sl_tot - {1'b0, sl_n};
		end
		4'd10: if (iv[0]) begin
			sl <= sl_more ? 4'd11 : 4'd0; sl_cont <= sl_more; sl_more <= 1'b0;
		end
		default: sl <= 4'd0;
	endcase
	if (flush || !rst_n) begin sl <= 4'd0; sl_more <= 1'b0; sl_cont <= 1'b0; end
end
endmodule
`default_nettype wire
