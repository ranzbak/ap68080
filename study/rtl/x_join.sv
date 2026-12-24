// E10: the loops of E5-E8 joined: instruction window (NP decoders) -> field registers -> register file read ->
// address add -> data cache (64 KB, 3 clocks) -> execute with forwarding selects from a hazard compare -> register
// file write; a registered stall goes back to the window.  Not a processor (the fields are cut straight from the
// instruction words); the structure, widths, fan-out and feedback are those of doc/ARCHITECTURE.md.
module x_join #(parameter int NP = 2, parameter bit CCSAME = 0, parameter int DCSIZE = 65536, parameter int DCWAYS = 4) (
	input  logic clk, rst,
	input  logic in_v, input logic [15:0] in_w [8], input logic [3:0] in_len [8], output logic in_rdy,
	input  logic [31:0] waddr, input logic [63:0] wdata, input logic [7:0] wbe, input logic [3:0] wway, twe,
	output logic [31:0] sig_q
);
	logic [NP-1:0] o_v; logic [15:0] o_w [NP][5]; logic [3:0] o_len [NP]; logic [1:0] take; logic stall;
	x_ifq #(.W(NP)) ifq (.clk, .rst, .in_v, .in_w, .in_len, .in_rdy, .take, .o_v, .o_w, .o_len);
	// decode registers
	logic [5:0] r_base [NP], r_idx [NP], r_a [NP], r_b [NP], r_d [NP], d1 [NP], d2 [NP], d3 [NP], a1 [NP], b1 [NP];
	logic [31:0] disp [NP], disp1 [NP]; logic [3:0] op [NP], op1 [NP], cond [NP], cond1 [NP]; logic [1:0] sz [NP], sz1 [NP];
	logic [NP-1:0] v0, v1, v2, v3, mem0, mem1, br0, br1, ccw0, ccw1;
	// register file
	logic [2*NP-1:0] we; logic [5:0] wa [2*NP]; logic [31:0] wd [2*NP]; logic [5:0] ra [4*NP]; logic [31:0] rd [4*NP];
	x_rf #(.NW(2*NP), .NR(4*NP), .DEPTH(64)) rf (.clk, .we, .wa, .wd, .ra, .rd_q(rd));
	// data cache, pipe 0
	logic [31:0] ld; logic hit;
	x_dc #(.SIZE(DCSIZE), .WAYS(DCWAYS), .AGDC(0), .DOREG(1)) dc (.clk, .base(rd[0]), .disp(rd[1] + disp1[0]), .sz(sz1[0]), .sx(op1[0][0]),
		.waddr, .wdata, .wbe, .wway(wway[DCWAYS-1:0]), .twe(twe[DCWAYS-1:0]), .ld_q(ld), .hit_q(hit));
	// execute
	logic [31:0] xa [NP], xb [NP], res [NP]; logic [2*NP:0] sa [NP], sb [NP]; logic [4:0] ccr; logic mp;
	x_ex #(.NP(NP), .CCSAME(CCSAME)) ex (.clk, .rf_a(xa), .rf_b(xb), .sel_a(sa), .sel_b(sb), .op(op1), .cond(cond1), .sz(sz1),
		.ccwe(ccw1 & v1), .isbr(br1 & v1), .pred(v2), .res_q(res), .ccr_q(ccr), .mispred_q(mp));
	always_comb begin
		for (int p = 0; p < NP; p++) begin
			ra[4*p] = r_base[p]; ra[4*p+1] = r_idx[p]; ra[4*p+2] = r_a[p]; ra[4*p+3] = r_b[p];
			xa[p] = (p == 0 && mem1[0]) ? ld : rd[4*p+2]; xb[p] = rd[4*p+3];
			// hazard compare: the newest matching producer of the last two groups
			sa[p] = '0; sb[p] = '0; sa[p][0] = 1'b1; sb[p][0] = 1'b1;
			for (int k = 0; k < NP; k++) begin
				if (v3[k] && d3[k] == a1[p]) begin sa[p] = '0; sa[p][1+NP+k] = 1'b1; end
				if (v3[k] && d3[k] == b1[p]) begin sb[p] = '0; sb[p][1+NP+k] = 1'b1; end
			end
			for (int k = 0; k < NP; k++) begin
				if (v2[k] && d2[k] == a1[p]) begin sa[p] = '0; sa[p][1+k] = 1'b1; end
				if (v2[k] && d2[k] == b1[p]) begin sb[p] = '0; sb[p][1+k] = 1'b1; end
			end
			we[2*p] = v3[p]; wa[2*p] = d3[p]; wd[2*p] = res[p];
			we[2*p+1] = v1[p] && mem1[p]; wa[2*p+1] = a1[p]; wd[2*p+1] = rd[4*p] + disp1[p];     // address register update
		end
	end
	always_ff @(posedge clk) begin
		stall <= (mem1[0] && v1[0] && !hit) || mp;
		take <= stall ? 2'd0 : 2'(NP);
		for (int p = 0; p < NP; p++) begin
			r_base[p] <= {3'b001, o_w[p][0][2:0]}; r_idx[p] <= {2'b00, o_w[p][1][15:12]}; r_a[p] <= {o_w[p][2][1:0], o_w[p][0][11:9], o_w[p][0][0]};
			r_b[p] <= o_w[p][0][8:3]; r_d[p] <= {o_w[p][3][2:0], o_w[p][0][11:9]};
			disp[p] <= o_len[p][2] ? {o_w[p][1], o_w[p][2]} : {{16{o_w[p][1][15]}}, o_w[p][1]};
			op[p] <= o_w[p][0][15:12]; cond[p] <= o_w[p][0][11:8]; sz[p] <= o_w[p][0][7:6];
			mem0[p] <= o_w[p][0][5:3] != 3'd0; br0[p] <= o_w[p][0][15:12] == 4'd6; ccw0[p] <= o_w[p][0][15:14] != 2'b01;
			disp1[p] <= disp[p]; op1[p] <= op[p]; cond1[p] <= cond[p]; sz1[p] <= sz[p]; a1[p] <= r_a[p]; b1[p] <= r_b[p];
			d1[p] <= r_d[p]; d2[p] <= d1[p]; d3[p] <= d2[p];
		end
		v0 <= o_v & {NP{!stall}}; v1 <= v0; v2 <= v1 & {NP{!mp}}; v3 <= v2; mem1 <= mem0; br1 <= br0; ccw1 <= ccw0;
		sig_q <= res[0] ^ res[NP-1] ^ {27'd0, ccr} ^ ld;
	end
endmodule
