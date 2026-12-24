// SPDX-License-Identifier: GPL-2.0-only
// ap68080_slow against ap68040_alu_slow, which runs on the board: every operation, size and count, random operands.
// +seeds=<n>: passes over all of them (20).
module tb_slow;
	import ap68040_pkg::*;
	localparam logic [6:0] OPS [13] = '{OP_ASL, OP_LSL, OP_ASR, OP_LSR, OP_ROL, OP_ROR, OP_ROXL, OP_ROXR, OP_ABCD, OP_SBCD, OP_NBCD, OP_PACK, OP_UNPK};
	logic clk = 1'b0, go = 1'b0;
	always #5 clk = !clk;
	logic [6:0] op_n, op, nxl, nxl_q;
	logic [5:0] nx, nx_q;
	logic [1:0] sz_n, sz;
	logic [31:0] an, a, b, sh_res, bcd_res, ref_r;
	logic [4:0] ccr, fl, ref_f;
	logic [7:0] shk;
	logic shift, sim_c;
	ap68080_slow dut (.cnt_n(an[5:0]), .a(a[15:0]), .*);
	ap68040_alu_slow model (.op, .shk, .sz, .a, .b, .cnt(a[5:0]), .nx_q, .nx, .nxl_q, .nxl, .flags_in(ccr), .res(ref_r), .flags_out(ref_f), .sim_c);
	always_comb shk = {op == OP_ROXR, op == OP_ROXL, op == OP_ROR, op == OP_ROL, op == OP_LSR, op == OP_ASR, op == OP_LSL, op == OP_ASL};
	always_ff @(posedge clk) begin
		nx_q <= nx; nxl_q <= nxl;
		if (go) begin a <= an; op <= op_n; sz <= sz_n; end
	end
	int seeds, n = 0;
	initial begin
		if (!$value$plusargs("seeds=%d", seeds)) seeds = 20;
		for (int s = 0; s < seeds; s++) for (int o = 0; o < 13; o++) for (int z = 0; z < 3; z++) for (int c = 0; c < 64; c++) begin
			@(negedge clk);
			op_n = OPS[o]; sz_n = o < 8 ? 2'(z) : SZ_B; an = $urandom; an[5:0] = 6'(c);
			b = s % 4 == 0 ? {32{1'($urandom)}} ^ (32'd1 << ($urandom % 32)) : $urandom;
			ccr = 5'($urandom); go = 1'b1;
			@(negedge clk); go = 1'b0; an = $urandom; op_n = 7'($urandom);
			if (o == 6 || o == 7) @(negedge clk);          // ROXL, ROXR
			#1 n++;
			if ((shift ? sh_res : bcd_res) !== ref_r || fl !== ref_f || shift !== (o < 8)) begin
				$display("FAIL slow: op %0d sz %0d count %0d a %h b %h ccr %b: %h %b, expected %h %b", op, sz, c, a, b, ccr,
				         shift ? sh_res : bcd_res, fl, ref_r, ref_f);
				$fatal(1);
			end
		end
		$display("PASS slow: %0d operations", n);
		$finish;
	end
endmodule
