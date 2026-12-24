// E9: the next-PC loop with a branch target cache of NE entries in WAYS ways (block RAM, tag PT bits).
//   LOOP=1: one clock: RAM output -> tag compare -> target select -> next PC -> RAM address and PC register.
//   LOOP=2: the RAM output is registered first; a predicted-taken branch then costs one empty fetch clock.
// The next PC also takes a redirect from the back end and a return-stack target.
module x_btc #(parameter int NE = 1024, parameter int WAYS = 4, parameter int PT = 12, parameter int LOOP = 1) (
	input  logic clk,
	input  logic redir, input logic [31:0] redir_pc, ras_pc,
	input  logic uwe, input logic [31:0] upc, utarget, input logic [1:0] utype, input logic [1:0] uway,
	output logic [31:0] pc_q, output logic tk_q
);
	localparam int SW = $clog2(NE / WAYS), EW = PT + 31 + 2 + 1;
	logic [31:0] pc, npc, rpc_r, ras_r, upc_r, ut_r; logic redir_r, uwe_r; logic [1:0] uty_r, uw_r;
	logic [EW-1:0] e [WAYS], e1 [WAYS]; logic [31:0] pc1; logic bub; logic tk_q_n;
	genvar w;
	generate for (w = 0; w < WAYS; w++) begin : g_way
		(* ram_style = "block" *) logic [EW-1:0] m [1 << SW];
		always_ff @(posedge clk) begin
			if (uwe_r && uw_r == 2'(w)) m[upc_r[SW:1]] <= {1'b1, uty_r, ut_r[31:1], upc_r[SW+PT:SW+1]};
			e[w] <= m[npc[SW:1]];
		end
	end endgenerate
	always_comb begin
		logic hit; logic [30:0] tg; logic [1:0] ty; logic [31:0] cp;
		hit = 1'b0; tg = '0; ty = '0; cp = LOOP == 1 ? pc : pc1;
		for (int i = 0; i < WAYS; i++) begin
			logic [EW-1:0] x; x = LOOP == 1 ? e[i] : e1[i];
			if (x[EW-1] && x[PT-1:0] == cp[SW+PT:SW+1]) begin hit = 1'b1; tg |= x[PT+:31]; ty |= x[PT+31+:2]; end
		end
		if (LOOP == 2 && bub) hit = 1'b0;
		tk_q_n = hit;
		npc = redir_r ? rpc_r : hit ? (ty == 2'd3 ? ras_r : {tg, 1'b0}) : pc + 32'd16;
	end
	always_ff @(posedge clk) begin
		redir_r <= redir; rpc_r <= redir_pc; ras_r <= ras_pc; uwe_r <= uwe; upc_r <= upc; ut_r <= utarget; uty_r <= utype; uw_r <= uway;
		pc <= npc; pc1 <= pc; bub <= tk_q_n || redir_r;
		for (int i = 0; i < WAYS; i++) e1[i] <= e[i];
		pc_q <= pc; tk_q <= tk_q_n;
	end
endmodule
