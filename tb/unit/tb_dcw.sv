// SPDX-License-Identifier: GPL-2.0-or-later
// The data cache with the bus unit and a memory, against an array of bytes: loads, stores and accesses that do both, of 1, 2, 4, 8 and 16 bytes at every offset of a line (T087, LSW=16; with LSW=4 up to 4 bytes).
// LSW=<4, 16>  TWO_LN=<0, 1>  LWB=<0, 1>  PIPES=<1, 2>  +n=<random accesses> (40000) +seed=<n> +err (one long word of memory gives a bus error) +dir (the directed part only)
// and the plusargs of mem_port_model.sv.  +cover: every special case that is counted must have been met
//
// EXT=1: with the registers of the units that write memory themselves (EXT_WRITER, EXT_MAP=<0, 1>): $0F000 to $0FFFF are $DFF000 to $DFFFFF, a device.  When the first byte of a wide store into $DFF240 to $27F or $1C0 to $1FF,
// or of a start ($DFF25E) at any time after such a store, comes on the bus, memory must have every older store.  (Narrow stores into the other registers: tb_extw.sv)
//
// Between the random accesses, as program order has it (+nocm: none of it): CPUSH and CINV of a line, a page, all, some cut by an interrupt and done again; behind a CPUSH memory is new, as after a device's DMA.  A reset at any
// clock: what was dirty is lost, nothing else.  Accesses behind a mispredicted branch: cut off in any stage.  A 16-byte block that a device writes for some time beside accesses to the rest of its line.  With EXT=1 MAP=1 a unit
// writes at any time into the last 16 bytes of lines that the program loads from and stores beside (region 9).
//
// The bench stands for ap68080_agen.sv (RR, AG), ap68080_exec.sv (EX) and ap68080_commit.sv (WB, kill).  What a 16 KB block is, by address bits 17-14:
// 0 to 7, 14, 15 copyback; 8, 9 write-through; 10, 11 not cachable: every byte once and in order, 11 serialized too (no blocks of 16 bytes, BLOCK_ST); 12 copyback, 13 write-through, both protected: a store there faults
`default_nettype none
module tb_dcw
	import ap68080_pkg::*, ap68040_pkg::SZ_B, ap68040_pkg::SZ_W, ap68040_pkg::SZ_L;
#(
	parameter int LSW = 16,
	parameter bit TWO_LN = 1, LWB = 1, B2B = 1, LONG = 1,
	parameter int PIPES = 2,
	parameter bit EXT = 0, MAP = 1,
	parameter bit BLOCK = 1
);
	localparam int AW = 18, M = 64;
	logic clk = 1'b0, rst = 1'b1;
	initial forever #5 clk = !clk;

	//---------------------------------------------------------------- the accesses
	typedef struct packed {
		logic         rd, wr, sxw, nofw, slot, wi, br;      // br: a mispredicted branch goes with it
		logic   [1:0] size, wide;
		logic [AW-1:0] ea;
		logic [127:0] d;                // left-aligned
		logic  [15:0] be;
		logic   [3:0] exw, gap;
	} op_t;
	op_t op [M];
	logic [AW-1:0] tr_a; bit trace_on = 1'b0; initial trace_on = $value$plusargs("trace=%h", tr_a) != 0;      // +trace=<address>: what touches this byte
	int  ngen = 0, rp = 0, cp = 0, n_rand, n_dir, total, seed;
	bit  err, dir, cover_, nocm, storm = 1'b0;
	logic [AW-1:0] bad_a = '0;
	logic [7:0] gold [1 << AW];
	bit  dma_v = 1'b0; logic [AW-1:4] dma_b = '0;                     // the block that belongs to a device now: no access touches it
	logic [31:0] u_old [1 << AW-2]; longint u_t [1 << AW-2], u_x [1 << AW-2];      // what the unit has written over, when, and until when a load may still have it
	logic [3:0] uf = '0; logic [17:6] ufl = '0;
	int n_unit = 0, n_cm = 0, n_cut = 0, n_rst = 0, n_dma = 0;
	function automatic int  rnd(input int k); return int'($urandom % 32'(k)); endfunction
	function automatic int  nb(input op_t o); return o.wide[1] ? 16 : o.wide[0] ? 8 : o.size == SZ_B ? 1 : o.size == SZ_W ? 2 : 4; endfunction
	function automatic logic a_reg(input logic [AW-1:0] a); return EXT && a[17:12] == 6'h0F; endfunction
	function automatic logic a_cach(input logic [AW-1:0] a); return !(a[17:14] inside {4'd10, 4'd11}) && !a_reg(a); endfunction
	function automatic logic [31:0] full(input logic [AW-1:0] a); return a_reg(a) ? {20'h00DFF, a[11:0]} : 32'(a); endfunction
	function automatic logic a_cb(input logic [AW-1:0] a); return !(a[17:14] inside {4'd8, 4'd9, 4'd10, 4'd11, 4'd13}) && !a_reg(a); endfunction
	function automatic logic a_wp(input logic [AW-1:0] a); return a[17:14] inside {4'd12, 4'd13}; endfunction
	function automatic logic a_unit(input logic [AW-1:0] a); return EXT && MAP && a[17:14] == 4'd9 && a[5:4] == 2'd3; endfunction
	task automatic fail(input string s);
		$display("FAIL tb_dcw: %s, access %0d of %0d, clock %0t", s, cp, total, $time / 10); $finish;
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
	logic [AW-1:0] near_ = '0; int n_hv = 0; bit hv_w = 1'b0; logic [AW-1:0] hv_a = '0;
	// stores one behind the other up through memory that is not copyback, of 8 or 16 bytes, now and then something else between them
	// (+ every third run begins with a load: its line is in the cache; behind every third one loads of a cached line, one a clock, as long as the stores take, and then the run's line again)
	int run_n = 0, run_k = 4, run_g = 0, run_l = 0; logic [AW-1:0] run_a = '0, run_b = '0;
	function automatic op_t stream();
		int k;
		if (run_l != 0) begin
			run_l--;
			return mk(1'b0, 4, run_l < 2 ? run_b + AW'(16 * run_l) : AW'(18'h04000 + 16 * (run_l % 4)));
		end
		if (run_n == 0) begin
			run_n = 1 + rnd(14); run_k = 3 + rnd(2); run_g = rnd(3) == 0 ? rnd(12) : 0;
			run_a = {4'(8 + rnd(4)), rnd(4) == 0 ? 8'hFF : 8'(rnd(4)), 6'(8 * rnd(8))};
			if (rnd(8) == 0) run_a += AW'(rnd(8));
			run_b = {run_a[AW-1:6], 6'd0};
			if (rnd(3) == 0) return mk(1'b0, 4, run_b);
		end
		k = rnd(12) == 0 ? rnd(5) : rnd(10) == 0 ? 7 - run_k : run_k;
		stream = mk(rnd(20) != 0, k, run_a);
		if (run_a[17:14] < 4'd8 || run_a[17:14] > 4'd11) begin stream.ea[17:14] = 4'd9; run_a[17:14] = 4'd9; end
		if (stream.wr && k >= 3 && rnd(12) == 0) stream.be = rnd(3) == 0 ? 16'd0 : 16'($urandom);
		if (run_g != 0) stream.gap = 4'(rnd(run_g));
		if (rnd(16) != 0) run_a += AW'(nb(stream));         // (else the same block again)
		if (rnd(12) == 0) run_a += AW'(64 * (1 + rnd(2)));  // (the next place, in another line)
		run_n--;
		if (run_n == 0 && rnd(3) == 0) run_l = 4 + rnd(40);
	endfunction
	function automatic op_t random();
		logic [AW-1:0] a; int k; op_t o;
		if (LSW == 16 && (run_n != 0 || run_l != 0 || rnd(24) == 0)) o = stream();
		else begin
		a[17:14] = 4'(rnd(16)); if (rnd(3) != 0) a[17:14] = rnd(5) == 0 ? 4'(8 + (EXT ? rnd(2) : 0)) : 4'(rnd(6));
		a[13:6]  = rnd(3) == 0 ? 8'hFF : 8'(rnd(3));
		a[5:0]   = rnd(2) == 0 ? 6'(rnd(64)) : 6'(48 + rnd(16));
		if (rnd(3) != 0) a = near_ + AW'(rnd(33)) - AW'(16);
		if (rnd(12) == 0) a = near_ + AW'(64);
		if (rnd(10) == 0) a[13:0] = '1 - 14'(rnd(16));
		if (rnd(100) == 0) a = 18'h30000 - AW'(4 * (1 + rnd(3)));           // (the next line is protected, MA is not set)
		if (a > {AW{1'b1}} - AW'(64)) a[6] = 1'b0;
		near_ = a;
		k = rnd(3) == 0 ? rnd(3) : LSW == 16 ? rnd(5) : rnd(3);
		if (storm && rnd(2) == 0) a[17:14] = 4'(7 + rnd(5));                // (stores that wait for the bus)
		o = mk(rnd(5) < (storm ? 4 : 2), k, a);
		if (LSW == 16 && !storm) begin                            // a load of 8 bytes and the stores that it can take its halves from, or (hv_w) of 16 and the store of the same bytes: for some accesses at one address
			if (n_hv == 0 && rnd(30) == 0) begin n_hv = 4 + rnd(9); hv_w = rnd(4) == 0; hv_a = a; if (rnd(3) == 0) hv_a[5:0] = 6'(56 + rnd(8)); hv_a[17:14] = rnd(3) == 0 ? 4'd8 : 4'(1 + rnd(7)); end
			if (n_hv != 0) begin
				n_hv--; k = rnd(20);
				o = hv_w && k < 16 ? mk(k < 7, 4, hv_a) : k < 7 ? mk(1'b1, 2, hv_a + AW'(4 * rnd(2))) : k < 15 ? mk(1'b0, 3, hv_a) : k == 15 ? mk(1'b1, 3, hv_a) : k == 16 ? mk(1'b1, 2, hv_a + AW'(rnd(9)) - AW'(2)) : k == 17 ? mk(1'b1, rnd(2), hv_a + AW'(rnd(8))) : k == 18 ? mk(1'b1, 2, (hv_a & ~AW'(63)) + AW'(64)) : mk(1'b0, 2, hv_a + AW'(4 * rnd(2)));
			end
		end
		o.nofw = rnd(4) == 0; o.sxw = o.rd && o.size == SZ_W && o.wide == 2'd0 && rnd(2) == 0;
		if (o.wide != 2'd0 && o.wr && rnd(4) == 0) o.be = rnd(3) == 0 ? 16'd0 : rnd(3) == 0 ? 16'hF0F0 >> rnd(8) : 16'($urandom);
		if (rnd(8) == 0) begin o.rd = 1'b1; o.wr = 1'b1; o.nofw = 1'b1; if (rnd(4) != 0) o.exw = 4'(1 + rnd(9)); end      // (read-modify-write in one group: STOREM, TAS, ADD to memory)
		if (rnd(12) == 0) o.exw = 4'(1 + rnd(9));
		o.gap = rnd(3) == 0 ? 4'(rnd(8)) : 4'd0; if (n_hv != 0 && o.rd && rnd(3) != 0) o.gap = 4'(2 + rnd(4)); o.br = !nocm && rnd(16) == 0;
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
		for (int q = 0; q < 2; q++) begin                       // bytes of the unit's, then of the device's block: a wide store leaves them out, anything else goes elsewhere
			logic d;
			d = 1'b0;
			for (int i = 0; i < nb(o); i++) if (q == 0 ? o.wr && a_unit(o.ea + AW'(i)) : dma_v && (o.ea + AW'(i)) >> 4 == AW'(dma_b)) begin d = 1'b1; if (o.wide != 2'd0 && !o.rd) o.be[15-i] = 1'b0; end
			if (d && !(o.wide != 2'd0 && !o.rd)) begin if (q == 0) o.ea[17:14] = 4'd2; else o.ea[13:12] ^= 2'd1; end
		end
		if (err && o.wr && (o.ea >> 2) <= (bad_a >> 2) && ((o.ea + AW'(nb(o) - 1)) >> 2) >= (bad_a >> 2)) begin o.wr = 1'b0; o.rd = 1'b1; o.be = '1; end
		if (err && o.rd && a_cach(o.ea) && !a_cach(o.ea + AW'(nb(o) - 1))) o.ea[5:0] = '0;      // (a device's second half is read before the error in front of it, as today)
		if (o.wr && !a_cach(o.ea) && a_wp(o.ea + AW'(nb(o) - 1))) o.rd = 1'b0;     // (a device's half in front of a protected one is read before the fault, doc/MEMORY.md section 3)
		return o;
	endfunction

	//---------------------------------------------------------------- the pipeline
	typedef struct packed { logic v; logic [31:0] n; logic hold, part; } sg_t;
	sg_t  ag = '0, s1 = '0, s2 = '0, s3 = '0, sx = '0, sw_ = '0;
	logic kill = 1'b0, redir = 1'b0, first = 1'b0, alone = 1'b0, blk = 1'b0, clear = 1'b0, brk = 1'b0, mnt_q = 1'b0, pausing = 1'b0;
	logic [31:2] mnt_aq = '0;
	int   gap = 0, xcnt = 0;
	logic solo3, ex_code, st_hit = 1'b0, st_code = 1'b0; int acnt = 0; logic [31:6] st_ln;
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
	function automatic logic code_(input logic [31:6] l); return l % 5 == 0; endfunction      // lines that hold code too
	function automatic logic dev_(input logic [31:0] a); return a[31:12] == 20'h00DFF; endfunction
	wire  fire = !rst && go && !alone && !kill && !blk && gap == 0 && rp < ngen && !pausing;
	wire op_t o1 = op[ag.n % M], ox = op[sx.n % M], o2_ = op[s2.n % M], ow = op[sw_.n % M], on_ = op[rp % M];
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
	int n_drop = 0, n_dropx = 0;
	longint tf [M]; int rpm = 0;                     // when an access went down the pipe for the first time
	logic cm = 1'b0, cm_on = 1'b0, cm_int = 1'b0, cm_cut; dcop_t cm_op = '0; logic [31:4] cm_addr = '0;
	logic ext_stb = 1'b0; logic [21:6] ext_ln = '0;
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
		automatic logic [31:0] e, e8, e16; automatic logic drop;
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
		d1_blk <= d1.ea[17:14] != 4'd11 && !dev_(d1.ea);
		s2 <= s1; s3 <= s2;
		if (!ex_w) begin sx <= s3; xcnt <= s3.v && !kill ? int'(op[s3.n % M].exw) : 0; end
		else xcnt <= xcnt - 1;
		fx <= s3.v && !ex_w; f1 <= ld_ex; f2 <= ld_wb; v1 <= narrow(ox); v2 <= narrow(ow);
		if (fx) got_w <= got_x;
		sw_ <= sx; sw_.v <= sx.v && !ex_w && !ex_slow && !kill;
		brk  <= sx.v && !ex_w && !ex_slow && !kill && ox.br;
		kill <= sx.v && !kill && (ex_slow || (!ex_w && ox.br)); redir <= ex_flt || (!ex_slow && ox.br);
		drop = kill && !redir && !nocm && op[cp % M].wr && !op[cp % M].rd && rnd(dut.xsw ? 8 : 60) == 0;      // an interrupt instead of its next pass, and the program does not come back to it
		if (drop) n_drop++;
		if (drop && dut.xsw) n_dropx++;
		if (kill) begin {ag.v, s1.v, s2.v, s3.v, sx.v} <= '0; xcnt <= 0; rp <= redir || drop ? cp + 1 : cp; first <= !redir && !drop; gap <= 0; end
		else if (fire) first <= 1'b0;
		if (acnt != 0) acnt <= acnt - 1;
		if (kill || commit || acnt == 1) alone <= 1'b0; else if (fire && first) begin alone <= solo; acnt <= solo && solo3 ? 2 : 0; end
		st_hit <= code_(st_ln); st_code <= sx.v && !ex_w && !ex_slow && !kill && ex_code;
		if (kill || (commit && ow.exw != 4'd0)) blk <= 1'b0;
		if (fire && on_.exw != 4'd0) blk <= 1'b1;
		clear <= !fire && !kill && rp == cp && !cm_on;
		if (fire && rp >= rpm) begin tf[rp % M] <= $time; rpm <= rp + 1; end
		st_w  <= st_push && ow.wide != 2'd0 ? {ow.d[127:64], ow.wide[1] ? ow.d[63:0] : {junk, ~junk}} : {4{junk}};
		st_be <= st_push && ow.wide != 2'd0 ? {ow.be[15:8], ow.wide[1] ? ow.be[7:0] : junk[7:0]} : junk[15:0];
		if (kill && (redir || drop)) cp <= cp + 1; else if (commit) cp <= cp + 1;
		if (rst) begin rp <= ngen; cp <= ngen; alone <= 1'b0; blk <= 1'b0; gap <= 0; xcnt <= 0; first <= 1'b0; {ag.v, s1.v, s2.v, s3.v, sx.v, sw_.v} <= '0; kill <= 1'b0; end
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
	ap68080_dcache #(.PIPES(PIPES), .EXT_WRITER(EXT), .EXT_SCREEN(EXT), .EXT_MAP(EXT && MAP), .EXT_SOUND(0), .EXT_IDLE(10), .LINE_WB(LWB), .LSW(LSW), .TWO_LN(TWO_LN), .BLOCK_ST(BLOCK)) dut (.clk, .rst(dc_rst), .de, .cm, .cm_op, .cm_addr, .rdy, .cm_int, .cm_cut, .cm_wrap(),
		.mnt, .mnt_a, .d1_v, .d1, .d1_cach, .d1_cb, .d1_wp, .d1_blk, .irq(1'b0), .dw_busy, .dw_bus, .ext_stb, .ext_ln, .ext_busy(1'b0), .ext_scr(1'b0), .ext_wtb('0), .ext_card(1'b0), .scr_n('0), .scr_all(1'b0),
		.snd_req(1'b0), .snd_ln('0), .snd_ok(), .wt, .ex_ag(), .ld_ex, .ld_wb, .dep_cf, .dep_ov, .wb_slot(), .ld_q, .ld_w, .st_w, .st_be, .ex_w, .ex_rd(), .ex_slow, .ex_st(), .ex_slot(), .ex_flt, .ex_ea(), .ex_size(),
		.kill, .redir, .we_ld(1'b0), .st_push, .wb_res, .wb_ea, .wb_ssw, .go, .part_next, .solo, .solo3, .st_cnt(), .clear, .st_ln, .st_hit, .st_new(1'b0), .ex_code, .st_code, .xi_v(), .xi_ln(),
		.if_v(1'b0), .if_dc(1'b0), .if_ln('0), .if_ok(), .flush, .flushed, .dw_pend, .dw_v, .dw, .dw_data, .dw_i, .dw_rdy, .dw_ln, .l_1, .l_v, .l_e, .l_a, .w_end, .mem_lroom, .mem_lno,
		.dr_v, .dr_fill, .dr, .dr_beat, .dr_word(rd_word), .dr_be(rd_be), .dr_data(rd_data), .dr_done, .dr_err(rd_err), .dr_bad(rd_bad));
	ap68080_biu #(.LONG_LINE(LONG), .STORE_B2B(B2B), .LINE_WB(LWB)) biu (.clk, .rst, .sup(1'b1), .quiet(1'b0), .idle(), .dw_pend, .dw_v, .dw, .dw_data, .dw_ln, .l_1, .l_v, .l_e, .l_a, .w_end, .w_bad(), .w_addr(), .w_data(), .dw_rdy, .dw_busy, .dw_bus,
		.dr_v, .dr_fill, .dr, .if_v(1'b0), .if_addr('0), .if_cach(1'b0), .if_last(), .if_keep(), .dr_beat, .if_beat(), .rd_word, .rd_be, .rd_data, .dr_done, .rd_err, .rd_bad,
		.mem_req, .mem_write, .mem_instr(), .mem_line, .mem_cach, .mem_blk, .mem_size, .mem_addr, .mem_wdata, .mem_fc, .mem_ack, .mem_burst, .mem_berr, .mem_lreq, .mem_wv, .mem_lroom, .mem_lno, .mem_rdata);
	mem_port_model #(.AW(AW), .DEVICE(EXT)) mp (.clk, .nreset(!rst), .mem_req, .mem_write, .mem_line, .mem_blk, .mem_size, .mem_addr, .mem_wdata, .mem_fc, .mem_ack, .mem_burst, .mem_berr, .mem_rdata, .snoop_stb(), .snoop_addr(), .hold(1'b0), .tea_req(1'b0), .ext_rdata('0),
		.mem_lreq, .mem_wv, .mem_lroom, .mem_lno, .lq_busy, .xfer_v(), .xfer_rd(), .xfer_addr(), .xfer_fc(), .ev, .ev_rd, .ev_err, .ev_addr, .ev_data, .ev_be, .ev_fc());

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
				n_ld++;
				for (int i = 0; i < nb(o); i++) begin            // (a byte that the unit has written over since the access began, or in a line that was on its way then: the old one will do too)
					automatic logic [AW-1:0] a = o.ea + AW'(i); automatic logic [7:0] g = u_old[a >> 2][8*(3 - a % 4) +: 8];
					want[8*(15-i) +: 8] = EXT && MAP && a_unit(a) && u_x[a >> 2] >= tf[cp % M] && got_w[8*(15 - i - (o.wide == 2'd0 ? 4 - nb(o) : 0)) +: 8] === g ? g : gold[a];
				end
				if (o.wide == 2'd0) want = {o.size == SZ_B ? {24'd0, want[127:120]} : o.size == SZ_W ? {{16{o.sxw && want[127]}}, want[127:112]} : want[127:96], 96'd0};
				for (int i = 0; i < (o.wide == 2'd0 ? 4 : nb(o)); i++) if (got_w[8*(15-i) +: 8] !== want[8*(15-i) +: 8]) begin
					$display("load %0d bytes at %05x: %032x, must be %032x, hold %b part %b", nb(o), o.ea, got_w, want, sw_.hold, sw_.part); fail("a load has wrong data");
				end
				for (int i = 0; i < nb(o); i++) if (!a_cach(o.ea + AW'(i))) qe.push_back({1'b1, o.ea + AW'(i), gold[o.ea + AW'(i)]});
			end
			if (o.wr) begin
				n_st++;
				if (st_code != (code_(26'(full(o.ea) >> 6)) || code_(26'(full(o.ea + AW'(nb(o) - 1)) >> 6)))) begin $display("%0d bytes at %05x, code %b, hold %b", nb(o), o.ea, st_code, sw_.hold); fail("a store into code is not told, or one into data is"); end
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
		if (kill && redir && !brk) begin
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
		if (ev && !ev_err) for (int i = 0; i < 4; i++) if (ev_be[3-i]) begin
			automatic logic [AW-1:0] a = dev_(ev_addr) ? {6'h0F, ev_addr[11:2], 2'(i)} : {ev_addr[AW-1:2], 2'(i)};
			if (nq.size() != 0 && n_dev == nq[0] && !ev_rd && !a_cb(a)) begin
				for (int b = 0; b < 1 << (AW - 2); b++) if (b >> 10 != 15 && !a_unit(AW'(4 * b)) && mp.mem[b] !== sq[0][b]) begin $display("store at %05x: memory at %05x has %08x, not yet %08x", a, 4 * b, mp.mem[b], sq[0][b]); fail("a unit gets its registers before memory is up to date"); end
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
		if (mp.bad != 0) fail("the handshake of the memory port");
	end

	//---------------------------------------------------------------- what must have been met
	localparam int NC = 42, NB = 33;                  // (from NB on with blocks only)
	logic rst_q = 1'b1;
	int cov [NC] = '{default: 0};
	string cname [NC] = '{"both lines in one pass", "a load over a 16 KB border in two passes", "port B taken from a load by a fill", "a pair of a fill waits while a store wants the port", "a store with holes", "a store without a byte",
		"a wide store's data comes when its entry is the first", "a wide load meets that entry", "a 16-byte store waits for port A", "a 16-byte store to the bus waits for the RAMs", "a second pass takes lanes from the hold register", "a protected second line", "a 16-byte store over a line's end",
		"a load in DC1 needs bytes of a wide store in the clock in which that enters the buffer", "... in the next clock, and takes them from the RAM",
		"a reset with a full store buffer", "a reset as a wide store's data comes", "a reset with the first line's pass done", "a reset in a fill", "CPUSH or CINV waits for a full store buffer", "... begins in a fill",
		"a push cut by an interrupt", "a load over two lines cut off by a branch", "a unit writes into a line that is here", "... that is on its way",
		"a load takes its halves from two stores in the buffer", "... one of them from the store in WB", "... one from the data RAMs", "... and an older store has that half too",
		"a store over two lines without a pass of its own for the second", "... a load of that line while it is on its way to the buffer", "... and never issued again, for an interrupt came",
		"a load of 16 bytes waits for a store in the buffer that has them all",
		"a job of 1 block from the store buffer", "... of 2", "... of 3", "... of 4", "a block of two stores of 8 bytes", "a job that the memory refuses", "a job begins while the next store is not here yet", "a wide store with holes does not go as a block", "a reset in a job"};
	int jn = 0;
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
			if (s2.v && !kill && o2_.rd && dut.pair && dut.conf0 && !dut.lost) begin
				if (dut.fw_all && !dut.qh4 && !dut.ql4) cov[25]++;
				if (dut.fw_all && (dut.qh4 ^ dut.ql4)) cov[26]++;
				if (!dut.fw_all) cov[27]++;
				if ($countones(dut.ch) > 1 || $countones(dut.cl) > 1 || (dut.qh4 && dut.ch != '0)) cov[28]++;
			end
			if (commit && ow.wr && dut.mw.xline && dut.hx) cov[29]++;
			if (s2.v && !kill && dut.px) cov[30]++;
			cov[31] = n_dropx;
			for (int i = 0; i < SB_N; i++) if (d1_v && o1.rd && o1.wide[1] && dut.sbv[i] && dut.os[i].all) cov[32]++;
			if (dut.jon && mem_lroom) jn++;
			if (w_end && dut.jon) begin if (jn inside {[1:4]}) cov[32 + jn]++; jn = 0; end
			if (dut.jon && dut.pop && !dut.sb[dut.sr].dbl && dut.sb[dut.sr].a.o[3]) cov[37]++;
			if (dut.jon && mem_lno) cov[38]++;
			if (dut.jon && mem_lroom && dut.l_1 && dut.push) cov[39]++;
			if (dut.pop && !dut.jon && dut.sb[dut.sr].dbl && dut.shol[dut.sr] && !dut.sb[dut.sr].loc && dut.sb[dut.sr].a.ln[17:14] != 4'd11) cov[40]++;
			if (dut.ks == 3'd1 && cm_on && dut.filling) cov[20]++;
			if (kill && brk && ((s2.v && dut.m2.xline && op[s2.n % M].rd) || (s3.v && dut.m3.xline && op[s3.n % M].rd))) cov[22]++;
			if (s1.v && s1.part) begin if (d1.wide[1]) off16[d1.ea[5:0]] = 1'b1; if (d1.wide[0]) off8[d1.ea[5:0]] = 1'b1; end
		end
		always @(posedge clk) begin
			if (rst && !rst_q) begin
				if (32'(dut.scnt) == SB_N) cov[15]++;
				if (dut.late) cov[16]++;
				if (dut.part_ok && cp != ngen) cov[17]++;
				if (dut.filling) cov[18]++;
				if (dut.jon) cov[41]++;
				jn = 0;
			end
			rst_q <= rst;
		end
		if (EXT && MAP) begin : g_u
			always @(negedge clk) if (!rst && |dut.dp) begin if (dut.filling && |(dut.dp & dut.vic)) cov[24]++; else cov[23]++; end
		end
	end endgenerate

	// the unit: a long word at a time, the same one not soon again
	always @(posedge clk) begin
		ext_stb <= 1'b0;
		for (int i = 0; i < 4; i++) if (uf[i]) begin        // loads take what is there of the line on its way until its end.  No program can know of the write so soon: a register is read behind the fill, an interrupt takes longer
			if (dut.filling && dut.fl_ln[17:6] == ufl) u_x[{ufl, 2'd3, 2'(i)}] = $time + 80; else uf[i] = 1'b0;
		end
		if (EXT && MAP && !nocm && !rst && ngen > n_dir && !ext_stb && rnd(dut.filling && dut.fl_ln[17:14] == 4'd9 ? 20 : 60) == 0) begin
			automatic logic [AW-1:0] a = {4'd9, rnd(3) == 0 ? 8'hFF : 8'(rnd(3)), 2'd3, 4'(4 * rnd(4))}; automatic logic [31:0] d = $urandom;
			if (dut.filling && dut.fl_ln[17:14] == 4'd9) a[13:6] = dut.fl_ln[13:6];      // (the line that is on its way)
			if ($time - u_t[a >> 2] > 30000) begin
				u_old[a >> 2] = mp.mem[a >> 2]; u_t[a >> 2] = $time; u_x[a >> 2] = $time + 80; mp.mem[a >> 2] = d; n_unit++;
				if (dut.filling && dut.fl_ln[17:6] == 12'(a >> 6)) begin uf[a[3:2]] = 1'b1; ufl = 12'(a >> 6); end
				for (int b = 0; b < 4; b++) gold[a + AW'(b)] = d[8*(3-b) +: 8];
				ext_stb <= 1'b1; ext_ln <= 16'(a >> 6);
			end
		end
	end

	// every output of the cache and of the bus at every clock, in one number: two versions that do the same have the same one
	logic [63:0] sig_ = '0;
	always @(negedge clk) if (!rst) sig_ <= {sig_[62:0], sig_[63] ^ sig_[3] ^ sig_[17]} ^ {mem_req, mem_write, mem_line, mem_lreq, mem_wv, mem_blk, mem_size, mem_addr} ^ {mem_wdata, 13'd0, go, part_next, solo, mnt, rdy, ex_slow, ex_flt, ld_ex, ld_wb, dw_pend, dw_v, dr_v, dr_fill, dw_ln, 5'd0} ^ {32'd0, ex_slow || !sx.v || !fx || ox.wr || f1 || f2 ? 32'd0 : ld_q};
	//---------------------------------------------------------------- the run
	int idle = 0, cpq = 0, nxt = 0;
	always @(posedge clk) begin idle <= cp != cpq || rst || pausing || cm_on ? 0 : idle + 1; cpq <= cp; if (idle > 20000) fail("nothing happens"); end
	task automatic settle();                           // everything to memory, and compare
		while (cp != ngen) @(posedge clk);
		pausing <= 1'b1;
		repeat (4) @(posedge clk);
		flush <= 1'b1;
		for (int i = 0; !flushed; i++) begin @(posedge clk); if (i > 200000) fail("the flush does not end"); end
		flush <= 1'b0;
		while (dw_busy || lq_busy) @(posedge clk);
		repeat (4) @(posedge clk);
		for (int a = 0; a < 1 << AW; a++) if (gold[a] !== mp.mem[a >> 2][8*(3 - a % 4) +: 8]) begin $display("at %05x: %02x, must be %02x", a, mp.mem[a >> 2][8*(3 - a % 4) +: 8], gold[a]); fail("memory is wrong"); end
		if (qe.size() != 0) fail("bytes that never came on the bus");
		pausing <= 1'b0;
	endtask
	task automatic gen(input int n);
		for (int i = 0; i < n; i++) begin
			while (ngen - cp >= 8) @(posedge clk);
			op[ngen % M] = random(); ngen = ngen + 1;
		end
	endtask
	// quiet for four clocks: what was issued again and cut off by an interrupt may still write, a victim, or (xrun) all that is dirty for a store into a unit's register
	task automatic quiet_bus(); for (int q = 0; q < 4; q++) begin if (dw_pend || dw_busy || lq_busy || dut.xrun || !rdy) q = -1; @(posedge clk); end endtask
	task automatic same_mem(input int lo, hi, input string s);
		for (int a = lo; a < hi; a++) if (gold[a] !== mp.mem[a >> 2][8*(3 - a % 4) +: 8]) begin $display("at %05x: %02x, must be %02x", a, mp.mem[a >> 2][8*(3 - a % 4) +: 8], gold[a]); fail(s); end
	endtask
	task automatic new_mem(input int a);                 // a device has written this long word
		mp.mem[a >> 2] = $urandom;
		for (int b = 0; b < 4; b++) gold[(a & ~3) + b] = mp.mem[a >> 2][8*(3-b) +: 8];
	endtask
	// one CPUSH or CINV, as ap68080_units.sv does it: behind everything older, when the store buffer is empty
	task automatic cmop(input dcop_t k, input logic [AW-1:0] a, output bit cut);
		int t;
		bit full;
		full = 1'b0;
		for (t = 0; cp != ngen || !go || kill || dw_pend; t++) begin full |= 32'(dut.scnt) == SB_N; @(posedge clk); if (t > 100000) fail("a CPUSH or CINV waits for ever"); end
		if (full) cov[19]++;
		cm_on <= 1'b1; cm <= 1'b1; cm_op <= k; cm_addr <= 28'(a >> 4); cm_int <= 1'b0;
		@(posedge clk); cm <= 1'b0;
		t = 0;
		do begin @(posedge clk); if (k.page && rnd(200) == 0) cm_int <= 1'b1; if (t++ > 400000) fail("a CPUSH or CINV does not end"); end while (!rdy || dw_pend);
		cut = cm_cut; n_cm++; if (cut) cov[21]++;
		cm_on <= 1'b0; cm_int <= 1'b0;
	endtask
	logic [31:0] was [1 << AW-2];
	task automatic event_();
		dcop_t k; logic [AW-1:0] a; bit cut, ever, still_; int lo, hi, x;
		x = rnd(100); ever = 1'b0; cut = 1'b1;
		a = near_; if (rnd(3) == 0) a += AW'(64); if (rnd(6) == 0) a[AW-1:12] = (AW-12)'(rnd(64)); a[3:0] = '0;
		if (x < 15) begin                                                       // a reset
			storm = 1'b1; gen(8 + rnd(8)); storm = 1'b0; x = rnd(4);
			for (int i = 0; i < 300 && (x == 1 && 32'(dut.scnt) != SB_N || x == 2 && !dut.late || x == 3 && !dw_v); i++) @(posedge clk);
			repeat (rnd(2) * rnd(20)) @(posedge clk);
			rst <= 1'b1; n_rst++; repeat (16 + rnd(3)) @(posedge clk);      // (doc/INTERFACES.md: 16 at least)
			for (int b = 0; b < 1 << AW; b++) gold[b] = mp.mem[b >> 2][8*(3 - b % 4) +: 8];
			qe.delete(); qb.delete(); nq.delete(); sq.delete(); dma_v = 1'b0;
			rst <= 1'b0; @(posedge clk);
			return;
		end
		k = '{all: x >= 97, page: x >= 90, push: rnd(4) != 0, vic: 1'b0, keep: 1'b0};
		lo = k.all ? 0 : k.page ? int'(a >> 12) << 12 : int'(a >> 6) << 6; hi = k.all ? 1 << AW : k.page ? lo + 4096 : lo + 64;
		if (k.push) begin
			while (cut) begin cmop(k, a, cut); if (cut) begin ever = 1'b1; gen(rnd(12)); end end
			if (ever || rnd(2) == 0) return;                                    // (the next accesses come at once)
			quiet_bus(); same_mem(lo, hi, "a CPUSH has not written everything");
			for (int b = lo; b < hi; b += 4) if (a_cach(AW'(b)) && !a_unit(AW'(b)) && !(dma_v && b >> 4 == int'(dma_b)) && rnd(2) == 0 && !(err && b >> 2 == int'(bad_a) >> 2)) new_mem(b);
			if (!k.page && !err && !dma_v && a[17:14] < 4'd8 && rnd(2) == 0) begin      // the block belongs to a device for a while
				dma_v = 1'b1; dma_b = (AW-4)'(a >> 4); n_dma++;
				gen(rnd(20)); while (nq.size() != 0) @(posedge clk); for (int b = 0; b < 16; b += 4) new_mem(int'(a) + b); gen(60 + rnd(100));
				if (!dma_v) return;
				k.push = rnd(2) == 0; cmop(k, a, cut); quiet_bus(); same_mem(int'(a), int'(a) + 16, "a device's block was written over"); dma_v = 1'b0;
			end
		end
		else begin                                                              // what is dirty is dropped: of a line the 16 bytes only
			still_ = rnd(2) == 0;
			for (int t = 0; cp != ngen; t++) begin @(posedge clk); if (t > 100000) fail("nothing ends"); end
			if (still_) quiet_bus();
			for (int b = 0; b < 1 << AW-2; b++) was[b] = mp.mem[b];
			cmop(k, a, cut); quiet_bus();
			for (int b = 0; b < 1 << AW; b++) if ((k.page ? b >= lo && b < hi : b >= int'(a) && b < int'(a) + 16) && !a_unit(AW'(b))) begin
				if (still_ && a_cb(AW'(b)) && mp.mem[b >> 2] !== was[b >> 2]) begin $display("at %05x: %08x, was %08x", b, mp.mem[b >> 2], was[b >> 2]); fail("a CINV has written"); end
				gold[b] = mp.mem[b >> 2][8*(3 - b % 4) +: 8];
			end
			if (!k.page) same_mem(lo, hi, "a CINV of 16 bytes has lost the others of the line");
		end
	endtask
	initial begin
		if (!$value$plusargs("n=%d", n_rand)) n_rand = 40000;
		if (!$value$plusargs("seed=%d", seed)) seed = 1;
		err = $test$plusargs("err") != 0; dir = $test$plusargs("dir") != 0; cover_ = $test$plusargs("cover") != 0; nocm = $test$plusargs("nocm") != 0;
		#1 void'($urandom(seed));
		for (int a = 0; a < 1 << AW-2; a++) u_t[a] = -1000000;
		for (int a = 0; a < 1 << (AW - 2); a++) begin mp.mem[a] = $urandom; for (int b = 0; b < 4; b++) gold[4 * a + b] = mp.mem[a][8*(3-b) +: 8]; end
		n_dir = KINDS * 64 * STEPS; if (dir) n_rand = 0;
		total = n_dir + n_rand;
		repeat (5) @(posedge clk);
		rst <= 1'b0;
		while (ngen < total) begin
			if (ngen - cp < 8) begin
				op[ngen % M] = ngen < n_dir ? directed(ngen) : random();
				ngen = ngen + 1;
				if (ngen > n_dir && !nocm && rnd(25) == 0) event_();
				if (ngen == n_dir || (ngen > n_dir && ngen >= nxt)) begin
					nxt = ngen + 4096;
					settle();
					de <= rnd(4) != 0;
					if (err) begin bad_a = {4'(rnd(10)), 8'(rnd(3) - 1), 6'(rnd(64))}; if (a_reg(bad_a)) bad_a[17:14] = 4'd2; mp.berr_on = 1'b1; mp.berr_a = 32'(bad_a); end
				end
			end
			else @(posedge clk);
		end
		settle();
		if (LSW == 16) for (int i = 0; i < NC; i++) $display("%7d  %s", cov[i], cname[i]);
		if (LSW == 16) $display("offsets seen in a second pass: 16 bytes %016x, 8 bytes %016x", off16, off8);
		if (cover_ && LSW == 16) begin
			for (int i = 0; i < NC; i++) if (cov[i] == 0 && !(i inside {0, 29, 30, 31} && !TWO_LN) && !(i inside {23, 24} && !(EXT && MAP)) && !(i inside {[15:24], 41} && nocm) && !(i >= NB && !(BLOCK && LWB)) && !(i == 38 && mp.lno_n == 0)) fail({"never met: ", cname[i]});
			if (off16[63:49] != '1 || off8[63:57] != '1) fail("offsets that no second pass has had");
		end
		if (!nocm) $display("%0d CPUSH and CINV, %0d resets, %0d blocks written by a device, %0d long words by the unit", n_cm, n_rst, n_dma, n_unit);
		$display("PASS tb_dcw: %0d loads, %0d stores, %0d faults, %0d bytes in order on the bus, %0d times everything in front of a register, %0d clocks, sum %016x", n_ld, n_st, n_flt, n_dev, n_reg, $time / 10, sig_);
		$finish;
	end
endmodule
`default_nettype wire
