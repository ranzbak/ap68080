// SPDX-License-Identifier: GPL-2.0-or-later
// Register file from distributed RAM: 32 registers, NW write ports, NR asynchronous read ports (doc/ARCHITECTURE.md
// section 8).  Every write port owns a copy per read port; a table names the port that wrote a register last.
// A read returns the value a write of the same clock brings.  Two ports writing one register: the higher port wins.
//
// The table is RAM too, for flip-flops with NW write ports are more logic than the copies.  Every write port has a part of it, and the
// port's number is the exclusive or of the parts: port w writes into its own what makes that w.
//
// A read ends in one multiplexer of at most 8: the copies, the data of the write ports, NX words from outside.  fv, fs: take this one,
// whatever the register is: NW + w the data of port w (also without we), 2 * NW + x word x.
// Low file: DW 32.  Wide file: NW 1, NR 3, DW 64.
`default_nettype none
module ap68080_rf #(
	parameter int NW = 2,
	parameter int NR = 4,
	parameter int DW = 32,
	parameter int NX = 1,
	parameter int SW = $clog2(2 * NW + NX)
)(
	input  wire logic                  clk,
	input  wire logic [NW-1:0]         we,
	input  wire logic [NW-1:0][4:0]    wa,
	input  wire logic [NW-1:0][DW-1:0] wd,
	input  wire logic [NR-1:0][4:0]    ra,
	input  wire logic [NX-1:0][DW-1:0] xd,
	input  wire logic [NR-1:0]         fv,
	input  wire logic [NR-1:0][SW-1:0] fs,
	output logic      [NR-1:0][DW-1:0] rd
);
	localparam int LW = NW > 1 ? $clog2(NW) : 1;
	logic [NR-1:0][LW-1:0] last;                 // who wrote the register that this port reads
	logic [NR-1:0][NW-1:0][DW-1:0] q;
	genvar gw, gr, gp;
	generate
		for (gw = 0; gw < NW; gw++) begin : g_w
			for (gr = 0; gr < NR; gr++) begin : g_r
				ap68080_lutram #(.AW(5), .DW(DW)) m (.clk, .we(we[gw]), .wa(wa[gw]), .wd(wd[gw]),
					.ra(ra[gr]), .q(q[gr][gw]));
			end
		end
		if (NW > 1) begin : g_last
			logic [NW-1:0]                 tw;       // no higher port writes this register
			logic [NW-1:0][LW-1:0]         td;
			logic [NR-1:0][NW-1:0][LW-1:0] tq;
			logic [NW-1:0][NW-1:0][LW-1:0] to;       // [w][p]: part p, of the register that port w writes
			for (gw = 0; gw < NW; gw++) begin : g_t
				for (gr = 0; gr < NR; gr++) begin : g_r
					ap68080_lutram #(.AW(5), .DW(LW)) t (.clk, .we(tw[gw]), .wa(wa[gw]), .wd(td[gw]), .ra(ra[gr]), .q(tq[gr][gw]));
				end
				for (gp = 0; gp < NW; gp++) begin : g_o
					if (gp == gw) begin : g_own
						assign to[gp][gw] = '0;
					end
					else begin : g_oth
						ap68080_lutram #(.AW(5), .DW(LW)) t (.clk, .we(tw[gw]), .wa(wa[gw]), .wd(td[gw]), .ra(wa[gp]), .q(to[gp][gw]));
					end
				end
			end
			always_comb begin
				for (int w = 0; w < NW; w++) begin
					tw[w] = we[w];
					for (int p = w + 1; p < NW; p++) if (we[p] && wa[p] == wa[w]) tw[w] = 1'b0;
					td[w] = LW'(w);
					for (int p = 0; p < NW; p++) td[w] ^= to[w][p];
				end
				for (int r = 0; r < NR; r++) begin
					last[r] = '0;
					for (int w = 0; w < NW; w++) last[r] ^= tq[r][w];
				end
			end
		end
		else begin : g_one
			assign last = '0;
		end
	endgenerate
	always_comb
		for (int r = 0; r < NR; r++) begin
			logic [SW-1:0]              s;
			logic [(1<<SW)-1:0][DW-1:0] m;
			m = {((1 << SW) * DW){1'bx}};
			for (int w = 0; w < NW; w++) begin m[w] = q[r][w]; m[NW+w] = wd[w]; end
			for (int x = 0; x < NX; x++) m[2*NW+x] = xd[x];
			s = SW'(last[r]);
			for (int w = 0; w < NW; w++) if (we[w] && wa[w] == ra[r]) s = SW'(NW + w);
			if (fv[r]) s = fs[r];
			rd[r] = m[s];
		end
endmodule
`default_nettype wire
