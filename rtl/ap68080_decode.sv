// SPDX-License-Identifier: GPL-2.0-only
// D2: from the words of an instruction to a record (drec_t) with its first micro-instruction and its two operand
// addresses worked out.  Functions and exception rules: ap68040_decode.sv.  Four clocks, nothing in them ever waits
// (ap68080_issue.sv has room for what is on the way):
//
//   P   operation word table (block RAM); the parts of a long instruction are collected
//   Q   table word -> decoder entry, lengths; attribute ROM addressed by the entry
//   R   words of both operand addresses and of the branch displacement; first micro-instruction
//   S   operand addresses, branch target, exceptions; branches fetch did not know, or knew with a wrong target
`default_nettype none
module ap68080_decode
	import ap68040_pkg::*, ap68040_upkg::*;
	import ap68080_pkg::dslot_t, ap68080_pkg::drec_t, ap68080_pkg::pred_t, ap68080_pkg::brk_t;
	import ap68080_pkg::BR_JUMP, ap68080_pkg::BR_CALL, ap68080_pkg::BR_RET;
#(
	parameter bit X080 = ap68080_pkg::X080
)(
	input  wire logic        clk, rst,
	input  wire logic        flush,               // the back end's redirect
	input  wire logic        d1_v,                // taken unless stall, which is a register
	input  wire dslot_t      d1,
	input  wire logic        stall,
	input  wire logic        smode,
	// to the fetch unit, registers
	output logic             dec_v,
	output brk_t             dec_kind,
	output logic [31:1]      dec_last, dec_target,
	input  wire logic [31:1] ras_top,
	// to D3
	output logic             r_v,
	output drec_t            r,
	output logic [31:0]      tg                   // the branch's target, one clock after r
);
	function automatic logic [2:0] ea_len(input logic [3:0] idx, input logic [15:0] w,
	                                      input logic [2:0] immlen);
		logic [2:0] n;
		case (idx)
			EM_AD16, EM_ABSW, EM_PC16: n = 3'd1;
			EM_ABSL: n = 3'd2;
			EM_IMM:  n = immlen;
			EM_AX, EM_PCX: begin
				n = 3'd1;
				if (w[8]) begin
					case (w[5:4])
						2'd2: n = n + 3'd1;
						2'd3: n = n + 3'd2;
						default: ;
					endcase
					case (w[1:0])
						2'd2: n = n + 3'd1;
						2'd3: n = n + 3'd2;
						default: ;
					endcase
				end
			end
			default: n = 3'd0;
		endcase
		ea_len = n;
	endfunction
	function automatic logic [31:0] sx16(input logic [15:0] v);
		sx16 = {{16{v[15]}}, v};
	endfunction
	function automatic ea_t mk_ea(input logic [3:0] idx, input logic [2:0] r,
	                              input logic [2:0] immlen,
	                              input logic [31:0] pcb,
	                              input logic [15:0] w0, input logic [15:0] w1,
	                              input logic [15:0] w2, input logic [15:0] w3,
	                              input logic [15:0] w4);
		ea_t e;
		logic [31:0] bdx, pcs;
		// the full-format base displacement (AX/PCX), formed for every mode, so
		// PC16 and PCX (exclusive) add the PC with one adder
		case (w0[5:4])
			2'd2:    bdx = sx16(w1);
			2'd3:    bdx = {w1, w2};
			default: bdx = 32'd0;
		endcase
		if (!w0[8]) bdx = {{24{w0[7]}}, w0[7:0]};
		pcs = pcb + ((idx == EM_PC16) ? sx16(w0) : bdx);
		e = '0;
		e.m    = idx;
		e.r    = r;
		case (idx)
			EM_AD16, EM_ABSW: e.bd = sx16(w0);
			EM_PC16: e.bd = pcs;
			EM_ABSL: e.bd = {w0, w1};
			EM_IMM:  e.bd = (immlen == 3'd1) ? {16'd0, w0} : {w0, w1};
			EM_AX, EM_PCX: begin
				e.xa = w0[15];
				e.xr = w0[14:12];
				e.xl = w0[11];
				e.sc = w0[10:9];
				if (w0[8]) begin
					logic [15:0] o0, o1;
					e.bs = w0[7];
					e.is = w0[6];
					case (w0[5:4])
						2'd2: begin o0 = w2; o1 = w3; end
						2'd3: begin o0 = w3; o1 = w4; end
						default: begin o0 = w1; o1 = w2; end
					endcase
					if (w0[1:0] != 2'd0)
						e.mi = (w0[2] && !w0[6]) ? 2'd2 : 2'd1;
					case (w0[1:0])
						2'd2: e.od = sx16(o0);
						2'd3: e.od = {o0, o1};
						default: e.od = 32'd0;
					endcase
				end
				// PC-relative with the base not suppressed: the PC is added here
				e.bd = (idx == EM_PCX && !e.bs) ? pcs : bdx;
			end
			default: ;
		endcase
		mk_ea = e;
	endfunction
	function automatic logic jcond(input logic [5:0] jc, input logic [3:0] e0,
	                               input logic [3:0] e1, input logic [15:0] ext1,
	                               input logic [1:0] s, input logic [2:0] ry);
		logic m0, m1;
		m0 = (e0 >= EM_AI) && (e0 != EM_IMM) && (e0 != EM_NONE);
		m1 = (e1 >= EM_AI) && (e1 != EM_IMM) && (e1 != EM_NONE);
		case (jc)
			JC_ALWAYS:   jcond = 1'b1;
			JC_EA0_MEM:  jcond = m0;
			JC_EA1_MEM:  jcond = m1;
			JC_EA0_REG:  jcond = (e0 == EM_DN) || (e0 == EM_AN);
			JC_EA0_DN:   jcond = (e0 == EM_DN);
			JC_EA0_AN:   jcond = (e0 == EM_AN);
			JC_EA0_IMM:  jcond = (e0 == EM_IMM);
			JC_NOT_EA0_MEM: jcond = !m0;
			JC_EXT11:    jcond = ext1[11];
			JC_EXT10:    jcond = ext1[10];
			JC_SZ_L:     jcond = (s == SZ_L);
			JC_SZ_B:     jcond = (s == SZ_B);
			JC_AY7:      jcond = (ry == 3'd7);
			JC_BOTH_MEM: jcond = m0 && m1;
			JC_MASK0:    jcond = (ext1 == 16'd0);
			JC_X1A:      jcond = ext1[15];
			JC_CREG_RF:  jcond = (ext1[11:0] == 12'h800) || (ext1[11:0] == 12'h803) ||
			                     (ext1[11:0] == 12'h804);
			JC_FP_OC0:   jcond = (ext1[15:13] == 3'b000);
			default:     jcond = 1'b0;
		endcase
	endfunction
	function automatic logic [2:0] fp_immlen(input logic [15:0] cmd);
		logic [2:0] crl;
		crl = (cmd[12:10] == 3'd0) ? 3'b001 : cmd[12:10];
		if (cmd[15:13] == 3'b100)
			// FMOVE(M) #imm to control registers: a long word each
			fp_immlen = {2'(crl[0]) + 2'(crl[1]) + 2'(crl[2]), 1'b0};
		else if (cmd[15:13] != 3'b010)
			fp_immlen = 3'd0;
		else case (cmd[12:10])
			3'd0, 3'd1: fp_immlen = 3'd2;   // L, S
			3'd2, 3'd3: fp_immlen = 3'd6;   // X, P
			3'd4, 3'd6: fp_immlen = 3'd1;   // W, B
			3'd5:       fp_immlen = 3'd4;   // D
			default:    fp_immlen = 3'd0;
		endcase
	endfunction
	function automatic logic movec_ok(input logic [11:0] r);
		movec_ok = (r[11:3] == 9'h000) || (r[11:3] == 9'h100 && r[2:0] != 3'd2);
	endfunction
	function automatic logic mac_ok(input logic [15:0] x);
		mac_ok = !x[15] && (x[11:10] != 2'd2) && (x[9:6] == 4'd0) && (x[3:2] != 2'd2) && !x[1];
	endfunction
	function automatic logic fp_ld(input logic [15:0] x);
		fp_ld = (x[15:13] == 3'b010) && (x[12:10] != 3'd7) && (opmode_class(x[6:0]) == 2'd0);
	endfunction
	function automatic logic [9:0] fpu_k(input logic [15:0] x, input logic [3:0] m,
	                                    input logic [9:0] dflt);
		fpu_k = dflt;
		if (fp_ld(x) && m != EM_AN) begin
			if (m == EM_DN) fpu_k = UA_FPU_K_LD4;
			else case (x[12:10])
				3'd6:       fpu_k = (m == EM_IMM) ? UA_FPU_K_LD4 : UA_FPU_K_LD1;
				3'd4:       fpu_k = (m == EM_IMM) ? UA_FPU_K_LD4 : UA_FPU_K_LD2;
				3'd5:       fpu_k = (m == EM_IMM) ? UA_FPU_K_IMM8 : UA_FPU_K_LD8;
				3'd2, 3'd3: fpu_k = (m == EM_IMM) ? UA_FPU_K_IMM12 : UA_FPU_K_LD12;
				default:    fpu_k = UA_FPU_K_LD4;
			endcase
		end
		else if (x[15:13] == 3'b011 && m != EM_AN) begin
			if (m == EM_DN) fpu_k = UA_FPU_K_OUTD;
			else case (x[12:10])
				3'd0, 3'd1: fpu_k = UA_FPU_K_OUT4;
				3'd6:       fpu_k = UA_FPU_K_OUT1;
				3'd4:       fpu_k = UA_FPU_K_OUT2;
				3'd5:       fpu_k = UA_FPU_K_OUT8;
				3'd2:       fpu_k = UA_FPU_K_OUT12;
				default: ;
			endcase
		end
		else if (x[15:14] == 2'b11 && !x[11] && x[7:0] != 8'd0) begin
			// FMOVEM, a static list: by its direction and register count
			logic [3:0] n;
			n = 4'd7;
			for (int i = 0; i < 8; i++) n = n + {3'd0, x[i]};   // n - 1, in the low bits
			fpu_k = UA_FPU_KMV | {5'd0, x[13], n[2:0], 1'b0};
		end
	endfunction
	function automatic logic am_ok(input logic [15:0] o, input logic [15:0] x, input logic [3:0] m);
		logic rg, ld, st, dp;
		rg = (m == EM_DN) || (m == EM_AN);
		dp = !x[8];                                   // d:d2, an even pair
		ld = rg || (m == EM_IMM) || !o[8];
		st = rg || (!o[8] && m <= EM_ABSL);
		casez (x[7:0])
			8'h01:                      am_ok = ld && x[15:12] == 4'd0 && !o[7];   // LOAD
			8'h04:                      am_ok = st && x[11:8] == 4'd0 && !o[6];    // STORE
			8'h05, 8'h24, 8'h25, 8'h26,                   // STOREM STOREC STOREILM STOREM3
			8'h06, 8'h07:               am_ok = st;       // PACKUSWB PACK3216
			8'h02, 8'h03:               am_ok = rg && dp && x[15:12] == 4'd0 && !o[7] && o[1:0] == 2'd0;  // TRANSHI TRANSLO
			8'h1D:                      am_ok = ld && dp;                                  // BFLYW
			8'h1E:                      am_ok = ld && dp && x[15:12] == 4'd0 && !o[7];     // UNPACK1632
			8'b0000_10??, 8'h0C,                          // PAND POR PEOR PANDN, PAVGB
			8'b0001_0???,                                 // PADD PSUB
			8'b0010_00??, 8'b0010_11??, 8'b0011_0???,     // PCMPcc, PMIN PMAX
			8'h28, 8'h29,                                 // C2P BSEL
			8'h18, 8'h1A, 8'h1B:        am_ok = ld;       // PMUL88 PMULH PMULL
			default:                    am_ok = 1'b0;
		endcase
	endfunction
	function automatic logic [9:0] am_k(input logic [15:0] o, input logic [15:0] x, input logic [3:0] m);
		logic rg, st, bs, pk, tw;
		rg = (m == EM_DN) || (m == EM_AN) || (m == EM_IMM && o[8]);
		st = (x[4:3] == 2'd0) && x[2];                // 04 05 24 25 26, 06 07
		pk = (x[5:1] == 5'h03);                       // PACKUSWB PACK3216
		tw = (x[5:0] == 6'h1D) || (x[5:0] == 6'h1E);  // BFLYW UNPACK1632: two results
		bs = (x[5:0] == 6'h29) || (x[5:3] == 3'b011); // (PMUL: two steps too)
		if (x[5:1] == 5'h01) am_k = UA_AM_TR;         // TRANSHI TRANSLO
		else if (pk) am_k = rg ? UA_AM_PR : UA_AM_PS;
		else if (tw) am_k = rg ? UA_AM_2R : (m == EM_IMM) ? UA_AM_2Q : UA_AM_2M;
		else if (st) am_k = rg ? UA_AM_SR : (x[5] || x[0]) ? UA_AM_SM : UA_AM_ST;
		else if (bs) am_k = rg ? UA_AM_BR : (m == EM_IMM) ? UA_AM_BQ : UA_AM_BM;
		else am_k = rg ? UA_AM_R : (m == EM_IMM) ? UA_AM_Q : UA_AM_M;
	endfunction

	`include "gen/ap68040_dec_pla.svh"

	wire logic die = rst || flush || dec_v;

	//----------------------------------------------------------------------
	// P
	//----------------------------------------------------------------------
	(* romstyle = "M10K", rom_style = "block" *) logic [31:0] pd_rom [8192];
	initial begin
		`include "gen/ap68040_pd_rom.svh"
	end
	logic [31:0]        q_t;
	logic               q_v, q_p1;                    // q_p1: the next part is the third
	logic [10:0][15:0]  q_w;
	logic [31:1]        q_pc;
	logic [3:0]         q_len;
	pred_t              q_pr;
	wire logic take = d1_v && !stall && !die;
	always_ff @(posedge clk) begin
		q_v <= take && !d1.more;
		if (take) begin
			q_p1 <= d1.cont;
			if (!d1.cont)   q_w[4:0] <= {d1.ext, d1.opw};
			else if (!q_p1) q_w[9:5] <= {d1.ext, d1.opw};
			else            q_w[10]  <= d1.opw;
			q_len <= (d1.cont ? q_len : 4'd0) + {1'b0, d1.len};
			q_pc  <= d1.pc;
			q_pr  <= d1.pred;
			if (d1.pred.taken && d1.more) q_pr.taken <= 1'b0;
		end
	end
	always_ff @(posedge clk) if (take && !d1.cont) q_t <= pd_rom[d1.opw[15:3]];

	//----------------------------------------------------------------------
	// Q
	//----------------------------------------------------------------------
	pd_t q_pd;
	ap68040_predec predec (.op(q_w[0]), .w(pdw_t'(q_t)), .pd(q_pd));
	(* romstyle = "M10K", rom_style = "block" *) logic [$bits(pla_t)-1:0] attr_rom [512];
	initial begin
		`include "gen/ap68040_attr_rom.svh"
	end
	logic [$bits(pla_t)-1:0] r_a;
	always_ff @(posedge clk) r_a <= attr_rom[q_pd.ent];
	logic              r_v0;
	logic [10:0][15:0] w;
	logic [31:1]       r_pc, r_pc2;
	logic [3:0]        r_len;
	pred_t             r_pr;
	pd_t               r_pd;
	always_ff @(posedge clk) begin
		r_v0  <= q_v && !die;
		w     <= q_w;
		r_pc  <= q_pc;
		r_pc2 <= q_pc + 31'd1;
		r_len <= q_len;
		r_pr  <= q_pr;
		r_pd  <= q_pd;
	end

	//----------------------------------------------------------------------
	// R
	//----------------------------------------------------------------------
	typedef struct packed {
		logic               legal, fimm, fldm, aimm;  // an FPU or AMMX instruction with an immediate operand
		logic        [31:1] pc, pc2, npc, pcb;        // pc2: pc + 2; pcb: the address of EA0's extension
		logic         [3:0] ilen, i0, i1;
		logic  [1:0]        sz;
		logic  [2:0]        il;                       // length of an immediate operand
		logic  [2:0][15:0]  w;
		logic  [5:0][15:0]  x0;
		logic  [4:0][15:0]  x1;
		logic  [31:0]       imm;
		logic  [31:0]       bd;                       // branch displacement or address
		logic  [31:1]       d2;                       // ... the one fetch's target means
		logic               abs, direct, uncond, ret, br_v, dbl;
		brk_t               kind;
		pred_t              pr;
		logic               m16, m16u, movec, trap, amg, ampm, mull, srl;
	} s_t;
	s_t          s, sn;
	logic        s_v;
	pla_t        a;                               // attributes, registered at the end of R
	logic  [9:0] s_rt;
	always_comb begin
		logic [15:0] op, w1, w2;
		logic        fpg, am, bcc, dbcc, fbcc, fdbcc, jmp, jsr, dir;
		logic  [2:0] l0, p1;
		op = w[0]; w1 = w[1]; w2 = w[2];
		sn = '0;
		fpg = op[15:6] == 10'b1111_0010_00;
		am  = op[15:9] == 7'h7F;
		sn.legal = r_pd.legal;
		sn.pc = r_pc; sn.pc2 = r_pc2; sn.ilen = r_len; sn.sz = r_pd.sz; sn.pr = r_pr;
		sn.npc = r_pc + 31'(r_len);
		sn.pcb = r_pc + 31'(r_pd.b);
		sn.w   = {w2, w1, op};
		// a register to register FPU instruction does not evaluate its EA field
		sn.i0  = (fpg && w1[15:13] == 3'b000) ? EM_NONE : r_pd.i0;
		sn.i1  = r_pd.i1;
		sn.il  = fpg ? fp_immlen(w1) : am ? (op[8] ? 3'd1 : 3'd4) : (r_pd.sz == SZ_L) ? 3'd2 : 3'd1;
		for (int k = 0; k < 6; k++)
			case (r_pd.b)
				3'd2:    sn.x0[k] = w[2+k];
				3'd3:    sn.x0[k] = w[3+k];
				3'd4:    sn.x0[k] = w[4+k];
				3'd5:    sn.x0[k] = w[5+k];
				default: sn.x0[k] = w[1+k];
			endcase
		// only MOVE has a second address: it has no words between the operation word and the first
		l0 = ea_len(r_pd.i0, w1, (r_pd.sz == SZ_L) ? 3'd2 : 3'd1);
		p1 = 3'd1 + l0;
		for (int k = 0; k < 5; k++)
			case (p1)
				3'd1:    sn.x1[k] = w[1+k];
				3'd2:    sn.x1[k] = w[2+k];
				3'd3:    sn.x1[k] = w[3+k];
				3'd4:    sn.x1[k] = w[4+k];
				3'd5:    sn.x1[k] = w[5+k];
				default: sn.x1[k] = w[6+k];
			endcase
		sn.fimm = fpg && sn.i0 == EM_IMM;
		sn.fldm = fp_ld(w1);
		sn.aimm = am  && sn.i0 == EM_IMM;
		sn.imm  = am ? {w2, w[3]} : (r_pd.b == 3'd3) ? {w1, w2} : (r_pd.b == 3'd2) ? sx16(w1) : 32'd0;
		// branches
		bcc   = op[15:12] == 4'h6;
		dbcc  = {op[15:12], op[7:3]} == 9'b0101_11001;
		fbcc  = op[15:7] == 9'b1111_0010_1;
		fdbcc = op[15:3] == 13'b1111_0010_0100_1;
		jmp   = op[15:6] == 10'b0100_1110_11;
		jsr   = op[15:6] == 10'b0100_1110_10;
		dir   = sn.i0 == EM_ABSW || sn.i0 == EM_ABSL || sn.i0 == EM_PC16;
		sn.ret    = op == 16'h4E74 || op == 16'h4E75 || op == 16'h4E77;
		sn.direct = r_pd.legal && (bcc || dbcc || fbcc || fdbcc || ((jmp || jsr) && dir));
		sn.uncond = r_pd.legal && ((bcc && op[11:9] == 3'd0) || ((jmp || jsr) && dir));
		sn.br_v   = r_pd.legal && (bcc || dbcc || fbcc || fdbcc || jmp || jsr || sn.ret);
		sn.kind   = sn.ret ? BR_RET : (jsr || (bcc && op[11:8] == 4'h1)) ? BR_CALL :
		            (jmp || (bcc && op[11:8] == 4'h0)) ? BR_JUMP : ap68080_pkg::BR_COND;
		sn.abs    = (jmp || jsr) && sn.i0 != EM_PC16;
		// (68080: an odd 8-bit displacement has twice the range; an odd one of DBcc says the counter is a long)
		if (bcc && op[7:0] != 8'h00 && op[7:0] != 8'hFF)
			sn.bd = {{24{op[7]}}, op[7] ^ (X080 && op[0]), op[6:1], op[0] && !X080};
		else if (fdbcc) sn.bd = {{15{w2[15]}}, {w2[15], w2} + 17'd2};
		else if ((bcc && op[0]) || (fbcc && op[6]) || (sn.i0 == EM_ABSL && !bcc && !dbcc && !fbcc)) sn.bd = {w1, w2};
		else sn.bd = {{16{w1[15]}}, w1[15:1], w1[0] && !(X080 && dbcc)};
		sn.dbl    = X080 && dbcc && w1[0];
		sn.d2     = r_pr.target - (sn.abs ? 31'd0 : r_pc2);
		// what the exception rules look at
		sn.m16   = op[15:6] == 10'b1111_0110_00;
		sn.m16u  = X080 && op[15:6] == 10'b0000_1110_11 && w1[15:10] == 6'b010101;
		sn.movec = op[15:1] == 15'b0100_1110_0111_101;
		sn.trap  = op[15:4] == 12'h4E4;
		sn.ampm  = am && op[5:0] == 6'h3F;
		sn.amg   = am && op[5:0] != 6'h3F;
		sn.mull  = op[15:6] == 10'b0100_1100_00;
	end
	// the first micro-instruction: the common forms of FPU and AMMX instructions have routines without jumps
	logic       k_v;
	logic [9:0] k_rt, rt_n;
	logic [31:0] jcv;                             // every jump condition, the attribute word picks one
	pla_t       an;
	assign an = pla_t'(r_a);
	always_comb begin
		logic [15:0] op;
		op   = w[0];
		k_v  = 1'b1;
		k_rt = UA_JSR_K;
		if (op[15:6] == 10'b0100_1110_10 && sn.direct) ;
		else if (op[15:6] == 10'b1111_0010_00) begin
			k_rt = fpu_k(w[1], sn.i0, UA_ILLEGAL);
			k_v  = k_rt != UA_ILLEGAL;
		end
		else if (sn.amg) k_rt = am_k(op, w[1], r_pd.i0);
		else if (sn.mull && w[1][5]) k_rt = UA_MACL;
		// MOVE16 always goes long word by long word
		else if (sn.m16u || (sn.m16 && op[5])) k_rt = UA_M16U;
		else if (sn.m16) k_rt = op[3] ? UA_M16L : UA_M16S;
		else k_v = 1'b0;
		for (int i = 0; i < 32; i++) jcv[i] = jcond(6'(i), sn.i0, sn.i1, w[1], r_pd.sz, op[2:0]);
		rt_n = k_v ? k_rt : jcv[an.jc0[4:0]] ? an.jt0 : (an.jc0 != JC_NEVER) ? an.rt + 10'd1 : an.rt;
	end
	always_ff @(posedge clk) begin
		s_v  <= r_v0 && !die;
		s    <= sn;
		a    <= an;
		s_rt <= rt_n;
	end

	//----------------------------------------------------------------------
	// S
	//----------------------------------------------------------------------
	logic [7:0]  exc;
	logic [31:1] tgt;
	logic        teq, redo;
	always_comb begin
		logic [15:0] op, w1;
		op = s.w[0]; w1 = s.w[1];
		exc = 8'd0;
		if (!s.legal) exc = (op[15:12] == 4'hA) ? 8'd10 : (op[15:12] == 4'hF) ? 8'd11 : 8'd4;
		else if (X080 && s.movec && w1[11:1] == 11'h40E) ;                                   // MOVEC from ACC0, ACC1
		else if ((s.mull && w1[5] && !(X080 && mac_ok(w1))) || (s.m16u && !(op[5:3] == 3'd3 && w1[9:3] == 7'd3))) exc = 8'd4;
		else if (a.priv && !smode) exc = 8'd8;
		else if (s.trap) exc = {4'd2, op[3:0]};
		else if ((s.movec && !movec_ok(w1[11:0])) || a.rt == UA_ILLEGAL) exc = 8'd4;
		else if ((s.amg && !am_ok(op, w1, s.i0)) || (s.ampm && w1[7:4] != 4'd0)) exc = 8'd11;

		tgt  = s.bd[31:1] + (s.abs ? 31'd0 : s.pc2);
		teq  = s.bd[31:1] == s.d2;
		redo = (s.direct && s.pr.taken && !teq) || ((s.uncond || s.ret) && !s.pr.taken);

		r = '0;
		r.pc = {s.pc, 1'b0}; r.npc = {s.npc, 1'b0}; r.ilen = s.ilen;
		{r.ext2, r.ext1, r.opw} = s.w;
		r.rt   = exc != 8'd0 ? UA_DEC_EXC : s_rt;
		r.eop  = a.eop; r.econd = a.econd; r.ccr = a.ccr;
		r.sz   = s.dbl ? SZ_L : s.sz;
		r.exc  = exc;
		r.imm  = (a.immk == 3'd2 || (a.immk == 3'd1 && s.sz == SZ_B)) ? {24'd0, s.imm[7:0]} : s.imm;
		r.ea0  = mk_ea(s.i0, op[2:0], s.il, {s.pcb, 1'b0}, s.x0[0], s.x0[1], s.x0[2], s.x0[3], s.x0[4]);
		r.ea1  = mk_ea(s.i1, op[11:9], 3'd0, 32'd0, s.x1[0], s.x1[1], s.x1[2], s.x1[3], s.x1[4]);
		if (s.fimm || s.aimm) r.ea0.od = {s.x0[2], s.x0[3]};
		if (s.fimm) begin
			if (s.fldm) r.imm = {s.x0[4], s.x0[5]};
			else r.ea0.bd = {s.pc2 + 31'd1, 1'b0};     // the microcode reads it from the instruction stream
		end
		// fixed operand forms
		if (s.m16u) r.ext1 = {1'b1, w1[2:0], 12'd0};
		else if (s.m16 && op[5]) begin
			r.ea0.m = EM_AIP;
			r.ext1  = {1'b1, w1[14:12], 12'd0};
		end
		else if (s.m16) begin
			r.ea0.m = op[4] ? EM_AI : EM_AIP;
			r.imm   = {w1, s.w[2]};
		end
		else if (a.fea != 2'd0) begin
			r.ea0.m = a.fea[0] ? EM_AIP : EM_APD; r.ea0.r = op[2:0];
			r.ea1.m = a.fea[0] ? EM_AIP : EM_APD; r.ea1.r = op[11:9];
		end
		r.mi    = r.ea0.mi != 2'd0 || r.ea1.mi != 2'd0;
		r.br_v  = s.br_v; r.kind = s.kind; r.known = s.pr.known; r.way = s.pr.way;
		r.pred  = s.br_v && (s.pr.taken || s.uncond || s.ret);
		r.wrong = s.direct && s.pr.taken && !teq;
	end
	assign r_v = s_v && !die;

	logic [31:1] tg_q;
	logic        tg_ras;
	assign tg = {tg_ras ? ras_top : tg_q, 1'b0};
	always_ff @(posedge clk) begin
		dec_v      <= r_v && s.br_v && redo;
		dec_kind   <= (s.pr.taken) ? BR_JUMP : s.kind;
		dec_last   <= s.npc - 31'd1;
		dec_target <= tgt;
		tg_q       <= s.direct ? tgt : s.pr.target;
		tg_ras     <= s.ret && !s.pr.taken;
	end
endmodule
`default_nettype wire
