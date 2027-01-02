// SPDX-License-Identifier: GPL-2.0-or-later
// D2, one lane: from the words of an instruction to a record (ap68080_decode.sv).  LONG=0, lane 1: only instructions that
// lane1() of tools/ucode.py allows, of at most 3 words and without full extension words; without exceptions, FPU, AMMX, B and E registers
`default_nettype none
module ap68080_dlane
	import ap68040_pkg::*, ap68040_upkg::*;
	import ap68080_pkg::dslot_t, ap68080_pkg::drec_t, ap68080_pkg::pred_t, ap68080_pkg::brk_t;
	import ap68080_pkg::x80_t, ap68080_pkg::pdt_t, ap68080_pkg::lane1_rec;
	import ap68080_pkg::BR_JUMP, ap68080_pkg::BR_CALL, ap68080_pkg::BR_RET;
#(
	parameter bit X080 = ap68080_pkg::X080,
	parameter int FPU_BANK = ap68080_pkg::FPU_BANK,
	parameter bit AMMX128 = ap68080_pkg::AMMX128,
	parameter bit LONG = 1'b1,
	parameter int AW   = 1                        // bits of a word of the attribute ROM
)(
	input  wire logic        clk, die, take,
	input  wire dslot_t      d1,
	input  wire logic [$bits(pdt_t)-1:0] q_t,     // the table's word for d1
	output logic       [8:0] en,                  // its entry
	input  wire logic [AW-1:0] r_a,               // the attribute ROM's, a clock later
	input  wire logic        smode,
	input  wire logic        pre,                 // a BANK prefix in front of it
	input  wire logic [31:1] ppc,
	input  wire logic [15:0] pop,
	output logic             pfx,                 // it is one itself
	input  wire logic [31:1] ras_top,
	output logic             r_v,
	output drec_t            r,
	output logic             odd,
	output logic             redo,                // fetch goes on at the wrong place; for dec_*:
	output brk_t             k_kind,
	output logic      [31:1] k_last, k_target,
	output logic      [31:0] tg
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
		logic        fx;                          // a full extension word
		fx = LONG && w0[8];
		// the full-format base displacement (AX/PCX), formed for every mode, so
		// PC16 and PCX (exclusive) add the PC with one adder
		case (w0[5:4])
			2'd2:    bdx = sx16(w1);
			2'd3:    bdx = {w1, w2};
			default: bdx = 32'd0;
		endcase
		if (!fx) bdx = {{24{w0[7]}}, w0[7:0]};
		pcs = LONG ? pcb + ((idx == EM_PC16) ? sx16(w0) : bdx) : 32'd0;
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
				if (fx) begin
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
	function automatic logic fp_ld(input logic [15:0] x);
		fp_ld = (x[15:13] == 3'b010) && (x[12:10] != 3'd7) && (opmode_class(x[6:0]) == 2'd0);
	endfunction
	function automatic logic fp_cr1(input logic [15:0] x);        // FPCR or FPSR alone
		fp_cr1 = x[15:14] == 2'b10 && (x[12] ^ x[11]) && !x[10];
	endfunction
	function automatic logic [9:0] fpu_k(input logic [15:0] x, input logic [3:0] m,
	                                    input logic [9:0] dflt);
		fpu_k = dflt;
		if (fp_ld(x) && m != EM_AN) begin
			if (m == EM_DN) fpu_k = X080 && x[12:10] == 3'd5 ? UA_FPU_K_LDQ : UA_FPU_K_LD4;
			else case (x[12:10])
				3'd6:       fpu_k = (m == EM_IMM) ? UA_FPU_K_LD4 : UA_FPU_K_LD1;
				3'd4:       fpu_k = (m == EM_IMM) ? UA_FPU_K_LD4 : UA_FPU_K_LD2;
				3'd5:       fpu_k = (m == EM_IMM) ? UA_FPU_K_IMM8 : UA_FPU_K_LD8;
				3'd2, 3'd3: fpu_k = (m == EM_IMM) ? UA_FPU_K_IMM12 : UA_FPU_K_LD12;
				default:    fpu_k = UA_FPU_K_LD4;
			endcase
		end
		else if (x[15:13] == 3'b011 && m != EM_AN) begin
			if (m == EM_DN) fpu_k = X080 && x[12:10] == 3'd5 ? UA_FPU_K_OUTQ : UA_FPU_K_OUTD;
			else case (x[12:10])
				3'd0, 3'd1: fpu_k = UA_FPU_K_OUT4;
				3'd6:       fpu_k = UA_FPU_K_OUT1;
				3'd4:       fpu_k = UA_FPU_K_OUT2;
				3'd5:       fpu_k = UA_FPU_K_OUT8;
				3'd2:       fpu_k = UA_FPU_K_OUT12;
				default: ;
			endcase
		end
		else if (fp_cr1(x) && m != EM_AN && !(x[13] && (m == EM_IMM || m == EM_PC16 || m == EM_PCX)))
			fpu_k = UA_FPU_K_CR | {8'd0, x[13], x[11]};
		else if (x[15:14] == 2'b11 && !x[11] && x[7:0] != 8'd0) begin
			// FMOVEM, a static list: by its direction and register count
			logic [3:0] n;
			n = 4'd7;
			for (int i = 0; i < 8; i++) n = n + {3'd0, x[i]};   // n - 1, in the low bits
			fpu_k = UA_FPU_KMV | {5'd0, x[13], n[2:0], 1'b0};
		end
	endfunction
	function automatic logic am_ok(input logic [15:0] o, input logic [15:0] x, input logic [3:0] m);
		logic rg, ld, st, dp, bs, n4;
		rg = (m == EM_DN) || (m == EM_AN);
		dp = !x[8];                                   // d:d2, an even pair
		bs = !o[8] || m <= EM_AX;                     // a B register as base
		n4 = x[15:12] == 4'd0 && !o[7] && o[1:0] == 2'd0;      // four registers, b is not used
		ld = rg || (m == EM_IMM) || bs;
		st = rg || (bs && m <= EM_ABSL);
		casez (x[7:0])
			8'h01:                      am_ok = ld && x[15:13] == 3'd0 && !o[7];   // LOAD LOADI
			8'h04:                      am_ok = st && x[11:9] == 3'd0 && !o[6];    // STORE STOREI
			8'h05, 8'h24, 8'h25,                          // STOREM STOREC STOREILM
			8'h06, 8'h07:               am_ok = st;       // PACKUSWB PACK3216
			8'h26:                      am_ok = st && !o[6];           // STOREM3
			8'h02, 8'h03:               am_ok = rg && dp && n4;        // TRANSHI TRANSLO
			8'h2A:                      am_ok = rg && n4;              // MINTERM
			8'h1C, 8'h1D:               am_ok = ld && dp;              // BFLYB BFLYW
			8'h28:                      am_ok = ld && x[15:12] == 4'd0 && !o[7];           // C2P
			8'h1E:                      am_ok = ld && dp && x[15:12] == 4'd0 && !o[7];     // UNPACK1632
			8'b0000_10??, 8'h0C,                          // PAND POR PEOR PANDN, PAVGB
			8'b0001_0???,                                 // PADD PSUB
			8'b0010_00??, 8'b0010_11??, 8'b0011_0???,     // PCMPcc, PMIN PMAX
			8'h29, 8'h38, 8'h39,                          // BSEL, LSLQ LSRQ
			8'h18, 8'h19, 8'h1A, 8'h1B: am_ok = ld;       // PMUL88 PMULA PMULH PMULL
			default:                    am_ok = 1'b0;
		endcase
	endfunction
	function automatic logic [9:0] am_k(input logic [15:0] o, input logic [15:0] x, input logic [3:0] m);
		logic rg, st, bs, pk, tw;
		rg = (m == EM_DN) || (m == EM_AN) || (m == EM_IMM && o[8]);
		st = (x[4:3] == 2'd0) && x[2];                // 04 05 24 25 26, 06 07
		pk = (x[5:1] == 5'h03);                       // PACKUSWB PACK3216
		tw = (x[5:2] == 4'h7);                        // BFLYB BFLYW UNPACK1632: two results
		bs = (x[5:0] == 6'h29) || (x[5:3] == 3'b011); // (PMUL: two steps too)
		if (x[5:1] == 5'h01) am_k = UA_AM_TR;         // TRANSHI TRANSLO
		else if (x[5:0] == 6'h2A) am_k = UA_AM_MT;    // MINTERM
		else if (x[5:0] == 6'h01 && x[12]) am_k = m == EM_IMM && !o[8] ? UA_AM_LQ : UA_AM_LI;
		else if (x[5:0] == 6'h04 && x[8])  am_k = UA_AM_SI;
		else if (pk) am_k = rg ? UA_AM_PR : UA_AM_PS;
		else if (tw) am_k = rg ? UA_AM_2R : (m == EM_IMM) ? UA_AM_2Q : UA_AM_2M;
		else if (st) am_k = rg ? UA_AM_SR : (x[5] || x[0]) ? UA_AM_SM : UA_AM_ST;
		else if (bs) am_k = rg ? UA_AM_BR : (m == EM_IMM) ? UA_AM_BQ : UA_AM_BM;
		else am_k = rg ? UA_AM_R : (m == EM_IMM) ? UA_AM_Q : UA_AM_M;
	endfunction

	function automatic logic [3:0] ea_idx(input logic [2:0] m, input logic [2:0] r);
		ea_idx = (m != 3'd7) ? {1'b0, m} : (r <= 3'd4) ? 4'd7 + {1'b0, r} : EM_NONE;
	endfunction

	`include "gen/ap68040_dec_pla.svh"
	`include "gen/ap68080_pd_alt.svh"

	//----------------------------------------------------------------------
	// Q.  The table is read in D1, so q_t belongs to d1.  The parts of a long instruction come together here
	//----------------------------------------------------------------------
	// The table (tools/ucode.py) has one word for eight operation words.  77 words need another one: pd_other finds them by
	// itself, beside the block RAM, so only one multiplexer is left between table and attribute ROM (the longest path of T012)
	typedef struct packed {
		logic       legal;
		logic [1:0] sz;
		logic [2:0] b;                            // operation word, fixed words, immediate
		logic [3:0] i0, i1;                       // operand addresses' modes
	} qpd_t;
	logic [$bits(pdt_t)-1:0] q_o;
	logic        q_other;
	pdt_t        q_w;
	qpd_t        q_pd;
	assign {q_other, q_o} = pd_other(d1.opw);
	assign q_w = q_other ? q_o : q_t;
	always_comb begin
		logic [15:0] op;
		logic  [2:0] nimm;
		op = d1.opw;
		q_pd.i0 = q_w.ea0v ? ea_idx(op[5:3], op[2:0]) : EM_NONE;
		q_pd.i1 = q_w.ea1v ? ea_idx(op[8:6], op[11:9]) : EM_NONE;
		q_pd.sz = q_w.szc == 2'd3 ? op[7:6] : q_w.szc;
		case (q_w.immk)
			3'd1:       nimm = (q_pd.sz == SZ_L) ? 3'd2 : 3'd1;
			3'd2, 3'd3: nimm = 3'd1;
			3'd4:       nimm = 3'd2;
			3'd5:       nimm = (op[7:0] == 8'h00) ? 3'd1 : (op[7:0] == 8'hFF) ? 3'd2 : 3'd0;
			3'd6:       nimm = (op[2:0] == 3'd2) ? 3'd1 : (op[2:0] == 3'd3) ? 3'd2 : 3'd0;
			3'd7:       nimm = op[6] ? 3'd2 : 3'd1;
			default:    nimm = 3'd0;
		endcase
		q_pd.b = 3'd1 + {1'b0, q_w.nfix} + nimm;
		q_pd.legal = q_w.ent != 9'd511 && (!q_w.ea1v || q_w.leg1) &&
		             (!q_w.ea0v || (op[5:3] != 3'd7 ? q_w.leg0[0] : (!op[2] || op[1:0] == 2'b00) && q_w.leg0[op[2:0]]));
		if (!X080 && x080_only(op)) q_pd.legal = 1'b0;
		if (!LONG) q_pd.legal = 1'b1;
	end
	assign en = q_w.ent;
	logic              r_v0, r_p1;                    // r_p1: the next part is the third
	logic [10:0][15:0] w;
	logic [31:1]       r_pc, r_pc2;
	logic [3:0]        r_len;
	pred_t             r_pr;
	qpd_t              r_pd;
	wire logic cont = LONG && d1.cont, more = LONG && d1.more;
	logic              r_pre;
	logic [31:1]       r_ppc;
	assign pfx = LONG && X080 && !cont && !pre && ap68080_pkg::is_bank(d1.opw, FPU_BANK == 2);
	x80_t              q_x, r_x;
	generate if (X080 && LONG) begin : g_x
		ap68080_x080 #(.FPU_BANK(FPU_BANK), .AMMX128(AMMX128)) x80 (.op(d1.opw), .x(d1.ext[0]), .pre, .bank(pop[3:0]), .third({pop[5:4], pop[11:9]}), .q(q_x));
	end else begin : g_x
		assign q_x = '0;
	end endgenerate
	logic              v_v;                       // R: an instruction of the 128-bit AMMX, its routine, its size
	logic              v_tex;                     // R: TEX or REX, if its third word is right
	logic [9:0]        v_rt;
	logic [1:0]        v_sz;
	ap68080_pkg::mv128_t v_mv;
	generate if (AMMX128 && X080 && LONG) begin : g_v
		ap68080_v128 v128 (.clk, .en(take && !cont), .op(d1.opw), .w(d1.ext[0]), .m(r_pd.i0), .v(v_v), .tex(v_tex), .rt(v_rt), .sz(v_sz), .mv(v_mv));
	end else begin : g_v
		assign v_v = 1'b0; assign v_tex = 1'b0; assign v_rt = '0; assign v_sz = '0; assign v_mv = '0;
	end endgenerate
	always_ff @(posedge clk) begin
		if (take && !cont) begin
			r_pre <= LONG && pre; r_ppc <= ppc; r_x <= q_x;
		end
	end
	always_ff @(posedge clk) begin
		r_v0 <= take && !more && !pfx;
		if (take) begin
			r_p1 <= cont;
			if (!cont) begin
				w[4:0] <= LONG ? {d1.ext, d1.opw} : {32'd0, d1.ext[1:0], d1.opw};
				if (!LONG) w[10:5] <= '0;
				r_pd   <= q_pd;
			end
			else if (!r_p1) w[9:5] <= {d1.ext, d1.opw};
			else            w[10]  <= d1.opw;
			r_len <= (cont ? r_len : 4'd0) + {1'b0, d1.len};
			r_pc  <= d1.pc;
			r_pc2 <= d1.pc + 31'd1;
			r_pr  <= d1.pred;
			if (d1.pred.taken && more) r_pr.taken <= 1'b0;
		end
	end

	//----------------------------------------------------------------------
	// R
	//----------------------------------------------------------------------
	typedef struct packed {
		logic               fimm, fldm, aimm;         // an FPU or AMMX instruction with an immediate operand; ... that is in the record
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
		logic               m16, m16u, v, tex;
		ap68080_pkg::mv128_t mv;
		logic               pre;                      // with a BANK prefix
		logic        [31:1] ppc;                      // ... its address
		x80_t               x;
		logic               ex;                       // an exception
		logic         [7:0] exc;                      // ... its vector, else 0
	} s_t;
	pla_t        an;
	assign an = pla_t'(r_a);
	s_t          s, sn;
	logic        s_v;
	pla_t        a;                               // attributes, registered at the end of R
	logic  [9:0] s_rt;
	always_comb begin
		logic [15:0] op, w1, w2;
		logic        m16u, mvr, mvx, user;
		logic        fpg, am, bcc, dbcc, fbcc, fdbcc, jmp, jsr, dir;
		logic  [2:0] l0, p1;
		logic [16:0] fd;
		op = w[0]; w1 = w[1]; w2 = w[2];
		fd = {w2[15], w2} + 17'd2;                    // FDBcc: its displacement counts from the third word
		sn = '0;
		fpg = LONG && op[15:6] == 10'b1111_0010_00;
		sn.v = v_v; sn.tex = v_tex; sn.mv = v_mv;
		am  = LONG && op[15:9] == 7'h7F;
		sn.pc = r_pc; sn.pc2 = r_pc2; sn.ilen = r_len; sn.sz = v_v ? v_sz : r_pd.sz; sn.pr = r_pr;
		sn.npc = r_pc + 31'(r_len);
		sn.pcb = LONG ? r_pc + 31'(r_pd.b) : 31'd0;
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
		// only MOVE has a second address: behind the first one's words, or MOVIW's immediate
		l0 = ea_len(r_pd.i0, w1, (r_pd.sz == SZ_L) ? 3'd2 : 3'd1);
		p1 = {1'b0, r_pd.b[1:0]} + l0;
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
		sn.fldm = fp_ld(w1) || fp_cr1(w1);
		sn.aimm = am  && sn.i0 == EM_IMM;
		sn.imm  = am ? {w2, w[3]} : (r_pd.b == 3'd3) ? {w1, w2} : (r_pd.b == 3'd2) ? sx16(w1) : 32'd0;
		// branches
		bcc   = op[15:12] == 4'h6;
		dbcc  = {op[15:12], op[7:3]} == 9'b0101_11001;
		fbcc  = LONG && op[15:7] == 9'b1111_0010_1;
		fdbcc = LONG && op[15:3] == 13'b1111_0010_0100_1;
		jmp   = op[15:6] == 10'b0100_1110_11;
		jsr   = op[15:6] == 10'b0100_1110_10;
		dir   = sn.i0 == EM_ABSW || sn.i0 == EM_ABSL || (LONG && sn.i0 == EM_PC16);
		sn.ret    = op == 16'h4E75 || (LONG && (op == 16'h4E74 || op == 16'h4E77));
		sn.direct = r_pd.legal && (bcc || dbcc || fbcc || fdbcc || ((jmp || jsr) && dir));
		sn.uncond = r_pd.legal && ((bcc && op[11:9] == 3'd0) || ((jmp || jsr) && dir));
		sn.br_v   = r_pd.legal && (bcc || dbcc || fbcc || fdbcc || jmp || jsr || sn.ret);
		sn.kind   = sn.ret ? BR_RET : (jsr || (bcc && op[11:8] == 4'h1)) ? BR_CALL :
		            (jmp || (bcc && op[11:8] == 4'h0)) ? BR_JUMP : ap68080_pkg::BR_COND;
		sn.abs    = (jmp || jsr) && sn.i0 != EM_PC16;
		// (68080: an odd 8-bit displacement has twice the range; an odd one of DBcc, FDBcc says the counter is a long)
		if (bcc && op[7:0] != 8'h00 && op[7:0] != 8'hFF)
			sn.bd = {{24{op[7]}}, op[7] ^ (X080 && op[0]), op[6:1], op[0] && !X080};
		else if (fdbcc) sn.bd = {{15{fd[16]}}, fd[16:1], fd[0] && !X080};
		else if ((bcc && op[0]) || (fbcc && op[6]) || (sn.i0 == EM_ABSL && !bcc && !dbcc && !fbcc)) sn.bd = {w1, w2};
		else sn.bd = {{16{w1[15]}}, w1[15:1], w1[0] && !(X080 && dbcc)};
		sn.dbl    = X080 && ((dbcc && w1[0]) || (fdbcc && w2[0]));
		sn.d2     = r_pr.target - (sn.abs ? 31'd0 : r_pc2);
		sn.m16   = LONG && op[15:6] == 10'b1111_0110_00 && op[5:4] != 2'd3;
		sn.x = r_x; sn.pre = r_pre; sn.ppc = r_ppc;
		// CAS.L's operation word with 010101 atop the extension word: the 68080's MOVE16 <ea>,<ea>, of which (Ay)+,(Ax)+ is here
		m16u     = LONG && X080 && !AMMX128 && op[15:6] == 10'b0000_1110_11 && op[5:0] != 6'h3C && w1[15:10] == 6'b010101;     // ($0EFC: CAS2.L)
		sn.m16u  = m16u;
		// exceptions (doc/ISA.md 4.2).  A change of smode refetches what comes after it: it may be looked at here
		mvr  = op == 16'h4E7A; mvx = movec_ok(w1[11:0]) || (X080 && (w1[11:1] == 11'h40E || w1[11:0] == 12'h808));   // 68080: ACC0, ACC1; PCR, if its unit agrees
		// 68080: MOVE from SR, ORI #$800,SR, ANDI #$F7FF,SR and MOVEC Rc,Rn are not privileged
		user = X080 && (op[15:6] == 10'b0100_0000_11 || (op == 16'h007C && w1 == 16'h0800) || (op == 16'h027C && w1 == 16'hF7FF) || (mvr && mvx) || r_x.user);
		if (r_pre && !r_pd.legal) sn.exc = 8'd4;
		else if (v_mv.v && !v_mv.ill && !r_pre) ;      // (behind a BANK prefix: r_x.ill)
		else if (!r_pd.legal) sn.exc = (op[15:12] == 4'hA) ? 8'd10 : (op[15:12] == 4'hF) ? 8'd11 : 8'd4;
		else if (r_x.ill || v_mv.ill || (r_x.noi && w2[8] && w2[2:0] != 3'd0 && (r_pd.i0 == EM_AX || r_pd.i0 == EM_PCX)) ||
		         (m16u && !(op[5:3] == 3'd3 && w1[9:3] == 7'd3))) sn.exc = 8'd4;
		else if (r_x.lin) sn.exc = 8'd11;
		else if (an.priv && !smode && !user) sn.exc = 8'd8;
		else if (op[15:4] == 12'h4E4) sn.exc = {4'd2, op[3:0]};                                   // TRAP
		else if (op[15:1] == 15'b0100_1110_0111_101 && !mvx) sn.exc = 8'd4;
		else if (am && (op[5:0] == 6'h3F ? w1[7:4] != 4'd0 : !am_ok(op, w1, r_pd.i0) && !v_v && !(v_tex && {w2[15], w2[11:3]} == 10'b1_0000_0000_1))) sn.exc = 8'd11;
		if (!LONG) sn.exc = 8'd0;
		sn.ex = sn.exc != 8'd0;
	end
	// the first micro-instruction: the common forms of FPU and AMMX instructions have routines without jumps
	logic       k_v;
	logic [9:0] k_rt, rt_n;
	logic [31:0] jcv;                             // every jump condition, the attribute word picks one
	always_comb begin
		logic [15:0] op;
		op   = w[0];
		k_v  = 1'b1;
		k_rt = UA_JSR_K;
		if (op[15:6] == 10'b0100_1110_10 && sn.direct) ;
		else if (!LONG) k_v = 1'b0;
		else if (op[15:6] == 10'b1111_0010_00) begin
			k_rt = fpu_k(w[1], sn.i0, UA_ILLEGAL);
			k_v  = k_rt != UA_ILLEGAL;
		end
		// (predicted taken by a stale entry of the branch cache: FBcc's routine turns it back)
		else if (op == 16'hF280 && w[1] == 16'd0 && !r_pr.taken) k_rt = UA_FNOP;
		else if (op[15:9] == 7'h7F && op[5:0] != 6'h3F) k_rt = v_v || v_tex ? v_rt : am_k(op, w[1], r_pd.i0);
		// the moves: of one register as VLOADM and VSTOREM of one
		else if (v_mv.v) k_rt = v_mv.rd ? (v_mv.rs ? UA_AM_R : UA_AM_M + 10'd1) : v_mv.b8 ? UA_VMV_8 : !v_mv.rs ? UA_VMV_M : v_mv.k != 3'd0 ? UA_VMV_R : UA_AM_ST;
		// MOVE16 always goes long word by long word
		else if (sn.m16u || (sn.m16 && op[5])) k_rt = X080 ? UA_M16U : UA_M16UA;
		else if (sn.m16) k_rt = op[3] ? (X080 ? UA_M16L : UA_M16LA) : (X080 ? UA_M16S : UA_M16SA);
		else begin k_v = r_x.k; k_rt = r_x.rt; end
		for (int i = 0; i < 32; i++) jcv[i] = jcond(6'(i), sn.i0, sn.i1, w[1], r_pd.sz, op[2:0]);
		rt_n = k_v ? k_rt : jcv[an.jc0[4:0]] ? an.jt0 : (an.jc0 != JC_NEVER) ? an.rt + 10'd1 : an.rt;
	end
	always_ff @(posedge clk) begin
		s_v  <= r_v0 && !die;
		s    <= sn;
		a    <= an;
		s_rt <= rt_n;
	end
`ifndef SYNTHESIS
	logic [15:0] r_pop, s_pop;
	always_ff @(posedge clk) begin
		if (take && !cont) r_pop <= pop;
		s_pop <= r_pop;
	end
