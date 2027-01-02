// SPDX-License-Identifier: GPL-2.0-or-later
// The 64-bit media operations.  Function, sub-operations and registers: ap68040_ammx.sv, whose header is the
// description; tb/unit/tb_ammx.sv compares the two.  What the AP68040 does not have, by the manual (doc/ISA.md 3.2):
//
//   19 PMULA      two uops as PMUL: q = <vea>, p = alpha times each colour; then the sums
//   1C BFLYB      as BFLYW
//   2A MINTERM    TR2: q = the third register, m = the fourth, the truth table; TR1: the result
//   38, 39 LSLQ, LSRQ
//   LOADI         a LOAD; bits 7 and 6 of the extension word say what else the number may name: 1 An and 3 none, nothing is
//                 written here; 2 Bn
//
// Here cut into stages, each with its own controls:
//
//   T     the numbers of the two registers read
//   T+1   ex_v with the uop: registers and operands into a and b; the controls decoded
//   T+2   the operation, into one of three registers; the latch q, the mask m and the products p are written
//   T+3   res; the unit registers it
//   T+4   the register file here is written
//
// One uop per clock can go through.  A uop that reads a register must come 2 clocks after the one that writes it, or later
// (RR in ap68080_agen.sv keeps the distance): results are forwarded from T+3 and T+4 into T+1.  q, m and p need no
// distance, but EXM and BSM take q in T+1: only an LDH may come right before them, and it always does.
// Bit 7 of the extension word, never set in an AMMX instruction: a long word for the integer unit (tools/ucode.py W).  STR gives the
// lower half of register b, LOAD writes that of d (bit 6: nothing).  The lower halves of 0 to 7 are not those of D0 to D7: they are B0 to B7.
// st_ra, st_rd: a register to store, read with the same forwarding, in the same clock.
//
// LSW=16: a step gets 8 bytes from memory at once, in ldw in T+1 (EXM, BSM; ldw_n: in T+2 the operand is from there; without it q and av, as with LSW=4).
// A store is read in WB, and st_rd has all of it: a store that leaves RR 2 clocks behind the step that makes its value finds it in r, 3 clocks in wq_r, later
// in the register file.  The lower half of D0-D7 is in the integer file; then it is st_lo.  STH and STR with a PACK are one step for both halves, of a and
// of b; STH leaves the result in q, where st_pk takes it, and one clock behind STH before it is there.
`default_nettype none
module ap68080_ammx
	import ap68040_pkg::*;
#(
	parameter int LSW = ap68080_pkg::LSW
)(
	input  wire logic        clk, rst,
	input  wire logic  [3:0] sub_n,                // T, whatever the uop in EX is
	input  wire logic [15:0] opw_n, ext_n,
	input  wire logic  [5:0] st_ra,
	input  wire logic        st_pk,
	input  wire logic [31:0] st_lo,
	output logic     [127:0] st_rd,                // the operand's first byte on top
	output logic      [15:0] st_be,                // one clock behind it, from a register: its bytes that are written
	input  wire logic        v_n,                  // T: a step of the 128-bit form (not here)
	input  wire logic        ldw_n,                // T: a load comes with the uop
	input  wire logic [127:0] ldw,                 // T+1: its data
	input  wire logic        ex_v,
	input  wire logic  [3:0] sub,
	input  wire logic [15:0] opw, ext,
	input  wire logic [31:0] av, bv,
	output logic      [31:0] res
);
	//----------------------------------------------------------------------
	// T+1: registers <vea>, b, d; the operands
	//----------------------------------------------------------------------
	wire logic [4:0] rd    = {opw[6], ext[11:8]};
	wire logic       a_d   = sub == AM_BS2 || sub == AM_MSK;    // operand A is register d
	wire logic       a_mem = sub == AM_EXM || sub == AM_BSM;
	wire logic       a_vp  = sub == AM_VPM;
	wire logic       b_mem = sub == AM_MRH || sub == AM_MRL;
	wire logic       pk    = ext[5:1] == 5'h03 && !a_vp;        // PACKUSWB 06, PACK3216 07
	wire logic       a_imm = !a_d && !a_mem && !a_vp && opw[5:3] == 3'd7 && !(LSW == 16 && pk);     // #imm.W
	logic            a_ldw;
	always_ff @(posedge clk) a_ldw <= LSW == 16 && ldw_n;
	// T
	wire logic [4:0] rv_n  = {opw_n[8], opw_n[3], opw_n[2:0]};
	wire logic [4:0] rd_n  = {opw_n[6], ext_n[11:8]};
	wire logic       pk_n  = ext_n[5:1] == 5'h03 && sub_n != AM_VPM;
	wire logic       trn_n = sub_n == AM_TR1 || sub_n == AM_TR2;
	wire logic [4:0] ra_n  = sub_n == AM_BS2 || sub_n == AM_MSK ? rd_n : sub_n == AM_VPM ? {opw_n[8], ext_n[3:0]} :
	                         sub_n == AM_TR2 ? {rv_n[4:2], 2'b10} : LSW == 16 && pk_n ? {opw_n[7], ext_n[15:12]} : rv_n;
	wire logic [4:0] rb_n  = trn_n ? {rv_n[4:2], sub_n == AM_TR2, 1'b1} : pk_n && (LSW == 16 || sub_n != AM_STH) ? rd_n : {opw_n[7], ext_n[15:12]};
	logic      [4:0] ra, rb;
	logic [1:0][1:0] fwa, fwb;                                   // [half]: the result in T+3, in T+4 is for this register
	wire logic [5:0] opn   = ext[5:0];
	wire logic       cmpn  = opn[5:4] == 2'b10 && opn[3] == opn[2];                // PCMPcc 20-23, 2C-2F
	wire logic       mnxn  = opn[5:3] == 3'b110;                // PMIN PMAX 30-37
	wire logic       shn   = opn[5:3] == 3'b111;                // LSLQ LSRQ
	wire logic       mtn   = opn == 6'h2A;
	wire logic       avgn  = opn == 6'h0C;

	logic        v2, v3;
	logic  [1:0] we2, we3, wq_we;                                // {upper, lower half}
	logic  [4:0] d2, d3, wq_d;
	logic [63:0] fa, fb, fs, sr_d, a, b, q, r, wq_r;
	logic [31:0] pv, pva;                          // PACK of b; of a (LSW=16)
	logic  [3:0] s2;                               // sub
	logic  [5:0] op;
	logic  [1:0] m3;                               // STOREM3's test
	logic  [7:0] lt;                               // logic: the result for {q, a, b}
	logic        pk2, bf, mt, pa, cmp, avg, subt, lnk, sgn;
	logic  [9:0] ls;                               // T+2: selects lo
	logic        ar2, sel2, ar3, sel3;             // the result is ar, sel; else lo
	wire logic   ls_n = ext[7];                                  // for the integer unit
	// (distributed RAM: as the ap68040_lutram of the AP68040 two of them became block RAM)
	for (genvar h = 0; h < 2; h++) begin : g_h
		ap68080_lutram #(.AW(5), .DW(32)) rfa (.clk, .we(wq_we[h]), .wa(wq_d), .wd(wq_r[32*h +: 32]), .ra(ra), .q(fa[32*h +: 32]));
		ap68080_lutram #(.AW(5), .DW(32)) rfb (.clk, .we(wq_we[h]), .wa(wq_d), .wd(wq_r[32*h +: 32]), .ra(rb), .q(fb[32*h +: 32]));
		// (the lower half of a result for D0-D7 is not written here, but it is on its way)
		ap68080_lutram #(.AW(5), .DW(32)) rfs (.clk, .we(wq_we[h]), .wa(wq_d), .wd(wq_r[32*h +: 32]), .ra(st_ra[4:0]), .q(fs[32*h +: 32]));
		wire logic low = LSW == 16 && h == 0 && st_ra[4:3] == 2'd0;
		assign sr_d[32*h +: 32] = v3 && we3[low ? 1 : h] && d3 == st_ra[4:0] ? r[32*h +: 32] : wq_we[low ? 1 : h] && wq_d == st_ra[4:0] ? wq_r[32*h +: 32] : low ? st_lo : fs[32*h +: 32];
	end
	assign st_be = '1;
	assign st_rd = {LSW == 16 && st_pk ? (v2 && s2 == AM_STH ? {pva, pv} : q) : sr_d, 64'd0};
	wire logic [3:0] trw = mtn ? AM_TR1 : AM_TR2;                // the uop with TRANS's, MINTERM's result
	wire logic [7:0] mb  = v2 && mt && s2 == AM_TR2 ? b[7:0] : m;
	logic        part, ex, sum, mm;                // a step with a result of its own; an operation; one with the adder; a minimum or compare
	assign part = sub inside {AM_VPM, AM_BS2, AM_STR, AM_TR2, AM_SEC, AM_STH, AM_STL, AM_MRH, AM_MRL};
	assign ex   = !part && opn != 6'h1E;
	assign mm   = ex && (cmpn || mnxn);
	assign sum  = ex && ((opn[4] && !opn[5]) || avgn);
	always_ff @(posedge clk) begin
		ra  <= ra_n; rb <= rb_n;
		for (int h = 0; h < 2; h++) begin
			fwa[h] <= {v3 && we3[h] && d3 == ra_n, v2 && we2[h] && d2 == ra_n};
			fwb[h] <= {v3 && we3[h] && d3 == rb_n, v2 && we2[h] && d2 == rb_n};
			a[32*h +: 32] <= fwa[h][0] ? r[32*h +: 32] : fwa[h][1] ? wq_r[32*h +: 32] : fa[32*h +: 32];
			b[32*h +: 32] <= fwb[h][0] ? r[32*h +: 32] : fwb[h][1] ? wq_r[32*h +: 32] : fb[32*h +: 32];
		end
		if (ra[4:3] == 2'd0) a[31:0] <= av;
		if (a_imm) a <= {4{av[15:0]}};
		if (a_mem) a <= LSW == 16 && a_ldw ? ldw[127:64] : {q[63:32], av};
		if ((rb[4:3] == 2'd0 && !ls_n) || b_mem) b[31:0] <= bv;
		s2 <= sub; op <= opn; m3 <= ext[9:8];
		pk2 <= pk; bf <= opn[5:1] == 5'h0E; mt <= mtn; pa <= opn == 6'h19;
		cmp <= cmpn; avg <= avgn;
		subt <= cmpn || mnxn || opn[1];
		lnk  <= opn[0];
		sgn  <= cmpn ? opn[3] : !opn[1];           // PCMPGE PCMPGT, PMINS PMAXS
		case (opn[3:0])                            // (bit 4q + 2a + b)
			4'h8:    lt <= 8'h88;                  // PAND
			4'h9:    lt <= 8'hEE;                  // POR
			4'hA:    lt <= 8'h66;                  // PEOR
			4'hB:    lt <= 8'h22;                  // PANDN
			default: lt <= 8'hCC;                  // LOAD
		endcase
		if (part) lt <= sub == AM_SEC ? 8'hF0 : sub == AM_BS2 ? 8'hE4 : 8'hAA;       // q; BSEL: q where b is 1, else a; b
		if (mtn) lt <= {mb[7], mb[5], mb[3], mb[1], mb[6], mb[4], mb[2], mb[0]};       // MINTERM's index is 4a + 2b + q
		// the result: SEC, TR2, BS2, VPM, STR and the parts for memory by sub, all others by the operation
		sel2 <= mm; ar2 <= sum;
		ls[0] <= ex && opn == 6'h28;                                        // C2P
		ls[1] <= (ex && !mm && !sum && !shn && opn != 6'h28) || (sub == AM_BS2 && opn[5]) ||
		         sub == AM_SEC || (sub inside {AM_STR, AM_STL} && !pk);              // logic, LOAD; BSEL, the second result, a register to store
		ls[2] <= sub inside {AM_VPM};
		ls[3] <= sub == AM_BS2 && opn == 6'h19;                             // PMULA
		ls[4] <= sub == AM_BS2 && !opn[5] && opn != 6'h19;
		ls[5] <= sub == AM_TR2;
		ls[6] <= sub == AM_STR && pk;
		ls[7] <= opn == 6'h1E && !part;
		ls[8] <= b_mem;
		ls[9] <= ex && shn;
		v2  <= ex_v && !rst;
		we2[1] <= sub inside {AM_EX1, AM_EXM, AM_BS2, AM_STR, AM_VPM, AM_SEC} && !ls_n && !ext[6] || sub == trw;
		we2[0] <= ls_n ? sub inside {AM_EX1, AM_EXM} && !ext[6] : sub == AM_STR ? opw[8] || opw[3] : (sub inside {AM_EX1, AM_EXM, AM_BS2, AM_VPM, AM_SEC} || sub == trw) && rd[4:3] != 2'd0;
		d2  <= sub == AM_STR ? {opw[8], opw[3:0]} : {rd[4:1], rd[0] || sub == AM_SEC};
	end

	//----------------------------------------------------------------------
	// T+2: one adder per byte lane, the word lanes linked: b + a, b + a + 1 (average), b - a (difference, compare, limits)
	//----------------------------------------------------------------------
	logic [31:0] p [4];                            // PMUL: the products
	logic  [7:0] m;                                // byte mask, bit 7 the first byte in memory
	logic [63:0] ar, sel;
	always_comb begin
		logic  [7:0] co, ge, eq;                   // per byte lane (7: bits 63-56)
		logic [63:0] s;
		co = '0;
		for (int i = 0; i < 8; i++) begin
			logic       ci;
			logic [7:0] x, y;
			x  = a[8*i +: 8] ^ {8{subt}};
			y  = b[8*i +: 8];
			ci = lnk && i[0] ? co[i-1] : subt || avg;
			{co[i], s[8*i +: 8]} = {1'b0, y} + {1'b0, x} + 9'(ci);
			eq[i] = a[8*i +: 8] == y;
			ge[i] = co[i] ^ (sgn && (a[8*i+7] ^ b[8*i+7]));
		end
		for (int i = 0; i < 8; i++) begin
			logic c, g, e, t;
			c = lnk && !i[0] ? co[i | 1] : co[i];
			g = lnk && !i[0] ? ge[i | 1] : ge[i];
			e = lnk ? eq[i] && eq[i ^ 1] : eq[i];
			// sum, difference, average; unsigned saturation (op[2]) on a carry or a borrow
			if (avg)                                  ar[8*i +: 8] = {co[i], s[8*i+1 +: 7]};
			else if (op[2] && !op[3] && c != op[1])   ar[8*i +: 8] = {8{!op[1]}};
			else                                      ar[8*i +: 8] = s[8*i +: 8];
			// EQ 20, HI 22 (unsigned >), GE 2C, GT 2E
			t = op[3:1] == 3'd0 ? e : g && (op[3:1] == 3'd6 || !e);
			// PMIN takes a when b >= a, PMAX b
			sel[8*i +: 8] = cmp ? {8{t}} : g != op[2] ? a[8*i +: 8] : b[8*i +: 8];
		end
	end

	logic [63:0] lg, tr, vp, pm, pma, df, sr, sh, lo;
	logic [31:0] ta, tb, mr;
	logic  [3:0] g1;
	wire         unused = &{1'b0, g1};
`ifndef SYNTHESIS
	wire logic         vq_we = 1'b0;     // (tb/lock_tap.sv has to find the names of ap68080_ammxv.sv)
	wire logic [127:0] vq_r = '0;
