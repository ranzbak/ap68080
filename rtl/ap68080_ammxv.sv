// SPDX-License-Identifier: GPL-2.0-or-later
// The media unit with both forms (AMMX128=1, which needs LSW=16): the 64-bit one on E0-E23 and D0-D7, whose operations ap68080_ammx.sv
// describes, and the 128-bit one on V0-V31 (plan/in-progress/T087-design.md, T087-contract.md).  Adders, multipliers, logic and the byte
// network serve both.  ap68080_ammx.sv stays for AMMX128=0; when that is never built again, it goes and this one takes its name.
//
// A register has 128 bits, its first byte in memory on top.  The 64-bit form lives in bits 127-64; numbers 0-31 are the wide file, 32-63 V0-V31.
//
//   T     the numbers of the two registers read; where the operands come from
//   T+1   ex_v with the uop: registers and operands into a and b; the controls decoded
//   T+2   the operation, into r; q, m and the products are written.  st_be for a store that was in T+1
//   T+3   r: the result, for the integer side, for a store that is in WB and for a uop that is in T+1.  The register file is written at its end
//
// A reader of a register comes 2 clocks after its writer or later.
// 64-bit uops: as in ap68080_ammx.sv, but
//   SEC   follows its first step (EX1, EXM or TR2 of the same instruction): a and b keep their values for it
//   BS2   keeps them, too, but for BSEL, which reads d into a
//   STR, STH   with PACKUSWB, PACK3216 (PKL): one step, a = register b, b = register d; STR writes register <ea>, for STH a store with st_pk takes
//         the result: from the operation itself when it is in T+2, else from r, which keeps it until the next operation
//   STL   the uop of a store, which the unit has nothing to do for; of MSK in 128 bits too: no result
//   ldw   the operand in memory is the 16 or 8 bytes at ldw
// 128-bit uops, v:
//   EX1, EXM    the operation; a list's LOAD and STORE are single uops with their register's number in D:d.  EXM: ldw, or the #imm's second
//               half at av behind LDH, which both halves of a get.  SPLAT, EX1 or EXM: a = Dn, or av for D0-D7 and for memory, right aligned
//   BS1, BSM, BS2   the multiplies and BSEL
//   SEC         d + 1
//   STR, STH    PACKUSWB, PACKPIX, as above, but a = register d, b = register b
//   MSK         STOREMask: bits 15-0 of Dn to st_be
// opw[15] = 0: VMOVE16 and its like (ap68080_dlane.sv), whose EX1 or EXM leaves the operand in r and writes no register.  Two clocks behind it the store, MSK, with
//   st_pk: opw[9] not the bytes that are 0, opw[10] not the words that are F81F, opw[11] only as many bytes as Dn says
// Nothing stays in q, m and the products from one instruction to the next.
`default_nettype none
module ap68080_ammxv
	import ap68040_pkg::*;
(
	input  wire logic         clk, rst,
	input  wire logic         v_n, ldw_n,           // T: the 128-bit form; operand a is ldw
	input  wire logic   [3:0] sub_n,
	input  wire logic  [15:0] opw_n, ext_n,
	input  wire logic   [5:0] st_ra,                // a register to store, read in the same clock
	input  wire logic         st_pk,                // ... no, what PKL made
	input  wire logic  [31:0] st_lo,                // the lower half of D0-D7 in the integer file
	output logic      [127:0] st_rd,
	output logic       [15:0] st_be,                // T+2: bit 15 = the first byte
	input  wire logic         ex_v,                 // T+1
	input  wire logic   [3:0] sub,
	input  wire logic  [15:0] opw, ext,
	input  wire logic  [31:0] av, bv,
	input  wire logic [127:0] ldw,
	output logic       [31:0] res                   // T+3, for the integer side
);
	`include "gen/ap68080_v128.svh"

	//----------------------------------------------------------------------
	// T: register numbers and the operands' sources
	//----------------------------------------------------------------------
	wire v128_t      u_n   = v128_dec({opw_n[7], ext_n});
	wire logic       pk_n  = (v_n || ext_n[5:1] == 5'h03) && (sub_n == AM_STR || sub_n == AM_STH);
	wire logic       trn_n = !v_n && (sub_n == AM_TR1 || sub_n == AM_TR2);
	wire logic [4:0] rv_n  = {opw_n[8], opw_n[3:0]};
	wire logic [4:0] rd_n  = {opw_n[6], ext_n[11:8]};
	wire logic [4:0] rs_n  = {opw_n[7], ext_n[15:12]};
	wire logic       im_n  = !v_n && opw_n[5:3] == 3'd7 && (sub_n == AM_EX1 || sub_n == AM_BS1);      // #imm.W
	logic      [5:0] ra_n, rb_n, ra, rb;
	always_comb begin
		ra_n = {v_n && sub_n != AM_MSK && u_n.op != VO_SPLAT,
		        sub_n == AM_BS2 || sub_n == AM_MSK || (v_n && pk_n) ? rd_n : pk_n ? rs_n : !v_n && sub_n == AM_VPM ? {opw_n[8], ext_n[3:0]} :
		        trn_n && sub_n == AM_TR2 ? {rv_n[4:2], 2'b10} : rv_n};
		rb_n = {v_n, trn_n ? {rv_n[4:2], sub_n == AM_TR2, 1'b1} : pk_n && !v_n ? rd_n : rs_n};
	end

	//----------------------------------------------------------------------
	// T+1
	//----------------------------------------------------------------------
	v128_t           u;                                          // the table's row, looked up in T
	logic            v;
	wire logic [4:0] rd    = {opw[6], ext[11:8]};
	wire logic [5:0] opn   = ext[5:0];
	wire logic       ls_n  = ext[7] && !v;                       // a long word of the integer side
	wire logic       b_mem = !v && (sub == AM_MRH || sub == AM_MRL);
	wire logic       sec   = sub == AM_SEC;
	wire logic       bs2   = sub == AM_BS2;
	wire logic       str   = sub == AM_STR;
	wire logic       bsel  = v ? u.op == VO_BSEL : opn == 6'h29;

	logic   [2:0] we2, we3;                                      // bits 127-96, 95-64, 63-0
	logic   [5:0] d2, d3;
	logic         v2, v3, v4, pk2, wl2, wl3;                     // wl: bits 95-64 of a result, of D0-D7 too
	logic   [2:0] d4;
	logic  [31:0] r4;
	logic   [1:0] sa_h, sa_l, sa_v;                              // operand a, the same three parts: 0 the file, 1 r, 2 ldw, 3 av or #imm
	logic         imw, fb_h, fb_l, fb_v, b_lo;                   // #imm.W; operand b: from r; D0-D7
	logic [127:0] fa, fb, fs, a, b, pkr, r;
	logic  [63:0] q, ql, avx;
	ap68080_lutram #(.AW(6), .DW(32)) rfa_h (.clk, .we(v3 && we3[2]), .wa(d3),      .wd(r[127:96]), .ra(ra),         .q(fa[127:96]));
	ap68080_lutram #(.AW(6), .DW(32)) rfa_l (.clk, .we(v3 && we3[1]), .wa(d3),      .wd(r[95:64]),  .ra(ra),         .q(fa[95:64]));
	ap68080_lutram #(.AW(5), .DW(64)) rfa_v (.clk, .we(v3 && we3[0]), .wa(d3[4:0]), .wd(r[63:0]),   .ra(ra[4:0]),    .q(fa[63:0]));
	ap68080_lutram #(.AW(6), .DW(32)) rfb_h (.clk, .we(v3 && we3[2]), .wa(d3),      .wd(r[127:96]), .ra(rb),         .q(fb[127:96]));
	ap68080_lutram #(.AW(6), .DW(32)) rfb_l (.clk, .we(v3 && we3[1]), .wa(d3),      .wd(r[95:64]),  .ra(rb),         .q(fb[95:64]));
	ap68080_lutram #(.AW(5), .DW(64)) rfb_v (.clk, .we(v3 && we3[0]), .wa(d3[4:0]), .wd(r[63:0]),   .ra(rb[4:0]),    .q(fb[63:0]));
	ap68080_lutram #(.AW(6), .DW(32)) rfs_h (.clk, .we(v3 && we3[2]), .wa(d3),      .wd(r[127:96]), .ra(st_ra),      .q(fs[127:96]));
	ap68080_lutram #(.AW(6), .DW(32)) rfs_l (.clk, .we(v3 && we3[1]), .wa(d3),      .wd(r[95:64]),  .ra(st_ra),      .q(fs[95:64]));
	ap68080_lutram #(.AW(5), .DW(64)) rfs_v (.clk, .we(v3 && we3[0]), .wa(d3[4:0]), .wd(r[63:0]),   .ra(st_ra[4:0]), .q(fs[63:0]));
	// a store: what PKL makes in this clock, r, or the file; D0-D7 also from T+4, as the integer file has the result only after that
	wire logic st_r = v3 && d3 == st_ra, st_n = st_pk && v2 && pk2;
	assign st_rd[127:96] = st_n ? pkr[127:96] : st_pk || (st_r && we3[2]) ? r[127:96] : fs[127:96];
	assign st_rd[95:64]  = st_n ? pkr[95:64]  : st_pk || (st_r && wl3)    ? r[95:64]  : st_ra[5:3] != 3'd0 ? fs[95:64] : v4 && d4 == st_ra[2:0] ? r4 : st_lo;
	assign st_rd[63:0]   = st_n ? pkr[63:0]   : st_pk || (st_r && we3[0]) ? r[63:0]   : fs[63:0];

	assign avx = imw ? {4{av[15:0]}} : {q[63:32], av};
	always_ff @(posedge clk) begin
		logic ha, hb;                                            // the uop in T+2 writes this register: it is in r a clock later
		ha = v2 && d2 == ra_n; hb = v2 && d2 == rb_n;
		ra <= ra_n; rb <= rb_n; u <= u_n; v <= v_n;
		imw  <= im_n;
		sa_h <= {1'b0, ha && we2[2]}; sa_l <= {1'b0, ha && we2[1]}; sa_v <= {1'b0, ha && we2[0]};
		if (ra_n[5:3] == 3'd0) sa_l <= 2'd3;                     // D0-D7
		if (sub_n == AM_EXM || sub_n == AM_BSM || im_n) begin
			sa_h <= {1'b1, !ldw_n}; sa_l <= {1'b1, !ldw_n}; sa_v <= {1'b1, !ldw_n};
		end
		if (v_n && u_n.op == VO_SPLAT && opw_n[5:4] != 2'd0) sa_l <= 2'd3;       // memory: an ordinary load
		fb_h <= hb && we2[2]; fb_l <= hb && we2[1]; fb_v <= hb && we2[0];
		b_lo <= rb_n[5:3] == 3'd0;
	end

	//----------------------------------------------------------------------
	// the controls of T+2
	//----------------------------------------------------------------------
	logic         sec2, lnk, cin, inv, shr, pa, us;         // the adder
	logic   [2:0] ac [4][2];                                     // [pixel][its alpha byte]: what goes on from its sums
	logic   [7:0] lt [2][2];                                     // logic in bits 127-64: the result for {q, a, b}; [pixel][its alpha byte]
	logic   [2:0] lc [2][2];                                     // ... in bits 63-0: which function
	logic         mm, mnx, eqo, kin, sgn;                        // PCMPcc, PMIN, PMAX
	logic   [3:0] nib [8];                                       // the byte network, for each byte of bits 127-64 one of {x, y}
	logic   [2:0] nl [8];                                        // ... for each of bits 63-0
	logic         nen, hsel;
	logic   [1:0] pm, g2, g3, g4;
	logic         pkq, pkp;
	logic   [3:0] s2;
	logic   [5:0] op;
	logic   [1:0] m3;
	logic         mpa, mt, q_we, mski, cnti;
	logic  [15:0] mvb;
	wire logic    cmpn = !v && opn[5:4] == 2'b10 && opn[3] == opn[2];                 // PCMPcc 20-23, 2C-2F
	wire logic    mnxn = !v && opn[5:3] == 3'b110;               // PMIN PMAX 30-37
	wire logic    mtn  = !v && opn == 6'h2A;
	wire logic    part = sub inside {AM_VPM, AM_BS2, AM_STR, AM_TR2, AM_SEC, AM_STH, AM_STL, AM_MRH, AM_MRL};
	wire logic    ex   = !part && !v && opn != 6'h1E;            // a 64-bit operation in one step
	wire logic    mul  = bs2 && !bsel;
	wire logic    mula = mul && (v ? u.op == VO_MULA : opn == 6'h19);
	wire logic    pkn  = (str || sub == AM_STH) && (v || opn[5:1] == 5'h03);
	wire logic    bfs  = sec && !v && opn[5:1] == 5'h0E;         // BFLY's difference
	wire logic    vex  = v && !part;
	// the adder's operations: 64-bit codes 10-17, 0C, 1C, 1D, and the same in 128 bits
	logic         sumn, subn, usn, wdn, avgn, shn;
	always_comb begin
		sumn = bfs || (ex && ((opn[4] && !opn[5]) || opn == 6'h0C));
		subn = bfs || cmpn || mnxn || opn[1]; usn = opn[2] && !opn[3] && opn[4]; wdn = opn[0]; avgn = opn == 6'h0C; shn = 1'b0;
		if (v) begin
			sumn = vex && u.op inside {VO_ADDB, VO_ADDW, VO_ADDUSB, VO_ADDUSW, VO_SUBB, VO_SUBW, VO_SUBUSB, VO_SUBUSW, VO_AVGB, VO_LSR1, VO_LSL1};
			subn = u.op inside {VO_SUBB, VO_SUBW, VO_SUBUSB, VO_SUBUSW};
			usn  = u.op inside {VO_ADDUSB, VO_ADDUSW, VO_SUBUSB, VO_SUBUSW};
			wdn  = u.op inside {VO_ADDW, VO_SUBW, VO_ADDUSW, VO_SUBUSW};
			avgn = u.op inside {VO_AVGB, VO_LSR1}; shn = u.op inside {VO_LSR1, VO_LSL1};
		end
		if (mula) begin sumn = 1'b1; subn = 1'b0; usn = 1'b1; wdn = 1'b0; avgn = 1'b0; end
	end
	localparam logic [2:0] A_0 = 3'd0, A_S = 3'd1, A_NS = 3'd2, A_SR = 3'd3, A_SL = 3'd4, A_1 = 3'd5;      // (at a limit A_S becomes A_1, A_NS A_0)
	localparam logic [2:0] L_0 = 3'd0, L_AND = 3'd1, L_OR = 3'd2, L_EOR = 3'd3, L_ANDN = 3'd4, L_NOR = 3'd5, L_SEL = 3'd6, L_B = 3'd7;
	// what the byte network gives
	localparam logic [3:0] N_VPM = 4'd0, N_A = 4'd1, N_B = 4'd2, N_MB = 4'd3, N_MW = 4'd4, N_ML = 4'd5, N_SB = 4'd6, N_SW = 4'd7, N_SL = 4'd8,
	                       N_T1H = 4'd9, N_T1L = 4'd10, N_T2H = 4'd11, N_T2HS = 4'd12, N_T2L = 4'd13, N_T2LS = 4'd14, N_STH = 4'd15;
	logic   [3:0] np;
	logic   [2:0] lvc;
	logic   [7:0] ltc;
	logic         zb, nenc;
	wire logic [7:0] mb = v2 && mt && s2 == AM_TR2 ? b[71:64] : m;
	always_comb begin
		np = N_A; nenc = 1'b0;
		unique case (sub)
			AM_MSK:  np = N_B;
			AM_TR1:  np = opn[0] ? N_T1L : N_T1H;
			AM_TR2:  begin np = mtn ? N_A : opn[0] ? N_T2L : N_T2H; nenc = !mtn; end
			AM_VPM:  begin np = N_VPM; nenc = 1'b1; end
			AM_STH:  begin np = N_STH; nenc = !pkn; end
			AM_SEC:  begin np = opn[0] ? N_T2LS : N_T2HS; nenc = !v && opn[5:1] == 5'h01; end
			default: ;
		endcase
		if (v) unique case (u.op)
			VO_MERGEB, VO_UNPACKBUSW: begin np = N_MB; nenc = 1'b1; end
			VO_MERGEW:                begin np = N_MW; nenc = 1'b1; end
			VO_MERGEL:                begin np = N_ML; nenc = 1'b1; end
			VO_SPLAT:                 begin np = u.bytes[0] ? N_SB : u.bytes[1] ? N_SW : N_SL; nenc = 1'b1; end
			default: ;
		endcase
		zb = v && u.op inside {VO_LD, VO_UNPACKBUSW, VO_LSR1, VO_LSL1};
		// logic in 128 bits; LOAD is a OR 0
		lvc = L_0;
		if (v) unique case (u.op)
			VO_LD, VO_OR: lvc = L_OR;
			VO_AND:  lvc = L_AND;
			VO_EOR:  lvc = L_EOR;
			VO_ANDN: lvc = L_ANDN;
			VO_NOR:  lvc = L_NOR;
			VO_BSEL: lvc = bs2 ? L_SEL : L_0;
			default: ;
		endcase
		unique case (lvc)
			L_AND:   ltc = 8'h88;
			L_OR:    ltc = 8'hEE;
			L_EOR:   ltc = 8'h66;
			L_ANDN:  ltc = 8'h22;
			L_NOR:   ltc = 8'h11;
			L_SEL:   ltc = 8'hE4;
			default: ltc = 8'h00;
		endcase
		if (!v) begin
			if (bs2) ltc = bsel ? 8'hE4 : 8'h00;                 // BSEL: q where b is 1, else a
			else if (str && !pkn) ltc = 8'hAA;
			else if (mtn) ltc = sub == AM_TR1 ? {mb[7], mb[5], mb[3], mb[1], mb[6], mb[4], mb[2], mb[0]} : 8'h00;    // MINTERM's index is 4a + 2b + q
			else if (ex && !cmpn && !mnxn && !sumn && opn[5:3] != 3'b111 && opn != 6'h28)
				case (opn[3:0])
					4'h8:    ltc = 8'h88;                        // PAND
					4'h9:    ltc = 8'hEE;                        // POR
					4'hA:    ltc = 8'h66;                        // PEOR
					4'hB:    ltc = 8'h22;                        // PANDN
					default: ltc = 8'hCC;                        // LOAD
				endcase
		end
	end
	always_ff @(posedge clk) begin
		if (ex_v && !sec) begin
			if (!bs2) b <= {fb_h ? r[127:96] : fb[127:96], b_mem || (b_lo && !ls_n) ? bv : fb_l ? r[95:64] : fb[95:64], fb_v ? r[63:0] : fb[63:0]};
			if (zb)   b <= '0;
			if (!mul)
				for (int i = 0; i < 128; i++)
					case (i >= 96 ? sa_h : i >= 64 ? sa_l : sa_v)
						2'd0: a[i] <= fa[i];
						2'd1: a[i] <= r[i];
						2'd2: a[i] <= ldw[i];
						2'd3: a[i] <= avx[i % 64];
					endcase
		end
		s2 <= sub; op <= opn; m3 <= ext[9:8]; mt <= mtn; sec2 <= sec;
		mski <= v && sub == AM_MSK && opw[15]; cnti <= v && sub == AM_MSK && !opw[15] && opw[11];
		// the masked moves: r has the operand since this clock
		for (int i = 0; i < 16; i++)
			mvb[i] <= !(v && sub == AM_MSK && !opw[15] && (opw[10] ? r[16*(i/2) +: 16] == 16'hF81F : opw[9] && r[8*i +: 8] == 8'd0));
		// the sums
		lnk <= wdn; inv <= subn; cin <= avgn && !shn || cmpn && (opn[3:1] == 3'd1 || opn[3:1] == 3'd7);
		shr <= shn; pa <= mula; us <= usn;
		for (int k = 0; k < 4; k++) begin
			logic ff;
			ff = mula && a[32*k + 24 +: 8] == 8'hFF;             // (a holds the multiply's operand since the first step)
			ac[k][0] <= !sumn || ff ? A_0 : avgn ? A_SR : shn ? A_SL : subn ? A_NS : A_S;
			ac[k][1] <= !sumn || mula ? A_0 : avgn ? A_SR : shn ? A_SL : subn ? A_NS : A_S;
			if (k >= 2) begin lt[k-2][0] <= ff ? 8'hAA : ltc; lt[k-2][1] <= ltc; end
			else        begin lc[k][0]   <= ff ? L_B : lvc;   lc[k][1]   <= lvc; end
		end
		// the 64-bit compares, minimum, maximum
		mm <= ex && (cmpn || mnxn); mnx <= mnxn; eqo <= cmpn && opn[3:1] == 3'd0; kin <= opn[2]; sgn <= cmpn ? opn[3] : !opn[1];
		// the byte network
		for (int k = 0; k < 8; k++) begin                        // (k: the byte's place, 0 = the first; 0-7 x, 8-15 y)
			logic [2:0] j;
			j = 3'(k);
			case (np)
				N_VPM:   nib[k] <= q[32 + 4*(7-k) +: 4];
				N_A:     nib[k] <= {1'b0, j};
				N_B:     nib[k] <= {1'b1, j};
				N_MB:    nib[k] <= {!j[0], 1'b0, j[2:1]};
				N_MW:    nib[k] <= {!j[1], 1'b0, j[2], j[0]};
				N_ML:    nib[k] <= {!j[2], 1'b0, j[1:0]};
				N_SB:    nib[k] <= 4'd7;
				N_SW:    nib[k] <= {3'd3, j[0]};
				N_SL:    nib[k] <= {2'd1, j[1:0]};
				N_T1H:   nib[k] <= {j[2], 1'b0, j[1:0]};
				N_T1L:   nib[k] <= {j[2], 1'b1, j[1:0]};
				N_T2H:   nib[k] <= {j[1], 2'd0, j[0]};
				N_T2HS:  nib[k] <= {j[1], 2'd1, j[0]};
				N_T2L:   nib[k] <= {j[1], 2'd2, j[0]};
				N_T2LS:  nib[k] <= {j[1], 2'd3, j[0]};
				default: nib[k] <= {2'b10, j[1:0]};              // (b's first long word, twice)
			endcase
			nl[k] <= 3'(np) - 3'd3;                              // MERGEB, W, L, SPLATB, W, L
		end
		nen <= nenc; hsel <= sec && v;
		// the other results, one code for each group of three
		pm <= !mul ? 2'd0 : (v ? u.op == VO_MUL88 : opn == 6'h18) ? 2'd1 : (v ? u.op == VO_MULHW : opn == 6'h1A) ? 2'd2 : (v ? u.op == VO_MULLW : opn == 6'h1B) ? 2'd3 : 2'd0;
		mpa <= v ? u.op == VO_MULA : opn == 6'h19;
		pkq <= !v; pkp <= v ? u.op == VO_PACKPIX : opn[0];
		g2 <= vex && u.op == VO_C2P ? 2'd1 : vex && u.op == VO_P2C ? 2'd2 : 2'd0;
		g3 <= (v ? (vex || sec) && u.op == VO_UNPACKPIX : (!part || sec) && opn == 6'h1E) ? 2'd1 : ex && opn == 6'h28 ? 2'd2 : ex && opn[5:3] == 3'b111 ? 2'd3 : 2'd0;
		g4 <= sub == AM_MRH ? 2'd2 : sub == AM_MRL ? 2'd3 : !v && ((sub == AM_TR2 && !mtn) || (sec && opn[5:1] == 5'h01)) ? 2'd1 : 2'd0;
		q_we <= ex_v && !rst && (sub inside {AM_BS1, AM_BSM, AM_TR1} || (sub == AM_MSK && !v) || (sub == AM_TR2 && mtn));
		v2   <= ex_v && !rst;
		wl2  <= !v && (sub inside {AM_EX1, AM_EXM, AM_BS2, AM_VPM, AM_SEC, AM_STR} || sub == (mtn ? AM_TR1 : AM_TR2)) && !ls_n && !ext[6] && !(str ? opw[8] || opw[3] : rd[4:3] != 2'd0);
		pk2  <= pkn;
		if (v) begin
			we2 <= {3{vex && sub inside {AM_EX1, AM_EXM} && opw[15] || sec || bs2 || str}};
			d2  <= {1'b1, str ? {opw[8], opw[3:0]} : rd + 5'(sec)};
		end
		else begin
			we2[2] <= (sub inside {AM_EX1, AM_EXM, AM_BS2, AM_VPM, AM_SEC} || str) && !ls_n && !ext[6] || sub == (mtn ? AM_TR1 : AM_TR2);
			we2[1] <= ls_n ? sub inside {AM_EX1, AM_EXM} && !ext[6] : str ? opw[8] || opw[3] :
			          (sub inside {AM_EX1, AM_EXM, AM_BS2, AM_VPM, AM_SEC} || sub == (mtn ? AM_TR1 : AM_TR2)) && rd[4:3] != 2'd0;
			we2[0] <= 1'b0;
			d2     <= {1'b0, str ? {opw[8], opw[3:0]} : {rd[4:1], rd[0] || sec}};
		end
	end

	//----------------------------------------------------------------------
	// T+2: one adder per word, cut between its bytes or not.  b - a is ~(a + ~b), so a goes into the carry chain as it is.  The products of
	// PMULA take b's place
	//----------------------------------------------------------------------
	logic  [31:0] p [8];                                         // of the word at 16k
	logic   [7:0] m;                                             // byte mask, bit 7 the first byte in memory
	logic [127:0] s, ar;
	logic  [15:0] c;                                             // carry out of each byte, of its word if they are linked: a > b (a >= b with cin), or a + b too large
	always_comb begin
		for (int w = 0; w < 8; w++) begin
			logic [15:0] x, y;
			logic        g;
			x = a[16*w +: 16];
			y = !pa ? b[16*w +: 16] ^ {16{inv}} : w % 2 == 0 ? {p[w][31:24], p[w][15:8]} : {8'd0, p[w][15:8]};
			{c[2*w+1], s[16*w+8 +: 8], g, s[16*w +: 8]} = {1'b0, x[15:8], !lnk && cin, x[7:0]} + {1'b0, y[15:8], lnk || cin, y[7:0]} + 18'(cin);
			c[2*w] = lnk ? c[2*w+1] : g;
		end
		for (int i = 0; i < 16; i++) begin
			logic [2:0] k;
			logic       up, dn, lm;
			lm = us && c[i];                                     // limits: 255 or 65535 for a sum, 0 for a difference
			k  = ac[i/4][int'(i%4 == 3)];
			k  = {k[2] || (lm && k[0]), k[1] && !lm, k[0]};
			up = !shr ? c[i] : i == 15 ? 1'b0 : s[(8*i + 8) % 128];
			dn = i == 0 ? 1'b0 : s[(8*i + 127) % 128];
			for (int j = 0; j < 8; j++)
				case (k)
					A_S:     ar[8*i+j] = s[8*i+j];
					A_NS:    ar[8*i+j] = !s[8*i+j];
					A_SR:    ar[8*i+j] = j == 7 ? up : s[8*i + (j+1)%8];
					A_SL:    ar[8*i+j] = j == 0 ? dn : s[8*i + (j+7)%8];
					A_1:     ar[8*i+j] = 1'b1;
					default: ar[8*i+j] = 1'b0;
				endcase
		end
	end

	//----------------------------------------------------------------------
	// everything else
	//----------------------------------------------------------------------
	function automatic logic [31:0] up(input logic [15:0] x);    // R5G6B5 to xRGB, its upper bits once more below
		up = {8'd0, x[15:11], x[15:13], x[10:5], x[10:9], x[4:0], x[4:2]};
	endfunction
	function automatic logic [15:0] dn565(input logic [31:0] x);
		dn565 = {x[23:19], x[15:10], x[7:3]};
	endfunction
	function automatic logic [7:0] lim(input logic [15:0] x);    // a signed word, limited to 0..255
		lim = x[15] ? 8'h00 : x[14:8] != 7'd0 ? 8'hFF : x[7:0];
	endfunction
	logic [127:0] lg, pmr, e2, e3, lo;
	logic  [63:0] sl, net, nlo, x, y, xl, yl, tr, sr, sh;
	logic  [31:0] e4, ua, ual;
	// PKL: words to bytes (in 64 bits the second quarter comes from b); pixels to words
	always_comb begin
		for (int k = 0; k < 4; k++) begin
			pkr[96 + 8*k +: 8] = lim(a[64 + 16*k +: 16]);
			pkr[64 + 8*k +: 8] = lim(pkq ? b[64 + 16*k +: 16] : a[16*k +: 16]);
			pkr[32 + 8*k +: 8] = lim(b[64 + 16*k +: 16]);
			pkr[     8*k +: 8] = lim(b[16*k +: 16]);
		end
		if (pkp) pkr = {dn565(a[127:96]), dn565(a[95:64]), dn565(b[127:96]), dn565(b[95:64]), dn565(a[63:32]), dn565(a[31:0]), dn565(b[63:32]), dn565(b[31:0])};
	end
	always_comb begin
		// logic; PCMPcc, PMIN and PMAX
		for (int i = 0; i < 64; i++) begin
			lg[64+i] = lt[i/32][int'(i%32 >= 24)][{q[i], a[64+i], b[64+i]}];
			case (lc[i/32][int'(i%32 >= 24)])
				L_0:     lg[i] = 1'b0;
				L_AND:   lg[i] = a[i] && b[i];
				L_OR:    lg[i] = a[i] || b[i];
				L_EOR:   lg[i] = a[i] ^ b[i];
				L_ANDN:  lg[i] = !a[i] && b[i];
				L_NOR:   lg[i] = !(a[i] || b[i]);
				L_SEL:   lg[i] = b[i] ? ql[i] : a[i];
				default: lg[i] = b[i];
			endcase
		end
		for (int i = 0; i < 8; i++) begin
			logic n, e, t;
			n = (sgn && (lnk ? a[64 + 8*(i|1) + 7] ^ b[64 + 8*(i|1) + 7] : a[64 + 8*i + 7] ^ b[64 + 8*i + 7])) ^ (mnx && kin);
			e = a[64 + 8*i +: 8] == b[64 + 8*i +: 8] && (!lnk || a[64 + 8*(i^1) +: 8] == b[64 + 8*(i^1) +: 8]);
			t = eqo ? e : !c[8+i] ^ n;                           // b >= a or b > a; PMIN takes a then, PMAX b
			for (int j = 0; j < 8; j++) sl[8*i+j] = mm && (!mnx ? t : t ? a[64+8*i+j] : b[64+8*i+j]);
		end
		// bytes in another order.  Of a pair's second step x and y are the operands' second halves
		x  = {hsel ? a[63:32] : a[127:96], a[95:64]};
		y  = {hsel ? b[63:32] : b[127:96], b[95:64]};
		for (int k = 0; k < 8; k++) net[63 - 8*k -: 8] = 8'({x, y} >> {~nib[k], 3'b000});
		xl = {32'd0, hsel ? a[31:0] : a[95:64]};
		yl = {32'd0, hsel ? b[31:0] : b[95:64]};
		for (int k = 0; k < 8; k++) begin
			logic [1:0] i;                                       // (the byte's place in the long word, 0 = the first)
			i = 2'(k);
			case (nl[k])
				3'd0:    nlo[63 - 8*k -: 8] = k % 2 == 1 ? xl[8*(3 - k/2) +: 8] : yl[8*(3 - k/2) +: 8];
				3'd1:    nlo[63 - 8*k -: 8] = k/2 % 2 == 1 ? xl[8*(3 - 2*(k/4) - k%2) +: 8] : yl[8*(3 - 2*(k/4) - k%2) +: 8];
				3'd2:    nlo[63 - 8*k -: 8] = k >= 4 ? xl[8*(3 - k%4) +: 8] : yl[8*(3 - k%4) +: 8];
				3'd3:    nlo[63 - 8*k -: 8] = xl[7:0];
				3'd4:    nlo[63 - 8*k -: 8] = xl[8*(1 - k%2) +: 8];
				default: nlo[63 - 8*k -: 8] = xl[8*(3 - int'(i)) +: 8];
			endcase
		end
		// products: bits 23-8, 31-16, 15-0
		for (int k = 0; k < 8; k++)
			pmr[16*k +: 16] = pm == 2'd1 ? p[k][23:8] : pm == 2'd2 ? p[k][31:16] : pm == 2'd3 ? p[k][15:0] : 16'd0;
		// C2P: word n from the left is bit 7-n of the 16 bytes; P2C back
		for (int i = 0; i < 128; i++)
			case (g2)
				2'd1:    e2[127-i] = a[127 - (8*(i%16) + i/16)];
				2'd2:    e2[127-i] = a[127 - (16*(i%8) + i/8)];
				default: e2[127-i] = 1'b0;
			endcase
		// words to pixels; the 64-bit C2P; LSLQ, LSRQ: one shifter to the right, the bits turned round before and behind it for the left
		for (int k = 0; k < 8; k++)
			for (int j = 0; j < 8; j++) tr[8*k + j] = a[64 + 8*j + k];
		for (int i = 0; i < 64; i++) sr[i] = b[64 + (op[0] ? i : 63 - i)];
		sr = sr >> {a[69], 5'd0};
		sr = sr >> {a[68:67], 3'd0};
		sr = sr >> {a[66:65], 1'b0};
		for (int i = 0; i < 64; i++) sh[i] = op[0] ? (a[64] ? i < 63 && sr[(i+1) % 64] : sr[i]) : (a[64] ? i > 0 && sr[(64-i) % 64] : sr[63-i]);
		ua  = sec2 ? a[95:64] : a[127:96];
		ual = sec2 ? a[31:0] : a[63:32];
		e3  = '0;
		case (g3)
			2'd1:    e3 = {up(ua[31:16]), up(ua[15:0]), up(ual[31:16]), up(ual[15:0])};
			2'd2:    e3[127:64] = tr;
			2'd3:    e3[127:64] = sh;
			default: ;
		endcase
		// TRANS: the two words kept from the first step; masked stores: a long word with q's bytes
		e4 = g4 == 2'd1 ? {sec2 ? q[47:32] : q[63:48], sec2 ? q[15:0] : q[31:16]} : 32'd0;
		if (g4[1])
			for (int i = 0; i < 4; i++)
				e4[8*i +: 8] = m[{!g4[0], 2'(i)}] ? q[{!g4[0], 2'(i), 3'd0} +: 8] : b[64 + 8*i +: 8];
		lo = lg | pmr | e2 | e3 | (nen ? {net, nlo} : 128'd0);
		if (g4 == 2'd1) lo[127:96] = e4;
		if (g4[1])      lo[95:64]  = lo[95:64] | e4;
	end

	logic [7:0] mn;                                              // masked stores
	always_comb begin
		mn = '0;
		case (op)
			6'h05: mn = a[71:64];                                                       // STOREM
			6'h24: for (int k = 0; k < 8; k++)                                          // STOREC
				mn[7-k] = !a[95] && (a[94:67] != 28'd0 || a[66:64] > 3'(k));
			6'h25: for (int i = 0; i < 8; i++) mn[i] = !a[64 + 8*i];                    // STOREILM
			default: case (m3)                                                          // STOREM3
				2'd0:    for (int i = 0; i < 8; i++) mn[i] = b[64 + 32*(i/4) + 31];
				2'd1:    for (int i = 0; i < 8; i++) mn[i] = b[64 + 8*i +: 8] != 8'd0;
				2'd2:    for (int i = 0; i < 8; i++) mn[i] = b[64 + 16*(i/2) +: 16] != 16'hF81F;
				default: for (int i = 0; i < 8; i++) mn[i] = !b[64 + 16*(i/2) + 15];
			endcase
		endcase
	end
	always_comb for (int i = 0; i < 16; i++)                     // (i = 15: the first byte; a counted move writes as many as the long word of Dn says)
		st_be[i] = (a[64 + i] || !mski) && mvb[i] && (!cnti || a[95:68] != 28'd0 || a[67:64] > 4'(15 - i));

	logic signed [24:0] mx [8];                                  // the multipliers: signed words, or alpha times two colours, or one
	logic signed [17:0] my [8];
	always_comb for (int k = 0; k < 8; k++) begin
		mx[k] = !mpa ? 25'($signed(b[16*k +: 16])) : k % 2 == 1 ? {17'd0, b[16*k +: 8]} : {1'b0, b[16*k+8 +: 8], 8'd0, b[16*k +: 8]};
		my[k] = !mpa ? 18'($signed(a[16*k +: 16])) : {10'd0, a[32*(k/2) + 24 +: 8]};
	end
	always_ff @(posedge clk) begin
		if (v2 && (s2 == AM_BS1 || s2 == AM_BSM))
			for (int k = 0; k < 8; k++) p[k] <= 32'(mx[k] * my[k]);
		if (q_we) begin q <= net; ql <= a[63:0]; end
		if (ex_v && sub == AM_LDH) q[63:32] <= av;               // T+1: the operation that follows reads it there
		if (v2 && s2 == AM_MSK) m <= mn;
		if (v2 && s2 == AM_TR2 && mt) m <= b[71:64];
		if (v2 && s2 != AM_STL && s2 != AM_MSK) r <= (pk2 ? pkr : lo) | ar | {sl, 64'd0};      // (not for a store: it may still need PKL's)
		v3 <= v2 && !rst; we3 <= we2; wl3 <= wl2 || (we2[1] && d2[5:3] != 3'd0); d3 <= d2;
		v4 <= v3 && wl3 && d3[5:3] == 3'd0 && !rst; d4 <= d3[2:0]; r4 <= r[95:64];
	end
	assign res = r[95:64];
`ifndef SYNTHESIS
	// BS2 names the same register b as the step in front of it, and nothing writes it in between: loading b again there (the critic's fault bsel_mask_lost) changes nothing.
	// (64-bit form: only the upper half; the lower one may be a V register that is written just now)
	always_ff @(posedge clk) if (!rst && ex_v && bs2 && ({fb_h ? r[127:96] : fb[127:96], b_lo && !ls_n ? bv : fb_l ? r[95:64] : fb[95:64]} != b[127:64] ||
	                                                     (v && (fb_v ? r[63:0] : fb[63:0]) != b[63:0]))) begin
		$display("FAIL: ammxv: operand b is not the same in the second step"); $finish;
	end
	// what the benches look at, as in ap68080_ammx.sv: what the wide file has got in the clock before; what came from r
	logic       [1:0] wq_we;
	logic       [4:0] wq_d;
	logic      [63:0] wq_r;
	logic [1:0][1:0]  fwa, fwb;
	logic             vq_we;                                     // V0-V31
	logic     [127:0] vq_r;
	always_ff @(posedge clk) begin
		wq_we <= v3 && !d3[5] && !rst ? we3[2:1] : 2'd0; wq_d <= d3[4:0]; wq_r <= r[127:64];
		vq_we <= v3 && d3[5] && !rst && we3[0]; vq_r <= r;
	end
	assign fwa = {1'b0, sa_h == 2'd1, 1'b0, sa_l == 2'd1};
	assign fwb = {1'b0, fb_h, 1'b0, fb_l};
`endif
	wire unused = &{1'b0, opw_n[15:9], opw[15:9], opw[7], opw[5:4], ext[15:12], u_n.ok, u_n.kind, u_n.rb, u_n.rd, u_n.dn_ea, u_n.dn_b, u_n.dn_d, u_n.bytes,
	                u.ok, u.kind, u.rb, u.rd, u.dn_ea, u.dn_b, u.dn_d, u.bytes[4:2], xl[63:32], yl[63:32]};
endmodule
`default_nettype wire
