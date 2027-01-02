// SPDX-License-Identifier: GPL-2.0-or-later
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
	logic [11:0] sel;
	logic [1:0] pf = '0;
	ap68080_slow dut (.cnt_n(an[5:0]), .x_n(ccr[4]), .*);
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
		// PERM: byte i of the result is the byte sel[i] of {a, b}; N and Z of the word, of the upper word (pf[1]), of the long word (pf[0])
		for (int s = 0; s < seeds * 1000; s++) begin
			logic [63:0] ab;
			@(negedge clk);
			op_n = OP_PERM; sz_n = SZ_L; an = $urandom & {32{s[0]}}; b = $urandom & {{16{s[1]}}, {16{s[2]}}};
			ccr = 5'($urandom); sel = 12'($urandom); pf = 2'($urandom % 3); go = 1'b1;
			@(negedge clk); go = 1'b0; an = $urandom;
			#1 n++;
			ab = {a, b};
			for (int i = 0; i < 4; i++) begin ref_r = ref_r << 8; ref_r[7:0] = 8'(ab >> (56 - 8 * int'(sel[11 - 3*i -: 3]))); end
			ref_f = {ccr[4], pf == 2'd0 ? ref_r[15] : ref_r[31], pf == 2'd0 ? ref_r[15:0] == '0 : pf == 2'd1 ? ref_r == '0 : ref_r[31:16] == '0, 2'b00};
			if (bcd_res !== ref_r || fl !== ref_f || shift) $fatal(1, "FAIL slow: PERM %o of %h: %h %b, expected %h %b", sel, ab, bcd_res, fl, ref_r, ref_f);
		end
		$display("PASS slow: %0d operations", n);
		$finish;
	end
endmodule