`endif
	function automatic logic [31:0] up(input logic [15:0] x);
		up = {8'd0, x[15:11], x[15:13], x[10:5], x[10:9], x[4:0], x[4:2]};
	endfunction
	always_comb begin
		for (int i = 0; i < 64; i++) lg[i] = lt[{q[i], a[i], b[i]}];
		// C2P: byte k (from the left) collects bit 7-k of every byte
		for (int k = 0; k < 8; k++)
			for (int j = 0; j < 8; j++)
				tr[8*k + j] = a[8*j + k];
		// VPERM: byte 0 is a's first, byte 8 b's first
		for (int k = 0; k < 8; k++) begin
			logic [127:0] ab;
			ab = {a, b};
			vp[8*k +: 8] = ab[{~q[32 + 4*k +: 4], 3'b000} +: 8];
		end
		// PMULH, PMULL, PMUL88 (the middle word)
		for (int k = 0; k < 4; k++)
			pm[16*k +: 16] = !op[1] ? p[k][23:8] : op[0] ? p[k][15:0] : p[k][31:16];
		// PACKUSWB: b's four words, signed, limited to 0..255; PACK3216: its two xRGB pixels to R5G6B5.  BFLYW's difference
		for (int k = 0; k < 4; k++) begin
			pv[8*k +: 8]   = b[16*k + 15] ? 8'h00 : b[16*k + 8 +: 7] != 7'd0 ? 8'hFF : b[16*k +: 8];
			// (the bit between the bytes: a borrow goes through it or, for BFLYB, does not)
			{df[16*k+8 +: 8], g1[k], df[16*k +: 8]} = {b[16*k+8 +: 8], 1'b1, b[16*k +: 8]} + {~a[16*k+8 +: 8], !lnk, ~a[16*k +: 8]} + 17'd1;
		end
		// PMULA: alpha 0 xRGB in q, alpha times G and B in one product, times R in the next; alpha 255: b's colour
		for (int k = 0; k < 2; k++)
			for (int c = 0; c < 4; c++) begin
				logic [8:0] t;
				t = {1'b0, q[32*k + 8*c +: 8]} + {1'b0, p[2*k + c/2][(c == 1 ? 24 : 8) +: 8]};
				pma[32*k + 8*c +: 8] = c == 3 ? 8'd0 : q[32*k + 24 +: 8] == 8'hFF ? b[32*k + 8*c +: 8] : t[7:0] | {8{t[8]}};
			end
		// LSLQ, LSRQ: one shifter to the right, the bits turned round before and behind it for the left.  Four steps of one
		// LUT6 each: with 32, 16 and 8, 4 and 2, with 1
		for (int i = 0; i < 64; i++) sr[i] = b[lnk ? i : 63 - i];
		sr = sr >> {a[5], 5'd0};
		sr = sr >> {a[4:3], 3'd0};
		sr = sr >> {a[2:1], 1'b0};
		sr = sr >> a[0];
		for (int i = 0; i < 64; i++) sh[i] = sr[lnk ? i : 63 - i];
		if (op[0])
			for (int k = 0; k < 2; k++)
				pv[16*k +: 16] = {b[32*k + 19 +: 5], b[32*k + 10 +: 6], b[32*k + 3 +: 5]};
		pva = '0;
		if (LSW == 16) for (int k = 0; k < 4; k++) begin
			pva[8*k +: 8] = a[16*k + 15] ? 8'h00 : a[16*k + 8 +: 7] != 7'd0 ? 8'hFF : a[16*k +: 8];
			if (op[0]) pva[16*(k/2) +: 16] = {a[32*(k/2) + 19 +: 5], a[32*(k/2) + 10 +: 6], a[32*(k/2) + 3 +: 5]};
		end
		// TRANS: the long word each register gives
		ta = op[0] ? a[31:0] : a[63:32];
		tb = op[0] ? b[31:0] : b[63:32];
		for (int i = 0; i < 4; i++)
			mr[8*i +: 8] = s2 == AM_MRH ? (m[4+i] ? q[32+8*i +: 8] : b[8*i +: 8]) : (m[i] ? q[8*i +: 8] : b[8*i +: 8]);
		lo = ({64{ls[0]}} & tr) | ({64{ls[1]}} & lg) | ({64{ls[2]}} & vp) | ({64{ls[3]}} & pma) | ({64{ls[4]}} & pm) |
		     ({64{ls[5]}} & {q[63:48], q[31:16], ta[31:16], tb[31:16]}) | ({64{ls[7]}} & {up(a[63:48]), up(a[47:32])}) |
		     ({64{ls[9]}} & sh);
		if (ls[6]) lo = {LSW == 16 ? pva : q[63:32], pv};
		if (ls[8]) lo[31:0] = mr;
		if (s2 == AM_STH) lo[31:0] = pk2 ? pv : b[63:32];
		if (s2 == AM_STL && pk2) lo[31:0] = pv;
	end

	logic [7:0] mn;                                // masked stores
	always_comb begin
		mn = '0;
		case (op)
			6'h05: mn = a[7:0];                                                        // STOREM
			6'h24: for (int k = 0; k < 8; k++)                                          // STOREC
				mn[7-k] = !a[31] && (a[30:3] != 28'd0 || a[2:0] > 3'(k));
			6'h25: for (int i = 0; i < 8; i++) mn[i] = !a[8*i];                         // STOREILM
			default: case (m3)                                                         // STOREM3
				2'd0:    for (int i = 0; i < 8; i++) mn[i] = b[32*(i/4) + 31];
				2'd1:    for (int i = 0; i < 8; i++) mn[i] = b[8*i +: 8] != 8'd0;
				2'd2:    for (int i = 0; i < 8; i++) mn[i] = b[16*(i/2) +: 16] != 16'hF81F;
				default: for (int i = 0; i < 8; i++) mn[i] = !b[16*(i/2) + 15];
			endcase
		endcase
	end

	logic signed [24:0] mx [4];                    // the multipliers: signed words, or PMULA's bytes
	logic signed [17:0] my [4];
	always_comb for (int k = 0; k < 4; k++) begin
		mx[k] = !pa ? 25'($signed(b[16*k +: 16])) : k % 2 == 1 ? {17'd0, b[16*k +: 8]} : {1'b0, b[16*k+8 +: 8], 8'd0, b[16*k +: 8]};
		my[k] = !pa ? 18'($signed(a[16*k +: 16])) : {10'd0, a[32*(k/2) + 24 +: 8]};
	end
	logic [63:0] ar_q, sel_q, lo_q;
	always_ff @(posedge clk) begin
		if (v2) case (s2)
			AM_BS1, AM_BSM: begin
				q <= a;
				for (int k = 0; k < 4; k++) p[k] <= 32'(mx[k] * my[k]);
			end
			AM_MSK: begin q <= b; m <= mn; end
			AM_STH: if (LSW == 16) q <= {pva, pv}; else q[63:32] <= pv;
			AM_TR1: q <= {ta, tb};
			AM_TR2: begin q <= mt ? a : {q[47:32], q[15:0], ta[15:0], tb[15:0]}; if (mt) m <= b[7:0]; end
			AM_EX1, AM_EXM: q <= bf ? df : {up(a[31:16]), up(a[15:0])};
			default: ;
		endcase
		if (ex_v && sub == AM_LDH) q[63:32] <= av;     // T+1: the operation that follows reads it there
		ar_q <= ar; sel_q <= sel; lo_q <= lo;
		ar3 <= ar2; sel3 <= sel2;
		v3 <= v2 && !rst; we3 <= we2; d3 <= d2;
	end

	//----------------------------------------------------------------------
	// T+3, T+4
	//----------------------------------------------------------------------
	assign r   = sel3 ? sel_q : ar3 ? ar_q : lo_q;
	assign res = r[31:0];
	always_ff @(posedge clk) begin
		wq_we <= {2{v3 && !rst}} & we3;
		wq_d  <= d3; wq_r <= r;
	end
endmodule
`default_nettype wire
