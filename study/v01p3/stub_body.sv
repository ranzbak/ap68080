// stub_body.sv: behind the port list of rtl/ap68080.sv (gen.sh), a store generator and the real bus unit in the core's place.  T087 P3, measuring.
// +mode=0: today's four long words for 16 bytes.  1: jobs of exactly +n blocks of a line, the stores always there.
// 2: a store buffer of 4 entries of 16 bytes, a store every +p clocks when there is room; a job goes on while the next store is there and in its line
//    +rd: a copy loop, a line is read for every four stores, each of which waits for its data.  +mode=0 +p=..: the same with today's buffer of four long words
//    +rdn=<n>: a line for every n stores (only its first 16 bytes are waited for).  +depth=<n>: the buffer holds n blocks of 16 bytes: 2 are four stores of 8 bytes, 1 four long words
//    (+any: in any line, needs JOB_LINES; +n: at most so many blocks).  +held: an entry stays until the job's end, else until its last long word is read
	localparam int N = 1024;
	int mode, n, p, depth, rdn; bit any_ln, held, rd;
	initial begin mode = 1; n = 1; p = 0; void'($value$plusargs("mode=%d", mode)); void'($value$plusargs("n=%d", n)); void'($value$plusargs("p=%d", p)); depth = mode == 0 ? 1 : 4; void'($value$plusargs("depth=%d", depth)); rdn = 4; void'($value$plusargs("rdn=%d", rdn)); any_ln = $test$plusargs("any") != 0; held = $test$plusargs("held") != 0; rd = $test$plusargs("rd") != 0; end
	logic rst = 1, go = 0; int boot = 0;
	always_ff @(posedge clk) begin rst <= !rst_n; boot <= rst ? 0 : boot + 1; go <= boot > 3000; end
	// blocks: made, freed, next one to send.  Their addresses: one behind the other; +n=3 alone leaves the fourth of a line out
	int made = 0, freed = 0, sent = 0, lw = 0, t = 0, tp = 0, jn = 0, jobs = 0, t0 = 0, j0 = 0, treq = 0, lat = 0, full = 0, njob [5], k;
	function automatic logic [31:4] ba(int i); return 28'h5600000 + 28'(mode == 1 && n == 3 ? i / 3 * 4 + i % 3 : i); endfunction
	function automatic logic [31:0] bd(int i, logic [1:0] w); return {ba(i), w, 2'b00} * 32'h9E3779B1; endfunction
	logic kon = 0, krun = 0, last_q = 0, dw_rdy, w_end, l_1, l_v, l_e; logic [1:0] kl = 0; logic [3:0] bw; ap68080_pkg::acc_t dw;
	logic [31:0] dw_data, dp [5]; logic [1:0] lk = 0;
	wire ready = made > sent;
	wire nxt   = mode == 1 ? jn + 1 < n : made > sent + 1 && (jn + 1 < n) && (any_ln || ba(sent + 1)[31:6] == ba(sent)[31:6]);      // another block in this job
	wire dw_v  = go && ready && !kon;
	assign l_1 = !nxt;
	assign l_v = kon && (mem_lroom || krun);
	assign l_e = (kl == 0 ? l_1 : last_q) && kl == 2'd3;
	assign bw  = {ba(sent)[5:4], mode == 0 ? lk : kl};
	always_comb begin dw = '0; dw.ln = ba(sent)[31:6]; dw.ie = bw[3:1]; dw.io = bw[3:1]; dw.be = bw[0] ? 8'h0F : 8'hF0; end
	assign dw_data = mode == 0 ? bd(sent, lk) : dp[4];
	// the line reads of a copy loop: one before every fourth store; `beats` long words of it are here
	logic dr_v = 0, dr_beat, dr_done; int beats = 0, wt = 0, asked = -1; ap68080_pkg::acc_t dr;
	always_comb begin dr = '0; dr.ln = 26'h1440000 + 26'(made / rdn); dr.be = 8'hF0; dr.cach = 1; end
	wire here = !rd || (asked == (made / rdn) && (rdn != 4 ? beats >= 4 : beats >= 4 * (made % 4) + 4) && wt == 0);
	always_ff @(posedge clk) if (rd && go) begin
		if (asked != (made / rdn) && !dr_v && tp == 0) begin dr_v <= 1; asked <= made / rdn; beats <= 0; end
		if (dr_beat) begin beats <= beats + 1; wt <= 4; end else if (wt != 0) wt <= wt - 1;      // (a beat to the store's push: about 4 clocks)
		if (dr_done) dr_v <= 0;
	end
	always_ff @(posedge clk) if (mem_wv && mem_wdata != mem_addr * 32'h9E3779B1) begin $display("ERROR: word %h at %h", mem_wdata, mem_addr); $finish; end
	always_ff @(posedge clk) if (mode == 0 && mem_req && mem_write && mem_wdata != mem_addr * 32'h9E3779B1) begin $display("ERROR: store %h at %h", mem_wdata, mem_addr); $finish; end
	always_ff @(posedge clk) begin
		t <= t + 1;
		dp[0] <= bd(sent, kl); for (int i = 1; i < 5; i++) dp[i] <= dp[i - 1];
		if (go && made < N + 8) begin
			if (mode < 2 && !rd && p == 0) made <= sent + 8;
			else if (tp != 0) tp <= tp - 1;
			else if (made - freed < depth && here) begin made <= made + 1; tp <= p - 1 > 0 ? p - 1 : 0; end
			else full <= full + 1;
		end
		if (mode == 0) begin if (dw_v && dw_rdy) begin lk <= lk + 1; if (lk == 3) begin sent <= sent + 1; freed <= sent + 1; end end end
		else begin
			if (dw_v && dw_rdy) begin kon <= 1; jn <= 0; jobs <= jobs + 1; end
			if (kon && mem_lroom) begin last_q <= l_1; lat <= lat + (jn == 0 ? t - treq : 0); end
			if (l_v) begin
				kl <= kl + 1; krun <= kl != 3;
				if (kl == 3) begin sent <= sent + 1; jn <= jn + 1; if (!held) freed <= sent + 1; end
			end
			if (kon && w_end) begin kon <= 0; freed <= sent; njob[jn > 4 ? 0 : jn] <= njob[jn > 4 ? 0 : jn] + 1; end
			if (mem_lno) begin $display("FAIL: refused"); $finish; end
		end
		if (dw_v && dw_rdy) treq <= t;
		if (sent == 128 && t0 == 0) begin t0 <= t; j0 <= jobs; end
		if (sent >= 128 + N / 2 && go) begin
			$display("P3 mode %0d n %0d p %0d any %0d held %0d rd %0d depth %0d: %0d.%0d clocks for 16 bytes; jobs %0d, the first room after %0d.%0d; jobs of 1/2/3/4/more %0d %0d %0d %0d %0d; buffer full %0d of %0d", mode, n, p, any_ln, held, rd ? rdn : 0, depth,
				(t - t0) * 2 / N, (t - t0) * 20 / N % 10, jobs, lat / (jobs | 1), lat * 10 / (jobs | 1) % 10, njob[1], njob[2], njob[3], njob[4], njob[0], full, t);
			go <= 0; boot <= -100000000; if (!kon) k <= 1; end
		if (boot < 0) begin k <= k + 1; if (k > 3000) $finish; end       // (what is left is written, store_rules.sv looks at it)
	end
`ifdef JOB_LINES
	wire [29:0] l_a = {ba(sent), kl};
`else
	wire [3:0] l_a = {ba(sent)[5:4], kl};
`endif
	ap68080_biu #(.LONG_LINE(1), .STORE_B2B(1), .LINE_WB(1)) biu (.clk, .rst, .sup(1'b1), .quiet(1'b0), .idle(), .dw_pend(1'b0), .dw_v, .dw, .dw_data, .dw_ln(mode != 0), .l_1, .l_v, .l_e, .l_a, .w_end, .w_bad(), .w_addr(), .w_data(),
		.dw_rdy, .dw_busy(), .dw_bus(), .dr_v(dr_v), .dr_fill(1'b1), .dr, .if_v(1'b0), .if_addr('0), .if_cach(1'b0), .if_last(), .if_keep(), .dr_beat, .if_beat(), .rd_word(), .rd_be(), .rd_data(), .dr_done, .rd_err(), .rd_bad(),
		.mem_req, .mem_write, .mem_instr, .mem_line, .mem_cach, .mem_blk, .mem_size, .mem_addr, .mem_wdata, .mem_fc, .mem_ack, .mem_burst, .mem_berr, .mem_lreq, .mem_wv, .mem_lroom, .mem_lno, .mem_rdata);
	assign rst_ack = rst_req; assign snd_ok = 0; assign {cacr_out, vbr_out} = '0; assign nresetout = 1; assign cache_maint = 0; assign debug_halted = 0; assign debug_pc = 0; assign debug_fe = '0;
endmodule
`default_nettype wire
