//--------------------------------------------------------------------------//
// AP68040 - pipelined MC68040                                               //
//                                                                          //
// ap68040_ammx.sv - a subset of the Apollo 68080's 64-bit AMMX unit, at EX //
//                                                                          //
// Registers 0-7 are D0-D7 (their low long words are the integer register   //
// file's: they come in as the uop's operands A and B and go out as its     //
// result), 8-31 are E0-E23.  The file here holds the upper halves and the  //
// E registers.  It is written at WB, when the uop commits, so an           //
// exception or a wrong path leaves no trace; WB's value is forwarded.      //
//                                                                          //
// An operand in memory or a 64-bit immediate comes as two long words: the  //
// first goes to the latch q (LDH), the second with the operation.          //
// Sub-operation in uop.cond:                                               //
//   EX1   d = op(<vea>, b)   <vea> a register or #imm.W (repeated)         //
//   EXM   d = op({q, A}, b)                                                //
//   LDH   q[63:32] = A                                                     //
//   BS1   q = <vea> & b      BSEL: b the mask                              //
//   BSM   q = {q, A} & b                                                   //
//   BS2   d = q | (d & ~b)                                                 //
//         (PMUL: BS1/BSM make the four products, BS2 picks their words)    //
//   VPM   d = the bytes of {<vea>, b} that q[63:32] names (VPERM)          //
//   STR   <vea> = b, a register                                            //
//   STH   STL   result = the upper / lower long word of b (stores)         //
//   MSK   q = b, m = the byte mask from register d (or b, STOREM3)         //
//   MRH   MRL   result = q over memory (B) where m says                    //
//   TR1   q = the halves of <vea>, <vea>+1 that TRANSHI / TRANSLO takes    //
//   TR2   d = the first two words' columns with <vea>+2, +3; q the others  //
//   SEC   d+1 = q       the second result (TRANS, BFLYW, UNPACK1632)       //
//   Packs (PACKUSWB, PACK3216) are stores: STH packs b and STL or STR      //
//   register d; STR's upper half is what STH left in q                     //
//--------------------------------------------------------------------------//

module ap68040_ammx
	import ap68040_pkg::*;
#(
	parameter bit OPR = 0           // the operands are registered: adv_ex a cycle later
)(
	input  logic        clk,
	input  logic        nreset,
	// the uop in EX
	input  logic        ex_v,           // an OP_AM uop
	input  logic  [3:0] sub,
	input  logic [15:0] opw,
	input  logic [15:0] ext,
	input  logic [31:0] av,
	input  logic [31:0] bv,
	input  logic        adv_ex,         // EX moves to WB (whatever the uop)
	output logic [31:0] res,
	// the uop in WB
	input  logic        wb_v,
	input  logic        wb_commit
);

