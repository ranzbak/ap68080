// SPDX-License-Identifier: GPL-2.0-or-later
// Memory behind the core's port (doc/INTERFACES.md section 1, handshake in doc/MEMORY.md section 5).
//
// Modes, by plusarg or by writing the variables of the same purpose:
//   +wait=<n>|rand   wait clocks before every beat: n (default 0), or 0 to 3 at random
//   +slowack=<n>     n clocks more before the first beat of every request
//   +wrack=<n>       ... of every write, in place of slowack.  The board's DDR3: about +slowack=28 +wrack=7
//   +noburst         a line request is answered with one long word and mem_burst low; the core asks for the rest itself
//   +berr=<hex>      every access to this long word ends in mem_berr (as every access outside the memory always does)
//   +snoop=<n>       a snoop_stb about every n clocks, at a random long word of the first 64 KB (the memory keeps its value)
//   +gap16=<n>       with mem_blk: n clocks more before each further 16 bytes of the line
//   +lno=<n>         LINE_WB: one line in n is refused, at random (0, the default: none; 1: all).  Always refused with +noburst, with +berr in the line, outside the memory, and with ltea_req
//   +lgap=<n>        ... the clocks between two rooms at least: 4 is the least the port allows (5)
//   +seed=<n>        for the random modes
// It also checks the core's side of the handshake: each violation prints a FAIL line and counts in `bad`.
//
// The bench may add wait clocks (hold) and bus errors (tea_req) by looking at xfer_*, the beat that is answered next.
// ev_*: one clock per finished beat; ev_data is the long word on the 68040's byte lanes, ev_be the lanes used.
// EXT = 1: the bench owns the memory: reads return ext_rdata for xfer_addr, writes are left to the ev_* outputs.
module mem_port_model #(
	parameter int AW       = 20,         // 2**AW bytes at address 0
	parameter bit EXT      = 0,
	parameter bit MIRROR01 = 0,          // the memory also at $01000000, $02000000, $03000000 (t_sbuf, t_ttmode)
	parameter bit DEVICE   = 0           // $F000 to $FFFF also at $00DFF000 (t_region)
)(
	input  logic        clk,
	input  logic        nreset,

	input  logic        mem_req, mem_write, mem_line,
	input  logic  [3:0] mem_blk = 4'd0,  // LONG_LINE
	input  logic  [1:0] mem_size,        // 0 byte, 1 word, 2 long
	input  logic [31:0] mem_addr, mem_wdata,
	input  logic  [2:0] mem_fc,
	output logic        mem_ack, mem_burst, mem_berr,
	output logic [31:0] mem_rdata,
	output logic        snoop_stb,
	output logic [31:0] snoop_addr,

	input  logic        hold,
	input  logic        tea_req,
	input  logic [31:0] ext_rdata,
	input  logic        mem_lreq = 1'b0, mem_wv = 1'b0,        // LINE_WB
	input  logic        ltea_req = 1'b0,                       // ... a store into the line at mem_addr would get a bus error: refused
	output logic        mem_lroom, mem_lno, lq_busy,           // lq_busy: long words of a line are on their way into the memory: they are answered (xfer_*, ev_*) before the next request
	output logic        xfer_v, xfer_rd,
	output logic [31:0] xfer_addr,
	output logic  [2:0] xfer_fc,

	output logic        ev, ev_rd, ev_err,
	output logic [31:0] ev_addr, ev_data,
	output logic  [3:0] ev_be,           // D31-24 .. D7-0
	output logic  [2:0] ev_fc
);

logic [31:0] mem [0:(1 << (AW - 2)) - 1];

int          wait_n = 0, slowack = 0, wrack = -1, snoop_per = 0;
bit          wait_rand = 0, noburst = 0, berr_on = 0;
logic [31:0] berr_a = '0;
int          bad = 0;                // handshake violations
initial begin
	int    seed;
	string s;
	if ($value$plusargs("wait=%s", s)) begin
		wait_rand = s == "rand";
		wait_n    = wait_rand ? 0 : s.atoi();
	end
	noburst = $test$plusargs("noburst") != 0;
	berr_on = $value$plusargs("berr=%h", berr_a) != 0;
	void'($value$plusargs("slowack=%d", slowack));
	void'($value$plusargs("wrack=%d", wrack));
	void'($value$plusargs("snoop=%d", snoop_per));
	if (!$value$plusargs("seed=%d", seed)) seed = 1;
	void'($urandom(seed));
end

logic [3:0] beat;
wire  [3:0] blast = mem_blk != 4'd0 ? 4'd15 : 4'd3;       // the last beat of a burst
int         gap16 = 0;
initial void'($value$plusargs("gap16=%d", gap16));
logic       run;                     // the request has been seen
logic       fin, fin_d;              // its last answer is on the port; the clock after
int         waits;

