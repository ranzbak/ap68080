// E6: register file with NW write and NR read ports from distributed RAM (one bank per write x read port and a
// table of the last writer per register, as ap68040_rf), DEPTH registers of DW bits.  Read addresses and data are
// registered here; a write in the same clock is bypassed.
module x_rf #(parameter int NW = 6, parameter int NR = 12, parameter int DEPTH = 64, parameter int DW = 32) (
	input  logic clk,
	input  logic [NW-1:0] we, input logic [$clog2(DEPTH)-1:0] wa [NW], input logic [DW-1:0] wd [NW],
	input  logic [$clog2(DEPTH)-1:0] ra [NR], output logic [DW-1:0] rd_q [NR]
);
	localparam int AW = $clog2(DEPTH), LW = NW > 1 ? $clog2(NW) : 1;
	logic [NW-1:0] we_r; logic [AW-1:0] wa_r [NW], ra_r [NR]; logic [DW-1:0] wd_r [NW];
	logic [LW-1:0] lvt [DEPTH];
	logic [DW-1:0] q [NW][NR];
	genvar gw, gr;
	generate for (gw = 0; gw < NW; gw++) begin : g_w for (gr = 0; gr < NR; gr++) begin : g_r
		(* ram_style = "distributed" *) logic [DW-1:0] m [DEPTH];
		always_ff @(posedge clk) if (we_r[gw]) m[wa_r[gw]] <= wd_r[gw];
		assign q[gw][gr] = m[ra_r[gr]];
	end end endgenerate
	always_ff @(posedge clk) begin
		we_r <= we;
		for (int w = 0; w < NW; w++) begin wa_r[w] <= wa[w]; wd_r[w] <= wd[w]; if (we_r[w]) lvt[wa_r[w]] <= LW'(w); end
		for (int r = 0; r < NR; r++) begin
			logic [DW-1:0] v;
			ra_r[r] <= ra[r];
			v = q[lvt[ra_r[r]]][r];
			for (int w = 0; w < NW; w++) if (we_r[w] && wa_r[w] == ra_r[r]) v = wd_r[w];
			rd_q[r] <= v;
		end
	end
endmodule
