// SPDX-License-Identifier: GPL-2.0-only
// The chipset's writes on their way to the instruction cache (doc/MEMORY.md section 4).
//
// Each one is compared with the lines that matter:
//   in the cache (a copy of the tags of its own)   the line goes into the queue for the fetch unit's invalidation port
//   on its way there                               the same, unless it is lost already: then this has been done for the write before
//   gone from the cache, but instructions of it may be under way: nothing to invalidate
// In all three `refetch` asks WB to fetch again what follows the instruction that commits next: with the invalidation done, and until
// a redirect comes.  All other writes, nearly all, cost nothing, one in every clock included.  So the queue fills only as fast as
// lines come into the cache.  If it is full all the same, the whole cache is emptied, and what waits goes with it.
`default_nettype none
module ap68080_snoop #(
	parameter int IC_KB = ap68080_pkg::IC_KB,
	parameter int QW    = 4                       // log2 of the queue's entries
) (
	input  wire logic        clk, rst,
	input  wire logic        stb,                 // a write, one clock
	input  wire logic [31:6] addr,
	// the fetch unit: its tag writes; the line being filled; is there something of sn_ln under way that the tags do not name
	input  wire logic  [3:0] tag_we,
	input  wire logic        tag_wv,
	input  wire logic [31:6] tag_ln,
	input  wire logic        fl_on, fl_kill,
	input  wire logic [31:6] fl_ln,
	output logic      [31:6] sn_ln,
	input  wire logic        sn_gone,
	// its invalidation port: v and rdy: taken; done: it is finished
	output logic             v, all,
	output logic      [31:6] ln,
	output logic             own,                 // the one under way came from here
	input  wire logic        rdy, done,
	// WB
	input  wire logic        redir,
	output logic             refetch
);
	localparam int IW = $clog2(IC_KB * 1024 / 4 / 64);
	localparam int TW = 26 - IW;
	typedef struct packed { logic [25-TW:0] z; logic v; logic [TW-1:0] t; } tag_t;    // three times nine bits (V4)

	logic         s0_v, s1_v, fl_q, hit, gone;
	logic  [31:6] s0, s1, s2;
	tag_t         wd;
	/* verilator lint_off UNUSEDSIGNAL */         // (z)
	tag_t  [3:0]  tag;
	/* verilator lint_on UNUSEDSIGNAL */
	logic  [QW:0] w, r;
	assign wd    = '{z: '0, v: tag_wv, t: tag_ln[31 -: TW]};
	assign sn_ln = s1;
	ap68080_bram #(.AW(IW), .DW(4 * 27), .NP(4), .OREG(0)) u_tag (.clk, .we(tag_we), .wa(tag_ln[6 +: IW]), .wd({4{wd}}),
		.ra(s0[6 +: IW]), .q(tag));
	wire logic fl = (fl_on || fl_q) && fl_ln == s1;   // (the tag is written in the last clock of fl_on: the read came too early for it)
	always_ff @(posedge clk) begin
		s0_v <= stb && !rst; s1_v <= s0_v && !rst;
		s0   <= addr; s1 <= s0; s2 <= s1;
		fl_q <= fl_on;
		hit  <= s1_v && !rst && fl && !fl_kill;
		for (int i = 0; i < 4; i++) if (s1_v && !rst && tag[i].v && tag[i].t == s1[31 -: TW]) hit <= 1'b1;
		gone <= s1_v && !rst && sn_gone;
	end

	wire logic full = (w ^ r) == {1'b1, QW'(0)};
	ap68080_lutram #(.AW(QW), .DW(26)) u_q (.clk, .we(hit && !full), .wa(w[QW-1:0]), .wd(s2), .ra(r[QW-1:0]), .q(ln));
	assign v = all || w != r;
	always_ff @(posedge clk) begin
		if (hit && !full) w <= w + 1'b1;
		if (done) own <= 1'b0;
		if (rdy) begin
			own <= v; all <= 1'b0;
			if (all) r <= w;                      // they go with the rest
			else if (v) r <= r + 1'b1;
		end
		if (hit && full) all <= 1'b1;
		refetch <= (refetch && !redir) || gone || (done && own);
		if (rst) begin w <= '0; r <= '0; all <= 1'b0; own <= 1'b0; refetch <= 1'b0; end
	end
endmodule
`default_nettype wire
