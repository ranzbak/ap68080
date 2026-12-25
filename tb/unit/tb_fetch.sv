// SPDX-License-Identifier: GPL-2.0-only
// The fetch unit against golden streams of tb/unit/fetch_model.py.
//   +seeds=<n> (10) +seed0=<n> (1) +steps=<n> instructions a seed (5000)
// The bench plays the memory, D2 (redirects for direct branches and returns that fetch did not know) and EX (resolves
// in order, redirects on a wrong next address, an "exception", or after self-modifying code), with random stalls,
// memory latencies, EX depths and invalidations of lines that did not change.
// Checked: every instruction on the right path has the golden pc and length and the words that are in memory, in
// order, none twice, none missing; also on wrong paths the words are memory's; a wrong prediction is only ever on a
// branch's last word; returns are predicted (the return stack is repaired after flushes); a block of a device (dev())
// is asked for only when it holds words of the next instruction of the program, and D1 has given out all in front of it.
// The answer to stores (st_ln): never no for the line of an instruction that D1 has given out and that is not the next in EX.
// (For an instruction whose length the predecoder did not find D1 wants the block behind it too: that one may be read.)
module tb_fetch import ap68080_pkg::*; #(
	parameter int PIPES = 1, parameter int IC_KB = 32, parameter int BTC_N = 1024,
	parameter int RETMIS = 6                          // returns mispredicted, percent, at most
);
logic clk = 0;
always #5 clk = ~clk;
logic [15:3] d1_nop, nop_q;
logic st_q = 1;
logic rst_n = 0, stall = 0, ex_v = 0, dec_v = 0, fill_req, fill_v = 0, fill_last = 0, fill_keep = 0;
logic inv_v = 0, inv_all = 0, inv_rdy, inv_done, inv_hit, st_hit, st_new; logic [31:6] st_ln = 0; logic [1:0] st_c = 0;
logic [PIPES-1:0] d1_v; dslot_t d1 [PIPES];
logic [31:1] ex_pc = 0, dec_last = 0, dec_target = 0, ras_top; bres_t res = '0; brk_t dec_kind = BR_JUMP;
logic [3:0] tag_we; logic tag_wv, fl_on, fl_kill, sn_gone; logic [31:6] tag_ln; logic [11:6] sn_ln = 0;
int seed;
logic [31:16] miss_addr; logic miss_dev = 0, empty = 0; int n_dev = 0;
logic [31:4] fill_addr; logic [31:0] fill_data = 0; logic [31:6] inv_addr = 0;
ap68080_fetch #(.PIPES(PIPES), .IC_KB(IC_KB), .BTC_N(BTC_N)) dut (.fill_bad(1'b0), .fe_v(), .fe_pc(), .fe_fa(), .*);

