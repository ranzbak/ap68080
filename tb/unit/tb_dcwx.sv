// SPDX-License-Identifier: GPL-2.0-or-later
// The critic's bench of T087, made from tb_dcw.sv: the same accesses beside everything that looks at or changes memory behind the cache.
// EXT=1: a unit that writes memory: every store into $DFF25E starts a job, which writes into $08000 to $0BFFF, 1 to 16 bytes at a time, every second clock at best.  Memory must be up to date there when it starts;
//   what is loaded there beside a job is not looked at; what is loaded after it must be new.  SND=1: questions of the sound unit for any line, at any time; the fetch's (if_v) too.
// CPUSHL, CPUSHP, CPUSHA with wide stores waiting, cut by interrupts; CINVL behind a CPUSHL; an interrupt level that comes and goes (ex_ag).
// +copper: pictures that no store has named (a Copper's: ext_busy with scr_all) begin beside stores over the end of a line.  Only for those the cache pushes all its lines at a time that no store of the CPU has chosen: between the two
//   halves of a store too, whose second one is write-through then.  Without it scr_all is 0.
// The data cache with the bus unit and a memory, against an array of bytes: loads, stores and accesses that do both, of 1, 2, 4, 8 and 16 bytes at every offset of a line (T087, LSW=16; with LSW=4 up to 4 bytes).
// LSW=<4, 16>  TWO_LN=<0, 1>  LWB=<0, 1>  PIPES=<1, 2>  +n=<random accesses> (40000) +seed=<n> +err (one long word of memory gives a bus error) +dir (the directed part only)
// and the plusargs of mem_port_model.sv.  +cover: every special case that is counted must have been met
//
// EXT=1: with the registers of the units that write memory themselves (EXT_WRITER, EXT_MAP=<0, 1>): $0F000 to $0FFFF are $DFF000 to $DFFFFF, a device.  When the first byte of a wide store into $DFF240 to $27F or $1C0 to $1FF,
// or of a start ($DFF25E) at any time after such a store, comes on the bus, memory must have every older store.  (Narrow stores into the other registers: tb_extw.sv)
//
// The bench stands for ap68080_agen.sv (RR, AG), ap68080_exec.sv (EX) and ap68080_commit.sv (WB, kill).  What a 16 KB block is, by address bits 17-14:
// 0 to 7, 14, 15 copyback; 8, 9 write-through; 10, 11 a device, not cachable: every byte once and in order; 12 copyback, 13 write-through, both protected: a store there faults
`default_nettype none
module tb_dcwx
	import ap68080_pkg::*, ap68040_pkg::SZ_B, ap68040_pkg::SZ_W, ap68040_pkg::SZ_L;
#(
	parameter int LSW = 16,
	parameter bit TWO_LN = 1, LWB = 1, B2B = 1, LONG = 1,
	parameter int PIPES = 2,
	parameter bit EXT = 1, MAP = 1, SND = 1,
	parameter bit BLOCK = 1
);
	localparam int AW = 18, M = 64;
	logic clk = 1'b0, rst = 1'b1;
	initial forever #5 clk = !clk;

	//---------------------------------------------------------------- the accesses
	typedef struct packed {
		logic         loose; logic [2:0] cm;      // loose: beside a job; cm: 1 CPUSHL, 2 CPUSHP, 3 CPUSHA, 4 CINVL
		logic         rd, wr, sxw, nofw, slot, wi;
		logic   [1:0] size, wide;
		logic [AW-1:0] ea;
		logic [127:0] d;                // left-aligned
		logic  [15:0] be;
		logic   [3:0] exw, gap;
	} op_t;
	op_t op [M];
	logic [AW-1:0] tr_a; bit trace_on = 1'b0; initial trace_on = $value$plusargs("trace=%h", tr_a) != 0;      // +trace=<address>: what touches this byte
	int  ngen = 0, rp = 0, cp = 0, n_rand, n_dir, total, seed;
	bit  err, dir, cover_;
	logic [AW-1:0] bad_a = '0;
	logic [7:0] gold [1 << AW];
	function automatic int  rnd(input int k); return int'($urandom % 32'(k)); endfunction
	function automatic int  nb(input op_t o); return o.wide[1] ? 16 : o.wide[0] ? 8 : o.size == SZ_B ? 1 : o.size == SZ_W ? 2 : 4; endfunction
	function automatic logic a_reg(input logic [AW-1:0] a); return EXT && a[17:12] == 6'h0F; endfunction
	function automatic logic a_cach(input logic [AW-1:0] a); return !(a[17:14] inside {4'd10, 4'd11}) && !a_reg(a); endfunction
	function automatic logic [31:0] full(input logic [AW-1:0] a); return a_reg(a) ? {20'h00DFF, a[11:0]} : {14'h0440, a}; endfunction
	function automatic logic a_cb(input logic [AW-1:0] a); return !(a[17:14] inside {4'd8, 4'd9, 4'd10, 4'd11, 4'd13}) && !a_reg(a); endfunction
	function automatic logic a_wp(input logic [AW-1:0] a); return a[17:14] inside {4'd12, 4'd13}; endfunction
	task automatic fail(input string s);
		$display("FAIL tb_dcwx: %s, access %0d of %0d, clock %0t", s, cp, total, $time / 10); $finish;
	endtask

	function automatic op_t mk(input bit wr, input int kind, input logic [AW-1:0] ea);      // kind: 0 to 4: 1, 2, 4, 8, 16 bytes
		mk = '0;
		mk.rd = !wr; mk.wr = wr; mk.ea = ea; mk.be = '1;
		mk.size = kind == 0 ? SZ_B : kind == 1 ? SZ_W : SZ_L; mk.wide = kind == 3 ? 2'd1 : kind == 4 ? 2'd2 : 2'd0;
		mk.d = {$urandom, $urandom, $urandom, $urandom};
		mk.slot = PIPES > 1 && $urandom % 2 == 0;
	endfunction
	// directed: for every size and offset a line that is not there, a load, again, a store, the load behind it at 0 to 3 clocks, one byte on, a byte in the middle of it, a load and store in one
	localparam int KINDS = LSW == 16 ? 5 : 3, STEPS = 18;
	function automatic op_t directed(input int i);
		int s, o, k; logic [AW-1:0] a;
		s = i % STEPS; o = (i / STEPS) % 64; k = i / STEPS / 64;
		a = AW'((i / STEPS) * 128 + o);                              // (every second line of 40 KB: 16 KB crossings come at random)
		case (s)
			0, 1, 2: directed = mk(1'b0, k, a);
			3:       directed = mk(1'b1, k, a);
			4:       directed = mk(1'b0, k, a);
			5:       directed = mk(1'b1, k, a);
			6:       begin directed = mk(1'b0, k, a); directed.gap = 4'd1; end
			7:       directed = mk(1'b1, k, a);
			8:       begin directed = mk(1'b0, k, a); directed.gap = 4'd2; end
			9:       directed = mk(1'b1, k, a);
			10:      begin directed = mk(1'b0, k, a); directed.gap = 4'd3; end
			11:      directed = mk(1'b1, k, a);
			12:      begin directed = mk(1'b0, k, a); directed.gap = 4'd9; end
			13:      directed = mk(1'b0, k, a + 1'b1);
			14:      directed = mk(1'b1, 0, a + AW'(nb(mk(1'b0, k, a)) / 2));
			15:      begin directed = mk(1'b1, k, a); directed.rd = 1'b1; directed.nofw = 1'b1; directed.exw = 4'd3; end
			16:      begin directed = mk(1'b0, k, a); directed.gap = 4'd9; end
			default: directed = mk(1'b0, k, a);
		endcase
	endfunction
	function automatic logic tgt(input logic [AW-1:0] a); return EXT && a[17:14] == 4'd2; endfunction
	function automatic logic any_t(input op_t o); return tgt(o.ea) || tgt(o.ea + AW'(nb(o) - 1)); endfunction
	int jseq = 0, j_last = -1, cm_next = 0; logic [AW-1:0] cm_ea; logic live = 1'b0; int n_job = 0, n_ew = 0, n_loose = 0, n_cm = 0, n_cut = 0, n_snd = 0, n_if = 0, n_ag = 0, n_after = 0;
	int n_blk = 0, n_shut = 0;      // blocks from the store buffer; clocks in which the sound's line overtakes what waits behind a job of them
	function automatic op_t random();
		op_t o;
		o = random0();
		if (cm_next != 0) begin o = '0; o.cm = 3'd4; o.ea = cm_ea; cm_next = 0; return o; end
		if (EXT && jseq != 0) begin
			case (jseq)
				6: o = mk(1'b1, 2, 18'h0F250);  5: o = mk(1'b1, 2, 18'h0F254);  4: o = mk(1'b1, 2, 18'h0F258);  3: o = mk(1'b1, 1, 18'h0F260);  2: o = mk(1'b1, 1, 18'h0F264);
				default: o = mk(1'b1, 1, 18'h0F25E);
			endcase
			if (jseq inside {[4:6]}) o.d[127:96] = 32'h11000000 + 32'($urandom % 8192);
			if (jseq == 3) o.d[127:112] = 16'd0;
			if (jseq == 2) o.d[127:112] = 16'(rnd(5));
			jseq--; if (n_job > 2 && !cin) while (jseq > 1 && rnd(2) == 0) jseq--;
		end
		else if (EXT && o.wr && a_reg(o.ea) && o.ea[11:0] == 12'h25E) begin jseq = 6; cin = n_job < 2; o = mk(1'b1, 2, 18'h0F250); o.d[127:96] = 32'h11000000; end
		else if (rnd(90) == 0) begin
			o = '0; o.cm = 3'(1 + rnd(8) % 3); if (o.cm != 3'd1 && rnd(3) != 0) o.cm = 3'd1;
			o.ea = near_; if (a_reg(o.ea)) o.ea[13:12] = 2'd1;
			if (o.cm == 3'd1 && rnd(2) == 0) begin cm_next = 1; cm_ea = o.ea; end
		end
		if (o.wr) for (int i = 0; i < nb(o); i++) if (a_reg(o.ea) && (o.ea[11:0] + 12'(i)) inside {12'h25E, 12'h25F}) begin live = 1'b1; j_last = ngen; end
		if (jseq != 0) live = 1'b1;
		if (live && o.wr && any_t(o)) begin o.wr = 1'b0; o.rd = 1'b1; o.be = '1; if (!a_cach(o.ea)) o.ea[5:0] = '0; end
		if (live && o.rd && !o.wr && !o.wi && !any_t(o) && rnd(6) == 0) begin o.ea[17:14] = 4'd2; o.ea[13:9] = '0; end
		o.loose = live && any_t(o);
		return o;
	endfunction
	// +loop=<k>: an inner loop over 4 KB, four times; the clocks of a turn in the last one, and what was issued again.  (EXT=0 SND=0)
	int loop_ = 0, lturn, lclk = 0, lkill = 0, n_kill = 0, n_fill = 0, lfill = 0;
	string lname [13] = '{"", "copy 16, both on 16", "copy 16, from an odd address", "copy 16, both odd", "copy 16 to write-through memory", "4 loads, 3 steps, a store", "2 loads, a store, nothing else", "4 loads, 4 stores", "fill 16", "copy 16, nothing in the cache",
		"copy 8", "4 loads from odd addresses, 3 steps, a store", "fill 16 of write-through memory"};
	function automatic int lops(input int k); case (k) 5, 11: lops = 5; 6: lops = 3; 7: lops = 8; 8, 12: lops = 1; default: lops = 2; endcase endfunction
	function automatic op_t looped(input int i);
		int t, j; logic [AW-1:0] x; bit st; logic [AW-1:0] a;
		t = (i / lops(loop_)) % (loop_ == 7 ? 64 : 256); j = i % lops(loop_); x = AW'(16 * t);
		if (loop_ == 10) x = AW'(8 * t);
		if (loop_ == 9) x = AW'(16 * (i / 2));
		case (loop_)
			5, 11:   begin st = j == 4; a = (st ? 18'h10000 : AW'(j * 18'h01000)) + x + (loop_ == 11 && !st ? AW'(3 + 2 * j) : '0); end
			6:       begin st = j == 2; a = st ? 18'h10400 + x : AW'(j * 18'h01000) + x; end
			7:       begin st = j > 3; a = (st ? 18'h10400 : 18'h00000) + AW'(64 * t + 16 * (j % 4)); end
			8, 12:   begin st = 1'b1; a = (loop_ == 12 ? 18'h20000 : 18'h10400) + x; end
			default: begin st = j == 1; a = (st ? loop_ == 4 ? 18'h20000 : 18'h10400 : 18'h00000) + x + (loop_ == 2 && !st ? 18'd5 : loop_ == 3 ? 18'd5 : '0); end
		endcase
		looped = mk(st, loop_ == 10 ? 3 : 4, a);
		if (st && loop_ inside {5, 11}) looped.gap = 4'd3;
		if (!st && j == 0 && loop_ != 6) looped.gap = 4'd1;                         // (the branch back)
	endfunction
	always @(posedge clk) begin
		if (kill) n_kill++;
		if (dr_v && dr_fill && dr_done) n_fill++;
		if (loop_ != 0 && commit && cp == lturn * lops(loop_)) begin lclk = int'($time / 10); lkill = n_kill; lfill = n_fill; end
	end
	int lt_ = 0; bit turns; initial turns = $test$plusargs("turns") != 0;      // +turns: the clocks of each
	always @(posedge clk) if (turns && loop_ != 0 && commit && cp % lops(loop_) == lops(loop_) - 1) begin lt_ <= int'($time / 10); if (cp / lops(loop_) > lturn) $write("%0d ", $time / 10 - lt_); end
	logic cin = 1'b0;
	logic [AW-1:0] near_ = '0;
	// stores of 8 and 16 bytes, one behind the other, up through write-through and uncached memory (BLOCK_ST: jobs of blocks)
	int run_n = 0, run_k = 4; logic [AW-1:0] run_a = '0;
	function automatic op_t random0();
		logic [AW-1:0] a; int k; op_t o;
		if (LSW == 16 && run_n == 0 && rnd(24) == 0) begin run_n = 2 + rnd(12); run_k = 3 + rnd(2); run_a = {4'(8 + rnd(4)), rnd(4) == 0 ? 8'hFF : 8'(rnd(4)), 6'(8 * rnd(8))}; end
		if (run_n != 0) begin
			if (run_a[17:14] > 4'd11 || run_a[17:14] < 4'd8) run_a[17:14] = 4'd9;
			o = mk(1'b1, rnd(8) == 0 ? rnd(5) : run_k, run_a); near_ = run_a; run_a += AW'(nb(o)); run_n--;
			if (o.wide != 2'd0 && rnd(16) == 0) o.be = 16'($urandom);
		end
		else begin
		a[17:14] = 4'(rnd(16)); if (rnd(3) != 0) a[17:14] = rnd(5) == 0 ? 4'd8 : 4'(rnd(6));
		a[13:6]  = rnd(3) == 0 ? 8'hFF : 8'(rnd(3));
		a[5:0]   = rnd(2) == 0 ? 6'(rnd(64)) : 6'(48 + rnd(16));
		if (rnd(3) != 0) a = near_ + AW'(rnd(33)) - AW'(16);
		if (rnd(12) == 0) a = near_ + AW'(64);
		if (rnd(10) == 0) a[13:0] = '1 - 14'(rnd(16));
		if (rnd(100) == 0) a = 18'h30000 - AW'(4 * (1 + rnd(3)));           // (the next line is protected, MA is not set)
		if (a > {AW{1'b1}} - AW'(64)) a[6] = 1'b0;
		near_ = a;
		k = rnd(3) == 0 ? rnd(3) : LSW == 16 ? rnd(5) : rnd(3);
		o = mk(rnd(5) < 2, k, a);
		o.nofw = rnd(4) == 0; o.sxw = o.rd && k == 1 && rnd(2) == 0;
		if (o.wide != 2'd0 && o.wr && rnd(4) == 0) o.be = rnd(3) == 0 ? 16'd0 : rnd(3) == 0 ? 16'hF0F0 >> rnd(8) : 16'($urandom);
		if (rnd(8) == 0) begin o.rd = 1'b1; o.wr = 1'b1; o.nofw = 1'b1; if (rnd(4) != 0) o.exw = 4'(1 + rnd(9)); end      // (read-modify-write in one group: STOREM, TAS, ADD to memory)
		if (rnd(12) == 0) o.exw = 4'(1 + rnd(9));
		o.gap = rnd(3) == 0 ? 4'(rnd(8)) : 4'd0;
		if (o.rd && !err && rnd(16) == 0 && a_cach(a)) o.wi = 1'b1;         // (a device's first line would be read before the second one faults, as today)
		if (EXT) begin                                      // (now and then none for a while: the caches have dirty lines then)
			if (rnd(40) == 0 && ngen % 512 < 128) begin                         // (a store of 8 or 16 bytes over an end of these 64 bytes too)
				o = mk(1'b1, LSW == 16 ? 3 + rnd(2) : rnd(3), 18'h0F238 + AW'(rnd(56))); if (rnd(3) == 0) o.ea = 18'h0F1B0 + AW'(rnd(64));
				if (rnd(6) == 0) o.be = 16'($urandom);
			end
			else if (rnd(40) == 0 && (ngen % 512 < 128 || rnd(8) == 0)) begin o = mk(1'b1, 1, 18'h0F25E); if (rnd(8) == 0) o.gap = 4'd15; end
			if ((a_reg(o.ea) ^ a_reg(o.ea + AW'(nb(o) - 1))) || (o.rd && a_reg(o.ea))) o.ea[13:12] = 2'd1;
		end
		end
		if (err && o.wr && (o.ea >> 2) <= (bad_a >> 2) && ((o.ea + AW'(nb(o) - 1)) >> 2) >= (bad_a >> 2)) begin o.wr = 1'b0; o.rd = 1'b1; o.be = '1; end
		if (err && o.rd && a_cach(o.ea) && !a_cach(o.ea + AW'(nb(o) - 1))) o.ea[5:0] = '0;      // (a device's second half is read before the error in front of it, as today)
		if (o.wr && !a_cach(o.ea) && a_wp(o.ea + AW'(nb(o) - 1))) o.rd = 1'b0;     // (a device's half in front of a protected one is read before the fault, doc/MEMORY.md section 3)
		return o;
	endfunction

	//---------------------------------------------------------------- the pipeline
	typedef struct packed { logic v; logic [31:0] n; logic hold, part; } sg_t;
	sg_t  ag = '0, s1 = '0, s2 = '0, s3 = '0, sx = '0, sw_ = '0;
	logic kill = 1'b0, redir = 1'b0, first = 1'b0, alone = 1'b0, blk = 1'b0, clear = 1'b0, mnt_q = 1'b0, pausing = 1'b0;
	logic [31:2] mnt_aq = '0;
	int   gap = 0, xcnt = 0;
	logic go, part_next, solo, mnt, rdy, ex_slow, ex_flt, ld_ex, ld_wb, flush = 1'b0, flushed, de = 1'b1;
	logic [31:2] mnt_a;
	logic [31:0] ld_q, wb_ea;
	logic [11:0] wb_ssw;
	logic [127:0] ld_w, st_w = '0;
	logic [15:0]  st_be = '0;
	logic d1_v;
	ag_t  d1 = '0;
	logic d1_cach = 1'b0, d1_cb = 1'b0, d1_wp = 1'b0, d1_blk = 1'b0;
	wire  ex_w = xcnt != 0;
	logic wt;
	function automatic logic dev_(input logic [31:0] a); return a[31:12] == 20'h00DFF; endfunction
	logic irq = 1'b0, cm = 1'b0, agq = 1'b0, cm_cut, ex_ag, cmb = 1'b0; int cmw = 0;
	wire  fire = !rst && go && !alone && !kill && !blk && gap == 0 && rp < ngen && !pausing && op[rp % M].cm == 3'd0;
	wire op_t oc = op[cp % M];
	wire  cm_rr = !rst && go && !kill && rp == cp && cp < ngen && oc.cm != 3'd0 && !(ag.v || s1.v || s2.v || s3.v || sx.v || sw_.v) && !cmb && cmw == 0 && !pausing;      // (it leaves RR, and is in EX five clocks later)
	wire  cm_go = cmw == 1 && !dw_busy;
	wire  cm_end = cmb && !cm && rdy && !dw_busy && !lq_busy;
	always_ff @(posedge clk) begin
		cmw <= rst ? 0 : cm_rr ? 6 : cmw > 1 ? cmw - 1 : cm_go ? 0 : cmw; cm <= cm_go; if (cm_go) cmb <= 1'b1; if (cm_end) cmb <= 1'b0;
		agq <= ex_ag; irq <= irq ? $urandom % 64 != 0 : $urandom % 700 == 0;
	end
	wire op_t o1 = op[ag.n % M], ox = op[sx.n % M], ow = op[sw_.n % M], on_ = op[rp % M];
	wire  commit = sw_.v;
	wire  st_push = sw_.v && ow.wr;
	logic [PIPES-1:0][31:0] wb_res;
	function automatic logic [31:0] narrow(input op_t o);
		return o.size == SZ_B ? {24'd0, o.d[127:120]} : o.size == SZ_W ? {16'd0, o.d[127:112]} : o.d[127:96];
	endfunction
	logic [31:0] junk = '0;
	always_comb begin
		for (int p = 0; p < PIPES; p++) wb_res[p] = junk ^ 32'(p);
		if (sw_.v) wb_res[PIPES > 1 && ow.slot ? PIPES-1 : 0] = ow.size == SZ_L ? narrow(ow) : ow.size == SZ_W ? {junk[31:16], ow.d[127:112]} : {junk[31:8], ow.d[127:120]};
	end
	assign d1_v = s1.v;
	logic f1 = 1'b0, f2 = 1'b0, fx = 1'b0; logic [31:0] v1 = '0, v2 = '0;      // the load in EX takes a store's data; the first clock there
	logic [127:0] got_x, got_w = '0;
	always_comb begin
		got_x = LSW == 16 ? ld_w : {ld_q, 96'd0};
		if (ox.wide == 2'd0) begin
			logic [31:0] r;
			r = f1 ? v1 : f2 ? v2 : ld_q;
			if (ox.size == SZ_W) r = {(f1 || f2) ? {16{ox.sxw && r[15]}} : r[31:16], r[15:0]};
			got_x = {r, 96'd0};
		end
	end
	always_ff @(posedge clk) begin
		automatic logic [31:0] e, e8, e16;
		junk <= $urandom;
		if (fire) begin rp <= rp + 1; gap <= rp + 1 < ngen ? int'(op[(rp + 1) % M].gap) : 0; end
		else if (gap != 0) gap <= gap - 1;
		ag <= '{v: fire, n: rp, hold: first, part: first && part_next};
		mnt_q <= mnt; mnt_aq <= mnt_a;
		if (mnt && fire) fail("an access is issued beside mnt");
		s1 <= ag; if (kill) s1.v <= 1'b0;
		e = full(o1.ea) + (ag.part ? (LSW == 16 ? 32'd64 : 32'd4) : 32'd0);
		if (mnt_q) e = {mnt_aq, 2'b00};
		e8 = e + 32'd8; e16 = e + 32'd16;
		d1 <= '{ea: e, ie: 3'((e + 32'd4) >> 3), row1: ag.part ? {e[13:6], e8[5:3]} : e8[13:3], row2: ag.part ? {e[13:6], e16[5:3]} : e16[13:3], size: mnt_q ? SZ_L : o1.size, wide: mnt_q ? 2'd0 : o1.wide,
		        rd: o1.rd, wr: o1.wr, su: 1'b1, lk: 1'b0, wi: o1.wi, l16: 1'b0, sxw: o1.sxw, nofw: o1.nofw, slot: o1.slot, part: ag.part && !mnt_q, hold: ag.hold && !mnt_q, upd_v: 1'b0, upd_reg: '0, upd_val: '0};
		d1_cach <= mnt || (a_cach(d1.ea[AW-1:0]) && !dev_(d1.ea)); d1_cb <= a_cb(d1.ea[AW-1:0]) && !dev_(d1.ea) && !wt; d1_wp <= a_wp(d1.ea[AW-1:0]) && !mnt && !dev_(d1.ea);
		d1_blk <= d1.ea[17:14] != 4'd11 && !dev_(d1.ea);      // (11: serialized)
		s2 <= s1; s3 <= s2;
		if (!ex_w) begin sx <= s3; xcnt <= s3.v && !kill ? int'(op[s3.n % M].exw) : 0; end
		else xcnt <= xcnt - 1;
		fx <= s3.v && !ex_w; f1 <= ld_ex; f2 <= ld_wb; v1 <= narrow(ox); v2 <= narrow(ow);
		if (fx) got_w <= got_x;
		sw_ <= sx; sw_.v <= sx.v && !ex_w && !ex_slow && !kill;
		kill <= sx.v && ex_slow && !kill; redir <= ex_flt;
		if (kill) begin {ag.v, s1.v, s2.v, s3.v, sx.v} <= '0; xcnt <= 0; rp <= redir && !agq ? cp + 1 : cp; first <= !redir; gap <= 0; end
		else if (fire) first <= 1'b0;
		if (kill || commit) alone <= 1'b0; else if (fire && first) alone <= solo;
		if (kill || (commit && ow.exw != 4'd0)) blk <= 1'b0;
		if (fire && on_.exw != 4'd0) blk <= 1'b1;
		clear <= !fire && !kill && rp == cp && !cm_rr && cmw == 0 && (!cmb || cm_end);      // (a CPUSH waits in EX)
		st_w  <= st_push && ow.wide != 2'd0 ? {ow.d[127:64], ow.wide[1] ? ow.d[63:0] : {junk, ~junk}} : {4{junk}};
		st_be <= st_push && ow.wide != 2'd0 ? {ow.be[15:8], ow.wide[1] ? ow.be[7:0] : junk[7:0]} : junk[15:0];
		if (kill && redir && !agq) cp <= cp + 1; else if (commit || cm_end) cp <= cp + 1;
		if (cm_end) rp <= rp + 1;
		if (rst) begin rp <= 0; cp <= 0; first <= 1'b0; {ag.v, s1.v, s2.v, s3.v, sx.v, sw_.v} <= '0; kill <= 1'b0; end
	end

	//---------------------------------------------------------------- the units
	logic dep_cf, dep_ov, dw_pend, dw_v, dw_rdy, dw_ln, l_1, l_v, l_e, w_end, mem_lroom, mem_lno, dr_v, dr_fill, dr_beat, dr_done, rd_err, rd_bad, dw_busy, dw_bus;
	acc_t dw, dr;
	logic [31:0] dw_data, rd_data, mem_addr, mem_wdata, mem_rdata;
	winfo_t dw_i;
	logic [3:0] l_a, rd_word, mem_blk;
	logic [0:7] rd_be;
	logic lq_busy, mem_req, mem_write, mem_line, mem_cach, mem_ack, mem_burst, mem_berr, mem_lreq, mem_wv, ev, ev_rd, ev_err;
	logic [1:0] mem_size;
	logic [2:0] mem_fc;
	logic [31:0] ev_addr, ev_data; logic [3:0] ev_be;
	wire dc_rst = rst;
	ap68080_dcache #(.PIPES(PIPES), .EXT_WRITER(EXT), .EXT_SCREEN(EXT), .EXT_MAP(EXT && MAP), .EXT_SOUND(SND), .EXT_IDLE(10), .LINE_WB(LWB), .LSW(LSW), .TWO_LN(TWO_LN), .BLOCK_ST(BLOCK)) dut (.clk, .rst(dc_rst), .de, .cm, .cm_op('{all: oc.cm == 3'd3, page: oc.cm inside {3'd2, 3'd3}, push: oc.cm != 3'd4, vic: 1'b0, keep: 1'b0}), .cm_addr(28'(full(oc.ea) >> 4)), .rdy, .cm_int(irq), .cm_cut, .cm_wrap(),
		.mnt, .mnt_a, .d1_v, .d1, .d1_cach, .d1_cb, .d1_wp, .d1_blk, .irq, .dw_busy, .dw_bus, .ext_stb, .ext_ln, .ext_busy(ext_busy || pic), .ext_scr(1'b0), .ext_wtb('0), .ext_card(1'b0), .scr_n({6'd0, pic}), .scr_all(pic),
		.snd_req, .snd_ln, .snd_ok, .wt, .ex_ag, .ld_ex, .ld_wb, .dep_cf, .dep_ov, .wb_slot(), .ld_q, .ld_w, .st_w, .st_be, .ex_w, .ex_rd(), .ex_slow, .ex_st(), .ex_slot(), .ex_flt, .ex_ea(), .ex_size(),
		.kill, .redir, .we_ld(1'b0), .st_push, .wb_res, .wb_ea, .wb_ssw, .go, .part_next, .solo, .solo3(), .st_cnt(), .clear, .st_ln(), .st_hit(1'b0), .st_new(1'b0), .ex_code(), .st_code(1'b0), .xi_v(), .xi_ln(),
		.if_v, .if_dc, .if_ln, .if_ok, .flush, .flushed, .dw_pend, .dw_v, .dw, .dw_data, .dw_i, .dw_rdy, .dw_ln, .l_1, .l_v, .l_e, .l_a, .w_end, .mem_lroom, .mem_lno,
		.dr_v, .dr_fill, .dr, .dr_beat, .dr_word(rd_word), .dr_be(rd_be), .dr_data(rd_data), .dr_done, .dr_err(rd_err), .dr_bad(rd_bad));
	ap68080_biu #(.LONG_LINE(LONG), .STORE_B2B(B2B), .LINE_WB(LWB)) biu (.clk, .rst, .sup(1'b1), .quiet(1'b0), .idle(), .dw_pend, .dw_v, .dw, .dw_data, .dw_ln, .l_1, .l_v, .l_e, .l_a, .w_end, .w_bad(), .w_addr(), .w_data(), .dw_rdy, .dw_busy, .dw_bus,
		.dr_v, .dr_fill, .dr, .if_v(1'b0), .if_addr('0), .if_cach(1'b0), .if_last(), .if_keep(), .dr_beat, .if_beat(), .rd_word, .rd_be, .rd_data, .dr_done, .rd_err, .rd_bad,
		.mem_req, .mem_write, .mem_instr(), .mem_line, .mem_cach, .mem_blk, .mem_size, .mem_addr, .mem_wdata, .mem_fc, .mem_ack, .mem_burst, .mem_berr, .mem_lreq, .mem_wv, .mem_lroom, .mem_lno, .mem_rdata);
	mem_port_model #(.AW(AW), .DEVICE(EXT)) mp (.clk, .nreset(!rst), .mem_req, .mem_write, .mem_line, .mem_blk, .mem_size, .mem_addr(mem_addr[31:24] == 8'h11 ? {8'd0, mem_addr[23:0]} : mem_addr), .mem_wdata, .mem_fc, .mem_ack, .mem_burst, .mem_berr, .mem_rdata, .snoop_stb(), .snoop_addr(), .hold(1'b0), .tea_req(1'b0), .ext_rdata('0),
		.mem_lreq, .mem_wv, .mem_lroom, .mem_lno, .lq_busy, .xfer_v(), .xfer_rd(), .xfer_addr(), .xfer_fc(), .ev, .ev_rd, .ev_err, .ev_addr, .ev_data, .ev_be, .ev_fc());

	//---------------------------------------------------------------- what looks at memory
	logic ext_stb = 1'b0, ext_busy = 1'b0, snd_req = 1'b0, snd_ok, if_v = 1'b0, if_dc = 1'b1, if_ok; logic [21:6] ext_ln = '0; logic [31:6] snd_ln = '0, if_ln = '0;
	logic pic = 1'b0, pic_x = 1'b0; bit copper; initial copper = $test$plusargs("copper") != 0;
	int pwait = 0, pleft = 0, n_pic = 0, n_half = 0;      // clocks until it begins, until it ends; pushes for them, ... between the two halves of a copyback store
	always @(negedge clk) if (!rst && copper) begin
		if (pleft != 0) begin pleft--; pic = pleft != 0; end
		else if (pwait != 0) begin pwait--; if (pwait == 0) begin pic = 1'b1; pleft = 30 + rnd(30); end end
		else if (s1.v && o1.wr && int'(o1.ea[5:0]) + nb(o1) > 64 && a_cb(o1.ea + AW'(nb(o1) - 1)) && !(dut.wt && dut.xok) && rnd(2) == 0) pwait = 1 + rnd(24);
		if (dut.xrun && !pic_x && pic) begin n_pic++; if (dut.hcb && (dut.part_ok || dut.part_next || dut.hx)) n_half++; end
		pic_x = dut.xrun;
	end
	int jleft = 0, jgap = 0, quiet_ = 0, sgap = 500, igap = 300;
	logic [AW-1:0] sad = '0, iad = '0; logic [63:0] sch = '0, ich = '0;      // bytes stored since the question
	function automatic logic [AW-1:0] some_line(); logic [AW-1:0] a; a = near_ + AW'(64 * rnd(3)) - AW'(64); a[5:0] = '0; if (a_reg(a) || tgt(a) || rnd(4) == 0) a = {4'(rnd(2)), 8'(rnd(4) - 1), 6'd0}; return a; endfunction
	task automatic look(input logic [AW-1:0] a, input logic [63:0] ch, input string who);
		for (int i = 0; i < 64; i++) if (!ch[i] && mp.mem[(a + AW'(i)) >> 2][8*(3 - i % 4) +: 8] !== gold[a + AW'(i)]) begin
			$display("%s reads %05x: %02x, must be %02x", who, a + AW'(i), mp.mem[(a + AW'(i)) >> 2][8*(3 - i % 4) +: 8], gold[a + AW'(i)]); fail({who, " reads old memory"}); end
	endtask
	always @(negedge clk) if (!rst) begin
		ext_stb = 1'b0;
		if (EXT) begin
			if (ev && !ev_rd && !ev_err && dev_(ev_addr) && ev_addr[11:2] == 10'(12'h25C >> 2) && ev_be[1:0] != '0) begin
				n_job++; jleft += 1 + rnd(40); ext_busy = 1'b1; if (jgap == 0) jgap = 1 + rnd(60);
				for (int a = 18'h08000; a < 18'h0C000; a++) if (mp.mem[a >> 2][8*(3 - a % 4) +: 8] !== gold[a]) begin $display("at %05x: %02x, must be %02x", a, mp.mem[a >> 2][8*(3 - a % 4) +: 8], gold[a]); fail("a job starts and memory is old"); end
			end
			if (jgap != 0) jgap--;
			else if (jleft != 0) begin
				automatic logic [AW-1:0] a; automatic int n;
				a = {4'd2, 5'd0, 9'(rnd(512))}; if (rnd(4) == 0) a[13:9] = '1; n = 1 + rnd(16);
				if (rnd(3) != 0 && tgt(d1.ea[AW-1:0])) a = {d1.ea[AW-1:6], 6'(rnd(64))};
				if (rnd(3) == 0 && tgt(d1.ea[AW-1:0] + AW'(64))) a = {d1.ea[AW-1:6] + 12'd1, 6'(rnd(64))};
				if (!tgt(a)) a = 18'h08000;
				for (int i = 0; i < n && (i == 0 || (a + AW'(i)) % 16 != 0); i++) begin gold[a + AW'(i)] = 8'($urandom); mp.mem[(a + AW'(i)) >> 2][8*(3 - (a + AW'(i)) % 4) +: 8] = gold[a + AW'(i)]; end
				if (trace_on && a[AW-1:6] == tr_a[AW-1:6]) $display("%0t unit writes %05x, %0d bytes", $time/10, a, n);
				ext_stb = 1'b1; ext_ln = 16'(full(a) >> 6); jleft--; n_ew++;
				jgap = rnd(3) != 0 ? 1 : 1 + rnd(50);
				if (jleft == 0) ext_busy = 1'b0;
			end
			quiet_ = jleft != 0 || dw_busy || cp <= j_last || jseq != 0 || j_last < 0 ? 0 : quiet_ + 1;
			if (quiet_ == 40) live = 1'b0;
		end
		if (commit && ow.wr) for (int i = 0; i < nb(ow); i++) begin
			automatic logic [AW-1:0] a = ow.ea + AW'(i);
			if (a[AW-1:6] == sad[AW-1:6]) sch[a[5:0]] = 1'b1;
			if (a[AW-1:6] == iad[AW-1:6]) ich[a[5:0]] = 1'b1;
		end
		if (SND) begin
			if (sgap != 0) sgap--;
			else if (!snd_req && !snd_ok) begin sad = some_line(); sch = '0; snd_ln = 26'(full(sad) >> 6); snd_req = 1'b1; end
			else if (snd_req && snd_ok && !lq_busy) begin look(sad, sch, "the sound"); snd_req = 1'b0; n_snd++; sgap = rnd(4) == 0 ? rnd(2000) : rnd(40); end
		end
		if (igap != 0) igap--;
		else if (!if_v) begin iad = some_line(); ich = '0; if_ln = 26'(full(iad) >> 6); if_v = 1'b1; end
		else if (if_ok && !lq_busy && !dw_busy) begin look(iad, ich, "the fetch"); if_v = 1'b0; n_if++; igap = 2 + rnd(600); end
		if (kill && redir && agq) n_ag++;
		if (cm_end) begin
			n_cm++;
			if (cm_cut) n_cut++;
			else for (int a = 0; a < 1 << AW; a++) if (!a_reg(AW'(a)) && (oc.cm == 3'd3 || (oc.cm == 3'd2 && a >> 12 == int'(oc.ea >> 12)) || a >> 6 == int'(oc.ea >> 6)) && mp.mem[a >> 2][8*(3 - a % 4) +: 8] !== gold[a]) begin
				$display("at %05x: %02x, must be %02x", a, mp.mem[a >> 2][8*(3 - a % 4) +: 8], gold[a]); fail("memory is old behind a CPUSH"); end
		end
	end

	//---------------------------------------------------------------- the checks
	// bytes on the bus that must come once and in order: reads of a device, stores there and into write-through memory
	typedef logic [AW+8:0] be_t;                    // read, address, data
	be_t qe [$], qb [$];
	typedef logic [0:(1 << (AW - 2)) - 1][31:0] snap_t;
	function automatic snap_t snap(input int x); for (int b = x; b < 1 << (AW - 2); b++) snap[b] = {gold[4*b], gold[4*b+1], gold[4*b+2], gold[4*b+3]}; endfunction
	int nq [$]; snap_t sq [$]; logic wide_seen = 1'b0; int n_reg = 0;      // the number of the first byte of such a store in that order; what memory must be then
	int  n_flt = 0, n_ld = 0, n_st = 0, n_dev = 0;
	function automatic logic first_bad(input op_t o, output int k);      // the long word of the operand with the bus error
		first_bad = 1'b0; k = 0;
		if (mp.berr_on && o.rd) for (int i = nb(o) - 1; i >= 0; i--) if ((o.ea + AW'(i)) >> 2 == bad_a >> 2) begin first_bad = 1'b1; k = i / 4; end
	endfunction
	always @(negedge clk) if (!rst) begin
		if (commit && trace_on && (a_reg(ow.ea) || (ow.ea <= tr_a && ow.ea + AW'(nb(ow)) > tr_a))) $display("%0t %s %0d at %05x be %04x hold %b cb %b wt %b xok %b", $time/10, ow.wr ? "st" : "ld", nb(ow), ow.ea, ow.be, sw_.hold, dut.mw.cb, wt, dut.xok);
		if (commit) begin
			automatic op_t o = ow; automatic int k;
			if (first_bad(o, k)) fail("a load with a bus error completes");
			if ((o.wr || o.wi) && (a_wp(o.ea) || a_wp(o.ea + AW'(nb(o) - 1)))) fail("an access to protected memory completes");
			if (o.rd) begin
				automatic logic [127:0] want = '0;
				n_ld++; if (o.loose) n_loose++; else if (any_t(o) && n_job != 0) n_after++;
				for (int i = 0; i < nb(o); i++) want[8*(15-i) +: 8] = gold[o.ea + AW'(i)];
				if (o.wide == 2'd0) want = {o.size == SZ_B ? {24'd0, want[127:120]} : o.size == SZ_W ? {{16{o.sxw && want[127]}}, want[127:112]} : want[127:96], 96'd0};
				for (int i = 0; i < (o.wide == 2'd0 ? 4 : nb(o)); i++) if (!o.loose && got_w[8*(15-i) +: 8] !== want[8*(15-i) +: 8]) begin
					$display("load %0d bytes at %05x: %032x, must be %032x, hold %b part %b", nb(o), o.ea, got_w, want, sw_.hold, sw_.part); fail("a load has wrong data");
				end
				for (int i = 0; i < nb(o); i++) if (!a_cach(o.ea + AW'(i))) qe.push_back({1'b1, o.ea + AW'(i), gold[o.ea + AW'(i)]});
			end
			if (o.wr) begin
				n_st++;
				if (a_reg(o.ea) && ((o.wide != 2'd0 && o.be[15 -: 16] != '0 && o.ea[11:6] inside {6'h07, 6'h09}) || (wide_seen && o.ea[11:0] == 12'h25E))) begin
					automatic int i0 = 0;
					while (o.wide != 2'd0 && i0 < nb(o) && !o.be[15 - i0]) i0++;
					if (i0 < nb(o)) begin nq.push_back(n_dev + qe.size() - qb.size()); sq.push_back(snap(0)); n_reg++; end
					if (o.wide != 2'd0) wide_seen = 1'b1;
				end
				for (int i = 0; i < nb(o); i++) if (o.wide == 2'd0 || o.be[15-i]) begin
					gold[o.ea + AW'(i)] = o.d[8*(15-i) +: 8];
					if (!a_cb(o.ea + AW'(i))) qe.push_back({1'b0, o.ea + AW'(i), o.d[8*(15-i) +: 8]});
				end
			end
		end
		if (kill && redir && !agq) begin
			automatic op_t o = op[cp % M]; automatic int k; automatic logic [31:0] fa; automatic logic ma, atc;
			n_flt++; fa = full(o.ea); ma = 1'b0; atc = 1'b1;
			if ((o.wr || o.wi) && a_wp(o.ea)) ;
			else if ((o.wr || o.wi) && a_wp(o.ea + AW'(nb(o) - 1))) begin
				if (o.wide == 2'd0) ma = 1'b1;
				else begin fa += 32'((64 - int'(o.ea[5:0])) / 4 * 4); ma = o.ea[1:0] != 2'd0; end
			end
			else if (first_bad(o, k)) begin fa += 32'(4 * k); atc = 1'b0; end
			else fail("a fault without a reason");
			if (wb_ea != fa || wb_ssw[11] != ma || wb_ssw[10] != atc) begin $display("%0d bytes at %05x: address %08x, must be %08x, MA %b, must be %b, ATC %b", nb(o), o.ea, wb_ea, fa, wb_ssw[11], ma, wb_ssw[10]); fail("the frame of a fault"); end
			for (int i = 0; i < nb(o); i++) if (o.rd && !a_cach(o.ea + AW'(i))) fail("(bench) a device's load has faulted");
		end
		if (ev && !ev_rd && trace_on && ev_addr[AW-1:2] == tr_a[AW-1:2]) $display("%0t bus %05x %08x %04b", $time/10, ev_addr, ev_data, ev_be);
		if (ev && !ev_err) for (int i = 0; i < 4; i++) if (ev_be[3-i]) begin
			automatic logic [AW-1:0] a = dev_(ev_addr) ? {6'h0F, ev_addr[11:2], 2'(i)} : {ev_addr[AW-1:2], 2'(i)};
			if (nq.size() != 0 && n_dev == nq[0] && !ev_rd && !a_cb(a)) begin
				for (int b = 0; b < 1 << (AW - 2); b++) if (b >> 10 != 15 && b >> 12 != 2 && mp.mem[b] !== sq[0][b]) begin $display("store at %05x: memory at %05x has %08x, not yet %08x", a, 4 * b, mp.mem[b], sq[0][b]); fail("a unit gets its registers before memory is up to date"); end
				void'(nq.pop_front()); void'(sq.pop_front());
			end
			if (ev_rd ? !a_cach(a) : !a_cb(a)) begin qb.push_back({ev_rd, a, ev_data[8*(3-i) +: 8]}); n_dev++; end
		end
		while (qe.size() != 0 && qb.size() != 0) begin
			if (qe[0] != qb[0]) begin $display("on the bus: read %b %05x %02x, must be: read %b %05x %02x", qb[0][AW+8], qb[0][AW+7:8], qb[0][7:0], qe[0][AW+8], qe[0][AW+7:8], qe[0][7:0]); fail("order or bytes on the bus"); end
			void'(qe.pop_front()); void'(qb.pop_front());
		end
		if (qb.size() > 32) fail("accesses on the bus that no program has made");
		if (mem_lreq && (mem_addr[17:14] == 4'd11 || dev_(mem_addr))) fail("a serialized store goes as a block");
		if (dut.jon && dut.shut) n_shut++;
		if (dut.jon && mem_lroom) n_blk++;
		if (mp.bad != 0) fail("the handshake of the memory port");
	end

	//---------------------------------------------------------------- what must have been met
	localparam int NC = 15;
	int cov [NC] = '{default: 0};
	string cname [NC] = '{"both lines in one pass", "a load over a 16 KB border in two passes", "port B taken from a load by a fill", "a pair of a fill waits while a store wants the port", "a store with holes", "a store without a byte",
		"a wide store's data comes when its entry is the first", "a wide load meets that entry", "a 16-byte store waits for port A", "a 16-byte store to the bus waits for the RAMs", "a second pass takes lanes from the hold register", "a protected second line", "a 16-byte store over a line's end",
		"a load in DC1 needs bytes of a wide store in the clock in which that enters the buffer", "... in the next clock, and takes them from the RAM"};
	logic [63:0] off16 = '0, off8 = '0;
	generate if (LSW == 16) begin : g_cov
		always @(negedge clk) if (!rst) begin
			if (dut.v3 && dut.cr3 && dut.h23 && !ex_slow && !kill) cov[0]++;
			if (commit && ow.rd && ow.ea[13:6] == '1 && int'(ow.ea[5:0]) + nb(ow) > 64) cov[1]++;
			if (dut.g_w16.ldw && dut.g_w16.fp_must) cov[2]++;
			if (dut.fp_v && dut.dw_pend) cov[3]++;
			if (dut.pop && dut.sb[dut.sr].wide && dut.shol[dut.sr]) cov[4]++;
			if (dut.pop && dut.hd_none) cov[5]++;
			if (dut.dw_pend && dut.g_w16.wait_d) cov[6]++;
			if (dut.late && d1_v && o1.rd && dut.os[dut.late_i].any) cov[7]++;
			if (dut.dw_pend && dut.sb[dut.sr].dbl && dut.g_w16.ld1) cov[8]++;
			if (dut.dw_pend && !dut.sb[dut.sr].loc && !dut.hd_ok && !dut.g_w16.wait_d) cov[9]++;
			if (commit && ow.rd && sw_.hold && dut.part_ok) cov[10]++;
			if (kill && redir && dut.hwf) cov[11]++;
			if (commit && ow.wr && ow.wide[1] && ow.ea[5:0] > 6'h30) cov[12]++;
			if (dut.push && dut.push_e.wide && d1_v && o1.rd && dut.ow.any) cov[13]++;
			if (dut.late && d1_v && o1.rd && o1.wide != 2'd2 && dut.os[dut.late_i].all && !dut.hole) cov[14]++;
			if (s1.v && s1.part) begin if (d1.wide[1]) off16[d1.ea[5:0]] = 1'b1; if (d1.wide[0]) off8[d1.ea[5:0]] = 1'b1; end
		end
	end endgenerate

	// every output of the cache and of the bus at every clock, in one number: two versions that do the same have the same one
	logic [63:0] sig_ = '0;
	always @(negedge clk) if (!rst) sig_ <= {sig_[62:0], sig_[63] ^ sig_[3] ^ sig_[17]} ^ {mem_req, mem_write, mem_line, mem_lreq, mem_wv, mem_blk, mem_size, mem_addr} ^ {mem_wdata, 13'd0, go, part_next, solo, mnt, rdy, ex_slow, ex_flt, ld_ex, ld_wb, dw_pend, dw_v, dr_v, dr_fill, dw_ln, 5'd0} ^ {32'd0, ex_slow || !sx.v || !fx || ox.wr || f1 || f2 ? 32'd0 : ld_q};
	//---------------------------------------------------------------- the run
	int idle = 0, cpq = 0;
	always @(posedge clk) begin idle <= cp != cpq || rst || pausing ? 0 : idle + 1; cpq <= cp; if (idle > 20000) fail("nothing happens"); end
	task automatic settle();                           // everything to memory, and compare
		while (cp != ngen || jleft != 0 || ext_busy) @(posedge clk);
		pausing <= 1'b1;
		repeat (4) @(posedge clk);
		flush <= 1'b1;
		for (int i = 0; !flushed; i++) begin @(posedge clk); if (i > 200000) fail("the flush does not end"); end
		flush <= 1'b0;
		while (dw_busy || lq_busy) @(posedge clk);
		repeat (4) @(posedge clk);
		for (int a = 0; a < 1 << AW; a++) if (!a_reg(AW'(a)) && gold[a] !== mp.mem[a >> 2][8*(3 - a % 4) +: 8]) begin $display("at %05x: %02x, must be %02x", a, mp.mem[a >> 2][8*(3 - a % 4) +: 8], gold[a]); fail("memory is wrong"); end
		if (qe.size() != 0) fail("bytes that never came on the bus");
		pausing <= 1'b0;
	endtask
	initial begin
		if (!$value$plusargs("n=%d", n_rand)) n_rand = 40000;
		if (!$value$plusargs("seed=%d", seed)) seed = 1;
		err = $test$plusargs("err") != 0; dir = $test$plusargs("dir") != 0; cover_ = $test$plusargs("cover") != 0;
		#1 void'($urandom(seed));
		for (int a = 0; a < 1 << (AW - 2); a++) begin mp.mem[a] = $urandom; for (int b = 0; b < 4; b++) gold[4 * a + b] = mp.mem[a][8*(3-b) +: 8]; end
		n_dir = KINDS * 64 * STEPS; if (dir) n_rand = 0;
		if ($value$plusargs("loop=%d", loop_)) begin lturn = loop_ == 7 ? 192 : 768; n_dir = 0; n_rand = (loop_ == 7 ? 256 : 1024) * lops(loop_); end
		total = n_dir + n_rand;
		repeat (5) @(posedge clk);
		rst <= 1'b0;
		while (ngen < total) begin
			if (ngen - cp < (loop_ != 0 ? 40 : 8)) begin
				op[ngen % M] = loop_ != 0 ? looped(ngen) : ngen < n_dir ? directed(ngen) : random();
				ngen = ngen + 1;
				if (ngen == n_dir || (loop_ == 0 && ngen > n_dir && ngen % 4096 == 0)) begin
					settle();
					de <= rnd(4) != 0;
					if (err) begin bad_a = {4'(rnd(10)), 8'(rnd(3) - 1), 6'(rnd(64))}; if (a_reg(bad_a)) bad_a[12] = 1'b0; mp.berr_on = 1'b1; mp.berr_a = 32'(bad_a); end
				end
			end
			else @(posedge clk);
		end
		if (loop_ != 0) begin
			while (cp != ngen) @(posedge clk);
			$display("PASS tb_dcwx: %s: %0.2f clocks a turn, %0d times issued again, %0d lines read in %0d turns", lname[loop_], ($time / 10.0 - lclk) / (ngen / lops(loop_) - lturn), n_kill - lkill, n_fill - lfill, ngen / lops(loop_) - lturn); $finish;
		end
		settle();
		if (LSW == 16) for (int i = 0; i < NC; i++) $display("%7d  %s", cov[i], cname[i]);
		if (LSW == 16) $display("offsets seen in a second pass: 16 bytes %016x, 8 bytes %016x", off16, off8);
		if (cover_ && LSW == 16) begin
			for (int i = 0; i < NC; i++) if (cov[i] == 0 && !(i == 0 && !TWO_LN)) fail({"never met: ", cname[i]});
			if (off16[63:49] != '1 || off8[63:57] != '1) fail("offsets that no second pass has had");
		end
		$display("%0d jobs, %0d writes, %0d loads beside, %0d behind; %0d CPUSH, %0d cut; %0d sound, %0d fetch, %0d interrupts first", n_job, n_ew, n_loose, n_after, n_cm, n_cut, n_snd, n_if, n_ag);
		$display("%0d blocks of stores, %0d clocks of a job with the store buffer held for the sound", n_blk, n_shut);
		if (copper) $display("%0d pushes for a picture, %0d between the halves of a store", n_pic, n_half);
		if (copper && MAP && n_half == 0) fail("never met: a push between the halves of a store");
		$display("PASS tb_dcwx: %0d loads, %0d stores, %0d faults, %0d bytes in order on the bus, %0d times everything in front of a register, %0d clocks, sum %016x", n_ld, n_st, n_flt, n_dev, n_reg, $time / 10, sig_);
		$finish;
	end
endmodule
`default_nettype wire