// LINE_WB: the long words of a line wait here.  At most two blocks are promised or here, as with the DDR3
logic [63:0] lq [$];
int          owed = 0;                           // long words that may come
int          lcnt = 0;                           // long words in lq
int          lskip = 0;                          // a pause between two of them, as between two requests
int          gap = 0, age = 0;                   // clocks until the next room; clocks since the last long word that is owed
logic        lq_q = 1'b0, lone = 1'b0, lref = 1'b0;    // mem_lreq a clock ago; it has had an answer; ... was refused
logic [31:6] la;                                 // the line
logic  [3:0] lseen;                              // its blocks that have come
logic  [1:0] lw;
wire         linmem = EXT || (mirror8 && mem_addr < 32'h0090_0000) || (mem_addr >> AW) == 0 || (MIRROR01 && mem_addr[31:26] == '0 && mem_addr[23:0] >> AW == '0);
wire         lbad = noburst || ltea_req || (berr_on && mem_addr[31:6] == berr_a[31:6]) || !linmem;
logic        lqv = 1'b0, lqv_q = 1'b0;             // (lqv_q: ev_* has the last long word)
logic [63:0] lqh = '0;
int          lno_n = 0, lgap = 5;
initial void'($value$plusargs("lgap=%d", lgap));
initial void'($value$plusargs("lno=%d", lno_n));
assign lq_busy   = lqv || lqv_q || lcnt != 0 || owed != 0;
assign xfer_v    = nreset && (lqv || (mem_req && !lq_busy && !fin && !fin_d));
assign xfer_addr = lqv ? lqh[63:32] : !mem_line ? mem_addr : mem_blk != 4'd0 ? {mem_addr[31:6], mem_addr[5:2] + beat, 2'b00} : {mem_addr[31:4], mem_addr[3:2] + beat[1:0], 2'b00};
assign xfer_rd   = !lqv && !mem_write;
assign xfer_fc   = mem_fc;

wire [31:0] junk  = 32'hBAD0_0BAD ^ {8{4'(bad)}};
wire        dev   = DEVICE && xfer_addr[31:12] == 20'h00DFF;
bit         mirror8 = 0;                         // the memory also up to $8FFFFF (tb_ap68080.sv, $F180 bit 2)
wire        inmem = EXT || (mirror8 && xfer_addr < 32'h0090_0000) || (xfer_addr >> AW) == 0 || (MIRROR01 && (xfer_addr[31:26] == '0 && (xfer_addr[23:0] >> AW == '0 || (xfer_addr[25:24] != 2'd0 && &xfer_addr[23:AW])))) || dev;
wire [AW-1:2] mi  = dev ? (AW-2)'({4'hF, xfer_addr[11:2]}) : xfer_addr[AW-1:2];
wire [31:0] rlong = EXT ? ext_rdata : mem[mi];
wire [31:0] wlong = lqv ? lqh[31:0] : mem_size == 2'd0 ? {4{mem_wdata[7:0]}} : mem_size == 2'd1 ? {2{mem_wdata[15:0]}} : mem_wdata;
wire  [3:0] be    = lqv ? 4'b1111 : mem_size == 2'd0 ? 4'b1000 >> xfer_addr[1:0] : mem_size == 2'd1 ? (xfer_addr[1] ? 4'b0011 : 4'b1100) : 4'b1111;

function automatic int pick_wait();
	return wait_rand ? int'($urandom % 4) : wait_n;
endfunction

task automatic violation(input string what);
	bad <= bad + 1;
	$display("FAIL mem_port_model: %s (addr %08x size %0d line %b write %b, %0t)", what, mem_addr, mem_size, mem_line, mem_write, $time);
endtask

