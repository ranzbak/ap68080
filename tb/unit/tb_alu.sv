// SPDX-License-Identifier: GPL-2.0-or-later
// ap68080_alu with its control word against ap68040_alu, which runs on the board: every operation code, size, condition and
// CCR, random operands with a bias to equal ones, opposite ones and few bits.  +n=<cases> (8000000).
module tb_alu;
	import ap68040_pkg::*;
	logic  [6:0] op;
	logic  [1:0] sz;
	logic  [3:0] cond;
	logic [31:0] a, b, ea, res, res_m, res_r;
	logic  [4:0] flags_in, flags_out, fl_m;
	logic        cc_true, trap, cc_m, tr_m;
	ap68080_alu_pkg::actl_t ac;
	always_comb ac = ap68080_alu_pkg::alu_ctl(op, sz);
	ap68080_alu dut (.*);
	ap68040_alu model (.op, .sz, .cond, .a, .b, .ea, .flags_in, .res(res_r), .flags_out(fl_m), .cc_true(cc_m), .trap(tr_m));
	// slot 1's: the operations that issue lets into it
	logic [31:0] res1;
	logic  [4:0] fl1;
	logic        cc1, tr1;
	ap68080_alu dut1 (.ac(ap68080_alu_pkg::alu_slot1(ac)), .cond, .a, .b, .ea, .flags_in, .res(res1), .flags_out(fl1), .cc_true(cc1), .trap(tr1));
	int n;
	initial begin
		if (!$value$plusargs("n=%d", n)) n = 8000000;
		for (int i = 0; i < n; i++) begin
			op = 7'(i); sz = 2'($urandom); cond = 4'($urandom); flags_in = 5'($urandom); ea = $urandom;
			a = $urandom; b = $urandom;
			case ($urandom % 8)
				0: b = a;
				1: b = 32'd0 - a;
				2: b = ~a;
				3: begin a = a & {{16{b[0]}}, {8{b[1]}}, 8'hFF}; b = 32'd0 - a - 32'(b[2]); end
				4: b = a + 32'(b[0]) + {15'd0, b[1], 16'd0} + {23'd0, b[2], 8'd0};
				5: begin a = 32'd1 << a[4:0]; b = b[31] ? a - 1 : 32'h80000000 >> b[4:0]; end
				6: if (a[31]) a = 32'd0; else b = 32'd0;
				default: ;
			endcase
			if (op == OP_DBCC) a = 32'd0;
			#1;
			res_m = op == OP_DBCC && sz == SZ_L ? b - 32'd1 : res_r;     // DBcc.L: the AP68040 counts it outside its ALU
			if (res !== res_m || flags_out !== fl_m || cc_true !== cc_m || trap !== tr_m)
				$fatal(1, "FAIL alu: op %0d sz %0d cond %h a %h b %h flags %b: %h %b %b%b, expected %h %b %b%b", op, sz, cond, a, b, flags_in,
				       res, flags_out, cc_true, trap, res_m, fl_m, cc_m, tr_m);
			if (op inside {OP_MOV, OP_ADD, OP_SUB, OP_CMP, OP_AND, OP_OR, OP_EOR, OP_NOT, OP_NEG, OP_CLR, OP_EXT, OP_EXTB, OP_SWAP, OP_BCC, OP_DBCC} &&
			    {res1, fl1, cc1, tr1} !== {res, flags_out, cc_true, trap})
				$fatal(1, "FAIL alu: slot 1: op %0d sz %0d a %h b %h: %h %b, expected %h %b", op, sz, a, b, res1, fl1, res, flags_out);
		end
		$display("PASS alu: %0d cases", n);
		$finish;
	end
endmodule
