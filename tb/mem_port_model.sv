// SPDX-License-Identifier: GPL-2.0-only
// Memory behind the core's port (doc/INTERFACES.md section 1, handshake in doc/MEMORY.md section 5).
//
// Modes, by plusarg or by writing the variables of the same purpose:
//   +wait=<n>|rand   wait clocks before every beat: n (default 0), or 0 to 3 at random
//   +slowack=<n>     n clocks more before the first beat of every request
//   +wrack=<n>       ... of every write, in place of slowack.  The board's DDR3: about +slowack=28 +wrack=7
//   +noburst         a line request is answered with one long word and mem_burst low; the core asks for the rest itself
//   +berr=<hex>      every access to this long word ends in mem_berr (as every access outside the memory always does)
//   +snoop=<n>       a snoop_stb about every n clocks, at a random long word of the first 64 KB (the memory keeps its value)
//   +seed=<n>        for the random modes
//   with H02_EXP (T045): a request for up to four blocks of 16 bytes (x_blk) is answered with a beat for each long word;
//   +gap16=<n>, +wgap16=<n>: n clocks more before the first beat of its second to fourth block, for reads and writes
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
	input  logic  [1:0] mem_size,        // 0 byte, 1 word, 2 long
	input  logic [31:0] mem_addr, mem_wdata,
	input  logic  [2:0] mem_fc,
`ifdef H02_EXP
	input  logic  [3:0] x_blk,           // 0: an ordinary request
	input  logic [15:0][31:0] x_lw,      // the data of a write of blocks
	input  logic [0:15] x_gbe,           // ... the bytes of each block
	input  logic        x_unc,           // the request is for memory that is not cached
`endif
	output logic        mem_ack, mem_burst, mem_berr,
	output logic [31:0] mem_rdata,
	output logic        snoop_stb,
	output logic [31:0] snoop_addr,

	input  logic        hold,
	input  logic        tea_req,
	input  logic [31:0] ext_rdata,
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

`ifdef H02_EXP
logic [3:0] beat;
int         gap16 = 0, wgap16 = 0, wcard = -1;    // wcard: wrack for memory that is not cached
initial begin
	void'($value$plusargs("gap16=%d", gap16));
	void'($value$plusargs("wgap16=%d", wgap16));
	void'($value$plusargs("wcard=%d", wcard));
end
wire        x     = x_blk != 4'd0;
wire  [3:0] xlast = x ? 4'(4 * $countones(x_blk) - 1) : 4'd3;
logic [3:0] xw;                      // the long word of this beat
always_comb begin
	int n;
	n  = int'(beat) >> 2;
	xw = mem_addr[5:2] + beat;       // a read: up from the wanted block, round the line
	if (mem_write) for (int b = 0; b < 4; b++) if (x_blk[b]) begin
		if (n == 0) xw = {2'(b), beat[1:0]};
		n--;
	end
end
`else
logic [1:0] beat;
wire        x     = 1'b0;
wire  [1:0] xlast = 2'd3;
`endif
logic       run;                     // the request has been seen
logic       fin, fin_d;              // its last answer is on the port; the clock after
int         waits;

assign xfer_v    = nreset && mem_req && !fin && !fin_d;
`ifdef H02_EXP
assign xfer_addr = x ? {mem_addr[31:6], xw, 2'b00} : mem_line ? {mem_addr[31:4], mem_addr[3:2] + beat[1:0], 2'b00} : mem_addr;
`else
assign xfer_addr = mem_line ? {mem_addr[31:4], mem_addr[3:2] + beat, 2'b00} : mem_addr;
`endif
assign xfer_rd   = !mem_write;
assign xfer_fc   = mem_fc;

wire [31:0] junk  = 32'hBAD0_0BAD ^ {8{4'(bad)}};
wire        dev   = DEVICE && xfer_addr[31:12] == 20'h00DFF;
bit         mirror8 = 0;                         // the memory also up to $8FFFFF (tb_ap68080.sv, $F180 bit 2)
wire        inmem = EXT || (mirror8 && xfer_addr < 32'h0090_0000) || (xfer_addr >> AW) == 0 || (MIRROR01 && (xfer_addr[31:26] == '0 && (xfer_addr[23:0] >> AW == '0 || (xfer_addr[25:24] != 2'd0 && &(xfer_addr[23:0] | 24'((1 << AW) - 1)))))) || dev;
wire [AW-1:2] mi  = dev ? (AW-2)'({4'hF, xfer_addr[11:2]}) : xfer_addr[AW-1:2];
wire [31:0] rlong = EXT ? ext_rdata : mem[mi];
`ifdef H02_EXP
wire [31:0] wlong = x ? x_lw[xw] : mem_size == 2'd0 ? {4{mem_wdata[7:0]}} : mem_size == 2'd1 ? {2{mem_wdata[15:0]}} : mem_wdata;
`else
wire [31:0] wlong = mem_size == 2'd0 ? {4{mem_wdata[7:0]}} : mem_size == 2'd1 ? {2{mem_wdata[15:0]}} : mem_wdata;
`endif
`ifdef H02_EXP
wire  [3:0] be    = x ? x_gbe[4*beat[1:0] +: 4] : mem_size == 2'd0 ? 4'b1000 >> xfer_addr[1:0] : mem_size == 2'd1 ? (xfer_addr[1] ? 4'b0011 : 4'b1100) : 4'b1111;
`else
wire  [3:0] be    = mem_size == 2'd0 ? 4'b1000 >> xfer_addr[1:0] : mem_size == 2'd1 ? (xfer_addr[1] ? 4'b0011 : 4'b1100) : 4'b1111;
`endif

function automatic int pick_wait();
	return wait_rand ? int'($urandom % 4) : wait_n;
endfunction

task automatic violation(input string what);
	bad <= bad + 1;
	$display("FAIL mem_port_model: %s (addr %08x size %0d line %b write %b, %0t)", what, mem_addr, mem_size, mem_line, mem_write, $time);
endtask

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
		beat <= '0;
	end
	else if (!mem_req) begin
		run  <= 1'b0;                // (dropped too early: reported below)
		beat <= '0;
	end
	else if (xfer_v) begin
`ifdef H02_EXP
		w = run ? waits : (mem_write && x_unc && wcard >= 0 ? wcard : mem_write && wrack >= 0 ? wrack : slowack) + pick_wait();
`else
		w = run ? waits : (mem_write && wrack >= 0 ? wrack : slowack) + pick_wait();
`endif
		run <= 1'b1;
		if (w != 0)     waits <= w - 1;
		else if (hold)  waits <= 0;
		else begin
			logic err, burst;
			err   = tea_req || !inmem || (berr_on && ((xfer_addr ^ berr_a) >> 2) == 0);
			burst = mem_line && (!noburst || (x && mem_write));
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
			waits   <= pick_wait();
`ifdef H02_EXP
			if (x && beat[1:0] == 2'd3) waits <= (mem_write ? wgap16 : gap16) + pick_wait();
`endif
			if (!err && burst && beat != xlast) beat <= beat + 1'd1;
			else begin
				beat <= '0;
				run  <= 1'b0;
				fin  <= 1'b1;
			end
		end
	end
end

//--------------------------------------------------------------------------
// the core's side of the handshake
//--------------------------------------------------------------------------
wire [71:0] fields = {mem_write, mem_line, mem_size, mem_addr, mem_write ? mem_wdata : 32'd0, mem_fc, 1'b0};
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
			if (mem_line && ((mem_write && !x) || mem_size != 2'd2)) violation("a line request must be a long-word read");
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
