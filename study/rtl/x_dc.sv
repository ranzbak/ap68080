// E7: the load path of the data cache.  SIZE bytes, WAYS ways, 64-byte lines, 8-byte data words with byte write
// enables; one read port (loads) and one write port (stores and fills).
//   AGDC=1: the address adder (base + displacement) drives the RAM address in the same clock; 0: from a register.
//   DOREG=1: a register after the RAMs, before the tag compare.
//   then: tag compare -> way select -> byte alignment and sign extension -> load data register.
module x_dc #(parameter int SIZE = 131072, parameter int WAYS = 4, parameter bit AGDC = 0, parameter bit DOREG = 1) (
	input  logic clk,
	input  logic [31:0] base, disp, input logic [1:0] sz, input logic sx,
	input  logic [31:0] waddr, input logic [63:0] wdata, input logic [7:0] wbe, input logic [WAYS-1:0] wway, twe,
	output logic [31:0] ld_q, output logic hit_q
);
	localparam int WB = $clog2(SIZE / WAYS), AW = WB - 3, LW = WB - 6, TW = 32 - WB;
	logic [31:0] base_r, disp_r, ea_r, ea1, ea2, wa_r; logic [1:0] sz_r, sz1, sz2; logic sx_r, sx1, sx2;
	logic [63:0] wd_r; logic [7:0] wbe_r; logic [WAYS-1:0] ww_r, twe_r;
	wire [31:0] sum = base_r + disp_r;
	wire [31:0] ra = AGDC ? sum : ea_r;
	logic [63:0] d [WAYS], d1 [WAYS], sel; logic [TW:0] t [WAYS], t1 [WAYS]; logic [WAYS-1:0] h;
	logic [31:0] ld_q_n;
	genvar w, l;
	generate for (w = 0; w < WAYS; w++) begin : g_way
		(* ram_style = "block" *) logic [TW:0] tm [1 << LW];
		always_ff @(posedge clk) begin
			if (twe_r[w]) tm[wa_r[WB-1:6]] <= {1'b1, wa_r[31:WB]};
			t[w] <= tm[ra[WB-1:6]];
		end
		for (l = 0; l < 8; l++) begin : g_lane
			(* ram_style = "block" *) logic [7:0] dm [1 << AW];
			always_ff @(posedge clk) begin
				if (ww_r[w] && wbe_r[l]) dm[wa_r[WB-1:3]] <= wd_r[8*l+:8];
				d[w][8*l+:8] <= dm[ra[WB-1:3]];
			end
		end
	end endgenerate
	always_comb begin
		logic [63:0] rot; logic [31:0] v;
		sel = '0;
		for (int i = 0; i < WAYS; i++) begin
			h[i] = (DOREG ? t1[i] : t[i]) == {1'b1, (DOREG ? ea2[31:WB] : ea1[31:WB])};
			sel |= h[i] ? (DOREG ? d1[i] : d[i]) : '0;
		end
		rot = sel << {(DOREG ? ea2[2:0] : ea1[2:0]), 3'b000};              // big-endian: the addressed byte to the top
		case (DOREG ? sz2 : sz1)
			2'd0: v = {{24{(DOREG ? sx2 : sx1) & rot[63]}}, rot[63:56]};
			2'd1: v = {{16{(DOREG ? sx2 : sx1) & rot[63]}}, rot[63:48]};
			default: v = rot[63:32];
		endcase
		ld_q_n = v;
	end
	always_ff @(posedge clk) begin
		base_r <= base; disp_r <= disp; sz_r <= sz; sx_r <= sx; ea_r <= sum;
		ea1 <= ra; sz1 <= sz_r; sx1 <= sx_r; ea2 <= ea1; sz2 <= sz1; sx2 <= sx1;
		for (int i = 0; i < WAYS; i++) begin d1[i] <= d[i]; t1[i] <= t[i]; end
		wa_r <= waddr; wd_r <= wdata; wbe_r <= wbe; ww_r <= wway; twe_r <= twe;
		ld_q <= ld_q_n; hit_q <= |h;
	end
endmodule
