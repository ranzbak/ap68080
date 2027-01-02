// SPDX-License-Identifier: GPL-2.0-or-later
// The 128-bit AMMX in D2 (AMMX128): what the operation word, the word behind it and the mode of <ea> say.  The codes come out of
// tools/v128.py; the traps are those of plan/in-progress/T087-contract.md.  Beside ap68080_x080 in Q, its answer in R.
`default_nettype none
module ap68080_v128
	import ap68040_pkg::*, ap68040_upkg::*, ap68080_pkg::mv128_t;
(
	input  wire logic        clk, en,
	input  wire logic [15:0] op, w,               // Q
	input  wire logic  [3:0] m,                   // R: EA0's mode, one that AMMX has
	output logic             v,                   // one of them, and nothing is wrong with it; else line F, or the 64-bit form
	output logic             tex,                 // TEX or REX, with one of its modes; its third word is the decoder's
	output logic       [9:0] rt,
	output logic       [1:0] sz,                  // of an operand of up to 4 bytes
	output mv128_t           mv                   // R: VMOVE8, VMOVE16 and the others between CAS and CMP2
);
	`include "gen/ap68080_v128.svh"
	// TWO: two steps, for the multipliers or the third register.  LD, ST: a V register and memory in one step.  LLD, LST: the walker of
	// ap68080_issue.sv.  Bit 3: memory only; bit 2: <ea> is written
	typedef enum logic [3:0] {C_ONE = 0, C_TWO = 1, C_PAIR = 2, C_SPLAT = 3, C_PACK = 4, C_LD = 8, C_LLD = 9, C_ST = 12, C_LST = 13, C_MASK = 14, C_TEX = 10, C_REX = 11} cls_t;
	v128_t      t;
	logic [4:0] sum;                              // StartReg + Count
	logic       list, bad;
	cls_t       cls, c;
	logic       ok, hi, la, tx;
	always_comb begin
		t    = v128_dec({op[7], w});
		list = t.kind == VK_LIST_V || t.kind == VK_LIST_D || t.kind == VK_LIST_A;
		sum  = {1'b0, w[15:12]} + {1'b0, w[11:8]};
		bad  = (list && (t.kind == VK_LIST_A ? sum[4] : (op[7] && op[6]) || ((op[7] || op[6]) && sum[4]))) ||      // (A registers have no fifth bit)
		       (t.kind == VK_PAIR && op[6] && w[11:8] == 4'd15);
		case (t.kind)
			VK_PAIR:  cls = C_PAIR;
			VK_STORE: cls = C_PACK;
			VK_SPLAT: cls = C_SPLAT;
			VK_MASK:  cls = C_MASK;
			VK_TEX:   cls = t.op == VO_LD ? C_TEX : C_REX;
			VK_LIST_V, VK_LIST_D, VK_LIST_A:
				if (t.kind == VK_LIST_V && {op[6], w[11:8]} == 5'd0) cls = t.op == VO_LD ? C_LD : C_ST;
				else cls = t.op == VO_LD ? C_LLD : C_LST;
			default:  cls = t.op inside {VO_MUL88, VO_MULA, VO_MULHW, VO_MULLW, VO_BSEL} ? C_TWO : C_ONE;
		endcase
	end
	always_ff @(posedge clk) if (en) begin
		ok <= t.ok && !bad && t.kind != VK_TEX && op[15:9] == 7'h7F && op[5:0] != 6'h3F;           // (3F: VPERM)
		tx <= t.ok && t.kind == VK_TEX && op[15:8] == 8'hFE;
		c  <= cls;
		hi <= op[8];
		la <= t.kind == VK_LIST_A;
		sz <= t.bytes[0] ? SZ_B : t.bytes[1] ? SZ_W : SZ_L;
	end
	// the moves.  Other modes stay what they are, a CAS, CMP2 or CHK2, or vector 4; but VMOVE16's own code never is a CAS.L.  Half a register
	// and a counted move to a register are in no manual: vector 4, too
	always_ff @(posedge clk) if (en) begin
		vmove_t     t2;
		logic [2:0] sm, dm;
		logic       st, k;
		t2 = vmove_dec(op, w); sm = op[5:3]; dm = w[5:3];
		st = sm == 3'd3 || sm == 3'd4 || dm == 3'd3 || dm == 3'd4;
		k  = t2.ok && (sm inside {3'd0, 3'd2, 3'd3, 3'd4, 3'd5} || op[5:0] == 6'h39) && (dm == 3'd0 || dm inside {3'd2, 3'd3, 3'd4}) &&
		     !(t2.cnt && st) && !(sm != 3'd0 && w[9:8] != 2'd0) && !(dm != 3'd0 && w[7:6] != 2'd0);
		mv.ill <= k ? (t2.bytes[3] && (sm == 3'd0 || dm == 3'd0)) || (t2.cnt && dm == 3'd0) : t2.ok && !t2.cnt && t2.mask == 2'd0 && t2.bytes[4];
		mv.v   <= k;
		mv.b8  <= t2.bytes[3];
		mv.k   <= {t2.cnt, t2.mask};
		mv.rs  <= sm == 3'd0; mv.rd <= dm == 3'd0;
		mv.one <= (sm == 3'd3 || sm == 3'd4) && (dm == 3'd3 || dm == 3'd4) && op[2:0] == w[2:0];
	end
	wire logic rg = m <= EM_AN, im = m == EM_IMM;
	assign tex = tx && (m == EM_AD16 || m == EM_AX);
	always_comb begin
		if (rg)      v = ok && !c[3];
		else if (im) v = ok && !c[3] && !c[2] && c != C_SPLAT && !hi;
		else         v = ok && (!c[2] || m <= EM_ABSL) && (!hi || (la && m <= EM_AX));
		case (c)
			C_TWO:   rt = rg ? UA_AM_BR : im ? UA_AM_BQ : UA_AM_BM;
			C_PAIR:  rt = rg ? UA_AM_2R : im ? UA_AM_2Q : UA_AM_2M;
			C_PACK:  rt = rg ? UA_AM_SR : UA_AM_PS;
			C_SPLAT: rt = UA_AM_R;                // (its operand is an ordinary one, of sz)
			C_MASK:  rt = UA_AM_ST + 10'd1;      // (LSW=16's microcode)
			C_TEX:   rt = UA_AM_TEX;
			C_REX:   rt = UA_AM_REX;
			C_LD:    rt = UA_AM_M + 10'd1;
			C_ST:    rt = UA_AM_ST;
			C_LLD:   rt = UA_MOVEM_MR + 10'd1;
			C_LST:   rt = UA_MOVEM_RM + 10'd1;
			default: rt = rg ? UA_AM_R : im ? UA_AM_Q : UA_AM_M;
		endcase
	end
endmodule
`default_nettype wire
