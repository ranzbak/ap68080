// SPDX-License-Identifier: GPL-2.0-or-later
// The adversary of EXT_MAP (T086, by its critic): random code, no rules for its registers; the real units' reach; memory and cache compared with a shadow of what has committed.
// As tb_h01crit, but with the screen unit's own registers and raster (EAGA, rtl/eaga of MinimigAGA_TC64) in place of a model of them, a driver and resets.
// LIB=<its rtl/eaga> tb/run_unit.sh h01real [+first=<n>] [+seeds=<n>] [+ln=<clocks a line>] [+case=1..13: a finding, the seed moves its timing] [NAME=value ...]; tb/run_h01crit.sh: all of it
`default_nettype none
module tb_h01real #(parameter int PIPES = 2, parameter bit SCREEN = 1, parameter bit MAP = 1, parameter bit SOUND = 0, LONG = 0, B2B = 0, LWB = 0, parameter int IDLE = 10);
	localparam int AW = 21, NB = 18, NL = 60;
	logic [15:0] blk [NB];
	initial blk = '{16'h1100, 16'h1101, 16'h1105, 16'h1106, 16'h1145, 16'h1146, 16'h1109, 16'h110A, 16'h110B, 16'h110E, 16'h5105, 16'h2005, 16'h4005, 16'h4009, 16'h4000, 16'h4045, 16'h1180, 16'h5106};
	function automatic logic [AW-1:0] ph(input logic [31:0] ad);
		logic [4:0] s;
		s = 5'd31;
		if (ad[31:16] == 0) s = 5'd30;
		else for (int i = 0; i < NB; i++) if (ad[31:16] == blk[i]) s = 5'(i);
		ph = {s, ad[15:0]};
	endfunction
	logic clk = 1'b0, rst_n = 1'b0;
	always #5 clk = !clk;
	logic [3:0] mem_blk; logic mem_lreq, mem_lroom, mem_lno, mem_wv, lq_busy;
	logic mem_req, mem_write, mem_line, mem_ack, mem_burst, mem_berr, halted, xfer_v, xfer_rd, ev, ev_rd, ev_err, hold;
	logic [1:0] mem_size; logic [2:0] mem_fc, xfer_fc, ev_fc; logic [3:0] ev_be;
	logic [31:0] mem_addr, mem_wdata, mem_rdata, xfer_addr, ev_addr, ev_data, dpc;
	logic ext_stb = 1'b0, ext_busy, mgb = 1'b0; logic [31:0] ext_addr = '0; logic irq = 1'b0;
	logic snd_req = 1'b0, snd_ok; logic [31:6] snd_ln = '0; logic [6:0] sn = '0; logic sall = 1'b0, son = 1'b0, held = 1'b0;
	ap68080 #(.PIPES(PIPES), .EXT_WRITER(1'b1), .EXT_SCREEN(SCREEN), .EXT_MAP(MAP), .EXT_SOUND(SOUND), .LONG_LINE(LONG), .STORE_B2B(B2B), .LINE_WB(LWB), .EXT_IDLE(IDLE)) dut (.clk, .rst_n, .rst_req(1'b0), .rst_ack(), .mem_req, .mem_write, .mem_instr(), .mem_size, .mem_line, .mem_blk, .mem_addr, .mem_wdata, .mem_fc, .mem_cach(),
		.mem_ack, .mem_burst, .mem_rdata, .mem_berr, .mem_lreq, .mem_lroom, .mem_lno, .mem_wv, .z2ram_ena(1'b0), .z3ram_base0(5'b01000), .z3ram_ena0(1'b1), .z3ram_blk(16'h0022), .z3ram_base2(8'h20),
		.z3ram_ena2(1'b1), .ichip_ena(1'b1), .chip8m(1'b0), .slow_cfg(2'd0), .z3ram_rtg(1'b1), .snoop_stb(1'b0), .snoop_addr(32'd0), .ext_stb, .ext_addr(ext_addr[21:6]), .ext_busy, .ext_scr(escr), .ext_card(ext_addr[31:24] == 8'h40), .scr_n({en[6:1], eall ? ehold : en[0]}), .scr_all(eall), .snd_req, .snd_ln, .snd_ok, .ipl_n(irq ? 3'b011 : 3'b111), .ipl_v20(1'b0),
		.cacr_out(), .vbr_out(), .nresetout(nrst), .cache_maint(), .debug_halted(halted), .debug_pc(dpc), .debug_fe());
	logic [31:0] rdata;
	mem_port_model #(.AW(20), .EXT(1)) mp (.clk, .nreset(rst_n), .mem_req, .mem_write, .mem_line, .mem_blk, .mem_size, .mem_addr, .mem_wdata, .mem_fc, .mem_ack, .mem_burst, .mem_berr, .mem_lreq, .mem_lroom, .mem_lno, .mem_wv, .lq_busy, .mem_rdata,
		.snoop_stb(), .snoop_addr(), .hold, .tea_req(1'b0), .ext_rdata(rdata), .xfer_v, .xfer_rd, .xfer_addr, .xfer_fc, .ev, .ev_rd, .ev_err, .ev_addr, .ev_data, .ev_be, .ev_fc);

	int now = 0, errors = 0, seed, seeds, first, nops, verbose = 0;
	logic [7:0] m [1 << AW];           // memory
	logic [7:0] sh [1 << AW];          // every store that has committed, and the unit's
	logic [31:0] hl [NL];              // hot lines
	logic        hw_ [NL];             // the unit may write its bytes 8 to 15 (the CPU never does)
	int n_mark = 0, n_job = 0, n_cont = 0, n_ew = 0, n_ck = 0, n_arm = 0, n_ovl = 0, n_push = 0, n_pushall = 0, n_asy = 0, n_loc = 0, n_wt = 0, n_irq = 0, n_flip = 0, n_cop = 0, n_cprel = 0, n_x2 = 0, n_snd = 0, n_ckl = 0, n_dirty = 0, n_lapse = 0, longest = 0, xr = 0;
	task automatic fail(input string s);
		errors++; if (errors < 12) $display("FAIL h01real seed %0d clock %0d pc %08x: %s", seed, now, dpc, s);
	endtask

	//---------------------------------------------------------------- shadow
	wire logic dpush = dut.backend.dcache.push;
	logic [31:0] pea [8]; always_comb for (int l = 0; l < 8; l++) pea[l] = {dut.backend.dcache.push_e.a.ln, l < 4 ? dut.backend.dcache.push_e.a.ie : dut.backend.dcache.push_e.a.io, 3'(l)};
	typedef logic [NL*64-1:0][7:0] snap_t;
	snap_t sq [$];                      // at each committed start or picture store: the hot lines, as every older store has left them
	typedef struct { logic [31:0] ad; int kind; } tag_t;    // kind 1 start, 2 screen
	tag_t  st [$];
	function automatic snap_t take();
		for (int i = 0; i < NL; i++) for (int b = 0; b < 64; b++) take[i*64+b] = sh[ph(hl[i] + 32'(b))];
	endfunction

	//---------------------------------------------------------------- the 3D unit
	logic [31:0] R [16];
	typedef struct { logic [31:0] lo, hi; } rng_t;     // hi: behind the last byte
	logic        wjob = 1'b0, wcont, run = 1'b0; int wlen;
	logic [31:0] dacc = '0, zacc = '0;
	rng_t        arm [3];               // tex, z, d of the job that runs
	rng_t        warm [3];              // ... that waits
	logic [31:0] wlist [$];
	int          jgap = 0, jend = 0;
	wire dev  = xfer_addr[31:12] == 20'h00DFF;
	wire d3   = dev && xfer_addr[11:8] == 4'd2;
	wire go_w = d3 && !xfer_rd && xfer_addr[7:2] == 6'(8'h5C >> 2);
	int blk_n = 0; always_ff @(posedge clk) if (!rst_n) blk_n <= 0; else if (xfer_v && dev && !xfer_rd && xfer_addr[11:2] == 10'(12'h180 >> 2)) blk_n <= blk_n + 1;
	logic pv = 1'b0; logic [31:0] pa, pd; logic [3:0] pb; int pn;
	assign hold = xfer_v && ((pv && (!dev || go_w)) || (d3 && !xfer_rd && wjob) || (dcase == 12 && dev && !xfer_rd && xfer_addr[11:2] == 10'(12'h180 >> 2) && blk_n < 3000));
	assign ext_busy = mgb || ehold;
	assign rdata = dev ? {15'd0, wjob || run, 16'd0} : {m[ph({xfer_addr[31:2], 2'b00})], m[ph({xfer_addr[31:2], 2'b01})], m[ph({xfer_addr[31:2], 2'b10})], m[ph({xfer_addr[31:2], 2'b11})]};
	function automatic int tbytes(input logic [31:0] r);
		int s, t;
		case (r[18:16]) 5: s = 32; 6: s = 64; 7: s = 128; 0: s = 256; 1: s = 512; 2: s = 1024; 3: s = 2048; default: s = 4096; endcase
		if (r[19] && r[18:16] > 4) s = 1024;       // (a level of 1024 under a small top)
		t = 0; while (s >= 32) begin t += s * s / 2; s /= 2; end
		return t;
	endfunction
	function automatic logic inr(input rng_t r, input logic [31:0] ad);
		return ad >= r.lo && ad < r.hi;
	endfunction
	function automatic logic board(input logic [31:0] ad);
		return ad[31:28] == 1 || ad[31:28] == 5 || ad[31:24] == 8'h20 || ad[31:24] == 8'h40;
	endfunction
	// a range of n steps from ad
	function automatic rng_t steps(input logic [31:0] ad, input int n, input int s, input int w);
		logic signed [33:0] a0, a1;
		a0 = {2'b00, ad}; a1 = a0 + 34'(n - 1) * 34'(s);
		if (n == 0) begin steps.lo = 0; steps.hi = 0; return steps; end
		if (a1 < a0) begin logic signed [33:0] t; t = a0; a0 = a1; a1 = t; end
		if (a0 < 0) a0 = 0;
		steps.lo = 32'(a0); steps.hi = a1 + w > 34'hFFFFFFFF ? 32'hFFFFFFFF : 32'(a1 + w);
	endfunction
	string why [4] = '{"texture", "depth", "target", "picture"};
	int sqt [$]; int snapt = 0, cst = 0;
	typedef struct { int t; logic [31:0] a; logic [7:0] v; } rec_t; rec_t rec [$];
	function automatic logic later(input logic [31:0] a, input logic [7:0] v); later = 1'b0; foreach (rec[i]) if (rec[i].a == a && rec[i].v == v && rec[i].t >= cst) later = 1'b1; endfunction
	task automatic check_start(input snap_t s, input rng_t r, input int w);
		for (int i = 0; i < NL; i++) if (r.hi > hl[i] && r.lo < hl[i] + 64 && board(hl[i])) for (int b = 0; b < 64; b++) if (inr(r, hl[i] + 32'(b))) begin
			logic [7:0] v; v = m[ph(hl[i] + 32'(b))]; n_ck++;
			if (w == 3 && pv && pa[31:2] == (hl[i] + 32'(b)) >> 2 && pb[3 - b % 4]) v = pd[8 * (3 - b % 4) +: 8];
			if (v != s[i*64+b] && v != sh[ph(hl[i] + 32'(b))] && !(w == 3 && later(32'(ph(hl[i] + 32'(b))), v))) begin fail($sformatf("%s %08x..%08x begins, memory at %08x is %02x, stored was %02x, now %02x", why[w], r.lo, r.hi, hl[i] + 32'(b), v, s[i*64+b], sh[ph(hl[i] + 32'(b))])); return; end
		end
	endtask
	task automatic popst(input logic [31:0] ad, input int kind, output snap_t s);
		if (st.size() == 0) begin fail("bench: a store that nobody has seen"); return; end
		if (st[0].ad != ad || st[0].kind != kind) fail($sformatf("bench: order %08x %0d, %08x %0d", st[0].ad, st[0].kind, ad, kind));
		s = sq.pop_front(); snapt = sqt.pop_front(); void'(st.pop_front());
	endtask

	//---------------------------------------------------------------- the screen (S05's registers, the length of H01)
	logic [15:0] smode = '0, smod = '0, ah = '0; logic [31:0] sptr = '0; logic half = 1'b0, cop = 1'b0, exempt = 1'b0;
	// case 10.  +cw=<k>: what the Copper writes: 0 the modulo, 1 a mode of another length, 2 a mode, and the CPU's own was 0, 3 an address, 4 the mode 0 (+cper: off and on), 5 the mode 0, and the CPU's store is a mode without a size, which counts only with the screen on.  +cper=<n>: a new modulo every n clocks from then on (case 13: always).
	// +fd=<n>: the flip and what follows it are in fast RAM, changed lines all, and begin n words behind the start of one: the fetch stops the CPU, as the sound's question does.  +fg=<n>: n words behind the flip a jump into the next such line.  +free: no write is on the bus then; +pre: the CPU has made the same flip before, so there is no push;
	// +chg=<n>: ... and has changed n lines elsewhere since
	int cw = 0, cper = 0, fd = -1, fg = -1, chg = 0; logic [15:0] cmo = '0; logic free = 1'b0, pre = 1'b0; initial begin free = $test$plusargs("free") != 0; pre = $test$plusargs("pre") != 0; end
	initial begin void'($value$plusargs("cw=%d", cw)); void'($value$plusargs("cper=%d", cper)); void'($value$plusargs("fd=%d", fd)); void'($value$plusargs("fg=%d", fg)); void'($value$plusargs("chg=%d", chg)); end
	int slate = 0, sbusy = 0, since = 0, ctrig = 0, cwait = 0, ci = -1; int slen = 0;
	rng_t pic;
	int lim = 6000000; initial void'($value$plusargs("lim=%d", lim));
	int irqp = 0, dfill = 100; initial begin void'($value$plusargs("irqp=%d", irqp)); void'($value$plusargs("fill=%d", dfill)); end
	int dcase = 0, dnop = 0, dkept = 0; initial begin void'($value$plusargs("case=%d", dcase)); void'($value$plusargs("nop=%d", dnop)); void'($value$plusargs("kept=%d", dkept)); end
	logic gate = 1'b0; initial gate = $test$plusargs("gate") != 0;            // the words of eaga.md: eaga_all only while eaga_hold
	logic fastlen = 1'b0; initial fastlen = $test$plusargs("fastlen") != 0;      // the length is known at once, and eaga_all never rises for it
	function automatic logic listed(input logic [15:0] v);
		listed = v[15:8] >= 1 && v[15:8] <= 21 && v[7:0] inside {[1:6], [8:11], 14};
	endfunction
	function automatic int plen(input logic [15:0] mo, input logic [15:0] md);
		plen = md[15] ? 65536 * 3 : (int'(mo[12:8]) * 16381 + int'(mo[3:0]) * 9000 + int'(md[1:0]) * 65536) % 400000 + 1000;
	endfunction
	task automatic swr(input logic [7:0] a, input logic [15:0] v, input logic cpu);
		case (a)
			8'hEC: begin ah = v; half = 1'b1; cop = !cpu; end
			8'hEE: begin sptr = {ah, v}; half = 1'b0; if (!cpu) cop = 1'b1; end
			8'hE6: begin if (v != smod) slate = $urandom_range(12, 1); smod = v; if (!cpu) cop = 1'b1; end
			8'hF4: begin if (v != smode) slate = $urandom_range(12, 1); smode = v; if (!cpu) cop = 1'b1; end
			default: ;
		endcase
	endtask
	task automatic picture();
		pic.lo = 0; pic.hi = 0;
		if (listed(smode) && board(sptr) && sptr[31:24] != 8'h40) begin pic.lo = smod[15] ? (sptr < 32'd131072 ? 0 : sptr - 131072) : sptr; pic.hi = sptr + 32'(plen(smode, smod)); end
	endtask
	logic nrst, prog_n = 0, p_we = 0, t_tgl = 0, dwe = 0, takepic = 0; logic [5:1] p_a = 0, t_a = 0; logic [15:0] p_d = 0, t_d = 0, dd_ = 0; logic [7:1] da = 0; logic [11:0] line = 0;
	wire [23:1] dstart; wire [15:1] stride; wire fmt32; wire [4:0] size, cur; wire [11:0] vt, va, width; wire [6:0] en; wire eall, escr, ehold, euse; wire [31:0] eadr; wire [2:0] efmt; wire [15:0] emod;
	eaga_regs regs (.clk, .reset_n(rst_n), .we(dwe), .a(da), .d(dd_), .start(dstart), .sbase(), .stride, .words(), .split(), .fmt32);
	eaga_raster ras (.clk, .reset_n(rst_n), .we(dwe && da[7:5] == 3'b011), .a(da[4:1]), .d(dd_), .q(), .size, .vbl(1'b0), .cur, .pw(), .width, .twice(), .line(), .vt, .va,
		.on(), .disp(), .hs(), .vs(), .hblank(), .vblank(), .frame_n(), .irq());
	eaga_prog prog (.clk, .reset_n(rst_n), .prog_n, .p_we, .p_a, .p_d, .p_ra(6'd0), .p_hold(1'b0), .q(), .t_tgl, .t_a, .t_d, .we(dwe), .a(da), .d(dd_), .start(dstart), .clut(1'b0), .f16(1'b1), .fmt32, .ena_mm(1'b0),
		.cur, .line, .vt, .va, .width, .stride, .in_board(board(eadr) && eadr[31:24] != 8'h40), .in_card(eadr[31:24] == 8'h40), .addr(eadr), .use_addr(euse), .size, .fmt(efmt), .modulo(emod), .moving(), .scr(escr), .hold(ehold), .n(en), .all(eall),
		.ptr_we(), .ptr_y(), .ptr_d());
	typedef struct { logic [5:1] a; logic [15:0] d; int w; snap_t s; int t; } pev_t;
	logic [13:0] lastv = '0; logic [21:0] tw_; logic [22:0] dw_; pev_t pq [$]; logic [21:0] tq [$]; logic [22:0] dq [$]; int calm = 0, tgap = 0, lc = 0, fl = 0, LN = 1200, FR = 12, cc = 0, nc = 0, stuck = 0, maxstuck = 0, n_drv = 0, n_rst = 0, n_a0 = 0, n_hot = 0; snap_t cs;
	initial begin void'($value$plusargs("ln=%d", LN)); void'($value$plusargs("fr=%d", FR)); end
	function automatic int by(); by = efmt == 1 ? 1 : efmt == 4 ? 3 : efmt == 5 ? 4 : 2; endfunction
	int tnc = 0;
	task automatic noncpu(); exempt = 1'b1; nc = 0; cc = 0; tnc = now; endtask
	task automatic real_();
		longint l; nc++;
		prog_n <= rst_n && nrst; if (rst_n && prog_n && !nrst) begin noncpu(); n_rst++; end
		p_we <= 1'b0; dwe <= 1'b0; takepic <= 1'b0;
		if (rst_n) begin
			if (pq.size() != 0) begin pev_t e; e = pq.pop_front(); p_we <= 1'b1; p_a <= e.a; p_d <= e.d; if (e.w != 0) begin cs = e.s; cst = e.t; cc = 8; n_flip++; end
				if (e.a == 5'h17 && tnc + 60 < e.t) exempt = 1'b0; end                // (an address that the CPU has stored after the change: all of that picture is in memory)
			else if (tgap == 0 && tq.size() != 0) begin tw_ = tq.pop_front(); {t_a, t_d} <= tw_[20:0]; t_tgl <= !t_tgl; tgap = 48; noncpu(); n_cop++; if (verbose > 0) $display("%0d copper %h %h", now, tw_[20:16], tw_[15:0]); end
			else if (dq.size() != 0) begin dw_ = dq.pop_front(); {da, dd_} <= dw_; dwe <= 1'b1; noncpu(); n_drv++; end
			if (tgap != 0) tgap--;
			lc++; if (lc >= LN) begin lc = 0; fl++; line <= line + 12'd1; if (fl >= FR) begin fl = 0; takepic <= 1'b1; end end
		end
		// what is shown
		pic.lo = 0; pic.hi = 0;
		if (rst_n && euse && escr && efmt != 7 && board(eadr) && eadr[31:24] != 8'h40) begin
			if (size != 0) l = longint'(vt - va) * (longint'(width) * by() + longint'(signed'(emod))); else l = longint'(vt - va) * longint'({stride, 1'b0});
			if (size != 0 && emod[15]) begin longint q; q = longint'(eadr) + l; pic.lo = q < 0 ? 0 : 32'(q); pic.hi = eadr + 32'(width) * 4; if (l > 0) begin pic.lo = eadr; pic.hi = 32'(eadr + l); end end
			else begin pic.lo = eadr; pic.hi = 32'(longint'(eadr) + l + (size != 0 ? 0 : 0)); end
		end
		if (cc != 0) begin cc--; if (cc == 0 && !exempt) check_start(cs, pic, 3); end
		if (ehold && !eall) n_a0++;
		if (verbose > 0 && {eall, ehold, escr, en, dut.backend.dcache.wt, dut.backend.dcache.xok, dut.backend.dcache.xrun, exempt} != lastv) $display("%0d all %0d hold %0d scr %0d n %0d wt %0d xok %0d xrun %0d exempt %0d irq %0d pic %08x..%08x", now, eall, ehold, escr, en, dut.backend.dcache.wt, dut.backend.dcache.xok, dut.backend.dcache.xrun, exempt, irq, pic.lo, pic.hi);
		lastv = {eall, ehold, escr, en, dut.backend.dcache.wt, dut.backend.dcache.xok, dut.backend.dcache.xrun, exempt};
		stuck = exempt && pic.hi != 0 && !irq ? stuck + 1 : 0; if (stuck > maxstuck) maxstuck = stuck;
		if (stuck == 400000) fail("the picture has never been pushed");
	endtask
	task automatic stick();
		if (fastlen) begin slate = 0; sbusy = 0; sn <= 7'((plen(smode, smod) + 65535) / 65536); end
		if (slate != 0) begin slate = slate - 1; if (slate == 0) begin sbusy = dcase == 1 || dcase == 4 ? 600 : $urandom_range(3) == 0 ? $urandom_range(1100) : $urandom_range(20, 1); sn <= dcase == 1 || dcase == 4 ? 7'd0 : 7'($urandom); end end
		else if (sbusy != 0) begin sbusy = sbusy - 1; if (sbusy == 0) sn <= 7'((plen(smode, smod) + 65535) / 65536); end
		sall <= eall; if (0) sall <= (!gate || held) && (!listed(smode) || sbusy != 0 || cop || smod[15]);        // (no picture of the CPU's: high as well)
		son  <= listed(smode);
		held <= listed(smode) && (half || (board(sptr) && sptr[31:24] != 8'h40));
	endtask

	//---------------------------------------------------------------- the sound
	// +snda=<n>: one question only, n clocks behind the end of each push; +sndx=<k>: ... behind the k-th permission for a store of the screen's once the case has begun
	snap_t dummy; logic [7:0] was [64]; int sgap = 0, snda = -1, sac = -1; logic xr_ = 1'b0, xp_ = 1'b0; int sndx = 0, sxn = 1; initial void'($value$plusargs("sndx=%d", sndx)); initial void'($value$plusargs("snda=%d", snda));
	always_ff @(posedge clk) if (SOUND) begin
		xr_ <= dut.backend.dcache.xrun;
		xp_ <= dut.backend.dcache.g_ext.xp; if (m[ph(32'h5E08)] != 8'h55) sxn <= 1; else if (!xp_ && dut.backend.dcache.g_ext.xp) sxn <= sxn + 1;
		if (sndx > 0 ? !xp_ && dut.backend.dcache.g_ext.xp && m[ph(32'h5E08)] == 8'h55 && sxn == sndx : sndx == 0 && xr_ && !dut.backend.dcache.xrun) sac <= snda; else if (sndx < 0 && sh[ph(32'h5E08)] == 8'h55 && dut.backend.dcache.g_ext.g_map.q_v && dut.backend.dcache.g_ext.g_map.c_p[2] && !dut.backend.dcache.g_ext.g_map.sq) sac <= snda; else if (sac > 0) sac <= sac - 1;
		if (!rst_n) begin snd_req <= 1'b0; sgap <= 1000; end
		else if (snda >= 0 && !snd_req && !snd_ok && sac != 0) ;
		else if (snda < 0 && sgap != 0) sgap <= sgap - 1;
		else if (!snd_req && !snd_ok) begin
			int x; x = $urandom_range(NL - 1); sac <= -1;
			if (sndx < 0) for (int i = 0; i < NL; i++) for (int b = 16; b < 64; b += 16) if (m[ph(hl[i] + 32'(b))] != sh[ph(hl[i] + 32'(b))]) x = i;        // (a changed line stops the CPU)
			snd_req <= 1'b1; snd_ln <= hl[x][31:6];
			for (int i = 0; i < 64; i++) was[i] <= sh[ph(hl[x] + 32'(i))];
		end
		else if (snd_req && snd_ok && !lq_busy) begin
			snd_req <= 1'b0; sgap <= $urandom_range(3) == 0 ? $urandom_range(3000) : $urandom_range(100); n_snd <= n_snd + 1;
			for (int i = 0; i < 64; i++) begin
				logic [31:0] a; logic [7:0] v;
				a = {snd_ln, 6'(i)}; v = m[ph(a)];
				if (pv && a[31:2] == pa[31:2] && pb[3 - a[1:0]]) v = pd[8 * (3 - a[1:0]) +: 8];
				if (v != was[i] && v != sh[ph(a)]) begin fail($sformatf("the sound reads %02x at %08x, stored was %02x, now %02x", v, a, was[i], sh[ph(a)])); break; end
			end
		end
	end

	//---------------------------------------------------------------- memory, the units' work
	logic aimp = 1'b0; initial aimp = $test$plusargs("aim") != 0;
	int irqs = 0;
	logic rw = 1'b0; logic [3:0] rb; logic [31:0] ra_, rd_;
	task automatic regw(input logic [31:0] ad, input logic [15:0] v);       // a word of the 3D unit
		int i; i = int'(ad[5:2]);
		if (ad[7:0] < 8'h50 || ad[7:0] > 8'h8F) return;
		if (ad[1]) R[i][15:0] = v; else R[i][31:16] = v;
		if (ad[7:0] == 8'h5E) begin
			snap_t s;
			wjob = 1'b1; wlen = int'(v[10:0]); wcont = v[15]; n_job++; if (wcont) n_cont++;
			popst(32'h00DFF25E, 1, s);
			if (dcase == 3) $display("%0d the job begins, %0d pushes, %0d interrupts", now, n_push, n_irq);
			if (!wcont) begin zacc = R[6]; dacc = R[5]; end
			warm[0].lo = {R[4][31:4], 4'd0}; warm[0].hi = wlen == 0 ? warm[0].lo : warm[0].lo + 32'(tbytes(R[8]));
			warm[1] = steps(zacc, wlen, 2, 2); warm[2] = steps(dacc, wlen, 32'(signed'(R[9][15:0])), 4);
			for (int k = 0; k < 3; k++) check_start(s, warm[k], k);
			dacc = dacc + 32'(wlen) * 32'(signed'(R[9][15:0])); zacc = zacc + 32'(2 * wlen);
		end
	endtask
	always_ff @(posedge clk) begin
		if (rst_n) checks();
		now <= now + 1;
		ext_stb <= 1'b0;
		stick(); real_();
		mgb <= wjob || run;
		since <= since + 1;
		calm = !dut.backend.dcache.xrun && !eall && !irq ? calm + 1 : 0;       // (a push that an interrupt or a walk holds up begins within 60 clocks)
		if (exempt && nc > 60 && calm > 60) exempt = 1'b0;
		if (exempt && nc > 60 && dut.backend.dcache.xok && dut.backend.dcache.wt) exempt = 1'b0;
		if (pv) begin
			pn <= pn - 1;
			if (pn == 0) begin pv <= 1'b0; for (int i = 0; i < 4; i++) if (pb[3-i]) m[ph(pa + 32'(i))] = pd[8*(3-i) +: 8]; end
		end
		if (dpush && rst_n) begin
			if (dut.backend.dcache.push_e.a.ln[31:8] == 24'h00DFF2 && dut.backend.dcache.push_e.a.ln[7:6] == 1 && dut.backend.dcache.push_e.a.io == 3 && dut.backend.dcache.push_e.a.be[6:7] != 0) begin
				if (dut.backend.dcache.push_e.a.be[6:7] == 2'b11 || 1) begin sqt.push_back(now); sq.push_back(take()); st.push_back('{32'h00DFF25E, 1}); end
			end
			if (dut.backend.dcache.push_e.a.ln[31:6] == 26'(32'h00DFF1C0 >> 6)) for (int l = 4; l < 8; l += 2) if (dut.backend.dcache.push_e.a.be[l +: 2] != 0 && dut.backend.dcache.push_e.a.io inside {3'd4, 3'd5, 3'd6}) begin
				sqt.push_back(now); sq.push_back(take()); st.push_back('{pea[l] | 32'(!dut.backend.dcache.push_e.a.be[l]), 2});
			end
			while (rec.size() > 512) void'(rec.pop_front());
			for (int l = 0; l < 8; l++) if (dut.backend.dcache.push_e.a.be[l]) rec.push_back('{now, 32'(ph(pea[l])), dut.backend.dcache.push_d[8 * (3 - l % 4) +: 8]});
			for (int l = 0; l < 8; l++) if (dut.backend.dcache.push_e.a.be[l]) sh[ph(pea[l])] = dut.backend.dcache.push_d[8 * (3 - l % 4) +: 8];
			if (dut.backend.dcache.push_e.a.ln[31:28] != 0) if (dut.backend.dcache.push_e.loc) n_loc++; else n_wt++;
			if (dut.backend.dcache.push2) n_x2++;
		end
		if (ev && !ev_rd) begin
			if (ev_addr[31:12] != 20'h00DFF) begin
				if (pv) fail("bench: posted store lost");
				pv <= 1'b1; pa <= {ev_addr[31:2], 2'b00}; pd <= ev_data; pb <= ev_be; pn <= $urandom_range(3) == 0 ? $urandom_range(30) : 0;
				if (ev_addr == 32'h5F20) begin n_mark++; for (int i = 0; i < 65536 - 4096; i++) if (m[ph(32'h11900000 + 32'(i))] != sh[ph(32'h11900000 + 32'(i))]) begin fail($sformatf("CPUSH has ended, memory at %08x is %02x, stored was %02x", 32'h11900000 + i, m[ph(32'h11900000 + 32'(i))], sh[ph(32'h11900000 + 32'(i))])); break; end end
				if (ev_addr == 32'h5F10) begin irq <= 1'b0; irqs++; n_irq++; end
			end
			else if (ev_addr[11:8] == 2) begin
				for (int h = 0; h < 2; h++) begin
					logic [1:0] e; logic [15:0] v;
					e = ev_be[3-2*h -: 2]; v = ev_data[31-16*h -: 16];
					if (e == 2'b10) v = {2{v[15:8]}}; else if (e == 2'b01) v = {2{v[7:0]}};
					if (e != 0) regw({ev_addr[31:2], 1'(h), 1'b0}, v);
				end
			end
			else if (ev_addr[11:8] == 3) begin for (int h = 0; h < 2; h++) if (ev_be[3-2*h -: 2] == 2'b11) dq.push_back({ev_addr[7:2], 1'(h), ev_data[31-16*h -: 16]}); end
			else if (ev_addr[11:8] == 1) begin
				for (int h = 0; h < 2; h++) begin
					logic [1:0] e; logic [15:0] v; logic [7:0] a;
					e = ev_be[3-2*h -: 2]; v = ev_data[31-16*h -: 16]; a = {ev_addr[7:2], 1'(h), 1'b0};
					if (e == 2'b10) v = {2{v[15:8]}}; else if (e == 2'b01) v = {2{v[7:0]}};
					if (e != 0) begin
						snap_t s; logic old;
						if (a[7:3] inside {5'(8'hE4 >> 3), 5'(8'hEC >> 3), 5'(8'hF4 >> 3)} && a[2]) popst({24'h00DFF1, a[7:1], e == 2'b01}, 2, s);
						old = cop;
						begin pev_t x; x.a = a[5:1]; x.d = v; x.s = s; x.t = snapt; x.w = int'(a == 8'hEE || a == 8'hF4 || a == 8'hE6); if (a[7:6] == 2'b11) pq.push_back(x); end
						
						if (verbose > 0) $display("%0d cpu %02x %04x pic %08x..%08x cop %0d", now, a, v, pic.lo, pic.hi, cop);
					end
				end
			end
		end
		else if (rst_n && cper != 0 && (dcase == 0 ? now > 3000 : dcase == 13 ? now > 50000 : cwait < 0)) begin if (now % cper == 0) begin cmo = cw == 4 ? 16'h0101 - cmo : cmo == 16'd2000 ? 16'd1900 : 16'd2000; tq.push_back({1'b0, cw == 4 ? 5'h1A : 5'h13, cmo}); end end
		else if (rst_n && dcase == 10) begin if (cwait > 0) begin cwait--; if (cwait == 0) begin cwait = -1;
				case (cw) 1, 2: tq.push_back({1'b0, 5'h1A, 16'h0B05}); 3: begin tq.push_back({1'b0, 5'h16, 16'h1106}); tq.push_back({1'b0, 5'h17, 16'd0}); end 4, 5: tq.push_back({1'b0, 5'h1A, 16'd0}); default: tq.push_back({1'b0, 5'h13, 16'd2000}); endcase $display("%0d the Copper's modulo, xrun %0d hold %0d, waiting on the bus %08x", now, dut.backend.dcache.xrun, ehold, xfer_addr); end end
			else if (cwait == 0 && cxp < 0 && m[ph(32'h5E08)] == 8'h55) cwait = dnop + 1; end
		else if (rst_n && dcase == 9) begin if (cwait > 0) begin cwait--; if (cwait == 0) begin tq.push_back({1'b0, 5'h13, 16'd2000}); $display("%0d the Copper's modulo, pushes so far %0d, xrun %0d hold %0d", now, n_push, dut.backend.dcache.xrun, ehold); end end
			else if (cwait == 0 && dut.backend.dcache.xrun && irqs == 0 && m[ph(32'h5E08)] == 8'h55) cwait = dnop + 1; if (cwait == 0 && tq.size() != 0) cwait = -1; end
		else if (rst_n && dcase == 0 && escr | (rst_n && dcase == 0 && $urandom_range(9) == 0) && $urandom_range(cmix == 0 ? 300 : cmix == 1 ? 3000 : cmix == 2 ? 30000 : 3000000) == 0 && tq.size() == 0) begin
			logic [31:0] x; logic [15:0] y, z; x = hl[$urandom_range(NL - 1)] - $urandom_range(60000); y = $urandom_range(5) == 0 ? 16'($urandom_range(3000) & ~1) : 16'($urandom_range(2) * 2); z = {8'($urandom_range(21, 1)), 8'($urandom_range(6, 1))};
			case ($urandom_range(7))
				0: tq.push_back({1'b0, 5'h13, y});
				1: tq.push_back({1'b0, 5'h1A, z});
				2: tq.push_back({1'b0, 5'h17, x[15:0]});
				3, 4: begin tq.push_back({1'b0, 5'h1A, cmode}); tq.push_back({1'b0, 5'h13, emod}); end          // a list that repeats itself
				5: begin tq.push_back({1'b0, 5'h1A, 8'd0, 8'd0}); end
				default: begin tq.push_back({1'b0, 5'h16, x[31:16]}); tq.push_back({1'b0, 5'h17, x[15:0]}); end
			endcase
		end
		// the 3D unit
		if (!rst_n) begin run <= 1'b0; wjob = 1'b0; end
		else if (!run && wjob && jgap == 0) begin
			run <= 1'b1; wjob = 1'b0; arm = warm; wlist.delete();
			for (int i = 0; i < NL; i++) if (hw_[i] && board(hl[i]) && (((inr(warm[1], hl[i] + 8) && inr(warm[1], hl[i] + 15))) || (inr(warm[2], hl[i] + 8) && inr(warm[2], hl[i] + 15)))) wlist.push_back(hl[i]);
			wlist.shuffle();
			jgap <= $urandom_range(3) == 0 ? $urandom_range(600) : $urandom_range(8);
			jend <= dcase == 10 ? 40000 : $urandom_range(4) == 0 ? $urandom_range(1500) : 3;
			n_ovl += wlist.size();
		end
		else if (jgap != 0) jgap <= jgap - 1;
		else if (run) begin
			if (wlist.size() != 0) begin
				logic [31:0] a; a = wlist.pop_front();
				for (int b = 8; b < 16; b++) begin logic [7:0] v; v = 8'($urandom); m[ph(a + 32'(b))] = v; sh[ph(a + 32'(b))] = v; end
				ext_stb <= 1'b1; ext_addr <= a; n_ew++;
				jgap <= $urandom_range(2) != 0 ? 1 : 1 + $urandom_range(60);
			end
			else if (jend != 0) jend <= jend - 1;
			else run <= 1'b0;
		end
		if (dcase == 5) begin                  // one interrupt, nop clocks into the first push of the core's own
			if (!rst_n) ci = -1; else if (ci < 0) begin if (dut.backend.dcache.xrun) ci = dnop + 1; end else if (ci > 0) begin ci--; if (ci == 0) irq <= 1'b1; end
			else if (dkept == 3 && irqs == 1 && !irq && dut.backend.dcache.kcm && dut.backend.dcache.kop.page && !dut.backend.dcache.rdy) begin if (cwait == 40) begin irq <= 1'b1; cwait = 1 << 30; end else if (cwait < 40) cwait++; end
		end
		else if (!irq && rst_n && now > 1500 && (irqp != 0 ? now % irqp == 0 : $urandom_range(seed[3] ? 500 : 5000) == 0)) irq <= 1'b1;
		if (dcase == 3 && dut.backend.dcache.xrun && xr == 0 && n_push < 3) $display("%0d the push begins", now);
		if (dut.backend.dcache.xrun && dut.backend.dcache.k_fl) begin n_push++; if (dut.backend.dcache.wt) n_pushall++; end
		xr <= dut.backend.dcache.xrun ? xr + 1 : 0; if (xr > longest) longest <= xr;
	end
	generate if (MAP) begin : g_cnt
		always_ff @(posedge clk) if (dcase inside {11, 12} && n_job > 0) begin if (dut.backend.dcache.g_ext.g_map.lapse) $display("lapse %0d all_ok %0d", now, dut.backend.dcache.g_ext.g_map.all_ok); if (dut.backend.dcache.v2 && dut.backend.dcache.g_ext.nam) $display("name %0d cnt %0d all_ok %0d", now, dut.backend.dcache.g_ext.cnt, dut.backend.dcache.g_ext.g_map.all_ok); end
		always_ff @(posedge clk) begin if (dut.backend.dcache.g_ext.g_map.async) n_asy <= n_asy + 1; if (dut.backend.dcache.g_ext.g_map.lapse) n_lapse <= n_lapse + 1; end
		always_ff @(posedge clk) if (verbose > 1 && dut.backend.dcache.g_ext.g_map.wk) $display("%0d mark %04x", now, dut.backend.dcache.g_ext.g_map.cur);
	end endgenerate

	logic [31:0] wa = '1; int wf = 0;
	initial begin void'($value$plusargs("wa=%h", wa)); void'($value$plusargs("wf=%d", wf)); end
	always_ff @(posedge clk) if (wa != '1 && now >= wf) begin
		if (ext_stb && ext_addr[21:6] == wa[21:6]) $display("%0d unit writes %08x", now, ext_addr);
		if (dut.backend.dcache.f_go && dut.backend.dcache.ra_q.ln[13:6] == wa[13:6]) $display("%0d fill begins %08x part %0d wr %0d cb %0d", now, {dut.backend.dcache.ra_q.ln, 6'd0}, dut.backend.dcache.mw.part, dut.backend.dcache.mw.wr, dut.backend.dcache.mw.cb);
		if (dut.backend.dcache.filling && dut.backend.dcache.dr_done && dut.backend.dcache.fl_ln[13:6] == wa[13:6]) $display("%0d fill ends %08x way %b kill %0d", now, {dut.backend.dcache.fl_ln, 6'd0}, dut.backend.dcache.vic, dut.backend.dcache.fl_kill);
		if (dut.backend.dcache.dp_go && dut.backend.dcache.dp_set == wa[13:6]) $display("%0d drop %b", now, dut.backend.dcache.dp);
		if (dpush && dut.backend.dcache.push_e.a.ln[31:6] == wa[31:6]) $display("%0d store %b %0d %0d way %b loc %0d data %08x second %0d", now, dut.backend.dcache.push_e.a.be, dut.backend.dcache.push_e.a.ie, dut.backend.dcache.push_e.a.io, dut.backend.dcache.push_e.way, dut.backend.dcache.push_e.loc, dut.backend.dcache.push_d, dut.backend.dcache.push2);
		if (dut.backend.dcache.k_end && dut.backend.dcache.kln[13:6] == wa[13:6]) $display("%0d k_end kw %b tag %0d cut %0d kc %b kd %b vic %0d x %0d", now, dut.backend.dcache.kw, dut.backend.dcache.k_tag, dut.backend.dcache.kcut, dut.backend.dcache.kc, dut.backend.dcache.kd, dut.backend.dcache.kop.vic, dut.backend.dcache.kx);
		if (dut.backend.dcache.xrun && dut.backend.dcache.k_fl) $display("%0d push begins wt %0d", now, dut.backend.dcache.wt);
		if (dut.backend.dcache.frun && dut.backend.dcache.rdy && dut.backend.dcache.kx) $display("%0d push ends cut %0d", now, dut.backend.dcache.cm_cut);
	end

	//---------------------------------------------------------------- the invariants, when nothing is on its way
	logic [255:0][3:0]        dirt [4]; logic [255:0][18:0] tags [4];
	logic [63:0] ldat [4];
	function automatic logic [18:0] tagf(input int w, input int i); case (w) 0: tagf = dut.backend.dcache.g_way[0].tag.mem[i]; 1: tagf = dut.backend.dcache.g_way[1].tag.mem[i]; 2: tagf = dut.backend.dcache.g_way[2].tag.mem[i]; default: tagf = dut.backend.dcache.g_way[3].tag.mem[i]; endcase endfunction
	function automatic logic [3:0] dirtf(input int w, input int i); case (w)
		0: dirtf = {dut.backend.dcache.g_way[0].g_dirty[3].d.mem[i], dut.backend.dcache.g_way[0].g_dirty[2].d.mem[i], dut.backend.dcache.g_way[0].g_dirty[1].d.mem[i], dut.backend.dcache.g_way[0].g_dirty[0].d.mem[i]};
		1: dirtf = {dut.backend.dcache.g_way[1].g_dirty[3].d.mem[i], dut.backend.dcache.g_way[1].g_dirty[2].d.mem[i], dut.backend.dcache.g_way[1].g_dirty[1].d.mem[i], dut.backend.dcache.g_way[1].g_dirty[0].d.mem[i]};
		2: dirtf = {dut.backend.dcache.g_way[2].g_dirty[3].d.mem[i], dut.backend.dcache.g_way[2].g_dirty[2].d.mem[i], dut.backend.dcache.g_way[2].g_dirty[1].d.mem[i], dut.backend.dcache.g_way[2].g_dirty[0].d.mem[i]};
		default: dirtf = {dut.backend.dcache.g_way[3].g_dirty[3].d.mem[i], dut.backend.dcache.g_way[3].g_dirty[2].d.mem[i], dut.backend.dcache.g_way[3].g_dirty[1].d.mem[i], dut.backend.dcache.g_way[3].g_dirty[0].d.mem[i]};
	endcase endfunction
	function automatic logic [7:0] cbyte(input int w, input int set, input int b);
		logic [31:0] v; logic [10:0] a;
		a = {8'(set), 3'(b >> 3)};
		case ({2'(w), b[2]})
			0: v = dut.backend.dcache.g_way[0].g_bank[0].data.mem[a]; 1: v = dut.backend.dcache.g_way[0].g_bank[1].data.mem[a];
			2: v = dut.backend.dcache.g_way[1].g_bank[0].data.mem[a]; 3: v = dut.backend.dcache.g_way[1].g_bank[1].data.mem[a];
			4: v = dut.backend.dcache.g_way[2].g_bank[0].data.mem[a]; 5: v = dut.backend.dcache.g_way[2].g_bank[1].data.mem[a];
			6: v = dut.backend.dcache.g_way[3].g_bank[0].data.mem[a]; default: v = dut.backend.dcache.g_way[3].g_bank[1].data.mem[a];
		endcase
		cbyte = v[8 * (3 - b % 4) +: 8];
	endfunction
	int q1 = 0, q2 = 0;
	wire logic still = dut.backend.dcache.scnt == 0 && !dpush && !dut.backend.dcache.push2 && !dut.backend.dcache.dw_busy && !lq_busy && !pv && !ev && !(xfer_v && !xfer_rd) && !ext_stb;
	task automatic check(input logic full);
		for (int i = 0; i < NL; i++) begin
			int s, w; logic [3:0] dd; logic a;
			s = int'(hl[i][13:6]); w = -1; dd = '0;
			for (int k = 0; k < 4; k++) if (tagf(k, s) == {1'b1, hl[i][31:14]}) begin if (w >= 0) fail("a line twice"); w = k; dd = dirtf(k, s); end
			a = 1'b0;
			if (dd != 0) n_dirty++;
			for (int b = 0; b < 64; b++) begin
				logic [31:0] ad; logic [7:0] v, x;
				ad = hl[i] + 32'(b); v = m[ph(ad)]; x = sh[ph(ad)]; n_ckl++;
				if (full && w >= 0 && cbyte(w, s, b) != x) begin fail($sformatf("I1: the cache at %08x has %02x, stored was %02x (memory %02x)", ad, cbyte(w, s, b), x, v)); return; end
				if ((full || w < 0) && !dd[b >> 4] && v != x) begin fail($sformatf("I2: memory at %08x is %02x, stored was %02x, and nothing is dirty (way %0d)", ad, v, x, w)); return; end
				if (v != x) begin
					if (run) for (int k = 0; k < 3; k++) if (inr(arm[k], ad) && board(ad)) begin fail($sformatf("I3: a job runs, its %s at %08x is %02x, stored was %02x", why[k], ad, v, x)); return; end
					if (wjob) for (int k = 0; k < 3; k++) if (inr(warm[k], ad) && board(ad)) begin fail($sformatf("I3: a job waits, its %s at %08x is %02x, stored was %02x", why[k], ad, v, x)); return; end
					if (SCREEN && inr(pic, ad)) n_hot++; if (SCREEN && inr(pic, ad) && !exempt && cc == 0 && pq.size() == 0) begin fail($sformatf("I3: the picture %08x..%08x at %08x is %02x, stored was %02x (cop %0d all %0d)", pic.lo, pic.hi, ad, v, x, prog.named, eall)); return; end
				end
			end
		end
		n_arm++;
	endtask
	task automatic checks();
		q1 <= still ? q1 + 1 : 0;
		q2 <= still && !dut.backend.dcache.filling && dut.backend.dcache.rdy && dut.backend.dcache.dp == 0 && !dut.backend.dcache.g_ext.x0 && !dut.backend.dcache.g_ext.x1 ? q2 + 1 : 0;
		if (still && dut.backend.dcache.dp == 0 && !dut.backend.dcache.filling && ((q2 == 3 && dcase < 8 && now % 4 == 0) || q2 % 256 == 255)) check(1'b1);
		else if (still && ((q1 == 3 && dcase < 8 && now % 4 == 0) || q1 % 256 == 255)) check(1'b0);
		// a dirty block of a line that is not there comes back with somebody else's tag
		if (now % 2048 == 0 && !dut.backend.dcache.filling && dut.backend.dcache.rdy && dut.backend.dcache.dp == 0) for (int w = 0; w < 4; w++) for (int i = 0; i < 256; i++)
			if (dirtf(w, i) != 0 && !tagf(w, i)[18]) begin fail($sformatf("I4: set %0d way %0d is dirty and not valid", i, w)); break; end
	endtask

	//---------------------------------------------------------------- the program
	int pc, pcmax, cmix = 0; logic inh;
	task automatic w16(input logic [15:0] v); {m[ph(32'(pc))], m[ph(32'(pc+1))]} = v; pc += 2; endtask
	task automatic w32(input logic [31:0] v); w16(v[31:16]); w16(v[15:0]); endtask
	int prof;                                     // bit 0: small textures, plain steps, few runs that go on; bit 1: hardly a mode
	int near; logic [31:0] ab [5]; int an [5];
	function automatic int rn(input int n); rn = $urandom_range(n - 1); endfunction
	function automatic logic [31:0] name();       // an address from which a hot line can be reached
		logic [31:0] h; int k;
		h = hl[rn(3) == 0 ? rn(NL) : an[rn(5)]];
		k = rn(10);
		case (k)
			0, 1: name = h;
			2, 3: name = h - rn(8000);
			4: name = h - rn(43000);
			5, 6: name = h - (prof[0] ? rn(8000) : k == 5 ? rn(174000) : rn(698000));
			7: name = h + rn(8000);
			8: name = {h[31:16], 16'hFFF0} - rn(64);
			default: name = rn(4) == 0 ? 0 : 32'h40000000 + $urandom_range(32'hFFFFFF);
		endcase
	endfunction
	// a store of v to ad: every way there is
	task automatic wrabs(input logic [31:0] ad, input logic [31:0] v);
		int k; k = rn(inh ? 4 : 10);
		case (k)
			0: begin w16(16'h33FC); w16(v[31:16]); w32(ad); w16(16'h33FC); w16(v[15:0]); w32(ad + 2); end
			1: begin w16(16'h33FC); w16(v[15:0]); w32(ad + 2); w16(16'h33FC); w16(v[31:16]); w32(ad); end
			4: begin w16(16'hF23C); w16(16'h4080); w32(v); w16(16'hF239); w16(16'h6080); w32(ad); end                  // FMOVE.L FP1,(ad).L
			5: begin w16(16'h2A3C); w32(v); w16(16'hEFF9); w16(16'h5000); w32(ad); end                                 // BFINS D5,(ad){0:32}
			6: if (rn(25) == 0) for (int i = 0; i < 4; i++) begin w16(16'h13FC); w16({8'd0, v[31-8*i -: 8]}); w32(ad + 32'(i)); end
			   else begin w16(16'h23FC); w32(v); w32(ad); end
			default: begin w16(16'h23FC); w32(v); w32(ad); end
		endcase
	endtask
	task automatic movem(input logic [31:0] ad, input logic [31:0] v0, input logic [31:0] v1, input logic [31:0] v2);
		w16(16'h263C); w32(v0); w16(16'h283C); w32(v1); w16(16'h2A3C); w32(v2);
		w16(16'h48F9); w16(16'h0038); w32(ad);
	endtask
	task automatic amx(input logic [31:0] ad, input logic [31:0] v0, input logic [31:0] v1);      // a 64-bit store: through memory at $5200
		w16(16'h23FC); w32(v0); w32(32'h5200); w16(16'h23FC); w32(v1); w32(32'h5204);
		w16(16'h2A7C); w32(32'h5200); w16(16'hFE15); w16(16'h0201);                                   // MOVEA.L #$5200,A5; LOAD (A5),D2
		w16(16'h2A7C); w32(ad); w16(16'hFE15); w16(16'h2004);                                         // STORE D2,(A5)
	endtask
	logic [15:0] cmode = 16'h0B0B;
	task automatic op();
		int x, k, a, o; logic [31:0] v;
		x = rn(100);
		if (inh) x = rn(3) == 0 ? 20 + rn(8) : 50 + rn(50);
		a = rn(3) == 0 ? rn(5) : near; if (rn(4) == 0) near = rn(5);
		k = rn(6);                                       // a data register
		// offsets that leave bytes 8 to 15 alone
		if (x < 24) begin                                // MOVE, all sizes
			int sz; sz = rn(4); sz = sz == 3 ? 2 : sz; o = rn(4) == 0 ? rn(8 - (sz == 0 ? 0 : sz == 1 ? 1 : 3)) : rn(3) == 0 ? 60 + rn(4) : 16 + rn(48);
			w16({2'b00, sz == 0 ? 2'b01 : sz == 1 ? 2'b11 : 2'b10, 3'(a), 3'b101, 3'b000, 3'(k)}); w16(16'(o));
		end
		else if (x < 34) begin w16({2'b00, 2'b10, 3'(k), 3'b000, 3'b101, 3'(a)}); w16(16'(rn(60))); end     // a load
		else if (x < 38) begin w16({4'hD, 3'(k), 3'b110, 3'b101, 3'(a)}); w16(16'(16 + rn(44))); end        // ADD.L Dn,(d16,An)
		else if (x < 41) begin w16({13'b0100_1000_1110_1, 3'(a)}); w16(16'h000F << rn(3)); w16(16'(16 + rn(41))); end   // MOVEM.L
		else if (x < 43) begin w16({13'b1111_0110_0001_0, 3'(a)}); w32(hl[an[rn(5)]] + 16 * $urandom_range(3, 1)); end  // MOVE16 (An),(xxx).L
		else if (x < 45) begin w16({13'b0000_1110_1110_1, 3'(a)}); w16({7'd0, 3'(k), 3'd0, 3'(rn(6))}); w16(16'(16 + 4 * rn(11))); end    // CAS.L
		else if (x < 46) begin w16({13'b0100_1010_1110_1, 3'(a)}); w16(16'(16 + rn(48))); end               // TAS
		else if (x < 49) begin w16({13'b1111_1110_0010_1, 3'(a)}); w16({1'b0, 3'(k), 12'h004}); w16(16'(16 + rn(48))); end      // STORE Dn,(d16,An)
		else if (x < 50) begin case (rn(4)) 0: w16(16'hF478); 1: w16({13'b1111_0100_0110_1, 3'(a)}); 2: w16({13'b1111_0100_0111_0, 3'(a)}); default: w16(16'hF498); endcase end
		else if (x < 53) begin a = rn(5); an[a] = rn(NL); if (!inh) begin ab[a] = hl[an[a]]; w16({4'h2, 3'(a), 9'h07C}); w32(ab[a]); end end
		else if (x < 62) case (rn(inh ? 4 : 6))              // the 3D unit's names
			0: wrabs(32'h00DFF250, name());
			1: wrabs(32'h00DFF254, name());
			2: wrabs(32'h00DFF258, name());
			3: begin w16(16'h33FC); w16(prof[0] ? 16'(5 + rn(4)) : rn(12) == 0 ? 16'(rn(16)) : 16'(rn(3) == 0 ? rn(3) : rn(2) == 0 ? 8 + rn(3) : 5 + rn(3)) | (rn(2) == 0 ? 16'h10 : 16'h0)); w32(32'h00DFF260); end
			4: movem(32'h00DFF250 + 2 * (rn(4) == 0 ? 1 : 0), name(), name(), name());
			default: amx(32'h00DFF250 + 4 * rn(2), name(), name());
		endcase
		else if (x < 64) begin w16(16'h33FC); w16(!prof[0] && rn(8) == 0 ? 16'($urandom) : 16'(rn(5))); w32(32'h00DFF266); end
		else if (x < 80) begin                               // a job
			v = {16'd0, 1'(rn(3) == 0), 4'd0, 11'(rn(3) == 0 ? 2047 : rn(8) == 0 ? 0 : rn(3) == 0 ? rn(20) : rn(2048))};
			k = rn(inh ? 1 : 8);
			if (k == 5) begin w16(16'h23FC); w32(v); w32(32'h00DFF25C); end
			else if (k == 6) begin w16(16'h23FC); w32({v[15:0], 16'(5 + rn(prof[0] ? 4 : 6))}); w32(32'h00DFF25E); end        // the start, and the next size
			else if (k == 7) movem(32'h00DFF254, name(), name(), v);
			else begin w16(16'h33FC); w16(v[15:0]); w32(32'h00DFF25E); end
			if (rn(prof[0] ? 40 : 3) == 0) repeat ($urandom_range(12, 1)) begin w16(16'h33FC); w16({1'b1, 4'd0, 11'(2047 - rn(3))}); w32(32'h00DFF25E); end
		end
		else if (x < 83) begin w16({8'h7C, 1'b0, 7'(inh ? rn(20) : rn(127))}); w16(16'h4E71); w16(16'h51CE); w16(16'hFFFC); end
		else if (x < 84) begin if (!inh) begin w16(16'h3C3C); w16(16'(1200 * (IDLE > 11 ? 16 : 1) / 4)); w16(16'h4E71); w16(16'h51CE); w16(16'hFFFC); end end     // longer than the marks live
		else if (x < 86) begin w16(16'h3C39); w32(32'h00DFF264); if (rn(2) == 0) w16(16'h66F8); end         // poll, once or until it is idle
		else if (SCREEN && !(prof[1] && rn(40) != 0)) case (rn(9))
			0: begin w16(16'h33FC); cmode = {8'($urandom_range(21, 1)), 8'($urandom_range(6, 1))}; w16(cmode); w32(32'h00DFF1F4); end
			1: begin w16(16'h33FC); w16(cmode); w32(32'h00DFF1F4);
				if (rn(3) == 0) case (rn(6))
					0: begin w16(16'h33FC); w16(16'(rn(4) != 0)); w32(32'h00DFF378); end
					1: begin w16(16'h33FC); w16(16'($urandom)); w32(32'h00DFF302); end
					2: begin w16(16'h33FC); w16(16'(rn(3) * 640)); w32(32'h00DFF308); end
					3: begin w16(16'h4E70); end
					4: begin w16(16'h33FC); w16(16'(200 + rn(500))); w32(32'h00DFF370); end
					default: begin w16(16'h33FC); w16(16'd1); w32(32'h00DFF37E); end
				endcase end
			2: begin w16(16'h33FC); w16(rn(3) == 0 ? 0 : cmode); w32(32'h00DFF1F4); end
			3: begin w16(16'h33FC); w16(rn(20) == 0 ? 16'hFF00 : 16'(rn(3))); w32(32'h00DFF1E6); end
			4: begin w16(16'h33FC); w16(16'(name() >> 16)); w32(32'h00DFF1EC); end
			5: begin w16(16'h33FC); w16(16'($urandom)); w32(32'h00DFF1EE); end
			default: wrabs(32'h00DFF1EC, name());
		endcase
		else begin w16(16'h33FC); w16(16'(rn(2048))); w32(32'h00DFF25E); end
	endtask
	task automatic build();
		int top, back; logic [31:0] a4;
		void'($urandom(seed));
		foreach (m[i]) m[i] = 8'($urandom);
		prof = $urandom_range(3);
		for (int i = 0; i < NL; i++) begin
			int s; s = i / NB;
			hl[i] = {blk[i % NB], s == 0 ? 16'hFFC0 : s == 1 ? 16'h0000 : s == 2 ? 16'h8000 : 16'h0040};
			hw_[i] = 1'b1;
		end
		for (int i = 0; i < 2; i++) begin hl[i + 2 * NB] = 32'h11068F80 + 32'(64 * i); hw_[i + 2 * NB] = 1'b0; end      // the stack
		for (pc = 0; pc < 32'h400; ) w32(pc == 0 ? 32'h11069000 : pc == 4 ? 32'h400 : pc == 'h70 ? 32'h3000 + 32'(0) : 32'h380);
		pc = 32'h380; w16(16'h60FE);
		pc = 32'h400;
		w16(16'h203C); w32(seed % 8 == 7 ? 32'h00FFC000 : 32'h00FFC020); w32(32'h4E7B0006);
		w16(16'h203C); w32(32'h80008000); w32(32'h4E7B0002);
		for (int i = 0; i < 5; i++) begin an[i] = rn(NL); if (an[i] inside {2*NB, 2*NB+1}) an[i] = 0; ab[i] = hl[an[i]]; w16({4'h2, 3'(i), 9'h07C}); w32(ab[i]); end
		for (int i = 0; i < 6; i++) begin w16(16'h203C | 16'(i << 9)); w32($urandom); end
		w16(16'hF23C); w16(16'h4080); w32(32'd1);
		w16(16'h7E03); w16(16'h46FC); w16(16'h2000);
		top = pc; near = 0; inh = 1'b0;
		if (dcase == 1) begin       // finding 1: lines of the picture are changed, the mode, and the address behind it; the kept address is the card's or 0
			if (dkept != 0) begin w16(16'h23FC); w32(32'h40050000); w32(32'h00DFF1EC); end
			for (int i = 0; i < 6; i++) begin w16(16'h207C); w32(hl[6 + i % 3 + NB * (i / 3)]); w16(16'h2140); w16(16'd16); w16(16'h2140); w16(16'd32); end      // MOVE.L D0
			w16(16'h33FC); w16(16'h0B0B); w32(32'h00DFF1F4);
			repeat (dnop) w16(16'h7C00);                          // MOVEQ (a NOP waits for the bus)
			w16(16'h23FC); w32({blk[6], 16'd0}); w32(32'h00DFF1EC);
			w16(16'h3C3C); w16(16'd2000); w16(16'h51CE); w16(16'hFFFE);
			for (int i = 0; i < 6; i++) begin w16(16'h207C); w32(hl[6 + i % 3 + NB * (i / 3)]); w16(16'h2140); w16(16'd20); end
			w16(16'h3C3C); w16(16'd2000); w16(16'h51CE); w16(16'hFFFE);
			w16(16'h4240 | 16'd7);
		end
		else if (dcase == 9) begin       // a picture in the card is on; the CPU names one of 1 block in fast RAM whose blocks are dirty; in the push the Copper's modulo makes it 8 blocks
			w16(16'h33FC); w16(16'h0101); w32(32'h00DFF1F4); w16(16'h3C3C); w16(16'd6000); w16(16'h51CE); w16(16'hFFFE);
			repeat (6) begin w16(16'h23FC); w32(32'h40050000); w32(32'h00DFF1EC); w16(16'h3C3C); w16(16'd6000); w16(16'h51CE); w16(16'hFFFE); end
			w16(16'h207C); w32(32'h11000000); w16(16'h323C); w16(16'(10 * dfill - 1)); w16(16'h2080); w16(16'h2140); w16(16'd32); w16(16'h41E8); w16(16'd64); w16(16'h51C9); w16(16'hFFF4);
			for (int k = 0; k < 4; k++) begin w16(16'h207C); w32(hl[2 + k % 2 + NB * (k / 2)]); w16(16'h2140); w16(16'd16); w16(16'h2140); w16(16'd32); end
			w16(16'h13FC); w16(16'h0055); w32(32'h5E08);
			w16(16'h23FC); w32(32'h11000000); w32(32'h00DFF1EC); w16(16'h3C3C); w16(16'd30000); w16(16'h51CE); w16(16'hFFFE);
			w16(16'h4240 | 16'd7);
		end
		else if (dcase == 11 || dcase == 12) begin      // everything is write-through behind a job of unknown reach; the screen names a picture about when that ends (12: the store waits behind one that the bus does not take)
			w16(16'h33FC); w16(16'h0101); w32(32'h00DFF1F4); w16(16'h3C3C); w16(16'd6000); w16(16'h51CE); w16(16'hFFFE);
			repeat (6) begin w16(16'h23FC); w32(32'h40050000); w32(32'h00DFF1EC); w16(16'h3C3C); w16(16'd6000); w16(16'h51CE); w16(16'hFFFE); end
			w16(16'h23FC); w32(32'h40100000); w32(32'h00DFF250); w16(16'h23FC); w32(32'h40200000); w32(32'h00DFF254); w16(16'h23FC); w32(32'h40300000); w32(32'h00DFF258);
			w16(16'h207C); w32(hl[0 + NB]); w16(16'h2010);
			w16(16'h33FC); w16(16'd12); w32(32'h00DFF260); w16(16'h33FC); w16(16'd16); w32(32'h00DFF25E); w16(16'h3C39); w32(32'h00DFF264); w16(16'h66F8);
			w16(16'h3C3C); w16(16'(dfill)); w16(16'h51CE); w16(16'hFFFE); repeat (dnop) w16(16'h7C00);
			if (dcase == 12) begin w16(16'h33FC); w16(16'd0); w32(32'h00DFF180); end
			w16(16'h23FC); w32(32'h11000000); w32(32'h00DFF1EC); for (int k = 0; k < 4; k++) begin w16(16'h2140); w16(16'(16 * k)); end
			w16(16'h3C3C); w16(16'd3000); w16(16'h51CE); w16(16'hFFFE); w16(16'h2140); w16(16'd4); w16(16'h3C3C); w16(16'd3000); w16(16'h51CE); w16(16'hFFFE);
			w16(16'h4240 | 16'd7);
		end
		else if (dcase == 13) begin      // 20 flips between two pictures in fast RAM, 4 KB of work between two; kept=0 by long words, 1 by two words
			w16(16'h33FC); w16(16'h0101); w32(32'h00DFF1F4); w16(16'h3C3C); w16(16'd6000); w16(16'h51CE); w16(16'hFFFE);
			for (int k = 0; k < 20; k++) begin
				if (dkept == 0) begin w16(16'h23FC); w32(32'h11000000 + 32'(k[0]) * 32'h50000); w32(32'h00DFF1EC); end
				else begin w16(16'h33FC); w16(16'h1100 + 16'(k[0]) * 16'h5); w32(32'h00DFF1EC); w16(16'h33FC); w16(16'h0000); w32(32'h00DFF1EE); end
				w16(16'h3C3C); w16(16'd3000); w16(16'h51CE); w16(16'hFFFE);
				w16(16'h207C); w32(32'h11900000); w16(16'h323C); w16(16'd1023); w16(16'h20C0); w16(16'h51C9); w16(16'hFFFC);
			end
			w16(16'h4240 | 16'd7);
		end
		else if (dcase == 10) begin      // as 9, but nothing is dirty in the first block, and the address waits behind a write that the 3D unit does not take
			w16(16'h33FC); w16(16'h0101); w32(32'h00DFF1F4); w16(16'h3C3C); w16(16'(quick ? 900 : 6000)); w16(16'h51CE); w16(16'hFFFE);
			repeat (6) begin w16(16'h23FC); w32(32'h40050000); w32(32'h00DFF1EC); w16(16'h3C3C); w16(16'(quick ? 900 : 6000)); w16(16'h51CE); w16(16'hFFFE); end
			for (int k = 0; k < 4; k++) begin w16(16'h207C); w32(hl[2 + k % 2 + NB * (k / 2)]); w16(16'h2140); w16(16'd16); w16(16'h2140); w16(16'd32); end
			w16(16'h23FC); w32(32'h40100000); w32(32'h00DFF250); w16(16'h23FC); w32(32'h40200000); w32(32'h00DFF254); w16(16'h23FC); w32(32'h40300000); w32(32'h00DFF258);
			w16(16'h33FC); w16(16'd5); w32(32'h00DFF260);
			w16(16'h33FC); w16(16'd16); w32(32'h00DFF25E); w16(16'h33FC); w16(16'd16); w32(32'h00DFF25E); w16(16'h3C3C); w16(16'd100); w16(16'h51CE); w16(16'hFFFE);
			if (cw == 2) begin w16(16'h33FC); w16(16'h0000); w32(32'h00DFF1F4); w16(16'h3C3C); w16(16'(quick ? 900 : 6000)); w16(16'h51CE); w16(16'hFFFE); end
			if (pre) begin      // the same flip, and back to the card, so that nothing is new to the second one (+cw=5: the picture stays in fast RAM)
				for (int k = 0; k < 2; k++) begin w16(16'h23FC); w32(k == int'(cw == 5) ? 32'h11000000 : 32'h40050000); w32(32'h00DFF1EC); w16(16'h3C3C); w16(16'(quick ? 900 : 6000)); w16(16'h51CE); w16(16'hFFFE); end
				if (chg != 0) begin w16(16'h207C); w32(32'h11800000); w16(16'h323C); w16(16'(chg - 1)); w16(16'h2080); w16(16'h2140); w16(16'd32); w16(16'h41E8); w16(16'd64); w16(16'h51C9); w16(16'hFFF4); end
				w16(16'h13FC); w16(16'h0055); w32(32'h5E08);
			end
			if (fd >= 0) begin back = pc; pc = 32'h11900000; repeat (fd) w16(16'h7C00); end
			if (!pre) begin w16(16'h13FC); w16(16'h0055); w32(32'h5E08); end if (!free) begin w16(16'h33FC); w16(16'd5); w32(32'h00DFF260); end
			if (cw == 2) begin w16(16'h33FC); w16(16'h0000); w32(32'h00DFF1F4); end      // (an address is asked with the screen off only right behind a mode)
			if (cw == 5) begin w16(16'h33FC); w16(16'h0005); w32(32'h00DFF1F4); end
			else begin w16(16'h23FC); w32(32'h11000000); w32(32'h00DFF1EC); end
			if (fg >= 0) begin repeat (fg) w16(16'h7C00); w16(16'h4EF9); w32(32'h11900200); pc = 32'h11900200; end w16(16'h3C3C); w16(16'(quick ? 6000 : 30000)); w16(16'h51CE); w16(16'hFFFE);
			if (fd >= 0) begin
				w16(16'h4EF9); w32(32'(back + 56)); pc = back;
				for (int k = 0; k < 9; k += k == 3 ? 5 : 1) begin w16(16'h23FC); for (int i = 0; i < 4; i++) a4[8 * (3 - i) +: 8] = m[ph(32'h1190003C + 32'(64 * k + i))]; w32(a4); w32(32'h1190003C + 32'(64 * k)); end
				w16(16'h4EF9); w32(32'h11900000);
			end
			w16(16'h4240 | 16'd7);
		end
		else if (dcase == 8) begin       // CPUSHA, CPUSHP, CPUSHL and CINV beside pushes for a job, with interrupts: at $5F20 everything stored in $1190xxxx must be in memory
			int lp, dsp, tgt [2] = '{32'h11450000, 32'h11060000};
			repeat (3) begin
				dsp = rn(3) == 0 ? 128 : 64;
				w16(16'h207C); w32(32'h11900000 + 32'(4 * rn(16))); w16(16'h0680 | 16'(rn(4))); w32($urandom); w16(16'h323C); w16(16'(958 * (rn(4) + 1) / 4 / (dsp / 64)));
				lp = pc; w16(16'h2080 | 16'(rn(4))); if (rn(2) == 0) begin w16(16'h2140); w16(16'd32); end w16(16'h41E8); w16(16'(dsp)); w16(16'h51C9);
				w16(16'(lp - pc));
				if (rn(3) != 0) begin w16(16'h23FC); w32(rn(3) == 0 ? 32'h11900000 : tgt[rn(2)]); w32(32'h00DFF254); w16(16'h33FC); w16(16'd16); w32(32'h00DFF25E); end
				case (dkept)
					0: w16(16'hF478);
					1: begin w16(16'h207C); w32(32'h11900000); w16(16'h323C); w16(16'd15); w16(16'hF470); w16(16'h41E8); w16(16'd4096); w16(16'h51C9); w16(16'hFFF8); end
					2: begin w16(16'h207C); w32(32'h11900000); w16(16'h323C); w16(16'd1023); w16(16'hF468); w16(16'h41E8); w16(16'd64); w16(16'h51C9); w16(16'hFFF8); end
					3: begin w16(16'h46FC); w16(16'h2700); w16(16'hF478); w16(16'hF458); w16(16'h46FC); w16(16'h2000); end
					default: begin w16(16'hF478); if (rn(2) == 0) begin w16(16'h207C); w32(32'h11900000 + 4096 * rn(16)); w16(16'hF470); end end
				endcase
				w16(16'h33FC); w16(16'd1); w32(32'h00005F20); w16(16'h4E71);
			end
			w16(16'h4240 | 16'd7);
		end
		else if (dcase == 4) begin       // the CPU has flipped in the card; lines are changed; the Copper's mode; the CPU's address while that one's length is worked out
			w16(16'h33FC); w16(16'h0B0B); w32(32'h00DFF1F4); w16(16'h3C3C); w16(16'd2000); w16(16'h51CE); w16(16'hFFFE);
			repeat (2) begin w16(16'h23FC); w32(32'h40050000); w32(32'h00DFF1EC); w16(16'h3C3C); w16(16'd2000); w16(16'h51CE); w16(16'hFFFE); end
			for (int i = 0; i < 6; i++) begin w16(16'h207C); w32(hl[6 + i % 3 + NB * (i / 3)]); w16(16'h2140); w16(16'd16); w16(16'h2140); w16(16'd32); end
			w16(16'h23FC); w32(32'h40050000); w32(32'h00DFF1EC); w16(16'h3C3C); w16(16'(dnop)); w16(16'h51CE); w16(16'hFFFE);
			w16(16'h23FC); w32({blk[6], 16'd0}); w32(32'h00DFF1EC);
			w16(16'h4240 | 16'd7);
		end
		else if (dcase == 7) begin       // a picture is named a loop of +fill and +nop instructions behind a job, about when the marks go; stores into it right behind that
			w16(16'h33FC); w16(16'h0101); w32(32'h00DFF1F4); w16(16'h23FC); w32(32'h40050000); w32(32'h00DFF1EC); w16(16'h207C); w32(hl[6 + NB]);
			w16(16'h33FC); w16(16'd12); w32(32'h00DFF260); w16(16'h33FC); w16(16'd16); w32(32'h00DFF25E); w16(16'h3C39); w32(32'h00DFF264); w16(16'h66F8);
			w16(16'h3C3C); w16(16'(dfill)); w16(16'h51CE); w16(16'hFFFE); repeat (dnop) w16(16'h7C00);
			w16(16'h23FC); w32({blk[6], 16'd0}); w32(32'h00DFF1EC); for (int k = 0; k < 4; k++) begin w16(16'h2140); w16(16'(16 * k)); end
			w16(16'h3C3C); w16(16'd2000); w16(16'h51CE); w16(16'hFFFE);
			w16(16'h4240 | 16'd7);
		end
		else if (dcase == 6) begin       // stores are copyback again behind the CPU's flip; lines behind the picture's end are changed; a modulo makes it longer (+fastlen: scr_all does not rise for that)
			w16(16'h33FC); w16(16'h0101); w32(32'h00DFF1F4); w16(16'h3C3C); w16(16'd2000); w16(16'h51CE); w16(16'hFFFE);
			repeat (2) begin w16(16'h23FC); w32({blk[6], 16'd0}); w32(32'h00DFF1EC); w16(16'h3C3C); w16(16'd2000); w16(16'h51CE); w16(16'hFFFE); end
			for (int k = 0; k < 6; k++) begin w16(16'h207C); w32(hl[6 + k % 3 + NB * (k / 3)]); w16(16'h2140); w16(16'd16); w16(16'h2140); w16(16'd32); end
			w16(16'h33FC); w16(16'd2); w32(32'h00DFF1E6); w16(16'h3C3C); w16(16'd2000); w16(16'h51CE); w16(16'hFFFE);
			w16(16'h4240 | 16'd7);
		end
		else if (dcase == 5) begin       // a push is cut; the handler names another block whose changed lines lie in sets that the push has passed.
			// kept=0, 5: a texture (5: alone in its set in front of the target's); 1: a picture; 2: a size that is none, so everything; 3, 4, 6: main names it, and the handler does a CPUSHP that is cut as well, or nothing (6: in the last set, behind the target's)
			if (dkept == 2) begin w16(16'h23FC); w32(32'h11000000); w32(32'h00DFF250); end
			if (dkept inside {3, 4, 6}) begin w16(16'h33FC); w16(16'd1); w32(32'h00DFF260); w16(16'h23FC); w32({blk[7], 16'd0}); w32(32'h00DFF250); end
			if (dkept == 6) begin w16(16'h207C); w32(32'h11903E00); w16(16'h323C); w16(16'd7); w16(16'h2080); w16(16'h2140); w16(16'd32); w16(16'h41E8); w16(16'd64); w16(16'h51C9); w16(16'hFFF4); end
			for (int k = 0; k < 6; k++) if (dkept < 5 || k % 3 == 1) begin w16(16'h207C); w32(hl[6 + k % 3 + NB * (k / 3)]); w16(16'h2140); w16(16'd16); w16(16'h2140); w16(16'd32); end
			if (dkept != 6) begin w16(16'h207C); w32(32'h11900000); w16(16'h323C); w16(16'd511); w16(16'h2080); w16(16'h2140); w16(16'd32); w16(16'h41E8); w16(16'd64); w16(16'h51C9); w16(16'hFFF4); end
			w16(16'h23FC); w32(32'h11900000); w32(32'h00DFF254);
			w16(16'h33FC); w16(16'd16); w32(32'h00DFF25E);
			w16(16'h4240 | 16'd7);
		end
		else if (dcase == 3) begin       // finding 3: a full cache of changed lines that nobody names, then a job with a new target, an interrupt every irqp clocks
			if (dkept == 0) begin w16(16'h207C); w32(32'h11900000); w16(16'h323C); w16(16'(1024 * dfill / 100 - 1)); w16(16'h2080); w16(16'h41E8); w16(16'd64); w16(16'h51C9); w16(16'hFFF8); end
			w16(16'h23FC); w32(32'h11450000); w32(32'h00DFF254);
			w16(16'h33FC); w16(16'd16); w32(32'h00DFF25E);
			w16(16'h4240 | 16'd7);
		end
		else if (dcase == 2) begin       // finding 2: a store over the end of a line, between its two halves a Copper's picture arrives
			w16(16'h33FC); w16(16'h0B0B); w32(32'h00DFF1F4);
			repeat (20) begin
				w16(16'h23FC); w32({blk[4], 16'd0}); w32(32'h00DFF1EC); w16(16'h3C3C); w16(16'd3000); w16(16'h51CE); w16(16'hFFFE);
				w16(16'h23FC); w32({blk[4], 16'd0}); w32(32'h00DFF1EC); w16(16'h3C3C); w16(16'd300); w16(16'h51CE); w16(16'hFFFE);
				w16(16'h207C); w32({blk[6], 16'hFFC0}); w16(16'h227C); w32({blk[7], 16'h0000});
				repeat (8) begin if (dnop == 1) w16(16'hF469); w16(16'h2140); w16(16'd62); w16(16'h2141); w16(16'd61); end
				if (dnop == 2) begin           // ... and then a job writes into the line of the second half: a dirty bit there would stay behind when the line is dropped
					w16(16'h23FC); w32({blk[7], 16'd0}); w32(32'h00DFF254); w16(16'h33FC); w16(16'd4); w32(32'h00DFF266);
					w16(16'h33FC); w16(16'd16); w32(32'h00DFF25E); w16(16'h3C39); w32(32'h00DFF264); w16(16'h66F8);
				end
			end
		end
		else repeat (nops) if (pc < 32'h2E00) op();
		w16(16'h51CF); w16(16'(top - pc));
		w16(16'h3C39); w32(32'h00DFF264); w16(16'h66F8);
		w16(16'h46FC); w16(16'h2700); w16(16'hF478);
		w16(16'h23FC); w32(32'h600DF00D); w32(32'h5E00); w16(16'h60FE);
		if (pc > 32'h3000) begin $display("too long"); $finish; end
		// the handler
		pc = 32'h3000; inh = 1'b1; near = 0;
		w16(16'h48E7); w16(16'hFFFC);                       // MOVEM.L D0-D7/A0-A5,-(A7)
		for (int i = 0; i < 5; i++) begin an[i] = rn(NL); if (an[i] inside {2*NB, 2*NB+1}) an[i] = 0; w16({4'h2, 3'(i), 9'h07C}); w32(hl[an[i]]); end
		if (dcase == 5) begin
			if (dkept == 1) begin w16(16'h33FC); w16(16'h0B0B); w32(32'h00DFF1F4); w16(16'h23FC); w32({blk[7], 16'd0}); w32(32'h00DFF1EC); end
			else if (dkept == 2) begin w16(16'h33FC); w16(16'd12); w32(32'h00DFF260); w16(16'h33FC); w16(16'd16); w32(32'h00DFF25E); end
			else if (dkept == 3) begin w16(16'h207C); w32(32'h11900000); w16(16'h33FC); w16(16'd0); w32(32'h5F10); w16(16'h46FC); w16(16'h2000); w16(16'hF470); end
			else if (!(dkept inside {4, 6})) begin w16(16'h23FC); w32({blk[7], 16'd0}); w32(32'h00DFF250); w16(16'h33FC); w16(16'd16); w32(32'h00DFF25E); end
		end
		if (dcase == 8 && (dkept == 4 || seed[0])) begin int q; q = rn(5);
			if (q < 3) begin w16(16'h23FC); w32(q == 0 ? 32'h11900000 : 32'h11050000 + 32'(rn(3) << 22)); w32(32'h00DFF250 + 4 * rn(3)); w16(16'h33FC); w16(16'd16); w32(32'h00DFF25E); end
			if (dkept == 4) case (rn(3)) 0: w16(16'hF478); 1: begin w16(16'h207C); w32(32'h11900000 + 4096 * rn(16)); w16(16'hF470); end default: begin w16(16'h207C); w32(32'h11900000 + 64 * rn(1024)); w16(16'hF468); end endcase
		end
		if (dcase < 3) repeat (seed % 4 == 0 ? 1 : $urandom_range(14, 3)) op();
		w16(16'h4CDF); w16(16'h3FFF);
		w16(16'h33FC); w16(16'd0); w32(32'h5F10); w16(16'h4E73);
		foreach (sh[i]) sh[i] = m[i];
	endtask
	initial begin
		foreach (R[i]) R[i] = 0;
		pic.lo = 0; pic.hi = 0;
		if (!$value$plusargs("seeds=%d", seeds)) seeds = 20;
		if (!$value$plusargs("first=%d", first)) first = 1;
		if (!$value$plusargs("ops=%d", nops)) nops = 250;
		void'($value$plusargs("v=%d", verbose));
		for (seed = first; seed < first + seeds && errors == 0; seed++) begin
			rst_n = 1'b0;
			repeat (6) @(posedge clk);
			#1 build();
			pq.delete(); tq.delete(); dq.delete(); lc = 0; fl = 0; stuck = 0; cc = 0; cmix = $urandom_range(3); if (seed % 3 != 0) begin dq.push_back({7'h38, 16'd624}); dq.push_back({7'h39, 16'd23}); dq.push_back({7'h04, 16'd1600}); dq.push_back({7'h3C, 16'd1}); end smode = 0; smod = 0; sptr = 0; ah = 0; half = 0; cop = 0; slate = 0; sbusy = 0; ctrig = n_flip; cwait = 0; exempt = 0; picture(); sq.delete(); sqt.delete(); rec.delete(); st.delete(); wlist.delete(); jgap = 0; pv = 0; irq = 0; irqs = 0;
			mp.wait_rand = seed[1]; mp.wait_n = seed % 3; mp.slowack = seed % 5 == 1 ? 12 : seed % 5 == 2 ? 28 : 0; mp.wrack = seed % 5 == 2 ? 7 : -1; mp.noburst = seed % 7 == 3;
			#1 rst_n = 1'b1; now = 0;
			while ({m[ph('h5E00)], m[ph('h5E01)], m[ph('h5E02)], m[ph('h5E03)]} != 32'h600DF00D && now < lim && !halted && errors == 0 && dpc != 32'h380) @(posedge clk);
			repeat (300) @(posedge clk);
			#1;
			if (errors == 0 && (now >= lim || halted || dpc == 32'h380)) fail(halted ? "halted" : dpc == 32'h380 ? "an exception" : "the program does not end");
			for (int i = 0; i < NL; i++) for (int b = 0; b < 64 && errors == 0; b++) if (m[ph(hl[i] + 32'(b))] != sh[ph(hl[i] + 32'(b))]) fail($sformatf("at the end %08x is %02x, not %02x", hl[i] + 32'(b), m[ph(hl[i] + 32'(b))], sh[ph(hl[i] + 32'(b))]));
		end
		errors += mp.bad;
		$display("%0d jobs (%0d go on), %0d hot lines written by the unit; %0d bytes checked at starts, %0d checks of %0d bytes, %0d dirty lines seen; %0d pushes, %0d of everything, longest %0d; %0d for the Copper (%0d writes); %0d flips; stores %0d kept %0d through, %0d second halves; %0d interrupts; %0d lapses; %0d sounds",
			n_job, n_cont, n_ew, n_ck, n_arm, n_ckl, n_dirty, n_push, n_pushall, longest, n_asy, n_cop, n_flip, n_loc, n_wt, n_x2, n_irq, n_lapse, n_snd);
		$display("%0d CPUSH checked; real: %0d resets, %0d driver words, hold with all=0 %0d clocks, longest exempt %0d, picture bytes looked at with a difference %0d", n_mark, n_rst, n_drv, n_a0, maxstuck, n_hot);
		if (errors == 0) $display("PASS h01real seeds %0d to %0d", first, first + seeds - 1); else $display("FAIL h01real: %0d errors at seed %0d", errors, seed - 1);
		$finish;
	end
	// a picture ends when the bench says so, for a whole one is 1.9 million clocks
	initial force ras.picture = 1'b0;
	always @(takepic) if (takepic) force ras.picture = 1'b1; else force ras.picture = 1'b0;
	// case 10, +irqo=<n>: an interrupt n clocks behind the 3D unit's last register write, about when the address of the picture arrives
	int irqo = -1, io = -1; initial void'($value$plusargs("irqo=%d", irqo));
	always_ff @(posedge clk) if (rst_n && dcase == 10 && irqo >= 0) begin
		if (ev && !ev_rd && ev_addr[31:2] == 30'(32'h00DFF260 >> 2) && m[ph(32'h5E08)] == 8'h55) io <= irqo;
		else if (io > 0) io <= io - 1;
		if (io == 0) begin irq <= 1'b1; io <= -1; end
	end
	// case 10, by its critic: +cxp=<n>: the Copper's write (+cw) n clocks behind each permission for a store of the screen's once the case has begun, +cxn=<k>: behind the k-th only; +ixp=<n>: an interrupt
	// n clocks behind it, +iw=<n>: which is taken back n clocks later, so that the program may go on without its handler.  +sndx=-1: the sound's question +snda clocks behind the first look at such a store
	logic quick = 1'b0; initial quick = $test$plusargs("quick") != 0;      // (with +ln=100 or less)
	int cxp = -1, cxn = 0, ixp = -1, iw = 0, kxp = 0, ca = -1, ia = -1, iv = -1; logic xq = 1'b0;
	initial begin void'($value$plusargs("cxp=%d", cxp)); void'($value$plusargs("cxn=%d", cxn)); void'($value$plusargs("ixp=%d", ixp)); void'($value$plusargs("iw=%d", iw)); end
	always_ff @(posedge clk) if (rst_n && dcase == 10 && (cxp >= 0 || ixp >= 0)) begin
		logic xx; xx = dut.backend.dcache.g_ext.xp && sh[ph(32'h5E08)] == 8'h55;
		xq <= xx;
		if (xx && !xq) begin kxp = kxp + 1; if (cxn == 0 || kxp == cxn) begin ca = cxp < 0 ? -1 : cxp + 1; ia = ixp < 0 ? -1 : ixp + 1; end end
		if (ca >= 0) ca = ca - 1; if (ia >= 0) ia = ia - 1; if (iv >= 0) iv = iv - 1;
		if (ca == 0) begin cmo = cmo == 16'd2000 ? 16'd1900 : 16'd2000;
			case (cw) 1, 2: tq.push_back({1'b0, 5'h1A, 16'h0B05}); 3: begin tq.push_back({1'b0, 5'h16, 16'h1106}); tq.push_back({1'b0, 5'h17, 16'd0}); end 4: begin tq.push_back({1'b0, 5'h1A, 16'd0}); tq.push_back({1'b0, 5'h1A, 16'h0101}); end default: tq.push_back({1'b0, 5'h13, cmo}); endcase end
		if (ia == 0) begin irq <= 1'b1; iv = iw == 0 ? -1 : iw + 1; end
		if (iv == 0) irq <= 1'b0;
	end
	// case 11: the search has met the clock that it looks for
	generate if (MAP) begin : g_met
		always_ff @(posedge clk) if (dcase == 11 && dut.backend.dcache.v2 && dut.backend.dcache.g_ext.nam && dut.backend.dcache.g_ext.cnt[IDLE]) $display("a name in the clock in which it ends");
		// the longest wait of a store of the screen's registers, from the first question to the store buffer, the most pushes in one, and the oldest permission
		int t0 = 0, xl = 0, xm = 0, tm = 0, tx = 0, np = 0, w = 0, wp = 0, ws = 0; logic xr = 1'b0;
		always_ff @(posedge clk) begin
			xr <= dut.backend.dcache.xrun;
			xl <= dut.backend.dcache.g_ext.xp ? xl + 1 : 0; if (rst_n && xl > xm) xm <= xl;
			if (m[ph(32'h5E08)] != 8'h55) tm <= now; else if (dut.backend.dcache.g_ext.xp && xl == 0) tx <= now - tm;
			if (!rst_n || irq) t0 <= 0;
			else if (t0 == 0 && dut.backend.dcache.g_ext.g_map.q_v && dut.backend.dcache.g_ext.g_map.c_p[2]) begin t0 <= now; np <= 0; end
			else if (t0 != 0) begin
				if (!xr && dut.backend.dcache.xrun) np <= np + 1;
				if (dut.backend.dcache.st_push && dut.backend.dcache.g_ext.g_map.c_p[2]) begin if (now - t0 > w) w <= now - t0; if (np > wp) wp <= np; ws <= ws + 1; t0 <= 0; end
			end
		end
		final $display("%0d asked stores of the screen, the longest wait %0d clocks, at most %0d pushes, a permission %0d clocks old; the last one %0d behind the case's begin", ws, w, wp, xm, tx);
	end endgenerate
endmodule
`default_nettype wire
