// SPDX-License-Identifier: GPL-2.0-only
// Instruction lengths, computed while a line is filled (from ap68040_predec.sv: the table is the AP68040's
// rtl/gen/ap68040_dec_pla.svh; pdl_t and its functions are in ap68080_pkg.sv).  Three clocks, each output a register enabled by en:
//   ap68080_predec   operation word -> decoder attributes -> lengths assuming brief index extensions (pdl_t)
//   ap68080_pdlen    pdl_t and the following words -> the predecode bits of the word (combinational)
`default_nettype none
module ap68080_predec import ap68040_pkg::*, ap68040_upkg::*, ap68080_pkg::pdl_t; #(
	parameter int PIPES = ap68080_pkg::PIPES,
	parameter bit X080  = ap68080_pkg::X080,
	parameter bit AMMX128 = ap68080_pkg::AMMX128
)(
	input  wire logic        clk, en,
	input  wire logic [15:0] iw,
	output pdl_t             q        // two enabled clocks after iw
);
`include "gen/ap68040_dec_pla.svh"

function automatic logic [3:0] ea_idx(input logic [2:0] m, input logic [2:0] r);
	ea_idx = (m != 3'd7) ? {1'b0, m} : (r <= 3'd4) ? 4'd7 + {1'b0, r} : EM_NONE;
endfunction
function automatic logic [1:0] ea_len(input logic [3:0] i, input logic l);
	case (i)
		EM_AD16, EM_ABSW, EM_PC16, EM_AX, EM_PCX: ea_len = 2'd1;
		EM_ABSL: ea_len = 2'd2;
		EM_IMM:  ea_len = l ? 2'd2 : 2'd1;
		default: ea_len = 2'd0;
	endcase
endfunction

// What lane 1 of D2 (ap68080_dlane, LONG=0) can do.  A superset of what may go in a group of two (tools/ucode.py emit_pair); none of
// them can take an exception in D2, is an FPU or AMMX instruction, or has a B register (tb/tb_decode.sv compares it with lane 0)
function automatic logic lane1(input logic [15:0] o);
	logic s3, rr, bn;
	s3 = o[7:6] == 2'd3;
	rr = o[8] && o[5:4] == 2'b00;                          // Dx,Dy or -(Ax),-(Ay)
	bn = o[5:3] == 3'd1;
	case (o[15:12])
		4'h0:       lane1 = o[8] ? !bn : o[11:9] != 3'd7 && o[5:0] != 6'h3C && (!s3 || o[11:9] == 3'd4);
		4'h1:       lane1 = !bn && o[8:6] != 3'd1;
		4'h2, 4'h3: lane1 = 1'b1;
		4'h4:       lane1 = (!o[8] && !s3 && (!o[11] || o[11:8] == 4'hA)) ||                                       // NEGX, CLR, NEG, NOT, TST
		                    o[15:3] == 13'b0100_1000_0100_0 || o[15:3] == 13'b0100_1001_1100_0 ||               // SWAP, EXTB
		                    (o[15:7] == 9'b0100_1000_1 && o[5:3] == 3'd0) || (o[8:6] == 3'd7 && o[5:4] != 2'b00) ||     // EXT, LEA
		                    o[15:7] == 9'b0100_1110_1 || o == 16'h4E75;                                             // JSR, JMP, RTS
		4'h5:       lane1 = o[7:3] != 5'b00001 && !(o[7:3] == 5'b11111 && o[2:1] != 2'b00);
		4'h6:       lane1 = 1'b1;
		4'h7:       lane1 = !o[8];
		4'h8, 4'hC: lane1 = !s3 && !rr;
		4'h9, 4'hD: lane1 = s3 || !rr;
		4'hB:       lane1 = s3 || !(o[8] && bn);
		default:    lane1 = 1'b0;
	endcase
	if (!X080 && x080_only(o)) lane1 = 1'b0;
endfunction

pla_t a;
struct packed {
	logic match; logic [9:0] rt; logic [1:0] szc; logic [11:0] ea0m, ea1m; logic [1:0] nfix; logic [2:0] immk; logic ea0v, ea1v;
} ar;
logic [15:0] o;
always_comb a = ent_attr_oh(dec_sel(iw));

