// SPDX-License-Identifier: GPL-2.0-or-later
// Critic's bench of the bit field unit (form c): against the 68020's definition of the instructions, not against the earlier version.  Random and
// border values, fields in a register and in 1 to 5 bytes of memory, the shortest pause after BFSET and longer ones, rubbish on every input while
// it does not count, instructions straight behind each other, several BF behind one BFSET.  bf.sh
module bf_tb;
	logic clk = 0; always #5 clk = !clk;
	logic go = 0, set_v = 0, set = 0; logic [3:0] cond_n = 0, cond = 0, fl; logic [31:0] a = 0, b = 0, res; logic [7:0] tail = 0; logic [2:0] nb;
	ap68080_bf dut (.*);
	int N = 2000000, bad = 0, c[16], nbs[6]; logic [31:0] off, wid, ra, rb; logic [7:0] rt; logic [3:0] op;
	function automatic logic [31:0] r32(); case ($urandom_range(5)) 0: return 0; 1: return '1; 2: return 32'd1 << $urandom_range(31); default: return $urandom; endcase endfunction
	task junk; {go, set_v} = 0; set = $urandom; cond_n = $urandom; cond = $urandom; a = $urandom; b = $urandom; tail = $urandom; endtask
	task t(); @(posedge clk) #1; junk; endtask
	task chk(input string w, input logic [31:0] g, e); if (g !== e) begin bad++; if (bad < 12) $display("%s: op %0d off %h wid %0d a %h b %h %h: %h, not %h", w, op, off, wid[4:0], ra, rb, rt, g, e); end endtask
	initial begin
		void'($value$plusargs("n=%d", N)); junk; repeat (4) t();
		for (int k = 0; k < N; k++) begin
			int w, o, n, again; logic [39:0] ring, mask, fld; logic [31:0] f, ex; logic [7:0] el; int lead;
			off = r32(); wid = r32();
			// T: go; T+1: set_v
			go = 1; cond_n = 0; t(); set_v = 1; set = 1; cond = 0; a = off; b = wid; #1 chk("byte offset", res, {{3{off[31]}}, off[31:3]}); t();
			w = wid[4:0] == 0 ? 32 : int'(wid[4:0]); n = (int'(off[2:0]) + w + 7) / 8;
			chk("bytes", 32'(nb), 32'(n));
			again = $urandom_range(3) == 0 ? $urandom_range(3) : 0;
			for (int j = 0; j <= again; j++) begin
				op = 4'($urandom); ra = r32(); rb = r32(); rt = 8'(r32());
				if (j == 0) begin repeat (op[3]) t(); end
				if ($urandom_range(2) == 0) repeat ($urandom_range(4)) t();
				go = 1; cond_n = op; t();
				// the definition, on 40 bits from the left: a register is its own ring of 32
				if (op[3]) begin o = off[2:0]; ring = n == 5 ? {rb, rt} : n == 4 ? {rb, 8'd0} : n == 3 ? {rb[15:0], rt, 16'd0} : n == 2 ? {rb[15:0], 24'd0} : {rb[7:0], 32'd0}; end
				else begin o = off[4:0]; ring = {rb, 8'd0}; end
				f = 0; for (int i = 0; i < w; i++) f = {f[30:0], ring[39 - (op[3] ? o + i : (o + i) % 32)]};       // the field, right-justified
				if (op[2:0] == 7) f = w == 32 ? ra : ra & ((32'd1 << w) - 1);
				lead = w; for (int i = 0; i < w; i++) if (f[w-1-i]) begin lead = i; break; end
				if (op[2:0] inside {2, 4, 6, 7}) for (int i = 0; i < w; i++) begin
					int p; p = 39 - (op[3] ? o + i : (o + i) % 32);
					case (op[2:0]) 2: ring[p] = !ring[p]; 4: ring[p] = 0; 6: ring[p] = 1; default: ring[p] = f[w-1-i]; endcase end
				repeat (op[2:0] == 7 ? 3 : 2) begin set = 0; cond = op; a = ra; b = rb; tail = rt; t(); end
				repeat (1 + ($urandom_range(3) == 0 ? $urandom_range(2) : 0)) begin      // it stands until the next go
					set = 0; cond = op; a = ra; b = rb; tail = rt; #1;
					chk("flags", 32'(fl), {28'd0, f[w-1], f == 0, 2'b00});
					case (op[2:0])
						1: chk("extu", res, f);
						3: chk("exts", res, w == 32 || !f[w-1] ? f : f | ~((32'd1 << w) - 1));
						5: chk("ffo", res, off + 32'(lead));
						2, 4, 6, 7: if (!op[3] || n >= 4) chk("result", res, ring[39:8]); else if (n == 1) chk("result", 32'(res[7:0]), 32'(ring[39:32])); else chk("result", 32'(res[15:0]), 32'(ring[39:24]));
						default: ;
					endcase
					if (op[3]) nbs[n]++; c[op]++; t(); end
				if (op[3] && op[2:0] inside {2, 4, 6, 7}) begin   // the byte behind
					if ($urandom_range(1) == 0) repeat ($urandom_range(3)) t();
					go = 1; cond_n = 1; t(); set_v = 1; set = 1; cond = 1; #1 if (n == 5 || n == 3) chk("byte behind", res, 32'(n == 5 ? ring[7:0] : ring[23:16])); t(); end
			end
		end
		for (int i = 0; i < 16; i++) if (c[i] < N / 40) begin $display("operation %0d: %0d only", i, c[i]); bad++; end
		$display("%s: %0d differences; memory fields of 1 to 5 bytes: %0d %0d %0d %0d %0d", bad != 0 ? "FAIL" : "PASS", bad, nbs[1], nbs[2], nbs[3], nbs[4], nbs[5]); $finish;
	end
endmodule
