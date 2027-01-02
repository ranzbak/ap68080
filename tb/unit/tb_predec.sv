// SPDX-License-Identifier: GPL-2.0-or-later
// The fetch unit's predecoder (block RAM) against the decoder's own table (predec_ref.sv): every operation word in both words of a long
// word, for the three kinds of core and with the moves of AMMX128, with random pauses, every output in every clock.  A pipeline of two enabled clocks without a way
// back, so every operation word once is every case.  +bad: a planted fault must be found.
module tb_predec import ap68080_pkg::pdl_t; ();
	logic             clk = 0, en = 1;
	logic [1:0][15:0] iw = '0;
	int               bad = 0, n = 0;
	always #1 clk = !clk;
	for (genvar c = 0; c < 4; c++) begin : g
		localparam int P = c == 2 ? 1 : 2;
		localparam bit X = c != 1;
		localparam bit V = c == 3;
		pdl_t q [2], w [2];
		ap68080_predec #(.PIPES(P), .X080(X), .AMMX128(V)) dut (.clk, .en, .iw, .q);
		predec_ref #(.PIPES(P), .X080(X), .AMMX128(V)) r0 (.clk, .en, .iw(iw[0]), .q(w[0]));
		predec_ref #(.PIPES(P), .X080(X), .AMMX128(V)) r1 (.clk, .en, .iw(iw[1]), .q(w[1]));
		always @(negedge clk) if (n > 2)
			for (int i = 0; i < 2; i++) if (q[i] !== w[i]) begin
				if (bad < 10) $display("core %0d word %0d: %b, not %b", c, i, q[i], w[i]);
				bad++;
			end
	end
	initial begin
		if ($test$plusargs("bad")) begin #0.5 g[0].dut.rom[10'h139][28] ^= 1'b1; end
		for (int i = 0; i < 65540; i++) begin
			@(posedge clk) #0.1 iw = {~16'(i), 16'(i)}; n++;
			en = 1;
			while ($urandom_range(3) == 0) begin en = 0; @(posedge clk) #0.1 iw = $urandom(); en = 0; end
			iw = {~16'(i), 16'(i)}; en = 1;
		end
		repeat (3) @(posedge clk);
		if (bad != 0) $display("FAIL predec: %0d differences", bad);
		else $display("PASS predec: 65,536 operation words, 4 cores, both words");
		$finish;
	end
endmodule
