// SPDX-License-Identifier: GPL-2.0-or-later
// ap68080_div against the simulator's own division: all dividends of 14 bits by all divisors of 8, signed and not (+few=1: of 11 by 6);
// then n (400000) operations in which the quotient, the remainder and the divisor are corner values or random of any width.
`default_nettype none
module tb_div;
	logic clk = 0, rst = 1;
	always #5 clk = !clk;
	logic start = 0, sg = 0, wd = 0, wake, done, ovf;
	logic [31:0] a = 1, hi = 0, lo = 0, q, r;
	ap68080_div dut (.clk, .rst, .start, .sg, .wd, .a, .hi, .lo, .wake, .done, .q, .r, .ovf);
	int n = 400000, few = 0, cnt = 0, novf = 0;

	task automatic op(input logic s, input logic w, input logic [31:0] dv, input logic [63:0] nu);
		logic [65:0] na, da, qa, ra;               // magnitudes
		logic        sn, sd, eo;
		logic [63:0] mn;
		logic [31:0] md;
		logic [31:0] eq, er;
		int          k;
		sn = s && nu[63]; sd = s && dv[31];
		mn = sn ? 64'd0 - nu : nu; md = sd ? 32'd0 - dv : dv;
		na = {2'd0, mn}; da = {34'd0, md};
		qa = na / da; ra = na % da;
		eq = sn != sd ? 32'd0 - qa[31:0] : qa[31:0];
		er = sn ? 32'd0 - ra[31:0] : ra[31:0];
		eo = s ? qa > (w ? 66'h7FFF : 66'h7FFF_FFFF) + 66'(sn != sd) : qa > (w ? 66'hFFFF : 66'hFFFF_FFFF);
		@(posedge clk) #1;
		start = 1; sg = s; wd = w; a = dv; {hi, lo} = nu;
		@(posedge clk) #1; start = 0;
		for (k = 1; !done && k < 20; k++) begin
			if (wake != (k == 8)) begin $display("FAIL div: wake %0d clocks after the start", k); $finish; end
			@(posedge clk) #1;
		end
		if (k != 12) begin $display("FAIL div: %0d clocks", k); $finish; end
		if (ovf != eo || (!eo && (q != eq || r[15:0] != er[15:0]))) begin
			$display("FAIL div: sg %0d wd %0d %016x / %08x: q %08x r %04x ovf %0d, not %08x %04x %0d", s, w, nu, dv, q, r[15:0], ovf, eq, er[15:0], eo); $finish; end
		@(posedge clk) #1;
		a = $urandom; {hi, lo} = {$urandom, $urandom}; sg = 1'($urandom); wd = 1'($urandom);      // the next uop's: the result stays
		repeat ($urandom_range(cnt % 64 == 0 ? 16 : 1)) @(posedge clk) #1;
		if (ovf != eo || (!eo && (q != eq || r != er))) begin
			$display("FAIL div: sg %0d wd %0d %016x / %08x: later q %08x r %08x ovf %0d, not %08x %08x %0d", s, w, nu, dv, q, r, ovf, eq, er, eo); $finish; end
		cnt++; novf += 32'(eo);
	endtask

	function automatic logic [31:0] any(input int bits);     // of at most that many
		logic [31:0] m;
		m = bits >= 32 ? '1 : (32'd1 << bits) - 1;
		case ($urandom_range(7))
			0:       any = m;
			1:       any = m ^ 32'($urandom_range(3));
			2:       any = (m >> 1) + 1 + 32'($urandom_range(2)) - 1;
			3:       any = m & (32'hFFFF_FFFF << $urandom_range(31));
			4:       any = 32'($urandom_range(3));
			default: any = $urandom & m;
		endcase
		any = any & m;
	endfunction

	initial begin
		int db, nb;
		void'($value$plusargs("n=%d", n)); void'($value$plusargs("few=%d", few));
		repeat (4) @(posedge clk); #1 rst = 0;
		db = few != 0 ? 6 : 8; nb = few != 0 ? 11 : 14;
		for (int s = 0; s < 2; s++) for (int i = 1; i < 1 << db; i++) for (int k = 0; k < 1 << nb; k++)
			op(1'(s), 1'(i ^ k), s != 0 ? 32'(i - (1 << (db - 1)) - 32'(i <= 1 << (db - 1))) : i, s != 0 ? 64'(k - (1 << (nb - 1))) : 64'(k));
		$display("exhaustive: %0d divisions, %0d overflows", cnt, novf);
		for (int i = 0; i < n; i++) begin
			logic s, w;
			logic [31:0] dv, qv, rv;
			logic [63:0] nu;
			s = 1'($urandom); w = $urandom_range(3) == 0;
			dv = any($urandom_range(32, 1)); if (dv == 0) dv = 1;
			if ($urandom_range(3) == 0) dv = 32'h8000_0000 >> $urandom_range(31) | $urandom_range(1) | ($urandom_range(511) << 22 >> $urandom_range(9));      // near the ends of the table's intervals
			qv = any($urandom_range(32, 1));
			rv = $urandom_range(2) == 0 ? dv - 1 : $urandom_range(1) == 0 ? 32'($urandom_range(1)) : 32'(64'($urandom) % 64'(dv));
			nu = 64'(qv) * 64'(dv) + 64'(rv);
			if ($urandom_range(15) == 0) nu = {$urandom, $urandom} >> $urandom_range(40);
			if (s && $urandom_range(1) == 1) nu = -nu;
			if (s && $urandom_range(1) == 1) dv = -dv;
			op(s, w, dv, nu);
		end
		$display("PASS div: %0d divisions, %0d overflows, 12 clocks each", cnt, novf);
		$finish;
	end
endmodule
`default_nettype wire
