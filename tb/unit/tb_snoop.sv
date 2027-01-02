// SPDX-License-Identifier: GPL-2.0-or-later
// The chipset's writes (ap68080_snoop.sv) in front of the real fetch unit: no stale instruction, no stop.
//   +rounds=<n> (300) +seed=<n> (1)
// Memory: LINES lines, half of them in the sets of the other half; each write of the bench makes the 32 words of a line MOVEQ #version.
// The bench plays the memory (each long word is read when it is sent), the pipeline (instructions commit in order some clocks after D1; a
// redirect to a random line after 1 to 400 of them, or to the next instruction when refetch says so) and the chipset: rounds without
// writes, with a write at every clock, to one line, to a few in turn, to all, at random gaps.
// Checked: an instruction is at least as new as the memory was when the one before it committed, writes that have not gone through yet
// left out (seven clocks, longer when something waits); every word is one that memory held; the longest time without a commit;
// overflows occur.  Another source has the invalidation port first now and then, as the core's own stores do.
module tb_snoop import ap68080_pkg::*; #(
	parameter int PIPES = 1, parameter int IC_KB = 32, parameter int STOP = 2000, parameter int LAT = 40
);
localparam int LINES = 128;
logic clk = 0;
always #5 clk = ~clk;
logic rst_n = 0, stall = 0, ex_v = 0, dec_v = 0, fill_req, fill_v = 0, fill_last = 0, fill_keep = 0, miss_dev = 0, empty = 0;
logic inv_v, inv_all, inv_rdy, inv_done, inv_hit, st_hit, st_new, own; logic [31:6] st_ln = 0, inv_addr;
logic [PIPES-1:0] d1_v; dslot_t d1 [PIPES]; logic [15:3] d1_nop;
logic [31:1] ex_pc = 0, dec_last = 0, dec_target = 0, ras_top; bres_t res = '0; brk_t dec_kind = BR_JUMP;
logic [31:16] miss_addr; logic [31:4] fill_addr; logic [31:0] fill_data = 0;
logic [3:0] tag_we; logic tag_wv, fl_on, fl_kill, sn_gone, refetch; logic [31:6] tag_ln; logic [11:6] sn_ln;
logic sv, sall, xv = 0; logic [31:6] sln, xln = 0; logic stb = 0; logic [31:6] addr = 0;
ap68080_fetch #(.PIPES(PIPES), .IC_KB(IC_KB)) fetch (.exc(1'b0), .fill_bad(1'b0), .fe_v(), .fe_pc(), .fe_fa(), .*);
ap68080_snoop #(.IC_KB(IC_KB)) dut (.clk, .rst(!rst_n), .stb, .addr, .tag_we, .tag_wv, .tag_ln, .fl_on, .fl_kill, .fl_ln(fill_addr[31:6]), .sn_ln, .sn_gone, .redir(ex_v), .refetch,
	.v(sv), .all(sall), .ln(sln), .own, .rdy(inv_rdy && !xv), .done(inv_done));
assign inv_v = sv || xv; assign inv_all = sall && !xv; assign inv_addr = xv ? xln : sln;