pdl_t d;
always_comb begin
	logic [3:0] i0, i1;
	logic [1:0] n;
	logic       l, ok;
	i0 = ar.ea0v ? ea_idx(o[5:3], o[2:0]) : EM_NONE;
	i1 = ar.ea1v ? ea_idx(o[8:6], o[11:9]) : EM_NONE;
	l  = (ar.szc == 2'd3) ? (o[7:6] == SZ_L) : (ar.szc == SZ_L);
	case (ar.immk)
		3'd1:       n = l ? 2'd2 : 2'd1;
		3'd2, 3'd3: n = 2'd1;
		3'd4:       n = 2'd2;
		3'd5:       n = (o[7:0] == 8'h00) ? 2'd1 : (o[7:0] == 8'hFF) ? 2'd2 : 2'd0;
		3'd6:       n = (o[2:0] == 3'd2) ? 2'd1 : (o[2:0] == 3'd3) ? 2'd2 : 2'd0;
		3'd7:       n = o[6] ? 2'd2 : 2'd1;
		default:    n = 2'd0;
	endcase
	ok = ar.match && (!ar.ea0v || (i0 != EM_NONE && ar.ea0m[i0])) && (!ar.ea1v || (i1 != EM_NONE && ar.ea1m[i1]));
	d.fpg = ok && ar.rt == UA_FPU_GEN;
	d.imm = ok && (ar.rt == UA_FPU_GEN || ar.rt == UA_AM_GEN) && i0 == EM_IMM;
	d.amw = o[8];
	d.one = PIPES > 1 && ok && lane1(o) && i0 != EM_PC16 && i0 != EM_PCX;     // (lane 1 has no adder for a PC-relative operand)
	d.x0  = ok && (i0 == EM_AX || i0 == EM_PCX);
	d.x1  = ok && (i1 == EM_AX || i1 == EM_PCX);
	d.b   = ok ? 3'd1 + {1'b0, ar.nfix} + {1'b0, n} : 3'd1;      // an illegal word: one word, and D2's exception
	// VMOVE16 and the others from a V register, where CAS and CMP2 have no mode (ap68080_v128.sv)
	if (AMMX128 && o[15:12] == 4'h0 && o[8:3] == 6'b011_000 && o[11:9] inside {3'd2, 3'd5, 3'd6, 3'd7}) d.b = 3'd2;
	d.l0  = ok ? ea_len(i0, l) : 2'd0;
	d.l1  = ok ? ea_len(i1, l) : 2'd0;
	d.br  = o[15:12] == 4'h6 || o[15:7] == 9'b0100_1110_1 || o[15:0] == 16'h4E74 || o[15:0] == 16'h4E75 || o[15:0] == 16'h4E77 ||
	        {o[15:12], o[7:3]} == 9'b0101_11001 || o[15:7] == 9'b1111_0010_1 || o[15:3] == 13'b1111_0010_0100_1;
end
always_ff @(posedge clk) if (en) begin
	ar <= '{a.match, a.rt, a.szc, a.ea0m, a.ea1m, a.nfix, a.immk, a.ea0v, a.ea1v};
	o  <= iw;
	q  <= d;
end
endmodule

module ap68080_pdlen import ap68080_pkg::*; #(
	parameter int PIPES = ap68080_pkg::PIPES
)(
	input  wire pdl_t             d,
	input  wire logic [3:1][15:0] w,     // the words that follow the operation word
	input  wire logic [3:1]       wv,    // ... and which of them are known
	input  wire logic             pre,   // the word in front of it may be a BANK prefix
	output pd_t                   pd
);
always_comb begin
	logic        rr, un;
	logic [1:0]  ix;
	logic [2:0]  e;
	logic [3:0]  t;
	rr = d.fpg && w[1][15:13] == 3'b000;
	ix = d.b[1:0] + (d.x1 ? d.l0 : 2'd0);                    // the index extension: EA1's, else EA0's (1 to 3)
	e  = pd_full(w[ix]);
	un = (d.fpg && !wv[1]) || ((d.x0 || d.x1) && !wv[ix]) || (d.x0 && rr) ||
	     (d.x0 && d.x1 && w[d.b[1:0]][8]);                   // EA1's place is not known then
	t  = {1'b0, d.b} + {2'b0, d.l1} + {1'b0, pd_ea0(d, w[1])} + ((d.x0 || d.x1) ? {1'b0, e} : 4'd0);
	e = (un || t > 4'd5) ? 3'd0 : t[2:0];
	pd = PIPES == 1 ? {d.br, e} : pd_enc(d.br, e, d.one && !pre && !un && t <= 4'd3 && !((d.x0 || d.x1) && w[ix][8]));
end
endmodule
`default_nettype wire
