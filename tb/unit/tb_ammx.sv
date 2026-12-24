// SPDX-License-Identifier: GPL-2.0-only
// ap68080_ammx against ap68040_ammx, which runs on the board: random uops of every kind, one per clock wherever no register
// is read less than 4 clocks after it is written.  The latch q, the mask and the products pass from uop to uop at distance 1.
// +n=<uops> (400000).
module tb_ammx;
	import ap68040_pkg::*;
	logic clk = 1'b0, rst = 1'b1, ex_v = 1'b0;
	always #5 clk = !clk;
	logic  [3:0] sub;
	logic [15:0] opw, ext;
	logic [31:0] av, bv, res, want, w1, w2;
	logic        c0, c1, c2, wb_v = 1'b0;
	ap68080_ammx dut (.*);
	ap68040_ammx model (.clk, .nreset(!rst), .ex_v, .sub, .opw, .ext, .av, .bv, .adv_ex(1'b1), .res(want), .wb_v, .wb_commit(wb_v));
	always_comb c0 = ex_v && !(sub inside {AM_BS1, AM_BSM, AM_LDH, AM_MSK, AM_TR1});     // it has a result
	always_ff @(posedge clk) begin
		wb_v <= ex_v; c1 <= c0; c2 <= c1; w1 <= want; w2 <= w1;
		if (rst) begin c1 <= 1'b0; c2 <= 1'b0; end
	end
	function automatic bit hits(input logic [4:0] r);
		return (dut.v2 && dut.we2 && dut.d2 == r) || (dut.v3 && dut.we3 && dut.d3 == r) || (dut.wq_we && dut.wq_d == r);
	endfunction
	function automatic logic [31:0] val();       // equal bytes, limits and signs often enough
		logic [31:0] v;
		v = $urandom;
		case ($urandom % 4)
			0: for (int i = 0; i < 4; i++) case ($urandom % 4) 0: v[8*i +: 8] = 8'h00; 1: v[8*i +: 8] = 8'hFF; 2: v[8*i +: 8] = 8'h80; default: ; endcase
			1: v = {4{v[7:0]}};
			2: if (v[0]) v = 32'hF81FF81F;
			default: ;
		endcase
		return v;
	endfunction
	int n, done = 0, b2b = 0;
	logic held = 1'b0;
	initial begin
		if (!$value$plusargs("n=%d", n)) n = 400000;
		repeat (3) @(negedge clk);
		rst = 1'b0;
		for (int i = 0; i < 32; i++) begin        // both files hold the same after reset; q, m and p get values here
			@(negedge clk); ex_v = 1'b1; sub = i == 0 ? AM_LDH : i == 1 ? AM_MSK : AM_BS1; opw = '0; ext = '0; av = $urandom; bv = $urandom;
		end
		while (done < n) begin
			@(negedge clk);
			if (c2 && res !== w2) $fatal(1, "FAIL ammx: uop %0d: %h, expected %h", done, res, w2);
			if (!held) begin
				sub = 4'($urandom); opw = 16'($urandom); ext = 16'($urandom); av = val(); bv = val();
				if ($urandom % 4 != 0) ext[5:0] = 6'($urandom % 64);
				if ($urandom % 2 == 0) begin opw[8:6] = '0; opw[5:0] = 6'($urandom % 8); ext[15:8] = ext[15:8] & 8'h33; end
			end
			ex_v = $urandom % 8 != 0;
			#1;
			held = hits(dut.ra) || hits(dut.rb) ||
			       (sub inside {AM_EXM, AM_BSM} && dut.v2 && !(dut.s2 inside {AM_LDH, AM_STR, AM_STL, AM_BS2, AM_VPM, AM_SEC, AM_MRH, AM_MRL}));
			if (held) ex_v = 1'b0;
			if (ex_v) begin done++; if (dut.v2) b2b++; end
		end
		$display("PASS ammx: %0d uops, %0d of them right behind the one before", done, b2b);
		$finish;
	end
endmodule