int   lwaits = 0;
always_ff @(posedge clk) begin
	int w;
	mem_ack   <= 1'b0;
	mem_burst <= 1'b0;
	mem_berr  <= 1'b0;
	mem_rdata <= junk;               // read data counts only with mem_ack
	ev        <= 1'b0;
	fin       <= 1'b0;
	fin_d     <= fin;
	if (!nreset) begin
		run  <= 1'b0;
		beat <= 4'd0;
	end
	else if (lqv) begin
		if (lwaits != 0) lwaits <= lwaits - 1;
		else if (!hold) begin
			if (!EXT) mem[mi] <= wlong;
			ev <= 1'b1; ev_rd <= 1'b0; ev_err <= 1'b0; ev_addr <= xfer_addr; ev_data <= wlong; ev_be <= be; ev_fc <= mem_fc;
			void'(lq.pop_front()); lwaits <= pick_wait(); lskip = 3;
		end
	end
	else if (!mem_req) begin
		run  <= 1'b0;                // (dropped too early: reported below)
		beat <= 4'd0;
	end
	else if (xfer_v) begin
		w = run ? waits : (mem_write && wrack >= 0 ? wrack : slowack) + pick_wait();
		run <= 1'b1;
		if (w != 0)     waits <= w - 1;
		else if (hold)  waits <= 0;
		else begin
			logic err, burst;
			err   = tea_req || !inmem || (berr_on && ((xfer_addr ^ berr_a) >> 2) == 0);
			burst = mem_line && !noburst;
			mem_ack   <= !err;
			mem_berr  <= err;
			mem_burst <= !err && burst;
			// right-aligned; the bits above the operand are not defined
			if (!err && !mem_write)
				mem_rdata <= mem_size == 2'd0 ? {junk[31:8], 8'(rlong >> {~xfer_addr[1:0], 3'd0})} :
				             mem_size == 2'd1 ? {junk[31:16], xfer_addr[1] ? rlong[15:0] : rlong[31:16]} : rlong;
			if (!err && mem_write && !EXT)
				for (int i = 0; i < 4; i++) if (be[i]) mem[mi][8*i +: 8] <= wlong[8*i +: 8];
			ev      <= 1'b1;
			ev_rd   <= !mem_write;
			ev_err  <= err;
			ev_addr <= xfer_addr;
			ev_data <= mem_write ? wlong : rlong;
			ev_be   <= be;
			ev_fc   <= mem_fc;
			waits   <= pick_wait() + (beat[1:0] == 2'd3 ? gap16 : 0);
			if (!err && burst && beat != blast) beat <= beat + 4'd1;
			else begin
				beat <= 4'd0;
				run  <= 1'b0;
				fin  <= 1'b1;
			end
		end
	end
	// LINE_WB: room for the line's blocks, and the core's side of that
	mem_lroom <= 1'b0; mem_lno <= 1'b0;
	lq_q <= mem_lreq;
	if (gap != 0) gap = gap - 1;
	if (lskip != 0) lskip = lskip - 1;
	if (!nreset) begin owed = 0; gap = 0; lone = 1'b0; lref = 1'b0; lw = 2'd0; age = 0; lq.delete(); end
	else begin
		if (mem_lreq && mem_req) violation("mem_lreq and mem_req");
		if (mem_req && owed != 0) violation("mem_req before the long words of a line are here");
		if (lq_q && !mem_lreq && !lone) violation("mem_lreq dropped without an answer");
		if (mem_lreq && lq_q && mem_addr[31:6] != la) violation("the line changed");
		if (mem_wv) begin
			if (owed == 0) violation("mem_wv without room");
			if (mem_addr[31:6] != la || mem_addr[3:0] != {lw, 2'b00}) violation("mem_wv: not the next long word of a block of the line");
			if (lw == 2'd0 && lseen[mem_addr[5:4]]) violation("mem_wv: a block comes twice");
			lseen[mem_addr[5:4]] = 1'b1; lw = lw + 2'd1; owed--;
			lq.push_back({mem_addr, mem_wdata});
		end
		if (mem_lreq && !lq_q) begin
			gap = 2 + (wrack >= 0 ? wrack : slowack) / 2 + pick_wait(); lone = 1'b0; lref = 1'b0; la <= mem_addr[31:6]; lseen = '0;
		end
		else if (mem_lreq && !lref && gap == 0 && owed + lq.size() <= 4) begin
			if (!lone && (lbad || (lno_n != 0 && $urandom % lno_n == 0))) begin mem_lno <= 1'b1; lref = 1'b1; end
			else begin mem_lroom <= 1'b1; owed += 4; end
			lone = 1'b1; gap = lgap + pick_wait();
		end
		age = owed == 0 || mem_wv ? 0 : age + 1;
		if (age == 20) violation("a long word that had room does not come");
	end
	lcnt <= lq.size(); lqv_q <= lqv; lqv <= lq.size() != 0 && lskip == 0;
	if (lq.size() != 0) lqh <= lq[0];
end

//--------------------------------------------------------------------------
// the core's side of the handshake
//--------------------------------------------------------------------------
wire [71:0] fields = {mem_write, mem_line, mem_size, mem_addr, mem_write ? mem_wdata : 32'd0, mem_fc, |mem_blk};
logic [71:0] fields_q;
always_ff @(posedge clk) begin
	fields_q <= fields;
	if (nreset) begin
		if (run && !mem_req)                      violation("mem_req dropped before the last answer");
		if (run && mem_req && fields != fields_q) violation("the request changed while it was waiting");
		if (fin_d && mem_req)                     violation("mem_req high in the clock after the last answer was taken");
		if (xfer_v && !run) begin
			if (mem_size == 2'd3 || (mem_size == 2'd1 && mem_addr[0]) || (mem_size == 2'd2 && mem_addr[1:0] != 2'd0))
				violation("size and address do not fit");
			if (mem_line && (mem_write || mem_size != 2'd2)) violation("a line request must be a long-word read");
			if (mem_blk != 4'd0 && (mem_blk != 4'hF || !mem_line || mem_addr[3:2] != 2'd0)) violation("mem_blk is for a whole line, from the first long word of 16 bytes on");
		end
	end
end

//--------------------------------------------------------------------------
// chipset writes, as the core sees them
//--------------------------------------------------------------------------
int sn_cnt = 0;
always_ff @(posedge clk) begin
	snoop_stb <= 1'b0;
	if (nreset && snoop_per != 0) begin
		sn_cnt <= sn_cnt + 1;
		if (sn_cnt >= snoop_per) begin
			sn_cnt     <= -int'($urandom % 8);
			snoop_stb  <= 1'b1;
			snoop_addr <= {16'd0, 14'($urandom), 2'b00};
		end
	end
end

endmodule
