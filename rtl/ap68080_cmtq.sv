// SPDX-License-Identifier: GPL-2.0-or-later
// Simulation only: the commit port in program order (doc/INTERFACES.md section 3).  A uop whose result comes late waits here,
// and everything behind it, until its register and the flags it shows are known.  Without one the port is the group in WB.
`default_nettype none
`ifndef SYNTHESIS
module ap68080_cmtq
	import ap68080_pkg::commit_t, ap68080_pkg::late_t;
(
	input  wire logic            clk, rst,
	input  wire commit_t [1:0]   in,
	input  wire logic            in_16,          // slot 0 stores 16 bytes: which of them are written is in st_be one clock later
	input  wire logic [15:0]     st_be,
	input  wire late_t           wl,             // of slot 0: a late register, from the uop with this tag
	input  wire logic [4:0]      owe,            // flags still owed, and by which uop
	input  wire logic [4:0]      owe0,           // ... after slot 0
	input  wire logic [4:0][2:0] owt,
	input  wire late_t           lw,             // a late result
	input  wire logic [31:0]     u_res,
	output commit_t [1:0]        cmt
);
	typedef struct packed {
		commit_t [1:0]   c;
		logic            r, w;
		logic [2:0]      rt;
		logic [4:0]      f, f0;
		logic [4:0][2:0] ft;
	} ent_t;
	localparam int N = 16;
	ent_t q [N], e [N], ei;
	int   n;
	int unsigned np, ne;                         // groups that came, that went: tb/lock_tap.sv keeps the bus in step with that
	logic take;
	function automatic ent_t late(input ent_t x);
		late = x;
		if (x.w) begin late.w = 1'b0; late.c[0].st_be = st_be; end
		if (lw.v && x.r && x.rt == lw.tag) begin late.r = 1'b0; late.c[0].val = 128'(u_res); late.c[0].reg_we = lw.d_v; end     // (a divide that overflowed writes nothing)
		for (int f = 0; f < 5; f++) if (lw.v && lw.we[f] && x.ft[f] == lw.tag) begin
			if (x.f0[f]) begin late.f0[f] = 1'b0; late.c[0].sr[f] = lw.f[f]; end
			if (x.f[f])  begin late.f[f]  = 1'b0; late.c[1].sr[f] = lw.f[f]; end
		end
	endfunction
	always_comb begin
		ei.c = in; ei.w = 1'b0; ei.r = wl.d_v; ei.rt = wl.tag; ei.f = owe; ei.f0 = owe0; ei.ft = owt;
		if (wl.d_v) begin ei.c[0].reg_we = 1'b1; ei.c[0].rnum = {1'b0, wl.d}; end
		ei = late(ei); ei.w = in_16;
		for (int i = 0; i < N; i++) e[i] = late(q[i]);
		cmt  = n == 0 ? ei.c : e[0].c;
		take = (n != 0 || in[0].valid) && (n == 0 ? !ei.r && !ei.w && (ei.f | ei.f0) == '0 : !e[0].r && (e[0].f | e[0].f0) == '0);
		cmt[0].valid = cmt[0].valid && take;
		cmt[1].valid = cmt[1].valid && take;
	end
	always_ff @(posedge clk) begin
		int k;
		k = n;
		for (int i = 0; i < N; i++) q[i] <= e[i];
		if (n != 0 && take) begin
			for (int i = 0; i + 1 < N; i++) q[i] <= e[i+1];
			k = n - 1;
		end
		if (in[0].valid && (n != 0 || !take)) begin q[k[3:0]] <= ei; k = k + 1; end
		n  <= rst ? 0 : k;
		np <= rst ? 0 : np + 32'(in[0].valid);
		ne <= rst ? 0 : ne + 32'(cmt[0].valid);
		if (k == N) begin $display("FAIL: cmtq: a late result does not come"); $finish; end
	end
endmodule
`endif
`default_nettype wire
