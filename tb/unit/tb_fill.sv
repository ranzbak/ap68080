// SPDX-License-Identifier: GPL-2.0-or-later
// The core while lines are being filled (doc/MEMORY.md section 2): random programs of loads and stores to a few lines, most of them of one
// set, straight through cold code.  +seeds=<n> (20) +first=<n> (1) +noerr  LONG=1: LONG_LINE
// Beside the program: chipset writes to the line on the bus (which change nothing), and in every second seed bus errors, each once, on any
// beat of a read.  The access error handler counts and returns, so the instruction runs again.
// Checked: registers and memory at the end against the bench's own model; an access error comes only for an operand or an instruction that
// holds the long word whose beat had an error, not for the rest of a line; and that all of this has happened.
`default_nettype none
module tb_fill #(parameter bit LONG = 0, B2B = 0, LWB = 0);
	localparam int AW = 20, HOT = 32'h10000;          // the lines: 64 KB up, addressed in the mirror at $01000000
	logic clk = 1'b0, rst_n = 1'b0;
	always #5 clk = !clk;
	logic [3:0] mem_blk; logic mem_lreq, mem_lroom, mem_lno, mem_wv, lq_busy;
	logic mem_req, mem_write, mem_instr, mem_line, mem_ack, mem_burst, mem_berr, halted, snoop_stb = 1'b0, tea_req;
	logic [1:0] mem_size; logic [2:0] mem_fc, xfer_fc, ev_fc; logic [3:0] ev_be;
	logic [31:0] mem_addr, mem_wdata, mem_rdata, snoop_addr = '0, xfer_addr, ev_addr, ev_data;
	logic xfer_v, xfer_rd, ev, ev_rd, ev_err;
	ap68080 #(.LONG_LINE(LONG), .STORE_B2B(B2B), .LINE_WB(LWB)) dut (.clk, .rst_n, .rst_req(1'b0), .rst_ack(), .mem_req, .mem_write, .mem_instr, .mem_size, .mem_line, .mem_blk, .mem_addr, .mem_wdata, .mem_fc, .mem_cach(),
		.mem_ack, .mem_burst, .mem_rdata, .mem_berr, .mem_lreq, .mem_lroom, .mem_lno, .mem_wv, .z2ram_ena(1'b0), .z3ram_base0(5'd0), .z3ram_ena0(1'b1), .z3ram_blk(16'd0), .z3ram_base2(8'd1),
		.z3ram_ena2(1'b0), .ichip_ena(1'b1), .chip8m(1'b0), .slow_cfg(2'd0), .z3ram_rtg(1'b0), .snoop_stb, .snoop_addr, .ext_stb(1'b0), .ext_addr('0), .ext_busy(1'b0), .ext_scr(1'b0), .ext_card(1'b0), .scr_n(7'd0), .scr_all(1'b0), .snd_req(1'b0), .snd_ln(26'd0), .snd_ok(), .ipl_n(3'b111), .ipl_v20(1'b0),
		.cacr_out(), .vbr_out(), .nresetout(), .cache_maint(), .debug_halted(halted), .debug_pc(), .debug_fe());
	mem_port_model #(.AW(AW), .MIRROR01(1)) mp (.clk, .nreset(rst_n), .mem_req, .mem_write, .mem_line, .mem_blk, .mem_size, .mem_addr, .mem_wdata, .mem_fc, .mem_ack, .mem_burst, .mem_berr, .mem_lreq, .mem_lroom, .mem_lno, .mem_wv, .lq_busy, .mem_rdata,
		.snoop_stb(), .snoop_addr(), .hold(1'b0), .tea_req, .ext_rdata(32'd0), .xfer_v, .xfer_rd, .xfer_addr, .xfer_fc, .ev, .ev_rd, .ev_err, .ev_addr, .ev_data, .ev_be, .ev_fc);

	//---------------------------------------------------------------- the program and its model
	typedef struct { int k, sz, n, m, a, off; } step_t;       // kind: 0 load, 1 store, 2 add, 3 moveq, 4 add Dm,Dn, 5 MOVEM out, 6 in, 7 others, 8 memory changed behind the cache, 9 store as noncachable
	step_t p [$];
	logic [7:0]  b [1 << AW];
	logic [31:0] d [8], a [8];
	int pc, seed, seeds, first, now, errors = 0, n_err = 0, n_ferr = 0, n_trap = 0, n_ctrap = 0, n_snoop = 0, n_clk = 0;
	task automatic w16(input logic [15:0] v); {b[pc], b[pc+1]} = v; pc += 2; endtask
	task automatic w32(input logic [31:0] v); w16(v[31:16]); w16(v[15:0]); endtask
	function automatic logic [31:0] rd(input logic [31:0] ad, input int n);
		rd = '0;
		for (int i = 0; i < n; i++) rd = {rd[23:0], b[AW'(ad + i)]};
	endfunction
	task automatic wr(input logic [31:0] ad, input int n, input logic [31:0] v);
		for (int i = 0; i < n; i++) b[AW'(ad + i)] = 8'(v >> (8 * (n - 1 - i)));
	endtask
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
			8, 9: begin wr(ad, 4, d[s.m]); d[s.n] = d[s.m]; end
			default: ;
		endcase
	endtask
	task automatic encode(input step_t s);
		logic [2:0] n, m, r; logic [1:0] z;
		n = 3'(s.n); m = 3'(s.m); r = 3'(s.a); z = s.sz == 0 ? 2'b01 : s.sz == 1 ? 2'b11 : 2'b10;
		case (s.k)
			0: begin w16({2'b00, z, n, 3'b000, 3'b101, r}); w16(16'(s.off)); end
			1: begin w16({2'b00, z, r, 3'b101, 3'b000, n}); w16(16'(s.off)); end
			2: begin w16({4'hD, n, 3'b010, 3'b101, r}); w16(16'(s.off)); end
			3: w16({4'h7, n, 1'b0, 8'(s.off)});
			4: w16({4'hD, n, 6'b010000, m});
			5: begin w16({13'b0100_1000_1110_1, r}); w16(16'hF << s.n); w16(16'(s.off)); end
			6: begin w16({13'b0100_1100_1110_1, r}); w16(16'hF << s.n); w16(16'(s.off)); end
			8: begin                                                    // load (a miss, often); CPUSHL DC,(An); store past the cache; load
				w16({4'h2, n, 3'b000, 3'b101, r}); w16(16'(s.off));
				w16({13'b1111_0100_0110_1, r});
				w16({13'b0010_0011_1100_0, m}); w32(32'(AW'(a[s.a])) + 32'(s.off));
				w16({4'h2, n, 3'b000, 3'b101, r}); w16(16'(s.off));
			end
			9: begin                                                    // load; DTT0: noncachable; store; DTT0 as before; load
				w16({4'h2, n, 3'b000, 3'b101, r}); w16(16'(s.off));
				w16(16'h2C7C); w32(32'h0100C040); w32(32'h4E7BE006);
				w16({4'h2, r, 3'b101, 3'b000, m}); w16(16'(s.off));
				w16(16'h2C7C); w32(seed[2] ? 32'h0100C020 : 32'h0100C000); w32(32'h4E7BE006);
				w16({4'h2, n, 3'b000, 3'b101, r}); w16(16'(s.off));
			end
			default: case (s.m)
				0: w16(16'h4E71);
				1: w16({13'b1111_0100_0110_1, r});                  // CPUSHL DC,(An)
				2: w16(s.off < 20 ? 16'hF478 : 16'h4E71);           // CPUSHA DC
				3: w16(s.off < 20 ? 16'hF498 : 16'h4E71);           // CINVA IC
				4: w16({13'b1111_0100_0111_0, r} & 16'hF4F7);       // CPUSHP DC,(An)
				default: begin                                      // BRA.S over up to 40 words that are no program
					n = 3'(s.off);
					w16(16'h6000 | 16'(8 * (int'(n) + 1)));
					repeat (4 * (int'(n) + 1)) w16(16'h4AFC);
				end
			endcase
		endcase
	endtask
	task automatic build();
		int top, near;
		void'($urandom(seed));
		p.delete();
		foreach (b[i]) b[i] = 8'($urandom);
		for (pc = 0; pc < 32'h400; ) w32(pc == 0 ? 32'h6000 : pc == 4 ? 32'h400 : pc == 8 ? 32'h300 : 32'h380);
		pc = 32'h300; w32(32'h23EF0014); w32(32'h5F04); w16(16'h4E73);     // MOVE.L 20(SP),$5F04.L; RTE
		pc = 32'h380; w16(16'h60FE);
		pc = 32'h400;
		w16(16'h203C); w32(seed[2] ? 32'h0100C020 : 32'h0100C000); w32(32'h4E7B0006);      // DTT0: copyback or write-through
		w16(16'h203C); w32(32'h80008000); w32(32'h4E7B0002);                               // CACR
		for (int i = 0; i < 6; i++) begin
			a[i] = 32'h01000000 + 32'(HOT + i * 'h4000 + (seed % 5 == 3 ? $urandom_range(15) * 64 : $urandom_range(1) * 64));
			w16(16'h207C | 16'(i << 9)); w32(a[i]);
		end
		for (int i = 0; i < 7; i++) begin d[i] = $urandom; w16(16'h203C | 16'(i << 9)); w32(d[i]); end
		d[7] = 32'd2; w16(16'h7E02);
		top = pc;
		near = $urandom_range(5);
		repeat (400) begin
			step_t s;
			int x;
			x = $urandom_range(99);
			s.k = x < 3 ? 8 : x < 5 ? 9 : x < 40 ? 0 : x < 62 ? 1 : x < 70 ? 2 : x < 78 ? 3 : x < 86 ? 4 : x < 89 ? 5 : x < 92 ? 6 : 7;
			s.sz = $urandom_range(3); s.n = $urandom_range(s.k == 5 || s.k == 6 ? 3 : 6); s.m = $urandom_range(s.k == 7 ? 5 : 6);
			if ($urandom_range(5) == 0) near = $urandom_range(5);           // (a few accesses to one line, then to another)
			s.a = near; s.off = $urandom_range(s.k == 3 ? 255 : 63);
			if (s.k >= 8 || (s.k < 3 && $urandom_range(1) == 0)) s.off &= ~3;
			if (s.k >= 8 && s.m == s.n) s.m = (s.n + 1) % 7;
			p.push_back(s);
			encode(s);
		end
		w16(16'h51CF); w16(16'(top - pc));                                 // DBRA D7
		w16(16'h48F9); w16(16'h007F); w32(32'h5000);                       // MOVEM.L D0-D6,$5000.L
		w16(16'hF478);
		w16(16'h23FC); w32(32'h600DF00D); w32(32'h5E00); w16(16'hF478); w16(16'h60FE);
		if (pc > 32'h4F00) begin $display("FAIL fill: the program is too long"); $finish; end
		for (int i = 0; i < (1 << (AW - 2)); i++) mp.mem[i] = {b[4*i], b[4*i+1], b[4*i+2], b[4*i+3]};
		repeat (3) foreach (p[i]) model(p[i]);
	endtask

	//---------------------------------------------------------------- beside the program
	logic [31:0] err_a = '0; logic err_v = 1'b0, err_c = 1'b0, errs = 1'b0; int quiet = 0;
	assign tea_req = errs && err_v && xfer_v && xfer_rd && quiet == 0 && (err_c || xfer_fc == 3'd5);
	task automatic fail(input string s);
		errors++; if (errors < 10) $display("FAIL fill seed %0d clock %0d: %s", seed, now, s);
	endtask
	always_ff @(posedge clk) begin
		now <= now + 1; n_clk <= n_clk + 1;
		err_v <= $urandom_range(9) == 0; err_c <= $urandom_range(49) == 0;                              // (the beat of this clock, if there is one)
		snoop_stb <= rst_n && $urandom_range(mem_req && mem_instr ? 15 : 200) == 0;
		snoop_addr <= mem_req ? mem_addr : 32'(HOT);
		if (snoop_stb && mem_req && mem_instr) n_snoop <= n_snoop + 1;
		if (quiet != 0) quiet <= quiet - 1;
		if (ev && ev_err) begin
			err_a <= ev_addr; quiet <= 3000;                            // (the handler and its first fetches run without errors)
			if (ev_fc == 3'd5 && mem_line) n_err <= n_err + 1;
			if (ev_fc == 3'd6) n_ferr <= n_ferr + 1;
		end
		if (ev && !ev_rd && ev_addr == 32'h5F04) begin                 // the frame's fault address
			if (ev_data >= 32'h01000000) n_trap <= n_trap + 1; else n_ctrap <= n_ctrap + 1;
			if (ev_data > err_a + 3 || ev_data + 3 < err_a) fail($sformatf("access error at %08x, the last bus error was at %08x", ev_data, err_a));
		end
	end

	initial begin
		if (!$value$plusargs("seeds=%d", seeds)) seeds = 20;
		if (!$value$plusargs("first=%d", first)) first = 1;
		for (seed = first; seed < first + seeds && errors == 0; seed++) begin
			rst_n = 1'b0; errs = 1'b0;
			repeat (4) @(posedge clk);
			#1 build();
			mp.wait_rand = seed[1]; mp.wait_n = seed % 3; mp.slowack = seed % 5 == 1 ? 12 : seed % 5 == 2 ? 3 : 0; mp.noburst = seed % 7 == 3; mp.gap16 = seed[2] ? seed % 11 : 0;
			#1 rst_n = 1'b1; now = 0;
			while (mp.mem['h5E00 >> 2] != 32'h600DF00D && now < 2000000 && !halted && errors == 0) begin
				@(posedge clk); #1 errs = seed[0] && now > 2000 && !$test$plusargs("noerr");
			end
			errs = 1'b0;
			repeat (300) @(posedge clk);
			#1;
			if (now >= 2000000 || halted) fail(halted ? "halted" : "the program does not end");
			for (int i = 0; i < 7; i++) if (mp.mem['h5000 / 4 + i] != d[i]) fail($sformatf("D%0d is %08x, not %08x", i, mp.mem['h5000 / 4 + i], d[i]));
			for (int i = HOT / 4; i < (1 << (AW - 2)); i++)
				if (mp.mem[i] != {b[4*i], b[4*i+1], b[4*i+2], b[4*i+3]}) fail($sformatf("memory at %05x is %08x, not %08x", 4 * i, mp.mem[i], {b[4*i], b[4*i+1], b[4*i+2], b[4*i+3]}));
		end
		errors += mp.bad;
		$display("%0d clocks, %0d chipset writes to a line on its way, %0d bus errors in data lines, %0d in code; access errors: %0d data, %0d code", n_clk, n_snoop, n_err, n_ferr, n_trap, n_ctrap);
		if (seeds >= 20 && (n_snoop < 1000 || (!$test$plusargs("noerr") && (n_err < 100 || n_ferr < 20 || n_trap < 20 || n_trap + 20 > n_err)))) fail("too little has happened");
		if (errors == 0) $display("PASS fill seeds %0d to %0d", first, first + seeds - 1); else $display("FAIL fill: %0d errors", errors);
		$finish;
	end
endmodule
`default_nettype wire
