// SPDX-License-Identifier: GPL-2.0-only
// ap68080_ammx against ap68040_ammx, which runs on the board: random uops of every kind, one per clock wherever no register
// is read right behind the uop that writes it.  Stores read their register beside: tb/unit/tb_backend.sv.  The latch q, the mask and the products pass from uop to uop at distance 1.
// Only operations that the model has; for the others: tb/asm/t_ammx_ops.s, t_x080_ammx.s.  Of BSEL's and PMUL's two uops the first leaves
// something else in q here, so the second always follows, and then one that fills q.
// +n=<uops> (400000).
module tb_ammx;
	import ap68040_pkg::*;
	logic clk = 1'b0, rst = 1'b1, ex_v = 1'b0;
	always #5 clk = !clk;
	logic  [3:0] sub, sub_n;                     // *_n: the uop in T, a clock before the unit has it
	logic [15:0] opw, ext, opw_n, ext_n;
	logic  [5:0] st_ra = '0;
	logic        st_pk = 1'b0, ldw_n = 1'b0, v_n = 1'b0;     // (LSW=16: tb/asm/t_ammx*.s)
	logic [31:0] st_lo = '0;
	logic [127:0] st_rd, ldw = '0;
	logic [15:0] st_be;
	logic [31:0] av, bv, res, want, w1, w2;
	logic        c0, c1, c2, wb_v = 1'b0;
	ap68080_ammx dut (.*);
	ap68040_ammx model (.clk, .nreset(!rst), .ex_v, .sub, .opw, .ext, .av, .bv, .adv_ex(1'b1), .res(want), .wb_v, .wb_commit(wb_v));
	always_comb c0 = ex_v && !(sub inside {AM_BS1, AM_BSM, AM_LDH, AM_MSK, AM_TR1});     // it has a result
	always_ff @(posedge clk) begin
		wb_v <= ex_v; c1 <= c0; c2 <= c1; w1 <= want; w2 <= w1;
		if (rst) begin c1 <= 1'b0; c2 <= 1'b0; end
	end
	function automatic bit hits(input logic [4:0] r);     // the uop in T+1 writes it
		return ex_v && sub inside {AM_EX1, AM_EXM, AM_BS2, AM_STR, AM_VPM, AM_TR2, AM_SEC} &&
		       r == (sub == AM_STR ? {opw[8], opw[3:0]} : {opw[6], ext[11:9], ext[8] || sub == AM_SEC});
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
	localparam logic [5:0] OPS [40] = '{1, 4, 5, 6, 7, 8, 9, 10, 11, 12, 16, 17, 18, 19, 20, 21, 22, 23, 29, 30, 32, 33, 34, 35, 36, 37, 38, 40, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55};
	localparam logic [5:0] TWO [4]  = '{24, 26, 27, 41};       // PMUL, BSEL
	int n, done = 0, b2b = 0;
	logic held = 1'b1;
	initial begin
		if (!$value$plusargs("n=%d", n)) n = 400000;
		repeat (3) @(negedge clk);
		rst = 1'b0;
		for (int i = 0; i < 32; i++) begin        // both files hold the same after reset; q, m and p get values here
			@(negedge clk); ex_v = 1'b1; sub = i == 0 ? AM_LDH : i == 31 ? AM_MSK : AM_BS1; opw = '0; ext = '0; av = $urandom; bv = $urandom;
		end
		sub_n = AM_MSK; opw_n = '0; ext_n = '0;
		while (done < n) begin
			@(negedge clk);
			if (c2 && res !== w2) $fatal(1, "FAIL ammx: uop %0d: %h, expected %h", done, res, w2);
			if (!held) begin
				if (ex_v) b2b++;
				ex_v = 1'b1; if (sub_n != AM_BS2) bv = val(); sub = sub_n; opw = opw_n; ext = ext_n; av = val(); done++;
				if (sub inside {AM_BS1, AM_BSM}) sub_n = AM_BS2;
				else begin
					do sub_n = sub == AM_BS2 ? AM_MSK : 4'($urandom); while (sub_n == AM_BS2);
					opw_n = 16'($urandom); ext_n = 16'($urandom);
					do ext_n[5:0] = sub_n inside {AM_BS1, AM_BSM} ? TWO[$urandom % 4] : OPS[$urandom % 40];
					while (sub_n inside {AM_EX1, AM_EXM} && ext_n[5:0] inside {[4:7], [36:38]});         // (stores)
					if ($urandom % 2 == 0) begin opw_n[8:6] = '0; opw_n[5:0] = 6'($urandom % 8); ext_n[15:8] = ext_n[15:8] & 8'h33; end
					ext_n[7:6] = 2'b00;          // (bit 7: the core's own long words, which the model does not have)
				end
			end
			else ex_v = 1'b0;
			st_ra = 6'($urandom);
			#1;
			held = $urandom % 8 == 0 || hits(dut.ra_n) || hits(dut.rb_n) ||
			       (sub_n inside {AM_EXM, AM_BSM} && ex_v && !(sub inside {AM_LDH, AM_STR, AM_STL, AM_BS2, AM_VPM, AM_SEC, AM_MRH, AM_MRL}));
		end
		$display("PASS ammx: %0d uops, %0d of them right behind the one before", done, b2b);
		$finish;
	end
endmodule
