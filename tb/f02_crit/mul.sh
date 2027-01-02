#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Critic's check of dea3b8e: the FPU's multiplier, cut out of ap68080_fpu.sv as it stands in git, before and after, in lock step with random
# stalls, and against 53 x 53 bits of integer arithmetic.  ./mul.sh [clocks]   MUT=<sed expression>: a planted fault in the new one
# Why this is enough: no kill reaches these registers (only ce).  Every width is checked below for the largest partial products, and with no
# carry lost both forms are the same sum of integers (x = (x >> 17) << 17 | x[16:0]).
set -e
cd "$(dirname "$0")/../.."; B=build/f02_crit; rm -rf $B; mkdir -p $B
cut_() { echo "module $1(input wire clk, ce, input wire [52:0] mul_x, mul_y, output wire [105:0] q);"; sed -n '/logic \[40:0\] m00/,/^wire .*prod = /p'; echo "assign q = prod; endmodule"; }
git show dea3b8e^:rtl/ap68080_fpu.sv | cut_ mold > $B/mold.sv
sed -E "${MUT:-}" rtl/ap68080_fpu.sv | cut_ mnew > $B/mnew.sv
python3 - <<'P'
a, b = 2**24-1, 2**17-1                                          # the largest factors
a01 = a*b + (a*b >> 17); a02 = a*b + (a01 >> 17); m2 = 31*b; m3 = 3*(2**53-1)
ps3 = m2 + (m2 << 17) + (m2 << 34) + (m3 << 3)
w = dict(m=(a*b, 41), a01=(a01, 41), a02=(a02, 41), m2=(m2, 22), m3=(m3, 55), ps3=(ps3, 58))
bad = [k for k, (v, n) in w.items() if v.bit_length() > n]
print('FAIL widths ' + str(bad) if bad else 'PASS widths: no partial sum can lose a carry'); raise SystemExit(bool(bad))
P
cat > $B/t.sv <<'S'
module t; logic clk = 0, ce = 1; logic [52:0] x = 0, y = 0; logic [105:0] a, b, p[3]; int bad = 0, N = 30000000, st = 0;
	mold o (.clk, .ce, .mul_x(x), .mul_y(y), .q(a)); mnew n (.clk, .ce, .mul_x(x), .mul_y(y), .q(b));
	always #1 clk = !clk;
	function automatic logic [52:0] v(); logic [52:0] r; r = {$urandom, $urandom};
		case ($urandom_range(7)) 0: v = '1; 1: v = '1 << $urandom_range(52); 2: v = ~(53'd1 << $urandom_range(52)); 3: v = r | (r << 1) | (r << 2) | (r >> 3);
			4: v = {r[52:29], 29'd0}; 5: v = {1'b1, 52'd0}; default: v = {1'b1, r[51:0]}; endcase endfunction
	initial begin void'($value$plusargs("n=%d", N));
		for (int i = 0; i < N; i++) begin @(negedge clk);
			if (i > 10 && (a !== b || b !== p[1])) begin if (bad < 3) $display("%h, before %h, right %h", b, a, p[1]); bad++; end
			ce = $urandom_range(3) != 0; if (!ce) st++; x = v(); y = v();
			#0.5 if (ce) begin p[1] = p[0]; p[0] = 106'(x) * 106'(y); end
		end
		$display("%s mul: %0d clocks, %0d stalls, %0d wrong", bad == 0 ? "PASS" : "FAIL", N, st, bad); $finish; end
endmodule
S
verilator --binary --timing -O3 -Wno-fatal -Wno-lint --top-module t --Mdir $B/o $B/mold.sv $B/mnew.sv $B/t.sv > $B/log 2>&1 || { tail $B/log; exit 1; }
$B/o/Vt +n=${1:-30000000} | grep -v '^-'
