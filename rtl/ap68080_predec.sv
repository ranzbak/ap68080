// SPDX-License-Identifier: GPL-2.0-only
// Instruction lengths, computed while a line is filled (from ap68040_predec.sv: the table is the AP68040's
// rtl/gen/ap68040_dec_pla.svh; pdl_t and its functions are in ap68080_pkg.sv).  Three clocks, each output a register enabled by en:
//   ap68080_predec   operation word -> decoder attributes -> lengths assuming brief index extensions (pdl_t)
//   ap68080_pdlen    pdl_t and the following words -> the predecode bits of the word (combinational)
`default_nettype none
module ap68080_predec import ap68040_pkg::*, ap68040_upkg::*, ap68080_pkg::pdl_t; (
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
	d.x0  = ok && (i0 == EM_AX || i0 == EM_PCX);
	d.x1  = ok && (i1 == EM_AX || i1 == EM_PCX);
	d.b   = ok ? 3'd1 + {1'b0, ar.nfix} + {1'b0, n} : 3'd1;      // an illegal word: one word, and D2's exception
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

module ap68080_pdlen import ap68080_pkg::*; (
	input  wire pdl_t             d,
	input  wire logic [3:1][15:0] w,     // the words that follow the operation word
	input  wire logic [3:1]       wv,    // ... and which of them are known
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
	pd.br  = d.br;
	pd.len = (un || t > 4'd5) ? 3'd0 : t[2:0];
end
endmodule
`default_nettype wire
