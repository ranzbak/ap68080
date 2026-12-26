// SPDX-License-Identifier: GPL-2.0-only
// D2: from the words of an instruction to a record (drec_t) with its first micro-instruction and its two operand
// addresses worked out.  Functions and exception rules: ap68040_decode.sv.  Three clocks, nothing in them ever waits
// (ap68080_issue.sv has room for what is on the way):
//
//   D1  operation word table (block RAM), addressed by the fetch unit's choice before it is registered (d1_nop)
//   Q   table word -> decoder entry, lengths; attribute ROM addressed by the entry; the parts of a long instruction
//       are collected
//   R   words of both operand addresses and of the branch displacement; first micro-instruction; exceptions
//   S   operand addresses, branch target; branches fetch did not know, or knew with a wrong target
//
// With PIPES=2 there are two lanes (ap68080_dlane).  Lane 1 has the fetch unit's second instruction, which is whole, at most 4
// words long, one clock behind lane 0: what the table needs is a register for it then.  So of the records that come out together
// lane 1's is the older one, and what is behind it in lane 0 is `ro.fol` of the record before (ap68080_issue.sv).
//
// X080=0: a plain 68040, without the 68080's instructions and exception rules
`default_nettype none
module ap68080_decode
	import ap68040_pkg::*, ap68040_upkg::*;
	import ap68080_pkg::dslot_t, ap68080_pkg::drec_t, ap68080_pkg::brk_t, ap68080_pkg::dord_t, ap68080_pkg::pdt_t;
#(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter bit X080  = ap68080_pkg::X080
)(
	input  wire logic        clk, rst,
	input  wire logic        flush,               // the back end's redirect
	input  wire logic [PIPES-1:0] d1_v,           // taken unless stall, which is a register
	input  wire dslot_t      d1 [PIPES],
	input  wire logic        stall,
	input  wire logic [15:3] d1_nop,              // what d1[0].opw[15:3] will be
	input  wire logic        smode,
	// to the fetch unit, registers
	output logic             dec_v,
	output brk_t             dec_kind,
	output logic [31:1]      dec_last, dec_target,
	input  wire logic [31:1] ras_top,
	// to D3
	output logic  [PIPES-1:0] r_v,
	output drec_t [PIPES-1:0] r,
	output dord_t [PIPES-1:0] ro,
	output logic  [PIPES-1:0][31:0] tg            // the branch's target, one clock after r
);
	`include "gen/ap68040_dec_pla.svh"
	(* romstyle = "M10K", rom_style = "block" *) logic [$bits(pdt_t)-1:0] pd_rom [8192];
	initial begin
		`include "gen/ap68080_pd_rom.svh"
	end
	(* romstyle = "M10K", rom_style = "block" *) logic [$bits(pla_t)-1:0] attr_rom [512];
	initial begin
		`include "gen/ap68040_attr_rom.svh"
	end
	logic [PIPES-1:0]                    dv, redo, k_v, pfx;       // dv: an instruction in Q
	logic [PIPES-1:0][$bits(pdt_t)-1:0]  q_t;
	logic [PIPES-1:0][$bits(pla_t)-1:0]  r_a;
	logic [PIPES-1:0][8:0]               en;
	brk_t [PIPES-1:0]                    k_kind;
	logic [PIPES-1:0][31:1]              k_last, k_target;
	wire logic die = rst || flush || dec_v;

	always_ff @(posedge clk) begin
		if (!stall) q_t[0] <= pd_rom[d1_nop];
		if (dv[0] && !d1[0].cont) r_a[0] <= attr_rom[en[0]];
	end
	// 68080: a BANK prefix waits here for the instruction behind it and becomes a part of it.  Its other bits: longer
	// instructions and sizes, of which no document says what they do: illegal
	typedef struct packed {
		logic        v;
		logic [31:1] pc;
		logic [15:0] op;
	} pre_t;
	pre_t                   pre;                   // behind the last instruction that Q took
	pre_t [PIPES-1:0]       pi;                    // in front of an instruction
	dslot_t                 dq [PIPES];
	wire logic  [PIPES-1:0] take = dv & {PIPES{!die}};
	assign dv[0] = d1_v[0] && !stall;
	assign dq[0] = d1[0];
	generate for (genvar g = 0; g < PIPES; g++) begin : g_lane
		ap68080_dlane #(.X080(X080), .LONG(g == 0), .AW($bits(pla_t))) dd (.clk, .die, .take(take[g]), .d1(dq[g]), .q_t(q_t[g]), .en(en[g]), .r_a(r_a[g]), .smode,
			.pre(pi[g].v), .ppc(pi[g].pc), .pop(pi[g].op), .pfx(pfx[g]),
			.ras_top, .r_v(k_v[g]), .r(r[g]), .odd(ro[g].odd), .redo(redo[g]), .k_kind(k_kind[g]), .k_last(k_last[g]), .k_target(k_target[g]), .tg(tg[g]));
	end
	if (PIPES == 1) begin : g_one
		assign pi[0] = pre;
		assign r_v = k_v;
		assign ro[0].fol = 1'b0; assign ro[0].nul = 1'b0;
		always_ff @(posedge clk) begin
			if (take[0] && !d1[0].cont) pre <= '{v: pfx[0], pc: d1[0].pc, op: d1[0].opw};
			if (die) pre.v <= 1'b0;
			dec_v    <= redo[0];
			dec_kind <= k_kind[0]; dec_last <= k_last[0]; dec_target <= k_target[0];
		end
	end else begin : g_two
		logic   d1_pfx, r_fol, r_nul, s_fol, s_nul, dv1;
		dslot_t dq1;
		assign dv[1] = dv1; assign dq[1] = dq1;
		assign d1_pfx = X080 && d1[1].opw[15:4] == 12'h710 && !pfx[0];
		wire logic fol = d1_v[1] && !d1_pfx;       // the one in lane 1, if it is an instruction
		wire logic nul = take[0] && pfx[0] && fol;
		always_ff @(posedge clk) begin
			if (!stall) q_t[1] <= pd_rom[d1[1].opw[15:3]];
			if (dv[1]) r_a[1] <= attr_rom[en[1]];
			dq1 <= d1[1];
			dv1 <= d1_v[1] && !stall && !die;
			// in the order of the program: what lane 1 has in Q, then lane 0
			if (dv1) pre <= '{v: pfx[1], pc: dq1.pc, op: dq1.opw};
			if (take[0] && !d1[0].cont) pre <= '{v: pfx[0], pc: d1[0].pc, op: d1[0].opw};
			if (die) pre.v <= 1'b0;
			r_fol <= fol; s_fol <= r_fol;
			r_nul <= nul; s_nul <= r_nul && !die;
			dec_v    <= |redo;
			dec_kind   <= redo[1] ? k_kind[1]   : k_kind[0];
			dec_last   <= redo[1] ? k_last[1]   : k_last[0];
			dec_target <= redo[1] ? k_target[1] : k_target[0];
		end
		assign pi[0] = dv1 ? '{v: pfx[1], pc: dq1.pc, op: dq1.opw} : pre;
		assign pi[1] = pre;
		assign r_v   = {k_v[1], (k_v[0] || (s_nul && !die)) && !redo[1]};
		assign ro[0].fol = s_fol && !redo[0]; assign ro[0].nul = s_nul;
		assign ro[1].fol = 1'b0; assign ro[1].nul = 1'b0;
	end endgenerate
endmodule
`default_nettype wire
