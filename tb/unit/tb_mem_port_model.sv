// SPDX-License-Identifier: GPL-2.0-or-later
// A small bus master against tb/mem_port_model.sv, in every mode: data, burst order, wait clocks, bus errors, snoops, and the
// model's own handshake checks (each must fire).
module tb_mem_port_model;
	logic clk = 0;
	always #5 clk = ~clk;
	logic nreset = 0;
	logic mem_req = 0, mem_write = 0, mem_line = 0;
	logic [3:0] mem_blk = 0;
	logic [1:0] mem_size = 0;
	logic [31:0] mem_addr = 0, mem_wdata = 0;
	logic [2:0] mem_fc = 3'd5;
	logic mem_ack, mem_burst, mem_berr, snoop_stb;
	logic [31:0] mem_rdata, snoop_addr;
	logic ev, ev_rd, ev_err, xfer_v, xfer_rd;
	logic [31:0] ev_addr, ev_data, xfer_addr;
	logic [3:0] ev_be;
	logic [2:0] ev_fc, xfer_fc;
	mem_port_model #(.AW(16)) u (.*, .hold(1'b0), .tea_req(1'b0), .ltea_req(1'b0), .ext_rdata(32'd0), .mem_lroom(), .mem_lno(), .lq_busy(), .mem_lreq(1'b0), .mem_wv(1'b0));

	logic [7:0] sh [65536];          // what the memory must hold
	int errors = 0, clocks = 0, snoops = 0, beats = 0, first = 0;
	always @(posedge clk) begin
		clocks <= clocks + 1;
		if (snoop_stb) snoops <= snoops + 1;
	end
	function automatic logic [31:0] shl(input logic [31:0] a);
		return {sh[a[15:0]], sh[a[15:0] + 1], sh[a[15:0] + 2], sh[a[15:0] + 3]};
	endfunction
	task automatic check(input logic ok, input string what, input logic [31:0] got, input logic [31:0] exp);
		if (!ok) begin
			errors++;
			if (errors < 20) $display("FAIL %s: got %08x expected %08x, addr %08x", what, got, exp, mem_addr);
		end
	endtask

	// a master with registers: it samples at the clock edge and its outputs change just after it
	// (in an initial block Verilator turns <= into =, which would race with the model: doc/TRAPS.md B11)
	logic s_ack, s_berr, s_burst;
	logic [31:0] s_rdata;
	task automatic tick();
		@(posedge clk);
		s_ack = mem_ack; s_berr = mem_berr; s_burst = mem_burst; s_rdata = mem_rdata;
		#1;
	endtask

	// one request; err: it ended in mem_berr; n: the beats before that
	task automatic request(input logic wr, input logic line, input logic [1:0] sz, input logic [31:0] a, input logic [31:0] d,
	                       output logic err, output int n);
		int t0, last;
		logic burst;
		mem_req = 1; mem_write = wr; mem_line = line; mem_size = sz; mem_addr = a; mem_wdata = d;
		tick();
		t0 = clocks; last = 0; n = 0; err = 0; burst = line && !u.noburst;
		forever begin
			tick();
			if (s_berr) begin
				check(!s_ack, "mem_ack with mem_berr", 1, 0);
				err = 1;
				break;
			end
			if (!s_ack) continue;
			if (n == 0) first = clocks - t0;
			else if (!u.wait_rand) check(clocks - last == 1 + u.wait_n, "clocks between beats", clocks - last, 1 + u.wait_n);
			last = clocks;
			check(s_burst == burst, "mem_burst", {31'd0, s_burst}, {31'd0, burst});
			if (!wr) begin
				logic [31:0] e, ba;
				ba = mem_blk != 0 ? {a[31:6], a[5:2] + 4'(n), 2'b00} : {a[31:4], a[3:2] + 2'(n), 2'b00};
				e  = line ? shl(ba) : sz == 0 ? {24'd0, sh[a[15:0]]} : sz == 1 ? {16'd0, sh[a[15:0]], sh[a[15:0] + 1]} : shl(a);
				check(sz == 0 ? s_rdata[7:0] == e[7:0] : sz == 1 ? s_rdata[15:0] == e[15:0] : s_rdata == e, "read data", s_rdata, e);
			end
			n++;
			beats++;
			if (!burst || n == (mem_blk != 0 ? 16 : 4)) break;
		end
		mem_req = 0;
		tick();
		check(!s_ack && !s_berr, "an answer too many", {30'd0, s_ack, s_berr}, 0);
	endtask

	task automatic mix(input int count);
		logic [31:0] a, d;
		logic [1:0] sz;
		logic err;
		int n;
		repeat (count) begin
			a = {16'd0, 7'd0, 9'($urandom)};       // 512 bytes: reads meet earlier writes
			d = $urandom;
			sz = 2'($urandom % 3);
			if (sz == 1) a[0] = 0;
			if (sz == 2) a[1:0] = 0;
			case ($urandom % 3)
				0: request(0, 0, sz, a, 0, err, n);
				1: begin
					request(1, 0, sz, a, d, err, n);
					for (int i = 0; i < (1 << sz); i++) sh[a[15:0] + 16'(i)] = 8'(d >> (8 * ((1 << sz) - 1 - i)));
				end
				default: begin
					a[1:0] = 0;
					if ($urandom % 2 == 1) begin a[3:2] = 0; mem_blk = 4'hF; end
					request(0, 1, 2, a, 0, err, n);
					check(n == (u.noburst ? 1 : mem_blk != 0 ? 16 : 4), "beats of a line", n, u.noburst ? 1 : 4);
				end
			endcase
			check(!err, "bus error", 1, 0);
			mem_blk = 0;
			if (!u.wait_rand) check(first == u.wait_n + u.slowack + 1, "clocks to the first beat", first, u.wait_n + u.slowack + 1);
			repeat ($urandom % 3) tick();
		end
	endtask

	task automatic violates(input string what, input int b0);
		repeat (3) tick();
		mem_req = 0;
		repeat (8) tick();
		check(u.bad > b0, {"not noticed: ", what}, u.bad, b0 + 1);
		nreset = 0; tick(); nreset = 1; tick();
	endtask

	initial begin
		logic err;
		int n, b;
		for (int i = 0; i < 65536; i++) sh[i] = 8'($urandom);
		for (int i = 0; i < 16384; i++) u.mem[i] = shl(4 * i);
		repeat (4) tick();
		nreset = 1;
		tick();
		mix(2000);
		u.wait_n = 2;                    mix(1000);
		u.wait_n = 0;  u.wait_rand = 1;  mix(3000);
		u.noburst = 1;                   mix(1000);
		u.wait_rand = 0;                 mix(1000);
		u.noburst = 0; u.slowack = 7;    mix(500);
		u.slowack = 0;
		check(snoops == 0, "snoops with +snoop off", snoops, 0);
		u.snoop_per = 20;                mix(2000);
		check(snoops > 200, "snoops with +snoop=20", snoops, 200);
		// bus errors: the named long word, alone and as the third beat of a line; outside the memory
		u.berr_a = 32'h0000_0108; u.berr_on = 1;
		request(0, 0, 0, 32'h0000_010A, 0, err, n);      check(err && n == 0, "+berr byte read", {31'd0, err}, 1);
		request(1, 0, 2, 32'h0000_0108, 32'h55, err, n); check(err && n == 0, "+berr write", {31'd0, err}, 1);
		request(0, 1, 2, 32'h0000_0100, 0, err, n);      check(err && n == 2, "+berr in a line", n, 2);
		request(0, 1, 2, 32'h0000_010C, 0, err, n);      check(err && n == 3, "+berr as the last beat", n, 3);
		request(0, 0, 2, 32'h0000_010C, 0, err, n);      check(!err && n == 1, "beside +berr", n, 1);
		u.berr_on = 0;
		request(0, 0, 2, 32'h0000_0108, 0, err, n);      check(!err, "the write that failed must not land", {31'd0, err}, 0);
		request(0, 0, 2, 32'h0002_0000, 0, err, n);      check(err, "outside the memory", {31'd0, err}, 1);
		// the handshake checks
		check(u.bad == 0, "handshake violations", u.bad, 0);
		u.wait_n = 4;
		b = u.bad; mem_req = 1; mem_write = 0; mem_line = 0; mem_size = 2; mem_addr = 32'h40; repeat (2) tick();
		mem_req = 0;                                                       violates("dropped request", b);
		b = u.bad; mem_req = 1; repeat (3) tick(); mem_addr = 32'h44; violates("changed address", b);
		b = u.bad; mem_req = 1; mem_addr = 32'h41;                        violates("misaligned long word", b);
		b = u.bad; mem_req = 1; mem_addr = 32'h40; mem_line = 1; mem_write = 1; violates("line write", b);
		b = u.bad; mem_req = 1; mem_write = 0; mem_addr = 32'h44; mem_blk = 4'hF; violates("a whole line from the middle of 16 bytes", b);
		mem_line = 0; mem_blk = 0; u.wait_n = 0;
		b = u.bad; mem_req = 1; repeat (5) tick();                 violates("no gap between requests", b);
		if (errors == 0) $display("PASS mem_port_model: %0d beats, %0d snoops", beats, snoops);
		else $display("FAIL mem_port_model: %0d errors", errors);
		$finish;
	end
endmodule