`endif

	//----------------------------------------------------------------------
	// S
	//----------------------------------------------------------------------
	logic [31:1] tgt;
	logic        teq, bad;                        // bad: fetch went on at the wrong place
	always_comb begin
		logic [15:0] op, w1;
		op = s.w[0]; w1 = s.w[1];
		tgt  = s.bd[31:1] + (s.abs ? 31'd0 : s.pc2);
		teq  = s.bd[31:1] == s.d2;
		bad  = (s.direct && s.pr.taken && !teq) || ((s.uncond || s.ret) && !s.pr.taken);

		r = '0;
		r.pc = {s.pre ? s.ppc : s.pc, 1'b0}; r.npc = {s.npc, 1'b0}; r.ilen = s.ilen + {3'd0, s.pre};
		{r.ext2, r.ext1, r.opw} = s.w;
		r.rt   = s.ex ? UA_DEC_EXC : s.x.rd == 2'd0 ? s_rt : s.x.rd == 2'd1 ? UA_PRE_X : s.x.rd == 2'd2 ? UA_PRE_Y : UA_PRE_XY;
		r.rt2  = s_rt;
		r.wr   = s.x.wr; r.po = s.x.wr != 2'd0 && !s.ex;
		r.wx   = s.x.x;  r.wy = s.x.y; r.ren = s.x.ren; r.ba = s.x.ba; r.fb = s.x.fb;
`ifndef SYNTHESIS
		r.opc  = s.pre ? s_pop : s.w[0];