// memory: 64 MB apart, two times 256 KB
typedef struct packed { logic v; logic [3:0] len; logic [2:0] kind; logic [31:0] tgt; } st_t;
logic [15:0] mem [1 << 18]; st_t stat [1 << 18];
function automatic int ix(input logic [31:0] a); return {14'd0, a[26], a[17:1]}; endfunction

function automatic logic dev(input logic [31:0] a); return a[17] && seed[0]; endfunction           // (not kept in the cache either)

int f; int op, ra, rb, rc, rd;
task automatic next(); if ($fscanf(f, "%h %h %h %h %h", op, ra, rb, rc, rd) != 5) begin op = 6; end endtask

int t_dev = 0, seeds, seed0, steps, now, idle, fails = 0;
int n_i, n_clk, n_ret, n_retmis, n_mis, n_br, n_long, n_smc, n_dec, n_bad, t_i = 0, t_clk = 0, t_ret = 0, t_retmis = 0, t_bad = 0, t_br = 0, t_mis = 0;
int p_stall, lat_ex, lat_mem, p_gap, p_inv;
task automatic fail(input string s);
	$display("FAIL fetch PIPES=%0d seed %0d clock %0d: %s", PIPES, seed, now, s);
	fails++; $finish;
endtask

typedef struct { logic [31:0] pc; int len; logic [31:0] nxt; pred_t pred; int t; logic dec; } ex_t;
ex_t q [$], cur; logic part;                       // instructions on their way to EX; the one being put together

typedef enum { M_IDLE, M_WAIT, M_SEND } m_t; m_t ms; int mt, mn; logic [31:0] line [16]; logic [31:0] ma;
int smc_n; logic [31:0] smc_a; logic [31:0] smc_next; logic smc, smc_all, smc_sent, inv_busy; int smc_wait;

task automatic d2(input dslot_t s, output logic redirected);
	st_t st;
	redirected = 0;
	if (s.cont) begin
		if (!part || {s.pc, 1'b0} != cur.pc) begin fail($sformatf("part of %h without its beginning", {s.pc, 1'b0})); return; end
	end else begin cur.pc = {s.pc, 1'b0}; cur.len = 0; end
	for (int k = 0; k < int'(s.len); k++) begin
		logic [15:0] w; logic [31:0] a;
		w = k == 0 ? s.opw : s.ext[k-1]; a = cur.pc + 32'(2 * (cur.len + k));
		if (w != mem[ix(a)]) begin fail($sformatf("pc %h: word at %h is %h, memory has %h", cur.pc, a, w, mem[ix(a)])); return; end
	end
	cur.len += int'(s.len); part = s.more;
	if (s.len == 0 || s.len > 5) fail("slot length");
	if (s.more) begin n_long++; if (s.pred.taken) fail("prediction in the middle of an instruction"); return; end
	st = stat[ix(cur.pc)];
	if (st.v && cur.len != int'(st.len)) begin fail($sformatf("pc %h (%h): %0d words, should be %0d", cur.pc, mem[ix(cur.pc)], cur.len, st.len)); return; end
	if (st.v && st.kind == 3'd7 && s.pred.taken) begin fail($sformatf("pc %h: taken, but no branch", cur.pc)); return; end
	cur.nxt = s.pred.taken ? {s.pred.target, 1'b0} : cur.pc + 32'(2 * cur.len);
	cur.pred = s.pred; cur.t = now + lat_ex; cur.dec = 0;
	if (st.v && st.kind inside {3'd1, 3'd2, 3'd3} && !s.pred.taken) begin       // D2 knows better
		dec_v <= 1; dec_last <= 31'((cur.pc >> 1) + 32'(cur.len) - 1); dec_target <= st.tgt[31:1]; n_dec++;
		dec_kind <= st.kind == 1 ? BR_JUMP : st.kind == 2 ? BR_CALL : BR_RET;
		cur.nxt = st.kind == 3 ? 32'hffffffff : st.tgt; cur.dec = 1;           // (a return: ras_top, next clock)
		redirected = 1;
	end
	q.push_back(cur);
endtask

always @(posedge clk) if (rst_n) begin : main
	automatic logic mis = 0, red = 0;
	now++; n_clk++; idle++;
	if (idle > 4000) fail("nothing executed for 4000 clocks");
	ex_v <= 0; dec_v <= 0; res <= '0; inv_v <= 0; inv_all <= 0;
	stall <= $urandom_range(99) < p_stall && idle < 100;       // (the back end does not stall when it has nothing)
	nop_q <= d1_nop; st_q <= stall;
	if (!st_q && d1_v[0] && d1[0].opw[15:3] != nop_q) fail("d1_nop is not the next operation word");
	if (dec_v && !ex_v && q.size() > 0 && q[$].nxt == 32'hffffffff) q[$].nxt = {ras_top, 1'b0};

	// a store to the line of an instruction behind it must count as one into code (two clocks from address to answer)
	if (st_c[1] && !ex_v && !st_hit) fail($sformatf("an instruction of line %h is on its way, a store there is not noticed", {dut.st_a, 6'd0}));
	st_c <= {st_c[0] && !ex_v, q.size() > 1 && !ex_v && !smc};
	if (q.size() > 1) begin
		automatic ex_t e = q[$urandom_range(q.size() - 1, 1)];
		st_ln <= 26'((e.pc + 32'($urandom_range(e.len - 1) * 2)) >> 6);
	end

	// self-modifying code: memory changes, then the lines one by one (or all), then the redirect
	if (smc && smc_wait > 0) begin
		smc_wait--;
		if (smc_wait == 0) begin
			while (op != 5) begin
				case (op)
					0: mem[ix(ra)] = rb[15:0];
					1: stat[ix(ra)] = '{1'b1, rb[3:0], rc[2:0], rd};
					default: for (int k = 0; k < rb; k++) stat[ix(ra) + k].v = 0;
				endcase
				next();
			end
			smc_a = ra; smc_n = rb; smc_all = $urandom_range(3) == 0;
			next();
		end
	end
	if (inv_done) begin
		inv_busy = 0;
		if (smc && smc_wait == 0 && smc_sent && (smc_all || smc_n == 0)) begin smc = 0; ex_v <= 1; ex_pc <= smc_next[31:1]; mis = 1; smc_sent = 0; end
	end
	if (inv_rdy && !inv_busy && !inv_v) begin
		if (smc && smc_wait == 0) begin
			inv_v <= 1; inv_all <= smc_all; inv_addr <= smc_a[31:6]; inv_busy = 1; smc_sent = 1;
			smc_a += 64; smc_n--;
		end else if ($urandom_range(999) < p_inv) begin   // (a line that did not change)
			inv_v <= 1; inv_busy = 1; inv_all <= $urandom_range(99) == 0;
			case ($urandom_range(3))
				0, 1: inv_addr <= q.size() > 0 ? q[0].pc[31:6] : fill_addr[31:6];
				2: inv_addr <= fill_addr[31:6];                    // (the line that is being filled)
				default: inv_addr <= 26'((32'h10000 + $urandom_range(65535)) >> 6);
			endcase
		end
	end

	// EX
	if (!smc) for (int n = 0; n < PIPES && !mis; n++) if (q.size() > 0 && q[0].t <= now && op == 4) begin
		automatic ex_t e = q[0]; automatic logic isbr;
		if (e.nxt == 32'hffffffff) break;
		void'(q.pop_front()); idle = 0; n_i++;
		if (e.pc != ra) begin fail($sformatf("instruction %0d: pc %h, should be %h", n_i, e.pc, ra)); break; end
		if (e.len != rb) begin fail($sformatf("instruction %0d: pc %h: %0d words, should be %0d", n_i, e.pc, e.len, rb)); break; end
		mis = e.nxt != rd; isbr = rc[2:0] != 7;
		if (isbr) begin
			res.v <= 1; res.taken <= rc[3]; res.known <= e.pred.known; res.way <= e.pred.way;
			res.kind <= rc[2:0] == 0 ? BR_COND : rc[2:0] == 3 ? BR_RET : rc[2:0] inside {2, 5} ? BR_CALL : BR_JUMP;
			res.retarget <= e.pred.taken && rc[3] && {e.pred.target, 1'b0} != rd;
			res.last <= 31'((e.pc >> 1) + 32'(e.len) - 1); res.target <= rd[31:1];
			n_br++; if (mis) n_mis++;
			if (rc[2:0] == 3) begin n_ret++; if (mis) n_retmis++; end
		end
		if (mis) begin ex_v <= 1; ex_pc <= rd[31:1]; end
		smc_next = rd;
		next();
		if (op == 2) begin                         // self-modifying code: first a wrong path into it, so that a fill may be under way
			smc = 1; smc_wait = $urandom_range(40, 1); mis = 1; n_smc++;
			ex_v <= 1; ex_pc <= 31'((ra >> 1) + $urandom_range(rb - 1));
		end
		if (isbr) break;
	end
	if (mis || smc) begin q.delete(); part = 0; dec_v <= 0; end

	// D2
	else if (!stall && !ex_v && !dec_v) for (int s = 0; s < PIPES; s++) if (d1_v[s] && !red) d2(d1[s], red);
	if (ex_v || dec_v) part = 0;

	miss_dev <= dev({miss_addr, 16'd0});
	empty    <= q.size() == 0 && !ex_v && !dec_v && !smc;

	// memory.  The line is read at once: what is written while it is on its way comes too late.
	fill_v <= 0; fill_last <= 0;
	case (ms)
		M_IDLE: if (fill_req && !fill_last) begin       // (fill_req falls behind fill_last)
			ms = M_WAIT; mt = $urandom_range(lat_mem); ma = {fill_addr, 4'd0}; mn = 0;
			if (dev(ma)) begin
				n_dev++;
				if (op == 4 && (q.size() != 0 || ma + 15 < ra || (ma >= ra + 2 * rb && !(dut.a_v && dut.a.pd[dut.rp].len == 0 && ma == ((ra + 16) & ~15)))))
					fail($sformatf("device block %h read, the next instruction is %h, %0d words", ma, ra, rb));
			end
			for (int k = 0; k < 16; k++) line[k] = {mem[ix({ma[31:6], 4'(k), 2'b00})], mem[ix({ma[31:6], 4'(k), 2'b10})]};
		end
		M_WAIT: if (mt-- <= 0) ms = M_SEND;
		default: if ($urandom_range(99) >= p_gap) begin
			fill_v <= 1; fill_data <= line[4'(ma[5:2] + mn[3:0])]; fill_keep <= !ma[17];
			mn++;
			if (mn == 16 || (ma[17] && mn == 4)) begin fill_last <= 1; ms = M_IDLE; end
		end
	endcase
	if (dut.bad_r) n_bad++;
end

always @(posedge clk) if (rst_n && $test$plusargs("dbg")) begin      // +dbg: the flow of every clock
	#1;
	if (d1_v != 0 && !stall) $write("%0d D1 %b %h l%0d m%b c%b t%b->%h", now, d1_v, {d1[0].pc, 1'b0}, d1[0].len, d1[0].more, d1[0].cont, d1[0].pred.taken, {d1[0].pred.target, 1'b0});
	if (d1_v != 0 && !stall && PIPES == 2) $write(" | %h l%0d t%b->%h", {d1[PIPES-1].pc, 1'b0}, d1[PIPES-1].len, d1[PIPES-1].pred.taken, {d1[PIPES-1].pred.target, 1'b0});
	if (d1_v != 0 && !stall) $write("\n");
	if (ex_v) $display("%0d EX -> %h", now, {ex_pc, 1'b0});
	if (dec_v) $display("%0d D2 -> %h kind %0d last %h", now, {dec_target, 1'b0}, dec_kind, {dec_last, 1'b0});
	if (dut.bad_r) $display("%0d bad %h", now, {dut.bad_pc, 1'b0});
	if (dut.f3_v) $display("%0d F3 %h hit %b pt %b stop %0d -> %h", now, {dut.f3_pc, 1'b0}, dut.f3_hit, dut.f3_pt, dut.f3_stop, {dut.f3_tgt, 1'b0});
	if (inv_v) $display("%0d inv %h all %b", now, {inv_addr, 6'd0}, inv_all);
	if (fill_v && fill_last) $display("%0d filled %h keep %b", now, {fill_addr, 4'd0}, fill_keep);
end

initial begin
	automatic string fn;
	if (!$value$plusargs("seeds=%d", seeds)) seeds = 10;
	if (!$value$plusargs("seed0=%d", seed0)) seed0 = 1;
	if (!$value$plusargs("steps=%d", steps)) steps = 5000;
	for (seed = seed0; seed < seed0 + seeds; seed++) begin
		rst_n = 0; stall = 0; part = 0; smc = 0; smc_sent = 0; smc_wait = 0; inv_busy = 0; ms = M_IDLE; q.delete(); idle = 0; now = 0; st_c = 0;
		ex_v = 0; dec_v = 0; res = '0; inv_v = 0; inv_all = 0; fill_v = 0; fill_last = 0;
		n_i = 0; n_clk = 0; n_ret = 0; n_retmis = 0; n_mis = 0; n_br = 0; n_long = 0; n_smc = 0; n_dec = 0; n_bad = 0;
		fn = $sformatf("build/unit/fetch_%0d_%0d_%0d_%0d_%0d.txt", PIPES, IC_KB, BTC_N, seed, $urandom_range(32'h7fffffff));
		if ($system($sformatf("python3 tb/unit/fetch_model.py %0d %0d %s", seed, steps, fn)) != 0) fail("fetch_model.py");
		f = $fopen(fn, "r");
		void'($urandom(seed));
		foreach (stat[i]) begin stat[i] = '0; mem[i] = 16'($urandom()); end
		do begin
			next();
			if (op == 0) mem[ix(ra)] = rb[15:0];
			if (op == 1) stat[ix(ra)] = '{1'b1, rb[3:0], rc[2:0], rd};
		end while (op != 7 && op != 6);
		void'($urandom(rd));                       // (the first numbers after small seeds are much the same)
		p_stall = $urandom_range(3) * 20; lat_ex = $urandom_range(9, 1); lat_mem = $urandom_range(30); p_gap = $urandom_range(2) * 30;
		p_inv = $urandom_range(3) * 30;
		if (seed % 8 == 7) p_inv = 1000;           // (one after the other without end: the program must go on)
		repeat (20) @(negedge clk);                // (inputs change away from the clock edge: trap B11)
		ex_pc = ra[31:1];
		next();
		rst_n = 1;
		repeat ($urandom_range(600)) @(negedge clk);
		ex_v = 1;
		while (op != 6) @(negedge clk);
		$fclose(f); void'($system({"rm -f ", fn}));
		if ($test$plusargs("v")) $display("seed %0d: %0d instructions, %0d clocks, %0d branches, %0d wrong, %0d returns, %0d wrong, D2 %0d, D1 %0d, parts %0d, smc %0d; stall %0d ex %0d mem %0d",
			seed, n_i, n_clk, n_br, n_mis, n_ret, n_retmis, n_dec, n_bad, n_long, n_smc, p_stall, lat_ex, lat_mem);
		if (n_i != steps) fail($sformatf("%0d instructions of %0d", n_i, steps));
		t_dev += n_dev; n_dev = 0;
		t_i += n_i; t_clk += n_clk; t_ret += n_ret; t_retmis += n_retmis; t_bad += n_bad; t_br += n_br; t_mis += n_mis;
	end
	if (seeds >= 10 && t_dev < 1000) fail($sformatf("only %0d device blocks", t_dev));
	$display("%0d instructions, %0d clocks, %0d of %0d branches mispredicted, %0d of %0d returns, %0d predictions refused in D1",
		t_i, t_clk, t_mis, t_br, t_retmis, t_ret, t_bad);
	if (t_ret >= 500 && t_retmis * 100 > t_ret * RETMIS) fail("too many returns mispredicted");
	if (fails == 0) $display("PASS fetch PIPES=%0d IC_KB=%0d BTC_N=%0d, seeds %0d to %0d", PIPES, IC_KB, BTC_N, seed0, seed0 + seeds - 1);
	$finish;
end
endmodule
