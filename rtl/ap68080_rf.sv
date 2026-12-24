// SPDX-License-Identifier: GPL-2.0-only
// Register file from distributed RAM: 32 registers, NW write ports, NR asynchronous read ports (doc/ARCHITECTURE.md
// section 8).  Every write port owns a copy per read port; a table names the port that wrote a register last.
// A read returns the value a write of the same clock brings.  Two ports writing one register: the higher port wins.
// Low file: DW 32.  Wide file: NW 1, NR 3, DW 64.
`default_nettype none
module ap68080_rf #(
	parameter int NW = 2,
	parameter int NR = 4,
	parameter int DW = 32
)(
	input  wire logic                  clk,
	input  wire logic [NW-1:0]         we,
	input  wire logic [NW-1:0][4:0]    wa,
	input  wire logic [NW-1:0][DW-1:0] wd,
	input  wire logic [NR-1:0][4:0]    ra,
	output logic      [NR-1:0][DW-1:0] rd
);
	localparam int LW = NW > 1 ? $clog2(NW) : 1;
	logic [31:0][LW-1:0] last;
	logic [NR-1:0][NW-1:0][DW-1:0] q;
	genvar gw, gr;
	generate
		for (gw = 0; gw < NW; gw++) begin : g_w
			for (gr = 0; gr < NR; gr++) begin : g_r
				ap68080_lutram #(.AW(5), .DW(DW)) m (.clk, .we(we[gw]), .wa(wa[gw]), .wd(wd[gw]),
					.ra(ra[gr]), .q(q[gr][gw]));
			end
		end
	endgenerate
	generate
		if (NW > 1) begin : g_last
			always_ff @(posedge clk)
				for (int w = 0; w < NW; w++) if (we[w]) last[wa[w]] <= LW'(w);
		end
		else begin : g_one
			assign last = '0;
		end
	endgenerate
	always_comb
		for (int r = 0; r < NR; r++) begin
			rd[r] = q[r][last[ra[r]]];
			for (int w = 0; w < NW; w++) if (we[w] && wa[w] == ra[r]) rd[r] = wd[w];
		end
endmodule
`default_nettype wire