`endif
		r.eop  = a.eop; r.econd = a.econd; r.ccr = a.ccr;
		r.sz   = s.dbl ? SZ_L : s.sz;
		r.exc  = s.exc;  r.v = s.v;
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
			if (!X080) r.imm[3:0] = 4'd0;              // whole lines
		end
		else if (LONG && a.fea != 2'd0) begin
			r.ea0.m = a.fea[0] ? EM_AIP : EM_APD; r.ea0.r = op[2:0];
			r.ea1.m = a.fea[0] ? EM_AIP : EM_APD; r.ea1.r = op[11:9];
		end
		// a move of the 128-bit AMMX: the words of a VLOADM (bit 6: VMOVE8, a 64-bit LOAD to nowhere) or VSTOREM.  Its own routines: bit 12 tells the units
		// and the steps behind them that it is one, bits 11-9 are the store's mask, D:d the register with the count
		if (AMMX128 && LONG && s.mv.v) begin
			r.v    = !s.mv.b8;
			r.ext1 = {s.mv.rd ? {w1[6], w1[2:0]} : {w1[8], op[2:0]}, 4'd0, s.mv.b8 ? 8'h41 : 8'h43};
			r.opw  = {7'h7F, s.mv.rs && w1[9], s.mv.rd ? w1[7] : w1[9], 1'b0, op[5:4], s.mv.rs ? w1[8] : op[3], op[2:0]};
			if (s.mv.rs && s.mv.rd) begin r.opw[6] = w1[7]; r.ext1[11:8] = r.ext1[15:12]; end
			r.ea1.m = {1'b0, w1[5:3]}; r.ea1.r = w1[2:0];
			if (s.mv.b8 || (!s.mv.rd && (!s.mv.rs || s.mv.k != 3'd0))) begin
				r.opw[15:9] = {4'h1, s.mv.k}; r.opw[6] = s.mv.k[2] && w1[11];
				if (s.mv.k[2]) r.ext1[11:8] = w1[15:12];
				if (s.mv.one) begin                       // (the address, and nothing moves)
					r.ea0.m = op[3] ? EM_AI : EM_AD16; r.ea0.bd = s.mv.b8 ? -32'd8 : -32'd16;
				end
			end
			else if (!s.mv.rd) begin r.ea0.m = {1'b0, w1[5:3]}; r.ea0.r = w1[2:0]; end
		end
		// 68080: registers of the wide file.  R_T0 + 4 and 5 are 6 and 7 with ren in front
		if (s.x.pm) r.ext1[11:0]  = s.x.sel;
		if (s.x.m2) r.ext2[15:12] = s.x.r2;
		if (s.x.ix) r.ext1[15:12] = w1[11:8];
		// STOREI to a register: d is <vea>, for the values that are no AMMX register
		if (LONG && op[15:9] == 7'h7F && op[5:0] != 6'h3F && w1[8] && w1[7:0] == 8'h04) {r.opw[6], r.ext1[11:8]} = {op[8], op[3:0]};
		if (s.tex) r.opw[11:9] = w1[10:8];          // (Dn, as DX; no step of its routine looks at the operation word)
		if (s.x.ren[0]) begin r.opw[2:0] = {2'b11, s.x.rny[0]}; r.ea0.r = r.opw[2:0]; r.ea0.m = EM_DN; end
		if (s.x.ren[1]) begin r.opw[11:9] = {2'b11, s.x.rny[1]}; r.ea1.r = r.opw[11:9]; end
		if (s.tex) begin r.ea1.m = EM_AN; r.ea1.r = s.w[2][2:0]; end        // Ax, as EA1R
		if (s.x.ren[2]) r.ext1[15:12] = {3'b011, s.x.rny[2]};
		if (s.x.ren[3]) r.ext2[15:12] = {3'b011, s.x.rny[3]};
		// (FMOVE(M) of control registers and FMOVEM are on the list as well, to memory only: not to Dn or An; the 68080's
		// words in the space of MOVES are not)
		r.t0    = (a.t0 && !s.x.user) || (op[15:6] == 10'b1111_0010_00 && op[5:4] != 2'd0 && w1[15] && w1[13]);
		r.mi    = r.ea0.mi != 2'd0 || r.ea1.mi != 2'd0;
		r.br_v  = s.br_v; r.kind = s.kind; r.known = s.pr.known; r.way = s.pr.way;
		r.pred  = s.br_v && (s.pr.taken || s.uncond || s.ret);
		r.wrong = s.direct && s.pr.taken && !teq;
		if (!LONG) r = lane1_rec(r);
	end
	assign r_v  = s_v && !die;
	assign odd  = s.direct && s.bd[0];
	assign redo = r_v && s.br_v && bad;
	assign k_kind = (s.pr.taken) ? BR_JUMP : s.kind;
	assign k_last = s.npc - 31'd1;
	assign k_target = tgt;

	logic [31:1] tg_q;
	logic        tg_ras, tg_odd;                  // a target at an odd address: the back end's address error
	assign tg = {tg_ras ? ras_top : tg_q, tg_odd};
	always_ff @(posedge clk) begin
		tg_q       <= s.direct ? tgt : s.pr.target;
		tg_odd     <= odd;
		tg_ras     <= s.ret && !s.pr.taken;
	end
endmodule
`default_nettype wire