// registers: <vea>, b, d
wire  [4:0] rv = {opw[8], opw[3], opw[2:0]};
wire  [4:0] rd = {opw[6], ext[11:8]};
wire        a_d   = (sub == AM_BS2) || (sub == AM_MSK);    // operand A is register d
wire        a_mem = (sub == AM_EXM) || (sub == AM_BSM);
wire        a_vp  = (sub == AM_VPM);                       // operand A is ext[3:0]
wire        a_imm = !a_d && !a_mem && !a_vp && (opw[5:3] == 3'd7);  // #imm.W
wire        pk    = (ext[5:1] == 5'h03) && !a_vp;         // PACKUSWB 06, PACK3216 07
wire        bf    = (ext[5:0] == 6'h1D);                  // BFLYW
wire        un    = (ext[5:0] == 6'h1E);                  // UNPACK1632
wire        trn   = (sub == AM_TR1) || (sub == AM_TR2);
wire  [4:0] ra = a_d ? rd : a_vp ? {opw[8], ext[3:0]} : (sub == AM_TR2) ? {rv[4:2], 2'b10} : rv;

wire  [4:0] rb = trn ? {rv[4:2], sub == AM_TR2, 1'b1} :
                 (pk && sub != AM_STH) ? rd : {opw[7], ext[15:12]};

// the register file and WB's value
logic [63:0] fa, fb, wq_r;
logic  [4:0] wq_d;
logic        wq_we;
ap68040_lutram #(.AW(5), .DW(64)) rfa (.clk(clk), .we(wq_we && wb_commit), .waddr(wq_d), .wdata(wq_r), .raddr(ra), .q(fa));
ap68040_lutram #(.AW(5), .DW(64)) rfb (.clk(clk), .we(wq_we && wb_commit), .waddr(wq_d), .wdata(wq_r), .raddr(rb), .q(fb));
wire fwa = wb_v && wq_we && (wq_d == ra);
wire fwb = wb_v && wq_we && (wq_d == rb);

logic [63:0] q;                     // latch
logic [31:0] p [4];                 // PMUL: the products
logic  [7:0] m;                     // byte mask, bit 7 the first byte in memory
logic [63:0] an, bn, a, b;
generate if (OPR) begin : g_opr
	always_ff @(posedge clk) begin a <= an; b <= bn; end
end
else begin : g_noopr
	assign a = an;
	assign b = bn;
end endgenerate
always_comb begin
	an = fwa ? wq_r : fa;
	if (ra[4:3] == 2'd0) an[31:0] = av;
	if (a_imm) an = {4{av[15:0]}};
	if (a_mem) an = {q[63:32], av};
	bn = fwb ? wq_r : fb;
	if (rb[4:3] == 2'd0) bn[31:0] = bv;
end

//--------------------------------------------------------------------------
// the operations.  One adder per byte lane, the word lanes linked: b + a,
// b + a + 1 (average), b - a (difference, compare, minimum, maximum)
//--------------------------------------------------------------------------
wire  [5:0] op   = ext[5:0];
wire        w    = op[0];
wire        cmp  = (op[5:4] == 2'b10);         // PCMPcc 20-23, 2C-2F
wire        mnx  = (op[5:4] == 2'b11);         // PMIN PMAX 30-37
wire        avg  = (op == 6'h0C);
wire        subt = cmp || mnx || op[1];
wire        lnk  = w && !avg;
// signed: PCMPGE PCMPGT, PMINS PMAXS
wire        sgn  = cmp ? op[3] : !op[1];

logic [63:0] ar, sel, lg, tr, vp, pm;
always_comb begin
	logic [7:0] co, ge, eq;          // per byte lane (7: bits 63-56)
	logic [63:0] s;
	co = '0;
	for (int i = 0; i < 8; i++) begin
		logic       ci;
		logic [7:0] x, y;
		x  = a[8*i +: 8] ^ {8{subt}};
		y  = b[8*i +: 8];
		ci = (lnk && i[0]) ? co[i-1] : (subt || avg);
		{co[i], s[8*i +: 8]} = {1'b0, y} + {1'b0, x} + 9'(ci);
		eq[i] = (a[8*i +: 8] == y);
		ge[i] = co[i] ^ (sgn && (a[8*i+7] ^ b[8*i+7]));
	end
	for (int i = 0; i < 8; i++) begin
		logic c, g, e, t;
		c = (lnk && !i[0]) ? co[i | 1] : co[i];
		g = (lnk && !i[0]) ? ge[i | 1] : ge[i];
		e = lnk ? (eq[i] && eq[i ^ 1]) : eq[i];
		// sum, difference, average; unsigned saturation (op[2]) on a carry
		// or a borrow
		if (avg)                          ar[8*i +: 8] = {co[i], s[8*i+1 +: 7]};
		else if (op[2] && !op[3] && (c != op[1]))   ar[8*i +: 8] = {8{!op[1]}};
		else                              ar[8*i +: 8] = s[8*i +: 8];
		// EQ 20, HI 22 (unsigned >), GE 2C, GT 2E
		t = (op[3:1] == 3'd0) ? e : g && ((op[3:1] == 3'd6) || !e);
		// PMIN takes a when b >= a, PMAX b
		sel[8*i +: 8] = cmp ? {8{t}} : (g != op[2]) ? a[8*i +: 8] : b[8*i +: 8];
	end
end
always_comb begin
	case (op[3:0])
		4'h8:    lg = a & b;
		4'h9:    lg = a | b;
		4'hA:    lg = a ^ b;
		4'hB:    lg = ~a & b;
		default: lg = a;                       // LOAD
	endcase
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
end

// PACKUSWB: b's four words, signed, limited to 0..255; PACK3216: its two
// xRGB pixels to R5G6B5.  BFLYW's difference.  TRANS: the long word each
// register gives.  UNPACK1632: a pixel, the upper bits again below
logic [31:0] pv, ta, tb;
logic [63:0] df;
function automatic logic [31:0] up(input logic [15:0] c);
	up = {8'd0, c[15:11], c[15:13], c[10:5], c[10:9], c[4:0], c[4:2]};
endfunction
always_comb begin
	for (int k = 0; k < 4; k++) begin
		pv[8*k +: 8]   = b[16*k + 15] ? 8'h00 : (b[16*k + 8 +: 7] != 7'd0) ? 8'hFF : b[16*k +: 8];
		df[16*k +: 16] = b[16*k +: 16] - a[16*k +: 16];
	end
	if (op[0])
		for (int k = 0; k < 2; k++)
			pv[16*k +: 16] = {b[32*k + 19 +: 5], b[32*k + 10 +: 6], b[32*k + 3 +: 5]};
	ta = op[0] ? a[31:0] : a[63:32];
	tb = op[0] ? b[31:0] : b[63:32];
end

logic [63:0] r;
always_comb begin
	if (sub == AM_VPM)                          r = vp;
	else if (sub == AM_BS2)                     r = op[5] ? q | (a & ~b) : pm;
	else if (sub == AM_STR)                     r = pk ? {q[63:32], pv} : b;
	else if (sub == AM_TR2)                     r = {q[63:48], q[31:16], ta[31:16], tb[31:16]};
	else if (sub == AM_SEC)                     r = q;
	else if (un)                                r = {up(a[63:48]), up(a[47:32])};
	else if (op == 6'h28)                       r = tr;
	else if (cmp || mnx)                        r = sel;
	else if (op[4] || avg)                      r = ar;
	else                                        r = lg;
end

//--------------------------------------------------------------------------
// masked stores
//--------------------------------------------------------------------------
logic [7:0] mn;
always_comb begin
	mn = '0;
	case (op)
		6'h05: mn = a[7:0];                                             // STOREM
		6'h24: for (int k = 0; k < 8; k++)                               // STOREC
			mn[7-k] = !a[31] && ((a[30:3] != 28'd0) || (a[2:0] > 3'(k)));
		6'h25: for (int i = 0; i < 8; i++) mn[i] = !a[8*i];              // STOREILM
		default: case (ext[9:8])                                        // STOREM3
			2'd0: for (int i = 0; i < 8; i++) mn[i] = b[32*(i/4) + 31];
			2'd1: for (int i = 0; i < 8; i++) mn[i] = (b[8*i +: 8] != 8'd0);
			2'd2: for (int i = 0; i < 8; i++) mn[i] = (b[16*(i/2) +: 16] != 16'hF81F);
			default: for (int i = 0; i < 8; i++) mn[i] = !b[16*(i/2) + 15];
		endcase
	endcase
end

always_comb begin
	res = r[31:0];
	case (sub)
		AM_STH: res = pk ? pv : b[63:32];
		AM_STL: res = pk ? pv : b[31:0];
		AM_MRH: for (int i = 0; i < 4; i++) res[8*i +: 8] = m[4+i] ? q[32+8*i +: 8] : bv[8*i +: 8];
		AM_MRL: for (int i = 0; i < 4; i++) res[8*i +: 8] = m[i]   ? q[8*i +: 8]    : bv[8*i +: 8];
		default: ;
	endcase
end

always_ff @(posedge clk) begin
	if (adv_ex) begin
		wq_we <= ex_v && (sub == AM_EX1 || sub == AM_EXM || sub == AM_BS2 || sub == AM_STR ||
		                  sub == AM_VPM || sub == AM_TR2 || sub == AM_SEC);
		wq_d  <= (sub == AM_STR) ? rv : {rd[4:1], rd[0] || sub == AM_SEC};
		wq_r  <= r;
		if (ex_v)
			case (sub)
				AM_LDH: q[63:32] <= av;
				AM_BS1, AM_BSM: begin
					q <= a & b;
					for (int k = 0; k < 4; k++) p[k] <= $signed(a[16*k +: 16]) * $signed(b[16*k +: 16]);
				end
				AM_MSK: begin q <= b; m <= mn; end
				AM_STH: q[63:32] <= pv;
				AM_TR1: q <= {ta, tb};
				AM_TR2: q <= {q[47:32], q[15:0], ta[15:0], tb[15:0]};
				AM_EX1, AM_EXM: q <= bf ? df : {up(a[31:16]), up(a[15:0])};
				default: ;
			endcase
	end
	if (!nreset) wq_we <= 1'b0;
end

endmodule

//--------------------------------------------------------------------------
// MACL (68080): two 48-bit accumulators.  The multiply is OP_MUL's; its
// product (bits 71-24, the lower ones cut off) is added at WB, when the
// uop commits.  MOVEC reads bits 39-8 and clears the accumulator.
//--------------------------------------------------------------------------
module ap68040_mac (
	input  logic        clk,
	input  logic        nreset,
	input  logic        ex_mac,         // EX: a MACL
	input  logic        ex_rd,          // EX: MOVEC from accumulator n
	input  logic        n,
	input  logic [15:0] ext,            // the MACL's extension word
	input  logic [63:0] p,              // its product
	input  logic        adv_ex,
	output logic [31:0] q,              // accumulator n, older uops done
	input  logic        wb_v,
	input  logic        wb_commit
);

logic [47:0] acc [2], nxt [2];
logic [47:0] w_p;
logic        w_mac, w_rd, w_n;
logic  [1:0] w_en, w_sub;

always_comb begin
	for (int i = 0; i < 2; i++) begin
		nxt[i] = acc[i];
		if (wb_v && w_mac && w_en[i])
			nxt[i] = acc[i] + (w_p ^ {48{w_sub[i]}}) + 48'(w_sub[i]);
		if (wb_v && w_rd && w_n == i[0]) nxt[i] = 48'd0;
	end
	q = nxt[n][39:8];
end

always_ff @(posedge clk) begin
	if (adv_ex) begin
		w_mac <= ex_mac;
		w_rd  <= ex_rd;
		w_n   <= n;
		// scale: 0 none, 1 up, 3 down
		case (ext[3:2])
			2'd1:    w_p <= {{7{p[63]}}, p[63:23]};
			2'd3:    w_p <= {{9{p[63]}}, p[63:25]};
			default: w_p <= {{8{p[63]}}, p[63:24]};
		endcase
		// type: 0 add to both, 1 add to A and subtract from B, 3 subtract
		// from both (A = B: one accumulator, once)
		for (int i = 0; i < 2; i++) begin
			w_en[i]  <= (ext[0] == i[0]) || (ext[4] == i[0]);
			w_sub[i] <= (ext[0] == i[0]) ? (ext[11:10] == 2'd3) : ext[10];
		end
	end
	if (wb_commit) begin
		acc[0] <= nxt[0];
		acc[1] <= nxt[1];
	end
	if (!nreset) begin
		w_mac  <= 1'b0;
		w_rd   <= 1'b0;
		acc[0] <= 48'd0;
		acc[1] <= 48'd0;
	end
end

endmodule
