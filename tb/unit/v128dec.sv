// SPDX-License-Identifier: GPL-2.0-or-later
// For tb_v128dec.cpp: the predecoder and lane 0 of ap68080_decode as they stand behind one another in the core, an instruction's first
// words in, its record out, 5 clocks later.  One of 6 words goes through D1 in two parts: give it in two clocks, the second with `part`.
`default_nettype none
module v128dec
	import ap68040_pkg::*, ap68040_upkg::*;
#(
	parameter bit AMMX128 = 1'b1
)(
	input  wire logic        clk, v, part,
	input  wire logic [15:0] op, x, x2,           // (the words behind them are 0)
	output logic             on, r_v, r_128,
	output logic [7:0]       exc,
	output logic [1:0]       pre,                 // PRE_X (also if a B register gives the address), PRE_Y or both come first
	output logic [4:0]       k,                   // the routine: a place in the list below, 31: another
	output logic [1:0]       sz,
	output logic [3:0]       ilen,
	output logic [3:0]       steps                // of the routine, up to the first uop with `last`, each word once
);
	logic [UW-1:0] urom [1024];
	initial begin
		`include "gen/ap68040_ucode_init.svh"
		`include "gen/ap68080_ucode_w.svh"
	end
	typedef struct packed {logic v, part; logic [15:0] op, x, x2;} in_t;
	in_t                 p [3];
	ap68080_pkg::pdl_t   pdl [2];
	ap68080_pkg::pd_t    pd;
	ap68080_pkg::pdw_t   len;
	ap68080_pkg::dslot_t d1 [1];
	ap68080_pkg::drec_t [0:0] r;
	logic [0:0]          rv;
	always_ff @(posedge clk) begin p[0] <= '{v, part, op, x, x2}; p[1] <= p[0]; p[2] <= p[1]; len <= ap68080_pkg::pd_dec(pd); end
	ap68080_predec #(.PIPES(1), .AMMX128(AMMX128)) pdc (.clk, .en(1'b1), .iw({16'd0, op}), .q(pdl));
	ap68080_pdlen  #(.PIPES(1)) pl (.d(pdl[0]), .w({16'd0, p[1].x2, p[1].x}), .wv(3'b111), .pre(1'b0), .pd);
	wire logic two = len.len == 3'd0;              // (6 words: #imm.Q)
	always_comb begin
		d1[0] = '0; d1[0].pc = 31'h800;
		d1[0].cont = p[2].part;
		d1[0].more = two && !p[2].part;
		d1[0].len  = two ? (p[2].part ? 3'd1 : 3'd5) : len.len;
		if (!p[2].part) begin d1[0].opw = p[2].op; d1[0].ext[0] = p[2].x; d1[0].ext[1] = p[2].x2; end
	end
	ap68080_decode #(.PIPES(1), .AMMX128(AMMX128)) dd (.clk, .rst(1'b0), .flush(1'b0), .d1_v(p[2].v && (two || !p[2].part)), .d1, .stall(1'b0), .d1_nop(p[1].op[15:3]), .smode(1'b1),
		.dec_v(), .dec_kind(), .dec_last(), .dec_target(), .ras_top('0), .r_v(rv), .r, .ro(), .tg());
	assign on = AMMX128; assign r_v = rv[0]; assign r_128 = r[0].v; assign exc = r[0].exc; assign sz = r[0].sz; assign ilen = 4'(r[0].ilen);
	assign pre = r[0].rt == UA_PRE_X ? 2'd1 : r[0].rt == UA_PRE_Y ? 2'd2 : r[0].rt == UA_PRE_XY ? 2'd3 : 2'd0;
	wire logic [9:0] rt = pre != 2'd0 ? r[0].rt2 : r[0].rt;
	always_comb case (rt)
		UA_AM_R:  k = 5'd0;  UA_AM_M:  k = 5'd1;  UA_AM_Q:  k = 5'd2;  UA_AM_BR: k = 5'd3;  UA_AM_BM: k = 5'd4;  UA_AM_BQ: k = 5'd5;
		UA_AM_2R: k = 5'd6;  UA_AM_2M: k = 5'd7;  UA_AM_2Q: k = 5'd8;  UA_AM_SR: k = 5'd9;  UA_AM_PS: k = 5'd10; UA_AM_ST: k = 5'd11;
		UA_MOVEM_MR + 10'd1: k = 5'd12;  UA_MOVEM_RM + 10'd1: k = 5'd13;
		UA_AM_M + 10'd1: k = 5'd14;  UA_AM_ST + 10'd1: k = 5'd15;       // VLOADM of one register; STOREMask
		UA_VMV_M, UA_VMV_R, UA_VMV_8: k = 5'd16;  UA_M16U: k = 5'd17;    // VMOVE16 and the others
		UA_AM_TEX: k = 5'd18;  UA_AM_REX: k = 5'd19;
		default:  k = 5'd31;
	endcase
	always_comb begin
		logic [9:0] a;
		logic       stop;
		uword_t     u;
		a = rt; stop = 1'b0; steps = '0; u = '0;
		for (int i = 0; i < 8; i++) if (!stop) begin u = urom[a]; stop = u.last; a = a + 10'd1; steps = steps + 4'd1; end
	end
endmodule
`default_nettype wire
