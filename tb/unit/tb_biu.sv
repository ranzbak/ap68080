// SPDX-License-Identifier: GPL-2.0-or-later
// The bus unit alone: random stores, data reads and instruction lines against a memory with random waits, refused bursts and bus errors.
// B2B=<0, 1> (STORE_B2B)  LONG=<0, 1> (LONG_LINE)  +n=<stores> (200000) +seed=<n> (1)
// Checked at every clock: each store goes out once, alone, in order, with its bytes and nothing else, lowest address first; w_end, w_addr, w_data and w_bad belong to it;
// a read starts with no store on its way and gets its long words; a request stands still until its answer; and how long mem_req is low
// between two stores that wait in a row: 2 clocks with B2B, 3 without it and behind a bus error.
`default_nettype none
module tb_biu import ap68080_pkg::acc_t; #(parameter bit B2B = 0, LONG = 0);
	logic clk = 1'b0, rst = 1'b1;
	always #5 clk = !clk;
	typedef struct { acc_t a; logic [31:0] d, first; int n; } job_t;
	logic        dw_v = 1'b0, dw_pend = 1'b0, dw_rdy, dw_busy, dw_bus, w_end, w_bad, dr_v = 1'b0, dr_beat, dr_done, rd_err, rd_bad, if_v = 1'b0, if_beat, if_last, if_keep, dr_fill = 1'b0, if_cach = 1'b0, idle;
	logic        mem_req, mem_write, mem_instr, mem_line, mem_cach, mem_ack = 1'b0, mem_burst = 1'b0, mem_berr = 1'b0;
	acc_t        dw = '0, dr = '0;
	logic [31:0] dw_data = '0, w_addr, w_data, rd_data, mem_addr, mem_wdata, mem_rdata = '0;
	logic [31:4] if_addr = '0;
	logic  [3:0] rd_word, mem_blk; logic [0:7] rd_be; logic [1:0] mem_size; logic [2:0] mem_fc;
	logic        mem_lreq, mem_wv;           // (LINE_WB: with the data cache, in the core's own benches)
	ap68080_biu #(.LONG_LINE(LONG), .STORE_B2B(B2B)) dut (.*, .dw_ln(1'b0), .l_1(1'b0), .l_v(1'b0), .l_e(1'b0), .l_a(4'd0), .mem_lroom(1'b0), .mem_lno(1'b0), .sup(1'b0), .quiet(1'b0));

	int n, seed, done = 0, cyc = 0, rows = 0, behind_err = 0, n_rd = 0, n_if = 0, n_err = 0;
	initial begin
		if (!$value$plusargs("n=%d", n)) n = 200000;
		if (!$value$plusargs("seed=%d", seed)) seed = 1;
		void'($urandom(seed));
		repeat (4) @(posedge clk);
		rst <= 1'b0;
	end
	task automatic fail(input string s);
		$display("FAIL tb_biu: %s, store %0d, clock %0d", s, done, cyc); $fatal(1);
	endtask
	function automatic int rnd(input int k); return int'($urandom % 32'(k)); endfunction
	function automatic logic [31:0] mem(input logic [31:0] a); return {a[31:2], 2'b00} * 32'h9E3779B1; endfunction      // what memory holds there

	// 1 to 4 bytes inside one line
	function automatic job_t make();
		job_t j; int o; logic [0:7] be; logic [2:0] ie, io;
		j.n = rnd(8) == 0 ? 3 : 1 << rnd(3); j.d = $urandom;
		o = rnd(65 - j.n); be = '0; ie = 3'(o >> 3); io = ie;
		for (int i = o; i < o + j.n; i++) begin
			be |= 8'h80 >> (i % 8);
			if (i % 8 < 4) ie = 3'(i >> 3); else io = 3'(i >> 3);
		end
		j.a = '{ln: 26'($urandom), ie: ie, io: io, be: be, su: 1'(rnd(2)), cach: 1'(rnd(2)), default: '0};
		j.first = {j.a.ln, 6'(o)};
		return j;
	endfunction

	job_t q [$], cur;                         // q[0]: the one that is shown;  cur: the one that the unit has
	bit   busy = 1'b0, bad, cur_bad = 1'b0;
	int   made = 0, sent, pause = 0, mode = 0, wait_n = 0, beats = 0, over = 0, low = 0, len, k;
	bit   row = 1'b0, after_bad = 1'b0;      // the store that is taken now waited when the last one ended; ... which had an error
	logic [77:0] held;
	wire logic [77:0] port = {mem_write, mem_instr, mem_line, mem_cach, mem_blk, mem_size, mem_addr, mem_wdata, mem_fc};
	logic req_q = 1'b0;
	int   got, want;
	always @(posedge clk) begin
		cyc <= cyc + 1; req_q <= mem_req;
		if (cyc > 100 * n + 10000) fail("it stands still");
		if (!rst) begin
			//------------------------------------------------ the asker
			if (cyc % 256 == 0) mode = rnd(4);              // 0: stores without a pause, 1: with a few, else single ones
			if (pause != 0) pause--;
			if (!dw_busy && (busy || dw_v)) fail("dw_busy is low");
			if (dw_bus != busy) fail("dw_bus is not `a write is on the bus`");
			if (w_end) begin
				if (!busy) fail("w_end without a store");
				if (sent != cur.n) fail("w_end, and bytes are left");
				if (w_addr != cur.first || w_data != cur.d || w_bad != cur_bad) fail("w_addr, w_data or w_bad is not this store's");
				row = dw_v; after_bad = cur_bad; busy = 1'b0; done++; if (cur_bad) n_err++;
			end
			if (dw_v && dw_rdy) begin
				if (busy) fail("a store is taken before the last one has ended");
				cur = q.pop_front(); busy = 1'b1; sent = 0; cur_bad = 1'b0;
				if (mode != 0) pause = rnd(4) == 0 ? rnd(20) : 0;
			end
			while (made < n && q.size() < 3 && (mode == 0 || rnd(mode == 1 ? 4 : 60) == 0)) begin q.push_back(make()); made++; end
			dw_v <= q.size() != 0 && pause == 0; dw_pend <= q.size() != 0;
			if (q.size() != 0) begin dw <= q[0].a; dw_data <= q[0].d; end
			if (dr_done) begin
				if (!dr_v || got != want) fail("a read has ended, and long words are missing");
				dr_v <= 1'b0; n_rd++;
			end
			else if (!dr_v && q.size() == 0 && !dw_v && !busy && rnd(6) == 0) begin
				job_t j; j = make();
				dr_v <= 1'b1; dr <= j.a; dr_fill <= 1'(rnd(2)); got = 0; if (rnd(2) == 0) dr.cach <= 1'b1;
				want = j.n;
			end
			if (dr_v && dr_fill && got == 0) want = 16;
			if (if_beat && if_last) begin if_v <= 1'b0; n_if++; end
			else if (!if_v && rnd(40) == 0) begin if_v <= 1'b1; if_addr <= 28'($urandom); if_cach <= 1'(rnd(2)); end
			if (dr_beat) begin
				if (dr_fill) begin if (!rd_bad && rd_data != mem({dr.ln, rd_word, 2'b00})) fail("a wrong long word in a fill"); got++; end
				else for (int l = 0; l < 8; l++) if (rd_be[l]) begin
					if (!dr.be[l]) fail("a lane that was not asked for");
					if (!rd_bad && rd_data[31 - 8*(l%4) -: 8] != 8'(mem({dr.ln, l < 4 ? dr.ie : dr.io, 3'(l)}) >> (24 - 8*(l%4)))) fail("a wrong byte");
					got++;
				end
			end
			if (if_beat && !rd_bad && rd_data != mem({if_addr[31:6], rd_word, 2'b00})) fail("a wrong long word for the instruction cache");

			//------------------------------------------------ the port
			if (mem_req && req_q && held != port) fail("a request has changed");
			if (mem_req && !req_q) begin
				if (mem_write) begin
					if (!busy) fail("a write that nobody asked for");
					if (sent == 0) begin
						if (row && !after_bad) begin rows++; if (low != (B2B ? 2 : 3)) fail($sformatf("mem_req low for %0d clocks between two stores", low)); end
						if (row && after_bad) begin behind_err++; if (low != 3) fail("behind a bus error the next store has not waited"); end
						row = 1'b0;
					end
					len = 1 << mem_size;
					if (mem_line || mem_blk != '0) fail("a store as a line");
					if (mem_addr != cur.first + 32'(sent) || (mem_addr & 32'(len - 1)) != 0 || sent + len > cur.n) fail("a write to a wrong address");
					if (mem_cach != cur.a.cach || mem_fc != {cur.a.su, 2'b01} || mem_instr) fail("a write with another one's attributes");
					for (int i = 0; i < len; i++) if (8'(mem_wdata >> 8 * (len - 1 - i)) != 8'(cur.d >> 8 * (3 - ((cur.first + 32'(sent + i)) & 3)))) fail("a write of wrong data");
				end
				else if (busy) fail("a read beside a store");
				held = port; wait_n = rnd(3) == 0 ? rnd(12) : 0; beats = 0; over = 0;
			end
			low = mem_req ? 0 : low + 1;
			mem_ack <= 1'b0; mem_berr <= 1'b0;
			if (mem_req && over != 0) begin over++; if (over == 3) fail("a request stays behind its last answer"); end
			else if (mem_req && wait_n != 0) wait_n--;
			else if (mem_req) begin
				bad = rnd(mem_write ? 6 : 60) == 0;
				if (beats == 0) beats = mem_line && rnd(4) != 0 ? (mem_blk == '1 ? 16 : 4) : -1;
				k = beats < 0 ? 0 : (mem_blk == '1 ? 16 : 4) - beats;
				mem_ack <= !bad; mem_berr <= bad; mem_burst <= beats > 0;
				mem_rdata <= mem({mem_addr[31:6], mem_blk == '1 ? mem_addr[5:2] + 4'(k) : {mem_addr[5:4], mem_addr[3:2] + 2'(k)}, 2'b00}) >> (mem_size == 2'd2 ? 0 : mem_size == 2'd1 ? (mem_addr[1] ? 0 : 16) : 24 - 8 * int'(mem_addr[1:0]));
				if (mem_write) begin sent += len; if (bad) cur_bad = 1'b1; end
				over = 32'(bad || beats <= 1);
				beats--; wait_n = rnd(4) == 0 ? rnd(5) : 0;
			end
			if (done == n) begin
				if (rows < n / 8 || behind_err < n / 100 || n_rd < n / 1000 || n_if < n / 1000) fail($sformatf("too few of something: %0d stores in a row, %0d behind an error, %0d reads, %0d instruction lines", rows, behind_err, n_rd, n_if));
				$display("PASS tb_biu B2B=%0d LONG=%0d: %0d stores, %0d behind another, %0d errors, %0d behind one, %0d reads, %0d instruction lines, %0d clocks", B2B, LONG, n, rows, n_err, behind_err, n_rd, n_if, cyc);
				$finish;
			end
		end
	end
endmodule
`default_nettype wire
