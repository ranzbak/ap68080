// SPDX-License-Identifier: GPL-2.0-only
// The memories of the core (doc/TRAPS.md V4): nothing else infers a RAM.  Contents start at 0 in simulation and on
// an FPGA; state that must be known after a reset is swept by the user.
//   ap68080_lutram   small, written on the clock, read without one
//   ap68080_bram     block RAM, one write and one read port; NP write enables, one per DW/NP bits
//   ap68080_tdp      block RAM with two addresses: ra reads; a reads or writes
// A read of the word written at the same edge returns the old word.
`default_nettype none
module ap68080_lutram #(parameter int AW = 4, parameter int DW = 32) (
	input  wire logic          clk, we,
	input  wire logic [AW-1:0] wa,
	input  wire logic [DW-1:0] wd,
	input  wire logic [AW-1:0] ra,
	output logic      [DW-1:0] q
);
	(* ramstyle = "MLAB, no_rw_check", ram_style = "distributed" *) logic [DW-1:0] mem [1 << AW];
	initial for (int i = 0; i < (1 << AW); i++) mem[i] = '0;
	always_ff @(posedge clk) if (we) mem[wa] <= wd;
	assign q = mem[ra];
endmodule

module ap68080_bram #(
	parameter int AW = 9, parameter int DW = 36,
	parameter int NP = 1,             // parts with a write enable each; with NP > 1 a multiple of 9 bits per part
	parameter bit OREG = 1            // output register: data two clocks after the address, else one
) (
	input  wire logic          clk,
	input  wire logic [NP-1:0] we,
	input  wire logic [AW-1:0] wa,
	input  wire logic [DW-1:0] wd,
	input  wire logic [AW-1:0] ra,
	output logic      [DW-1:0] q
);
	localparam int PW = DW / NP;
	(* ramstyle = "no_rw_check", ram_style = "block" *) logic [DW-1:0] mem [1 << AW];
	logic [DW-1:0] q1;
	initial for (int i = 0; i < (1 << AW); i++) mem[i] = '0;
	always_ff @(posedge clk) begin
		for (int p = 0; p < NP; p++) if (we[p]) mem[wa][p*PW +: PW] <= wd[p*PW +: PW];
		q1 <= mem[ra];
	end
	generate
		if (OREG) begin : g_oreg
			always_ff @(posedge clk) q <= q1;
		end else begin : g_noreg
			assign q = q1;
		end
	endgenerate
endmodule

module ap68080_tdp #(parameter int AW = 9, parameter int DW = 16) (
	input  wire logic          clk,
	input  wire logic [AW-1:0] ra,
	output logic      [DW-1:0] q,
	input  wire logic          we,
	input  wire logic [AW-1:0] a,
	input  wire logic [DW-1:0] d,
	output logic      [DW-1:0] qa
);
	(* ramstyle = "no_rw_check", ram_style = "block" *) logic [DW-1:0] mem [1 << AW];
	initial for (int i = 0; i < (1 << AW); i++) mem[i] = '0;
	always_ff @(posedge clk) begin
		if (we) mem[a] <= d;
		qa <= mem[a];
	end
	always_ff @(posedge clk) q <= mem[ra];
endmodule
`default_nettype wire