// line n: 64 sets from $1000, then the same sets 64 KB further
function automatic logic [31:6] la(input int n); la = 26'(32'h1000 >> 6) + 26'(n % (LINES / 2)) + (n >= LINES / 2 ? 26'h400 : 26'd0); endfunction
function automatic int ix(input logic [31:6] l); ix = int'(6'(l - 26'h40)) + (l[16] ? LINES / 2 : 0); endfunction
function automatic logic nokeep(input logic [31:4] a); nokeep = a[8:6] == 3'd3; endfunction     // lines that may not be cached
int ver [LINES], safe [LINES], seen [LINES];     // versions: in memory; that have gone through; ... when the last instruction committed
int hist [LINES][7];                             // ... in memory one to seven clocks ago
int now = 0, last = 0, longest = 0, n_i = 0, n_over = 0, n_sweep = 0, n_wr = 0, n_rd = 0, n_ref = 0, rounds, seed, bad = 0;
int kind, gap, wn, run_n, mt, mn; logic going, all_q = 0, x_any = 0; logic [2:0] quiet = 0; int lat_ex = 5;
typedef struct { logic [31:0] pc; int v; int t; logic ok; } ex_t; ex_t q [$]; logic [31:4] fa;
task automatic fail(input string s); if (bad == 0) $display("FAIL snoop PIPES=%0d seed %0d clock %0d kind %0d: %s", PIPES, seed, now, kind, s); bad++; $finish; endtask

always @(posedge clk) if (rst_n) begin
	automatic int k; automatic logic mis;
	now++;
	// what has gone through
	quiet = {quiet[1:0], !inv_v && inv_rdy && !dut.hit};
	if (&quiet) for (int i = 0; i < LINES; i++) safe[i] = hist[i][6];
	for (int i = 0; i < LINES; i++) begin
		for (int j = 6; j > 0; j--) hist[i][j] = hist[i][j-1];
		hist[i][0] = ver[i];
	end
	if (dut.all && !all_q) n_over++;
	all_q <= dut.all;
	if (inv_v && inv_all && inv_rdy) n_sweep++;
	if (inv_rdy) xv <= 0;
	if ($urandom_range(kind == 0 ? 999 : 49) == 0) begin xv <= 1; xln <= la($urandom_range(LINES - 1)); end

	// commit: one a clock
	ex_v <= 0; mis = 0;
	if (now == 1) begin ex_v <= 1; ex_pc <= {la(0), 5'd0}; end
	else if (!ex_v && q.size() > 0 && q[0].t <= now) begin
		automatic ex_t e = q.pop_front();
		automatic int n = ix(e.pc[31:6]);
		n_i++; last = now; run_n--;
		if (e.pc[31:6] != la(n)) ;                       // (ran out of the pool)
		else if (!e.ok) fail($sformatf("%h: no MOVEQ", e.pc));
		// versions count modulo 2048
		else if (((ver[n] - e.v) & 2047) > ver[n] - seen[n]) fail($sformatf("%h: version %0d, but %0d had gone through (now %0d)", e.pc, e.v, seen[n] & 2047, ver[n] & 2047));
		seen = safe;
		if (x_any) n_ref++;
		mis = x_any || run_n <= 0;
		ex_v <= mis; ex_pc <= e.pc[31:1] + 31'd1;
		if (run_n <= 0) begin
			ex_pc <= {la($urandom_range(LINES - 1)), 5'($urandom)};
			run_n = $urandom_range(3) == 0 ? $urandom_range(400, 1) : $urandom_range(40, 1); lat_ex = $urandom_range(20, 1);
		end
	end
	x_any <= refetch && !ex_v;
	if (now - last > longest) longest = now - last;
	if (now - last > STOP) fail($sformatf("no instruction for %0d clocks", STOP));

	// D1's instructions
	stall <= $urandom_range(9) == 0;
	if (ex_v || mis) q.delete();
	else if (!stall) for (int s = 0; s < PIPES; s++) if (d1_v[s])
		q.push_back('{{d1[s].pc, 1'b0}, int'({d1[s].opw[11:9], d1[s].opw[7:0]}), now + lat_ex, d1[s].opw[15:12] == 4'h7 && d1[s].len == 1});
	empty <= q.size() == 0 && !(|d1_v) && !ex_v;

	// memory
	fill_v <= 0; fill_last <= 0;
	if (!going) begin
		if (fill_req && !fill_last) begin going = 1; mt = $urandom_range(LAT); mn = 0; fa = fill_addr; end
	end else if (mt > 0) mt--;
	else begin
		k = ver[ix(fa[31:6])];
		fill_v <= 1; fill_data <= {2{4'h7, 3'(k >> 8), 1'b0, 8'(k)}}; n_rd++;
		fill_keep <= !nokeep(fa); mn++;
		mt = $urandom_range(LAT / 16);
		if (mn == 16 || (nokeep(fa) && mn == 4)) begin fill_last <= 1; going = 0; end
	end

	// the chipset: memory changes, the strobe comes in the clock after it or later
	stb <= 0;
	if (now % 1500 == 0) begin
		kind = $urandom_range(7); gap = 0; wn = $urandom_range(LINES - 1);
		rounds--;
	end
	if (gap > 0) gap--;
	else if (kind != 0) begin
		case (kind)
			1, 2: k = wn;                                                  // one line
			3: begin wn = (wn + 1) % LINES; k = wn; end                    // all in turn
			4: k = (wn & ~7) + $urandom_range(7);                          // eight
			5: k = q.size() > 0 ? ix(q[$urandom_range(q.size() - 1)].pc[31:6]) : wn;      // the one of an instruction under way
			6: k = ix(fill_addr[31:6]);                                    // the one that is filled, or was last
			default: k = $urandom_range(LINES - 1);
		endcase
		gap = kind == 7 ? $urandom_range(60) : kind == 2 ? 15 : kind inside {5, 6} ? $urandom_range($urandom_range(2) == 0 ? 3 : 80) : 0;
		ver[k]++; n_wr++;
		stb <= 1; addr <= la(k);
	end
	if (rounds < 0) $finish;
end

initial begin
	if (!$value$plusargs("rounds=%d", rounds)) rounds = 300;
	if (!$value$plusargs("seed=%d", seed)) seed = 1;
	void'($urandom(seed));
	for (int i = 0; i < LINES; i++) begin ver[i] = 0; safe[i] = 0; seen[i] = 0; hist[i] = '{default: 0}; end
	kind = 0; gap = 0; run_n = 0; going = 0;
	repeat (4) @(negedge clk);
	rst_n = 1;
end
final if (bad == 0) begin
	$display("%0d clocks, %0d instructions, %0d writes, %0d long words filled, %0d overflows, %0d times emptied, fetched again %0d times, longest pause %0d clocks",
		now, n_i, n_wr, n_rd, n_over, n_sweep, n_ref, longest);
	if (n_over == 0) $display("FAIL snoop: the queue was never full");
	else $display("PASS snoop PIPES=%0d IC_KB=%0d seed %0d", PIPES, IC_KB, seed);
end
endmodule
