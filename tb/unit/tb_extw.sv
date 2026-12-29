// SPDX-License-Identifier: GPL-2.0-only
// The data cache beside a unit that reads and writes memory behind it (EXT_WRITER, doc/MEMORY.md section 4): random programs against a model.
// PIPES=<1, 2>  +seeds=<n> (20) +first=<n> (1) +nofence (planted fault of the wrapper: a job is taken while a posted store has not reached memory)
//
// The unit is a drawing unit in small: $DFF250 source, $DFF254 target, $DFF25E length and go; target byte += source byte + 1, 16 bytes at a time, a line every second
// clock at best, bytes beside its own left alone.  Up to 100 jobs wait.  $DFF264 bit 0: a job waits or runs.  The memory behind the port posts one store.
// The program follows the rules of doc/MEMORY.md: until it has seen the unit idle it does not write what a job reads or writes, and does not rely on what it reads of a target.
// It does read there (into D6, which nothing looks at), and stores right beside it.  An interrupt handler stores into one of these lines too.  Lines A4 and A5 are the
// graphics card's (z3ram_rtg: cached, write-through), the others copyback in three seeds of four.
// Checked: registers and memory at the end; first of all a line of the card read, changed by the unit and read again; a job waits for the posted store only, however busy the CPU is; that all of this has happened.
`default_nettype none
module tb_extw #(parameter int PIPES = 2);
	localparam int AW = 20, HOT = 32'h10000, HC = HOT + 60, HC2 = 32'hF0C0;
	logic clk = 1'b0, rst_n = 1'b0;
	always #5 clk = !clk;
	logic mem_req, mem_write, mem_line, mem_ack, mem_burst, mem_berr, halted, xfer_v, xfer_rd, ev, ev_rd, ev_err, hold;
	logic [1:0] mem_size; logic [2:0] mem_fc, xfer_fc, ev_fc; logic [3:0] ev_be;
	logic [31:0] mem_addr, mem_wdata, mem_rdata, xfer_addr, ev_addr, ev_data;
	logic ext_stb = 1'b0, ext_busy; logic [31:0] ext_addr = '0; logic irq = 1'b0;
	ap68080 #(.PIPES(PIPES), .EXT_WRITER(1'b1), .EXT_IDLE(10)) dut (.clk, .rst_n, .rst_req(1'b0), .rst_ack(), .mem_req, .mem_write, .mem_instr(), .mem_size, .mem_line, .mem_addr, .mem_wdata, .mem_fc, .mem_cach(),
		.mem_ack, .mem_burst, .mem_rdata, .mem_berr, .z2ram_ena(1'b0), .z3ram_base0(5'b01000), .z3ram_ena0(1'b1), .z3ram_blk(16'd0), .z3ram_base2(8'd1),
		.z3ram_ena2(1'b1), .ichip_ena(1'b1), .slow_cfg(2'd0), .z3ram_rtg(1'b1), .snoop_stb(1'b0), .snoop_addr(32'd0), .ext_stb, .ext_addr(ext_addr[21:6]), .ext_busy, .ipl_n(irq ? 3'b011 : 3'b111),
		.cacr_out(), .vbr_out(), .nresetout(), .cache_maint(), .debug_halted(halted), .debug_pc(), .debug_fe());
	logic [31:0] rdata;
	mem_port_model #(.AW(AW), .EXT(1)) mp (.clk, .nreset(rst_n), .mem_req, .mem_write, .mem_line, .mem_size, .mem_addr, .mem_wdata, .mem_fc, .mem_ack, .mem_burst, .mem_berr, .mem_rdata,
		.snoop_stb(), .snoop_addr(), .hold, .tea_req(1'b0), .ext_rdata(rdata), .xfer_v, .xfer_rd, .xfer_addr, .xfer_fc, .ev, .ev_rd, .ev_err, .ev_addr, .ev_data, .ev_be, .ev_fc);

	//---------------------------------------------------------------- memory: bytes; one posted store
	typedef struct { logic [31:0] s, d; int n; } job_t;
	logic [7:0]  m [1 << AW];
	logic        pv = 1'b0; logic [AW-1:0] pa; logic [31:0] pd; logic [3:0] pb; int pn;
	job_t q [$]; job_t j;
	logic [31:0] rs = '0, rt = '0;
	logic        run = 1'b0, nofence;
	int jo, jgap, jq, qn = 0, fw = 0, fw_max = 0;
	wire  dev  = xfer_addr[31:12] == 20'h00DFF;
	wire  go_w = dev && !xfer_rd && xfer_addr[11:2] == 10'(12'h25C >> 2);
	assign hold     = xfer_v && ((pv && (!dev || (go_w && !nofence))) || (dev && !xfer_rd && qn >= jq));
	assign ext_busy = qn != 0;
	wire [AW-1:0] ra = {xfer_addr[AW-1:2], 2'b00};
	assign rdata    = dev ? {15'd0, qn != 0, 16'd0} : {m[ra], m[ra + 1], m[ra + 2], m[ra + 3]};
	int now, n_job = 0, n_ln = 0, n_irq = 0, n_ent = 0, n_drop = 0, n_kill = 0, n_blk = 0, n_cut = 0, n_poll = 0, n_edge = 0, aim = 0, fcnt = 0, flen = 0, errors = 0, seed, seeds, first, irqs;
	always_ff @(posedge clk) begin
		now <= now + 1;
		ext_stb <= 1'b0;
		if (pv) begin
			pn <= pn - 1;
			if (pn == 0) begin
				pv <= 1'b0;
				for (int i = 0; i < 4; i++) if (pb[3-i]) m[pa + AW'(i)] <= pd[8*(3-i) +: 8];
			end
		end
		if (ev && !ev_rd) begin
			if (ev_addr[31:12] != 20'h00DFF) begin
				pv <= 1'b1; pa <= {ev_addr[AW-1:2], 2'b00}; pd <= ev_data; pb <= ev_be; pn <= $urandom_range(3) == 0 ? $urandom_range(30) : 0;
				if (ev_addr == 32'h5F10) begin irq <= 1'b0; irqs <= irqs + 1; end
			end
			else case (ev_addr[11:0])
				12'h250: rs <= ev_data;
				12'h254: rt <= ev_data;
				12'h25E: begin q.push_back('{rs, rt, int'(ev_data[15:0])}); n_job <= n_job + 1; end
				default: begin errors++; $display("FAIL extw: a write to %08x", ev_addr); end
			endcase
		end
		if (!irq && rst_n && now > 1500 && $urandom_range(seed[3] ? 400 : 4000) == 0) irq <= 1'b1;
		fcnt <= dut.backend.dcache.filling ? fcnt + 1 : 0;
		if (!dut.backend.dcache.filling && fcnt != 0) flen <= fcnt;
		if (dut.backend.dcache.g_ext.x1 && !dut.backend.dcache.filling && dut.backend.dcache.fl_ln[21:6] == dut.backend.dcache.g_ext.ln1 && fcnt != 0) n_edge <= n_edge + 1;
		// the unit
		if (jgap != 0) jgap <= jgap - 1;
		else if (q.size() != 0) begin
			int o;
			j = q[0];
			o = run ? jo : 0;
			// a job of 7 bytes waits for a fill and aims at one of its clocks, more often at the last ones: the drop has the fewest guards there
			if (!run && j.n == 7 && aim < 300) begin
				aim <= aim + 1;
				if (dut.backend.dcache.filling) begin aim <= 300; jgap <= $urandom_range(2) == 0 || flen < 6 ? $urandom_range(flen) : flen - 6 + $urandom_range(7); end
			end
			else if (!run && j.n == 5 && aim < 2) begin aim <= aim + 1; jgap <= 1500; end    // (longer than 2**EXT_IDLE clocks: only ext_busy says that the unit is in use)
			else if (!run && j.n != 7 && j.n != 5 && $urandom_range(3) == 0) jgap <= $urandom_range(300);
			else begin
				run <= 1'b1;
				ext_stb <= 1'b1; ext_addr <= (j.d + 32'(o)) & ~32'hF; n_ln <= n_ln + 1;
				do begin
					m[AW'(j.d + 32'(o))] <= m[AW'(j.d + 32'(o))] + m[AW'(j.s + 32'(o))] + 8'd1;
					o++;
				end while (o < j.n && ((j.d + 32'(o)) & 32'hF) != 0);
				jo <= o;
				jgap <= $urandom_range(2) != 0 ? 1 : $urandom_range(60);
				if (o >= j.n) begin void'(q.pop_front()); run <= 1'b0; aim <= 0; end
			end
		end
		qn <= q.size();
		// a job's own write waits for the one posted store, not for the CPU to have none
		fw <= xfer_v && go_w && hold && qn < jq ? fw + 1 : 0;
		if (fw > fw_max) fw_max <= fw;
		if (fw > 40) begin errors++; $display("FAIL extw seed %0d: a job has waited %0d clocks for a store", seed, fw); end
		if (xfer_v && dev && xfer_rd) n_poll <= n_poll + 1;
		if (dut.backend.dcache.xrun && dut.backend.dcache.k_fl) n_ent <= n_ent + 1;
		if (dut.backend.dcache.dp_go) n_drop <= n_drop + 1;
		if (dut.backend.dcache.fl_kill && dut.backend.dcache.filling && dut.backend.dcache.dr_done) n_kill <= n_kill + 1;
		if (dut.backend.dcache.dp != '0 && !dut.backend.dcache.dp_go) n_blk <= n_blk + 1;
		if (dut.backend.ex_ag && dut.backend.ex_flt) n_cut <= n_cut + 1;
	end

	//---------------------------------------------------------------- the program and its model
	typedef struct { int k, sz, n, m, a, off, d, doff, len; } step_t;     // 0 load, 1 store, 2 add, 3 moveq, 4 add Dm,Dn, 5 MOVEM out, 6 in, 7 others, 8 job, 9 poll, 10 delay
	step_t p [$];
	logic [7:0]  b [1 << AW];
	logic [1:0]  own [1 << AW];                       // until the next poll: 1 a job reads it, 2 a job writes it, 3 the handler's
	logic [31:0] d [8], a [8];
	int pc;
	task automatic w16(input logic [15:0] v); {b[pc], b[pc+1]} = v; pc += 2; endtask
	task automatic w32(input logic [31:0] v); w16(v[31:16]); w16(v[15:0]); endtask
	function automatic logic [31:0] rd(input logic [31:0] ad, input int n);
		rd = '0;
		for (int i = 0; i < n; i++) rd = {rd[23:0], b[AW'(ad + 32'(i))]};
	endfunction
	task automatic wr(input logic [31:0] ad, input int n, input logic [31:0] v);
		for (int i = 0; i < n; i++) b[AW'(ad + 32'(i))] = 8'(v >> (8 * (n - 1 - i)));
	endtask
	function automatic int most(input logic [31:0] ad, input int n);       // the strictest owner of these bytes
		most = 0;
		for (int i = 0; i < n; i++) if (int'(own[AW'(ad + 32'(i))]) > most) most = int'(own[AW'(ad + 32'(i))]);
	endfunction
	task automatic model(input step_t s);
		logic [31:0] ad, v;
		int n;
		n  = s.sz == 0 ? 1 : s.sz == 1 ? 2 : 4;
		ad = a[s.a] + 32'(s.off);
		case (s.k)
			0: begin v = rd(ad, n); d[s.n] = n == 1 ? {d[s.n][31:8], v[7:0]} : n == 2 ? {d[s.n][31:16], v[15:0]} : v; end
			1: wr(ad, n, d[s.n]);
			2: d[s.n] += rd(ad, 4);
			3: d[s.n] = {{24{s.off[7]}}, 8'(s.off)};
			4: d[s.n] += d[s.m];
			5: for (int i = 0; i < 4; i++) wr(ad + 32'(4 * i), 4, d[s.n + i]);
			6: for (int i = 0; i < 4; i++) d[s.n + i] = rd(ad + 32'(4 * i), 4);
			8: for (int i = 0; i < s.len; i++) b[AW'(a[s.d] + 32'(s.doff + i))] += b[AW'(ad + 32'(i))] + 8'd1;
			default: ;
		endcase
	endtask
	task automatic encode(input step_t s);
		logic [2:0] n, mm, r; logic [1:0] z;
		n = 3'(s.n); mm = 3'(s.m); r = 3'(s.a); z = s.sz == 0 ? 2'b01 : s.sz == 1 ? 2'b11 : 2'b10;
		case (s.k)
			0: begin w16({2'b00, z, n, 3'b000, 3'b101, r}); w16(16'(s.off)); end
			1: begin w16({2'b00, z, r, 3'b101, 3'b000, n}); w16(16'(s.off)); end
			2: begin w16({4'hD, n, 3'b010, 3'b101, r}); w16(16'(s.off)); end
			3: w16({4'h7, n, 1'b0, 8'(s.off)});
			4: w16({4'hD, n, 6'b010000, mm});
			5: begin w16({13'b0100_1000_1110_1, r}); w16(16'hF << s.n); w16(16'(s.off)); end
			6: begin w16({13'b0100_1100_1110_1, r}); w16(16'hF << s.n); w16(16'(s.off)); end
			8: begin
				w16(16'h23FC); w32(a[s.a] + 32'(s.off));  w32(32'h00DFF250);
				w16(16'h23FC); w32(a[s.d] + 32'(s.doff)); w32(32'h00DFF254);
				w16(16'h33FC); w16(16'(s.len));           w32(32'h00DFF25E);
			end
			9: begin w16(16'h3C39); w32(32'h00DFF264); w16(16'h66F8); end              // MOVE.W $DFF264,D6; BNE.S
			10: begin w16({8'h7C, 1'b0, 7'(s.off)}); w16(16'h4E71); w16(16'h51CE); w16(16'hFFFC); end    // MOVEQ, NOP, DBRA D6
			default: case (s.m)
				0: w16(16'h4E71);
				1: w16({13'b1111_0100_0110_1, r});                  // CPUSHL DC,(An)
				2: w16(s.off < 20 ? 16'hF478 : 16'h4E71);           // CPUSHA DC
				3: w16(s.off < 20 ? 16'hF498 : 16'h4E71);           // CINVA IC
				default: w16({13'b1111_0100_0111_0, r});            // CPUSHP DC,(An)
			endcase
		endcase
	endtask
	task automatic idle();
		foreach (own[i]) if (own[i] != 2'd3) own[i] = 2'd0;
	endtask
	task automatic build();
		int top, near;
		step_t s;
		void'($urandom(seed));
		p.delete();
		foreach (b[i]) b[i] = 8'($urandom);
		foreach (own[i]) own[i] = 2'd0;
		for (pc = 0; pc < 32'h400; ) w32(pc == 0 ? 32'h0100_E800 : pc == 4 ? 32'h400 : pc == 'h70 ? 32'h300 : 32'h380);
		pc = 32'h300;                                                       // level 4: ADDQ.L #1 to two counters, CPUSHA DC in some seeds, the request goes, RTE
		w16(16'h52B9); w32(32'h01000000 + HC); w16(16'h52B9); w32(32'h01000000 + HC2);
		w16(seed % 3 == 0 ? 16'hF478 : 16'h4E71);
		w16(16'h33FC); w16(16'd0); w32(32'h5F10); w16(16'h4E73);
		pc = 32'h380; w16(16'h60FE);
		pc = 32'h400;
		w16(16'h203C); w32(seed[1:0] != 2'd3 ? 32'h0100C020 : 32'h0100C000); w32(32'h4E7B0006);     // DTT0: copyback or write-through
		w16(16'h203C); w32(32'h80008000); w32(32'h4E7B0002);                                        // CACR
		wr(32'(HC), 4, 0); wr(32'(HC2), 4, 0);
		for (int i = 0; i < 4; i++) own[HC + i] = 2'd3;
		for (int i = 0; i < 6; i++) begin
			a[i] = (i >= 4 ? 32'h40000000 : 32'h01000000) + 32'(HOT + i * 'h4000 + (i != 0 && seed[2] ? $urandom_range(3) * 64 : 0));
			w16(16'h207C | 16'(i << 9)); w32(a[i]);
		end
		for (int i = 0; i < 6; i++) begin d[i] = $urandom; w16(16'h203C | 16'(i << 9)); w32(d[i]); end
		w16(16'h7E02); w16(16'h46FC); w16(16'h2000);                         // D7: rounds; SR
		top = pc;
		near = $urandom_range(5);
		// first of all, in every seed: a line of the card and a copyback line are read, the unit changes them, they are read again
		for (int i = 0; i < 2; i++) begin
			s = '{k: 0, sz: 2, n: i, m: 0, a: i == 0 ? 4 : 1, off: 64, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s.k = 8; s.d = s.a; s.doff = 60; s.a = 2; s.len = 12; p.push_back(s); encode(s);
			s.k = 9; p.push_back(s); encode(s);
			s.k = 0; s.a = s.d; p.push_back(s); encode(s);
		end
		// then the unit writes into a line that is being filled, or into one that is there while another is filled, in each clock of the fill sooner or later:
		// CPUSHL, a job, 0 to 15 NOPs, a load into D6, poll, load
		for (int i = 0; i < 16; i++) begin
			int t, f;
			t = i[0] ? 4 : 1; f = i[1] ? 0 : t;
			s = '{k: 7, sz: 2, n: 0, m: 1, a: f, off: 0, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s = '{k: 0, sz: 2, n: 5, m: 0, a: t, off: 8, d: 0, doff: 0, len: 0}; if (f != t) begin p.push_back(s); encode(s); end
			s = '{k: 8, sz: 2, n: 0, m: 0, a: 2, off: 64, d: t, doff: 8, len: 7}; p.push_back(s); encode(s);
			s.k = 7; repeat ($urandom_range(15)) begin p.push_back(s); encode(s); end
			s = '{k: 0, sz: 2, n: 6, m: 0, a: f, off: 8, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s.k = 9; p.push_back(s); encode(s);
			s.k = 0; s.n = i % 6; s.a = t; p.push_back(s); encode(s);
		end
		// a job that begins after 2**EXT_IDLE clocks; bytes are stored beside its own just before
		s = '{k: 8, sz: 2, n: 0, m: 0, a: 2, off: 64, d: 1, doff: 8, len: 5}; p.push_back(s); encode(s);
		s = '{k: 10, sz: 0, n: 0, m: 0, a: 1, off: 127, d: 0, doff: 0, len: 0}; repeat (2) begin p.push_back(s); encode(s); end
		s.k = 1; s.off = 14; p.push_back(s); encode(s); s.n = 1; s.off = 20; p.push_back(s); encode(s);
		s.k = 9; p.push_back(s); encode(s);
		s.k = 0; s.sz = 2; s.off = 8; p.push_back(s); encode(s);
		repeat (300) begin
			int x, n, lim;
			x = $urandom_range(99);
			s.k = x < 38 ? 0 : x < 58 ? 1 : x < 64 ? 2 : x < 69 ? 3 : x < 74 ? 4 : x < 77 ? 5 : x < 80 ? 6 : x < 85 ? 7 : x < 94 ? 8 : x < 98 ? 9 : 10;
			s.sz = $urandom_range(2); s.n = $urandom_range(s.k == 5 || s.k == 6 ? 2 : 5); s.m = $urandom_range(s.k == 7 ? 4 : 5);
			if ($urandom_range(4) == 0) near = $urandom_range(5);           // (a few accesses to one line, then to another)
			s.a = near; s.off = $urandom_range(s.k == 3 ? 255 : 111);
			if (s.k < 3 && $urandom_range(1) == 0) s.off &= ~3;
			n = s.k == 5 || s.k == 6 ? 16 : s.k == 2 || s.sz == 2 ? 4 : s.sz + 1;
			lim = most(a[s.a] + 32'(s.off), n);
			case (s.k)
				0: if (lim >= 2) s.n = 6;                                    // a target: into D6
				2: if (lim >= 2) s.n = 6;
				1, 5: if (lim != 0) continue;
				6: if (lim >= 2) continue;
				8: begin
					s.d = $urandom_range(5); s.len = $urandom_range(3) == 0 ? $urandom_range(120, 1) : $urandom_range(20, 1);
					s.doff = $urandom_range(128 - s.len); s.off = $urandom_range(128 - s.len);
					if (s.d == s.a || most(a[s.a] + 32'(s.off), s.len) == 3 || most(a[s.d] + 32'(s.doff), s.len) == 3) continue;
					for (int i = 0; i < s.len; i++) begin
						if (own[AW'(a[s.a] + 32'(s.off + i))] == 2'd0) own[AW'(a[s.a] + 32'(s.off + i))] = 2'd1;
						own[AW'(a[s.d] + 32'(s.doff + i))] = 2'd2;
					end
				end
				9: idle();
				10: s.off = $urandom_range(127);
				default: ;
			endcase
			p.push_back(s);
			encode(s);
		end
		s.k = 9; idle(); p.push_back(s); encode(s);
		w16(16'h51CF); w16(16'(top - pc));                                 // DBRA D7
		w16(16'h46FC); w16(16'h2700);
		w16(16'h48F9); w16(16'h003F); w32(32'h5000);                       // MOVEM.L D0-D5,$5000.L
		w16(16'hF478);
		w16(16'h23FC); w32(32'h600DF00D); w32(32'h5E00); w16(16'hF478); w16(16'h60FE);
		if (pc > 32'h4F00) begin $display("FAIL extw: the program is too long"); $finish; end
		foreach (m[i]) m[i] = b[i];
		repeat (3) foreach (p[i]) model(p[i]);
	endtask
	task automatic fail(input string s);
		errors++; if (errors < 10) $display("FAIL extw seed %0d clock %0d: %s", seed, now, s);
	endtask
	initial begin
		if (!$value$plusargs("seeds=%d", seeds)) seeds = 20;
		if (!$value$plusargs("first=%d", first)) first = 1;
		nofence = $test$plusargs("nofence") != 0;
		for (seed = first; seed < first + seeds && errors == 0; seed++) begin
			rst_n = 1'b0;
			repeat (4) @(posedge clk);
			#1 build();
			q.delete(); run = 1'b0; jgap = 0; aim = 0; pv = 1'b0; irq = 1'b0; irqs = 0;
			jq = seed % 3 == 0 ? 100 : seed % 3 == 1 ? 2 : 8;
			mp.wait_rand = seed[1]; mp.wait_n = seed % 3; mp.slowack = seed % 5 == 1 ? 12 : seed % 5 == 2 ? 28 : 0; mp.wrack = seed % 5 == 2 ? 7 : -1; mp.noburst = seed % 7 == 3;
			#1 rst_n = 1'b1; now = 0;
			// (seed 507 needs 5,000,000 clocks: slow memory, a CPUSHA in the handler that takes longer than 2**EXT_IDLE, an interrupt every 2,450 clocks)
			while ({m['h5E00], m['h5E01], m['h5E02], m['h5E03]} != 32'h600DF00D && now < 10000000 && !halted && errors == 0) @(posedge clk);
			repeat (300) @(posedge clk);
			#1;
			if (now >= 10000000 || halted) fail(halted ? "halted" : "the program does not end");
			for (int i = 0; i < 6; i++) if ({m['h5000 + 4*i], m['h5001 + 4*i], m['h5002 + 4*i], m['h5003 + 4*i]} != d[i])
				fail($sformatf("D%0d is %08x, not %08x", i, {m['h5000 + 4*i], m['h5001 + 4*i], m['h5002 + 4*i], m['h5003 + 4*i]}, d[i]));
			wr(32'(HC), 4, 32'(irqs)); wr(32'(HC2), 4, 32'(irqs));
			for (int i = 'hF0C0; i < (1 << AW); i++) if (m[i] != b[i]) fail($sformatf("memory at %05x is %02x, not %02x", i, m[i], b[i]));
			n_irq += irqs;
		end
		errors += mp.bad;
		$display("%0d jobs, %0d lines; %0d pushes at the unit's first use, %0d ended by an interrupt (%0d interrupts); %0d lines dropped, %0d fills not kept, %0d drops waited, %0d in the clock behind a fill; %0d polls; a job waited %0d clocks at most for the posted store",
			n_job, n_ln, n_ent, n_cut, n_irq, n_drop, n_kill, n_blk, n_edge, n_poll, fw_max);
		if (seeds >= 20 && (n_ent < 100 || n_cut < 10 || n_irq < 200 || n_drop < 1000 || n_kill < 5 || n_blk < 1 || n_edge < 1 || fw_max == 0)) fail("too little has happened");
		if (errors == 0) $display("PASS extw seeds %0d to %0d", first, first + seeds - 1); else $display("FAIL extw: %0d errors", errors);
		$finish;
	end
endmodule
`default_nettype wire
