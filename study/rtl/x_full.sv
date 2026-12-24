// E11: the joined trial (E10, 2 pipes, clock under test) in a device filled by NF more copies of itself on a second,
// relaxed clock (17.63 ns), each fed from the one before so that nothing merges.  the copies have one pipe and a small cache
// (the device has only 19,000 LUTs that can be RAM, and 135 block RAM tiles).  NF=15: about 80 % of the LUTs, NF=17: about 90 %.  The copies compete for placement and routing as the rest of a real image does.
module x_full #(parameter int NF = 9, parameter int NP = 2) (
	input  logic clk, clk2, rst,
	input  logic in_v, input logic [15:0] in_w [8], input logic [3:0] in_len [8],
	input  logic [31:0] waddr, input logic [63:0] wdata, input logic [7:0] wbe, input logic [3:0] wway, twe,
	output logic [31:0] sig_q, output logic [31:0] fill_q
);
	logic rdy;
	x_join #(.NP(NP)) dut (.clk, .rst, .in_v, .in_w, .in_len, .in_rdy(rdy), .waddr, .wdata, .wbe, .wway, .twe, .sig_q);
	logic [31:0] s [NF+1];
	logic in_v2, rst2; logic [15:0] w2 [8]; logic [3:0] l2 [8]; logic [31:0] wa2; logic [63:0] wd2; logic [7:0] be2; logic [3:0] ww2, tw2;
	always_ff @(posedge clk2) begin
		in_v2 <= in_v; rst2 <= rst; wa2 <= waddr; wd2 <= wdata; be2 <= wbe; ww2 <= wway; tw2 <= twe;
		for (int i = 0; i < 8; i++) begin w2[i] <= in_w[i]; l2[i] <= in_len[i]; end
	end
	assign s[0] = 32'h1234_5678;
	genvar g;
	generate for (g = 0; g < NF; g++) begin : g_f
		logic [15:0] fw [8]; logic [3:0] fl [8]; logic fr;
		always_comb for (int i = 0; i < 8; i++) begin fw[i] = w2[i] ^ s[g][15:0] ^ 16'(g * 77 + i); fl[i] = l2[i] ^ s[g][19+:4]; end
		x_join #(.NP(1), .DCSIZE(16384), .DCWAYS(1)) f (.clk(clk2), .rst(rst2), .in_v(in_v2 ^ s[g][31]), .in_w(fw), .in_len(fl), .in_rdy(fr),
			.waddr(wa2 ^ s[g]), .wdata(wd2 ^ {s[g], s[g]}), .wbe(be2 ^ s[g][7:0]), .wway(ww2), .twe(tw2), .sig_q(s[g+1]));
	end endgenerate
	always_ff @(posedge clk2) fill_q <= s[NF];
endmodule
