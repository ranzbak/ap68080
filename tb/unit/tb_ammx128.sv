// SPDX-License-Identifier: GPL-2.0-or-later
// The media unit with both forms (rtl/ap68080_ammxv.sv) against a model of its own: whole instructions of 64 and 128 bits in every order, as the
// uops that the microcode makes of them (plan/in-progress/T087-contract.md), as close together as issue may send them (a reader 2 clocks behind the
// writer, the store of a PKL 1) or with up to 3 empty clocks, in which the inputs are junk.  Stores stay in WB for a while now and then.
//   1. Apollo's example for each instruction (core/cpu-68080/prm/ammx, knowledge base 3d0baf5), the model against it, too;
//   2. every operation with 00, 01, 7F, 80, FF in every byte pair, d = a, d = b, a = b, odd pairs, d = 30;
//   3. +n=<instructions> (200000) at random.  At the end every ordered pair of instructions must have followed each other as close as they may,
//      every register must have been each operand and the result of both forms.
// The simulator's own seed: +verilator+seed+<n>.
module tb_ammx128;
	import ap68040_pkg::*;
	`include "gen/ap68080_v128.svh"
	// verilator lint_off ASCRANGE
	typedef logic [0:15][7:0] vec;                   // [0]: the byte at the lowest address
	typedef logic [0:7][7:0]  qw;

	logic clk = 1'b0, rst = 1'b1;
	always #5 clk = !clk;
	logic         v_n = 0, ldw_n = 0, ex_v = 0, st_pk = 0;
	logic   [3:0] sub_n = 0, sub = 0;
	logic  [15:0] opw_n = 0, ext_n = 0, opw = 0, ext = 0, st_be;
	logic   [5:0] st_ra = 0;
	logic  [31:0] st_lo = 0, av = 0, bv = 0;
	logic  [31:0] res;
	logic [127:0] st_rd, ldw = 0, r;
	ap68080_ammxv dut (.*);
	assign r = {dut.r[127:96], res, dut.r[63:0]};

	//----------------------------------------------------------------------
	// what an instruction does
	//----------------------------------------------------------------------
	// 64-bit codes, and above them the 128-bit operations
	localparam int C_ST = 200, C_LS = 201, C_SS = 202;            // STORE; a long word of the integer side into, out of the wide file
	localparam int V = 64;                                       // V + v128_op_e
	localparam int OPS [73] = '{1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 32, 33, 34, 35, 36, 37, 38,
		40, 41, 42, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 63, C_ST, C_LS, C_SS,
		V+VO_LD, V+VO_ST, V+VO_SPLAT, V+VO_PACKUSWB, V+VO_PACKPIX, V+VO_AND, V+VO_OR, V+VO_EOR, V+VO_ANDN, V+VO_NOR, V+VO_BSEL, V+VO_C2P, V+VO_P2C,
		V+VO_ADDB, V+VO_ADDW, V+VO_SUBB, V+VO_SUBW, V+VO_ADDUSB, V+VO_ADDUSW};
	localparam int OPS2 [18] = '{V+VO_SUBUSB, V+VO_SUBUSW, V+VO_MUL88, V+VO_MULA, V+VO_MULHW, V+VO_MULLW, V+VO_UNPACKPIX, V+VO_UNPACKBUSW, V+VO_MERGEB, V+VO_MERGEW,
		V+VO_MERGEL, V+VO_AVGB, V+VO_LSR1, V+VO_LSL1, V+40, V+41, V+42, V+43};
	localparam int S_MASK = V+40, S_SPW = V+41, S_SPL = V+42, S_IMM = V+43;      // STOREMask, SPLATW, SPLATL; an operation with #imm
	localparam int NOPS = 91;
	function automatic int nth(int i);
		return i < 73 ? OPS[i] : OPS2[i - 73];
	endfunction

	function automatic int sb(logic [7:0] x); return x[7] ? int'(x) - 256 : int'(x); endfunction
	function automatic int sw(logic [15:0] x); return x[15] ? int'(x) - 65536 : int'(x); endfunction
	function automatic int lim(int x, int lo, int hi); return x < lo ? lo : x > hi ? hi : x; endfunction
	function automatic logic [31:0] px(logic [15:0] c);  /*verilator no_inline_task*/           // 565 to 0RGB, the upper bits repeated
		int red, green, blue;
		red = int'(c) / 2048; green = int'(c) / 32 % 64; blue = int'(c) % 32;
		return 32'((red * 8 + red / 4) * 65536 + (green * 4 + green / 16) * 256 + blue * 8 + blue / 4);
	endfunction
	function automatic logic [15:0] c565(logic [31:0] p);
		return 16'(int'(p[23:16]) / 8 * 2048 + int'(p[15:8]) / 4 * 32 + int'(p[7:0]) / 8);
	endfunction

	// the first n bytes of a and b are the operands (8: the 64-bit form); o2 the second register
	function automatic void lanes(input int kind, input bit wide, input int n, input vec a, b, output vec o);  /*verilator no_inline_task*/
		o = '0;
		for (int i = 0; i < n; i += wide ? 2 : 1) begin
			int p, q, sp, sq, top, x;
			p  = wide ? int'({a[i], a[i+1]}) : int'(a[i]); sp = wide ? sw({a[i], a[i+1]}) : sb(a[i]);
			q  = wide ? int'({b[i], b[i+1]}) : int'(b[i]); sq = wide ? sw({b[i], b[i+1]}) : sb(b[i]);
			top = wide ? 65535 : 255;
			case (kind)
				0: x = q + p;
				1: x = q - p;
				2: x = lim(q + p, 0, top);
				3: x = lim(q - p, 0, top);
				4: x = (p + q + 1) / 2;
				5: x = q == p ? top : 0;
				6: x = q > p ? top : 0;
				7: x = sq >= sp ? top : 0;
				8: x = sq > sp ? top : 0;
				9: x = sp < sq ? p : q;
				10: x = p < q ? p : q;
				11: x = sp > sq ? p : q;
				12: x = p > q ? p : q;
				13: x = (sp * sq) >>> 8;
				14: x = (sp * sq) >>> 16;
				15: x = sp * sq;
				default: x = 0;
			endcase
			if (wide) {o[i], o[i+1]} = 16'(x); else o[i] = 8'(x);
		end
	endfunction
	function automatic void mula(input int n, input vec a, b, output vec o);  /*verilator no_inline_task*/
		o = '0;
		for (int i = 0; i < n; i++) if (i % 4 != 0) begin
			int al;
			al = int'(a[i / 4 * 4]);
			o[i] = al == 255 ? b[i] : 8'(lim(int'(a[i]) + al * int'(b[i]) / 256, 0, 255));
		end
	endfunction

	function automatic void m128(input int op, input vec a, b, d, output vec o, o2);  /*verilator no_inline_task*/
		o = '0; o2 = '0;
		case (op - V)
			VO_LD:    o = a;
			VO_AND:   for (int i = 0; i < 16; i++) o[i] = a[i] & b[i];
			VO_OR:    for (int i = 0; i < 16; i++) o[i] = a[i] | b[i];
			VO_EOR:   for (int i = 0; i < 16; i++) o[i] = a[i] ^ b[i];
			VO_ANDN:  for (int i = 0; i < 16; i++) o[i] = ~a[i] & b[i];
			VO_NOR:   for (int i = 0; i < 16; i++) o[i] = ~(a[i] | b[i]);
			VO_BSEL:  for (int i = 0; i < 16; i++) for (int j = 0; j < 8; j++) o[i][j] = b[i][j] ? a[i][j] : d[i][j];
			VO_C2P:   for (int n = 0; n < 8; n++) for (int p = 0; p < 16; p++) o[2*n + p/8][7 - p%8] = a[p][7-n];
			VO_P2C:   for (int n = 0; n < 8; n++) for (int p = 0; p < 16; p++) o[p][7-n] = a[2*n + p/8][7 - p%8];
			VO_ADDB:   lanes(0, 0, 16, a, b, o);
			VO_ADDW:   lanes(0, 1, 16, a, b, o);
			VO_SUBB:   lanes(1, 0, 16, a, b, o);
			VO_SUBW:   lanes(1, 1, 16, a, b, o);
			VO_ADDUSB: lanes(2, 0, 16, a, b, o);
			VO_ADDUSW: lanes(2, 1, 16, a, b, o);
			VO_SUBUSB: lanes(3, 0, 16, a, b, o);
			VO_SUBUSW: lanes(3, 1, 16, a, b, o);
			VO_AVGB:   lanes(4, 0, 16, a, b, o);
			VO_MUL88:  lanes(13, 1, 16, a, b, o);
			VO_MULHW:  lanes(14, 1, 16, a, b, o);
			VO_MULLW:  lanes(15, 1, 16, a, b, o);
			VO_MULA:   mula(16, a, b, o);
			VO_LSR1:   for (int i = 0; i < 16; i++) o[i] = 8'(int'(a[i]) / 2 + (i > 0 && a[i-1] % 2 == 1 ? 128 : 0));
			VO_LSL1:   for (int i = 0; i < 16; i++) o[i] = 8'(int'(a[i]) * 2 + (i < 15 && a[i+1] > 127 ? 1 : 0));
			VO_MERGEB, VO_MERGEW, VO_MERGEL, VO_UNPACKBUSW: begin
				logic [0:31][7:0] t;
				int z;
				z = op - V == VO_MERGEL ? 4 : op - V == VO_MERGEW ? 2 : 1;
				for (int i = 0; i < 16 / z; i++) for (int j = 0; j < z; j++) begin
					t[2*i*z + j]     = op - V == VO_UNPACKBUSW ? 8'd0 : b[i*z + j];
					t[2*i*z + z + j] = a[i*z + j];
				end
				{o, o2} = t;
			end
			VO_UNPACKPIX: begin                                                 // pixels 1 2 5 6 to d, 3 4 7 8 to d + 1
				o  = {px({a[0], a[1]}), px({a[2], a[3]}), px({a[8],  a[9]}),  px({a[10], a[11]})};
				o2 = {px({a[4], a[5]}), px({a[6], a[7]}), px({a[12], a[13]}), px({a[14], a[15]})};
			end
			VO_PACKUSWB: for (int i = 0; i < 8; i++) begin o[i] = 8'(lim(sw({d[2*i], d[2*i+1]}), 0, 255)); o[8+i] = 8'(lim(sw({b[2*i], b[2*i+1]}), 0, 255)); end
			VO_PACKPIX: o = {c565(d[0:3]), c565(d[4:7]), c565(b[0:3]), c565(b[4:7]), c565(d[8:11]), c565(d[12:15]), c565(b[8:11]), c565(b[12:15])};
			VO_SPLAT:  for (int i = 0; i < 16; i++) o[i] = a[7];                // (a Dn, or memory: the long word in bytes 4 to 7)
			S_SPW - V: for (int i = 0; i < 16; i++) o[i] = a[6 + i%2];
			S_SPL - V: for (int i = 0; i < 16; i++) o[i] = a[4 + i%4];
			default: ;
		endcase
	endfunction

	// 64 bits: in bytes 0 to 7.  c, e: the third and fourth register of TRANS and MINTERM
	function automatic void m64(input int op, input vec a, b, d, c, e, input logic [31:0] sel, output vec o, o2);  /*verilator no_inline_task*/
		bit w;
		w = op % 2 == 1;
		o = '0; o2 = '0;
		case (op)
			1, 0:   o = a;
			2, 3:   for (int i = 0; i < 2; i++) begin
				o[i]  = a[op*4 - 8 + i];     o[2+i]  = b[op*4 - 8 + i];  o[4+i]  = c[op*4 - 8 + i];  o[6+i]  = e[op*4 - 8 + i];
				o2[i] = a[op*4 - 6 + i];     o2[2+i] = b[op*4 - 6 + i];  o2[4+i] = c[op*4 - 6 + i];  o2[6+i] = e[op*4 - 6 + i];
			end
			6:      for (int i = 0; i < 4; i++) begin o[i] = 8'(lim(sw({b[2*i], b[2*i+1]}), 0, 255)); o[4+i] = 8'(lim(sw({d[2*i], d[2*i+1]}), 0, 255)); end
			7:      o[0:7] = {c565(b[0:3]), c565(b[4:7]), c565(d[0:3]), c565(d[4:7])};
			8:      o = a & b;
			9:      o = a | b;
			10:     o = a ^ b;
			11:     o = ~a & b;
			12:     lanes(4, 0, 8, a, b, o);
			16, 17, 28, 29: begin lanes(0, w, 8, a, b, o); lanes(1, w, 8, a, b, o2); end
			18, 19: lanes(1, w, 8, a, b, o);
			20, 21: lanes(2, w, 8, a, b, o);
			22, 23: lanes(3, w, 8, a, b, o);
			24:     lanes(13, 1, 8, a, b, o);
			25:     mula(8, a, b, o);
			26:     lanes(14, 1, 8, a, b, o);
			27:     lanes(15, 1, 8, a, b, o);
			30:     begin o[0:7] = {px({a[0], a[1]}), px({a[2], a[3]})}; o2[0:7] = {px({a[4], a[5]}), px({a[6], a[7]})}; end
			32, 33: lanes(5, w, 8, a, b, o);
			34, 35: lanes(6, w, 8, a, b, o);
			44, 45: lanes(7, w, 8, a, b, o);
			46, 47: lanes(8, w, 8, a, b, o);
			40:     for (int n = 0; n < 8; n++) for (int p = 0; p < 8; p++) o[n][7-p] = a[p][7-n];
			41:     o = (a & b) | (d & ~b);
			42:     for (int i = 0; i < 64; i++) o[i/8][i%8] = e[7][{a[i/8][i%8], b[i/8][i%8], c[i/8][i%8]}];
			48, 49: lanes(9, w, 8, a, b, o);
			50, 51: lanes(10, w, 8, a, b, o);
			52, 53: lanes(11, w, 8, a, b, o);
			54, 55: lanes(12, w, 8, a, b, o);
			56:     o[0:7] = b[0:7] << a[7][5:0];
			57:     o[0:7] = b[0:7] >> a[7][5:0];
			63:     for (int i = 0; i < 8; i++) o[i] = sel[31 - 4*i] ? b[sel[28 - 4*i +: 3]] : a[sel[28 - 4*i +: 3]];
			default: ;
		endcase
		o[8:15] = '0; o2[8:15] = '0;
	endfunction

	//----------------------------------------------------------------------
	// instructions to uops.  The registers change here at once; what the unit must give goes with the uop
	//----------------------------------------------------------------------
	typedef struct {
		logic         v, ldw;
		logic   [3:0] sub;
		logic  [15:0] opw, ext;
		logic  [31:0] av, bv;
		logic [127:0] mem;
		int           ra, rb, rc, wr;                // registers read and written (wide numbers), -1: none
		logic [127:0] want, care;                    // r in T+3
		int           st, pk;                        // a store: its register, or what PKL made
		logic [127:0] sd, scare;
		logic  [15:0] be;
		int           op;                            // the instruction, in its first uop, else -1
		int           lod;                           // D0-D7: the result goes to the integer file
	} uop_t;
	uop_t        uq [$];
	vec          V_ [32];
	qw           E_ [32];
	logic [31:0] bl [8];                             // the lower halves of 0-7 in the wide file: B0-B7
	localparam logic [127:0] HI = {64'hFFFF_FFFF_FFFF_FFFF, 64'd0}, ALL = '1, NONE = '0;

	function automatic uop_t mk(input bit wide, input logic [3:0] s, input logic [15:0] w1, w2);
		mk = '{v: wide, ldw: 1'b0, sub: s, opw: w1, ext: w2, av: $urandom, bv: $urandom, mem: {$urandom, $urandom, $urandom, $urandom}, ra: -1, rb: -1, rc: -1, wr: -1,
		       want: '0, care: NONE, st: -1, pk: 0, sd: '0, scare: NONE, be: 16'hFFFF, op: -1, lod: -1};
	endfunction
	function automatic vec ev(int n); return {E_[n], 64'd0}; endfunction
	// the result of a 64-bit instruction
	function automatic void wr64(inout uop_t u, input int n, input vec x);
		u.wr = n; u.want = x; u.care = HI; E_[n] = x[0:7];
		if (n < 8) u.lod = n;
	endfunction

	localparam int IMM = 1, MEM = 2, REG = 0;
	typedef struct { int op, ra, rb, rd, src; vec mem; } ins_t;      // op; the registers' numbers; where a comes from; its value there
	ins_t rq [$];
	function automatic void ins(input int op, ra, rb, rd, src, input vec mem);
		rq.push_back('{op, ra, rb, rd, src, mem});
	endfunction
	task automatic expand(input int op, ra, rb, rd, src, input vec mem);
		uop_t        u;
		vec          a, b, d, o, o2;
		logic [15:0] w1, w2;
		int          rt, code, first;
		logic        two;
		first = uq.size();
		rt = ra;
		if (op >= V && op < C_ST) begin                                   // 128 bits
			case (op)
				S_MASK:  code = 'h44;
				S_IMM:   code = 'h40 + 8 + int'($urandom % 5);                   // (the logic ones)
				S_SPW, S_SPL, V+VO_SPLAT: code = 'h41;
				default: code = codes[op - V];
			endcase
			a = V_[ra]; b = V_[rb]; d = V_[rd];
			w2 = {4'(rb), 4'(rd), 8'(code)};
			w1 = {7'h7F, 1'(ra >> 4), 1'(rb >> 4), 1'(rd >> 4), src == REG ? 6'(ra & 15) : src == IMM ? 6'h3C : 6'h12};
			if (src != REG) w1[8] = 1'b0;
			case (op)
				V+VO_ST: begin
					u = mk(1, AM_STL, w1, w2); u.st = 32 + rd; u.sd = V_[rd]; u.scare = ALL; uq.push_back(u);
				end
				S_MASK: begin
					logic [31:0] n;
					w1[5:0] = 6'h12; w1[8] = 1'b0;
					n = E_[rd][4:7];
					u = mk(1, AM_MSK, w1, w2); u.ra = rd; if (rd < 8) u.av = n; u.st = 32 + rb; u.sd = V_[rb]; u.scare = ALL; u.be = n[15:0]; uq.push_back(u);
				end
				V+VO_SPLAT, S_SPW, S_SPL: begin
					logic [31:0] x;
					w2[15:12] = op == S_SPW ? 4'hC : op == S_SPL ? 4'h8 : 4'h4; w1[7] = 1'b0;
					x = src == REG ? E_[ra][4:7] : mem[4:7];
					u = mk(1, src == REG || $urandom % 2 == 0 ? AM_EX1 : AM_EXM, w1, w2);
					if (src == REG) u.ra = ra; else u.ldw = 1'($urandom);          // (an ordinary load: ldw is junk)
					if (src != REG || ra < 8) u.av = x;
					m128(op, {32'd0, x, 64'd0}, b, d, o, o2);
					u.wr = 32 + rd; u.want = o; u.care = ALL; V_[rd] = o; uq.push_back(u);
				end
				V+VO_PACKUSWB, V+VO_PACKPIX: begin
					m128(op, a, b, d, o, o2);
					u = mk(1, src == REG ? AM_STR : AM_STH, w1, w2); u.ra = 32 + rd; u.rb = 32 + rb; u.want = o; u.care = ALL;
					if (src == REG) begin u.wr = 32 + ra; V_[ra] = o; uq.push_back(u); end
					else begin
						uq.push_back(u);
						u = mk(1, AM_STL, w1, w2); u.pk = 1; u.sd = o; u.scare = ALL; uq.push_back(u);
					end
				end
				default: begin
					v128_t t;
					t = v128_dec({1'(rb >> 4), w2});
					if (!t.ok || int'(t.op) != op - V && op != S_IMM) begin w2[15:12] = op inside {V+VO_LSR1, V+VO_LSL1} ? 4'd1 : 4'd0; w1[7] = 1'b0; t = v128_dec({1'b0, w2}); end
					if (src == MEM) a = mem;
					if (src == IMM) a = {mem[0:7], mem[0:7]};
					m128(op == S_IMM ? V + int'(t.op) : op, a, b, d, o, o2);
					two = op inside {V+VO_MUL88, V+VO_MULA, V+VO_MULHW, V+VO_MULLW, V+VO_BSEL};
					if (src == IMM) begin u = mk(1, AM_LDH, w1, w2); u.av = mem[0:3]; uq.push_back(u); end
					u = mk(1, src == REG ? (two ? AM_BS1 : AM_EX1) : two ? AM_BSM : AM_EXM, w1, w2);
					if (src == REG) u.ra = 32 + ra;
					if (src == MEM) begin u.ldw = 1'b1; u.mem = mem; end
					if (src == IMM) u.av = mem[4:7];
					if (t.rb) u.rb = 32 + rb;
					if (two) begin
						uq.push_back(u);
						u = mk(1, AM_BS2, w1, w2); if (op == V+VO_BSEL) u.ra = 32 + rd;
						u.rb = 32 + rb;
					end
					u.wr = 32 + rd; u.want = o; u.care = ALL; V_[rd] = o; uq.push_back(u);
					if (t.kind == VK_PAIR) begin
						u = mk(1, AM_SEC, w1, w2); u.wr = 33 + rd; u.want = o2; u.care = ALL; V_[rd+1] = o2; uq.push_back(u);
					end
				end
			endcase
		end
		else begin
			code = op >= C_ST ? (op == C_ST ? 4 : 1) : op;
			if (op inside {2, 3, 42}) begin rt = ra & 28; end
			if (op inside {2, 3, 28, 29, 30}) rd = rd & 30;
			a = ev(rt); b = ev(rb); d = ev(rd);
			w2 = {4'(rb), 4'(rd), 8'(code)};
			w1 = {7'h7F, 1'(rt >> 4), 1'(rb >> 4), 1'(rd >> 4), src == REG ? 6'(rt & 15) : src == IMM ? 6'h3C : 6'h12};
			if (src != REG) w1[8] = 1'b0;
			case (op)
				C_ST: begin
					w1[5:0] = 6'h12;
					u = mk(0, AM_STL, w1, w2); u.st = rb; u.sd = {E_[rb], 64'd0}; u.scare = HI; u.lod = -1; uq.push_back(u);
				end
				C_LS: begin                                                    // (tools/ucode.py W: bits 15-12 and 11-8 name the register)
					logic [31:0] x;
					x = mem[0:3];
					w1 = {8'hFE, {2{1'(rd >> 4)}}, 6'd0}; w2 = {4'(rd), 4'(rd), 8'h81};
					u = mk(0, AM_EX1, w1, w2); u.av = x; u.wr = rd; u.want = {32'd0, x, 64'd0}; u.care = {32'd0, 32'hFFFF_FFFF, 64'd0};
					if (rd < 8) bl[rd] = x; else E_[rd][4:7] = x;
					uq.push_back(u);
				end
				C_SS: begin
					w1 = {8'hFE, {2{1'(rb >> 4)}}, 6'd0}; w2 = {4'(rb), 4'(rb), 8'h81};
					u = mk(0, AM_STR, w1, w2); u.rb = rb; u.want = {32'd0, rb < 8 ? bl[rb] : 32'(E_[rb][4:7]), 64'd0}; u.care = {32'd0, 32'hFFFF_FFFF, 64'd0};
					uq.push_back(u);
				end
				5, 36, 37, 38: begin                                           // the masked ones: MSK, then two long words that the integer side writes back
					logic [7:0] m;
					logic [31:0] x;
					if (op != 5) w2[11:8] = 4'(rd);
					w1[5:0] = 6'h12; w1[8] = 1'b0;
					for (int i = 0; i < 8; i++)
						case (op)
							5:       m[7-i] = d[7][7-i];
							36:      m[7-i] = !d[4][7] && 32'(d[4:7]) > 32'(i);
							37:      m[7-i] = !d[i][0];
							default: m[7-i] = rd % 4 == 0 ? b[i / 4 * 4][7] : rd % 4 == 1 ? b[i] != 8'd0 : rd % 4 == 2 ? {b[i / 2 * 2], b[i / 2 * 2 + 1]} != 16'hF81F : !b[i / 2 * 2][7];
						endcase
					u = mk(0, AM_MSK, w1, w2); u.ra = rd; u.rb = rb; if (rd < 8) u.av = E_[rd][4:7]; if (rb < 8) u.bv = E_[rb][4:7]; uq.push_back(u);
					for (int k = 0; k < 2; k++) begin
						x = mem[4*k +: 4];
						u = mk(0, k == 0 ? AM_MRH : AM_MRL, w1, w2); u.bv = x; u.care = {32'd0, 32'hFFFF_FFFF, 64'd0};
						for (int i = 0; i < 4; i++) u.want[88 - 8*i +: 8] = m[7 - 4*k - i] ? b[4*k + i] : x[24 - 8*i +: 8];
						uq.push_back(u);
					end
				end
				6, 7: begin
					m64(op, a, b, d, b, b, '0, o, o2);
					u = mk(0, src == REG ? AM_STR : AM_STH, w1, w2); u.ra = rb; u.rb = rd; u.want = o; u.care = HI;
					if (rb < 8) u.av = E_[rb][4:7];
					if (rd < 8) u.bv = E_[rd][4:7];
					if (src == REG) begin wr64(u, rt, o); uq.push_back(u); end
					else begin
						uq.push_back(u);
						u = mk(0, AM_STL, w1, w2); u.pk = 1; u.sd = o; u.scare = HI; uq.push_back(u);
					end
				end
				2, 3, 42: begin
					m64(op, ev(rt), ev(rt+1), d, ev(rt+2), ev(rt+3), '0, o, o2);
					for (int k = 0; k < 2; k++) begin
						int j;
						j = (k == 1) != (op == 42) ? 2 : 0;                        // MINTERM reads the last two first
						u = mk(0, j == 2 ? AM_TR2 : AM_TR1, w1, w2); u.ra = rt + j; u.rb = rt + j + 1;
						if (rt < 8) begin u.av = E_[rt+j][4:7]; u.bv = E_[rt+j+1][4:7]; end
						if (k == 0) uq.push_back(u);
					end
					wr64(u, rd, o); uq.push_back(u);
					if (op != 42) begin u = mk(0, AM_SEC, w1, w2); wr64(u, rd + 1, o2); uq.push_back(u); end
				end
				63: begin
					logic [31:0] sel;
					sel = mem[0:3];
					w1[8] = 1'(ra >> 4); w1[5:0] = 6'h3F; w2[7:0] = {4'd0, 4'(ra)};
					a = ev(ra);
					m64(op, a, b, d, b, b, sel, o, o2);
					u = mk(0, AM_LDH, w1, w2); u.av = sel; uq.push_back(u);
					u = mk(0, AM_VPM, w1, w2); u.ra = ra; u.rb = rb;
					if (ra < 8) u.av = E_[ra][4:7];
					if (rb < 8) u.bv = E_[rb][4:7];
					wr64(u, rd, o); uq.push_back(u);
				end
				default: begin
					two = op inside {24, 25, 26, 27, 41};
					if (src != REG) a = {mem[0:7], 64'd0};
					if (src == IMM && mem[15][0]) begin a = {{4{mem[0:1]}}, 64'd0}; w1[8] = 1'b1; end       // #imm.W
					m64(op, a, b, d, b, b, '0, o, o2);
					if (src == IMM && !w1[8]) begin u = mk(0, AM_LDH, w1, w2); u.av = mem[0:3]; uq.push_back(u); end
					u = mk(0, src == REG || w1[8] ? (two ? AM_BS1 : AM_EX1) : two ? AM_BSM : AM_EXM, w1, w2);
					u.rb = rb; if (rb < 8) u.bv = E_[rb][4:7];
					if (src == REG) begin u.ra = rt; if (rt < 8) u.av = E_[rt][4:7]; end
					if (src == MEM) begin u.ldw = 1'b1; u.mem = {mem[0:7], $urandom, $urandom}; end
					if (src == IMM) u.av = w1[8] ? {16'($urandom), mem[0:1]} : mem[4:7];
					if (two) begin
						uq.push_back(u);
						u = mk(0, AM_BS2, w1, w2); u.ra = rd; u.rb = rb;
						if (rd < 8) u.av = E_[rd][4:7];
						if (rb < 8) u.bv = E_[rb][4:7];
					end
					wr64(u, rd, o); uq.push_back(u);
					if (op inside {28, 29, 30}) begin u = mk(0, AM_SEC, w1, w2); wr64(u, rd + 1, o2); uq.push_back(u); end
				end
			endcase
		end
		if (uq.size() > first) uq[first].op = op;
	endtask

	// the code of each 128-bit operation, out of the decoder's own table
	int codes [64];
	initial for (int c = 'h40; c < 'h80; c++) for (int b = 0; b < 32; b++) begin
		v128_t t;
		t = v128_dec({5'(b), 4'd0, 8'(c)});
		if (t.ok && t.kind inside {VK_EA_B_D, VK_EA_D, VK_PAIR, VK_STORE, VK_LIST_V}) codes[int'(t.op)] = c;
	end

	//----------------------------------------------------------------------
	// issue: one uop a clock at most
	//----------------------------------------------------------------------
	longint      now = 0, due [64];                  // the first clock in which a uop that reads the register may leave T
	logic [31:0] lo [8], lo4 [8];                    // D0-D7 in the integer file: a result of T+3 is there in T+5
	uop_t        p1, p2, p3;                         // T+1, T+2, T+3
	logic  [2:0] pv = '0;
	logic        sv = 1'b0;                          // a store asks for its data
	int          gap = 0, held = 0, ck = 0, stores = 0, maxgap = 3;
	int          seen [NOPS][NOPS], ix [512], regs [2][4][32], prev = -1;
	bit          close;
	// (one place that calls expand: Verilator copies it into each)
	int          idle = 0;
	always @(negedge clk) if (!rst) begin
		uop_t u;
		ins_t q;
		bit   go;
		now++;
		if (uq.size() <= 8 && rq.size() > 0) begin q = rq.pop_front(); expand(q.op, q.ra, q.rb, q.rd, q.src, q.mem); end
		idle = uq.size() > 0 ? 0 : idle + 1;
		go = 1'b0;
		// T
		v_n = 1'($urandom); ldw_n = 1'($urandom); sub_n = 4'($urandom); opw_n = 16'($urandom); ext_n = 16'($urandom);
		if (pv[0] && p1.scare != 0) begin sv = 1'b1; held = $urandom % 8 == 0 ? 1 + int'($urandom % 5) : 0; end
		else if (held > 0) held--;
		else sv = 1'b0;
		if (gap > 0) gap--;
		else if (uq.size() > 0) begin
			u = uq[0];
			v_n = u.v; ldw_n = u.ldw; sub_n = u.sub; opw_n = u.opw; ext_n = u.ext;
			go = held == 0 && !(u.ra >= 0 && due[u.ra] > now) && !(u.rb >= 0 && due[u.rb] > now) && !(u.st >= 0 && due[u.st] > now);
		end
		// T+1
		ex_v = pv[0]; sub = p1.sub; opw = p1.opw; ext = p1.ext; av = p1.av; bv = p1.bv; ldw = p1.mem;
		if (!pv[0]) begin sub = 4'($urandom); opw = 16'($urandom); ext = 16'($urandom); av = $urandom; bv = $urandom; ldw = {$urandom, $urandom, $urandom, $urandom}; end
		if (!sv) begin st_ra = 6'($urandom); st_pk = 1'($urandom); end
		else if (pv[0]) begin st_ra = p1.pk != 0 ? 6'($urandom) : 6'(p1.st); st_pk = p1.pk != 0; end
		st_lo = lo[st_ra[2:0]];
		#1;
		if (sv) begin
			stores++;
			if (((st_rd ^ sr.sd) & sr.scare) != 0)
				$fatal(1, "FAIL ammx128: clock %0d: store of %0d (PKL %0d), words %h %h: %h, expected %h", now, sr.st, sr.pk, sr.opw, sr.ext, st_rd & sr.scare, sr.sd & sr.scare);
		end
		if (pv[1] && p2.scare != 0 && st_be !== p2.be) $fatal(1, "FAIL ammx128: clock %0d: words %h %h: byte enables %h, expected %h", now, p2.opw, p2.ext, st_be, p2.be);
		for (int i = 0; i < 8; i++) lo[i] = lo4[i];
		if (pv[2]) begin
			ck++;
			if (((r ^ p3.want) & p3.care) != 0)
				$fatal(1, "FAIL ammx128: clock %0d: step %0d of %h %h (%0d bits): %h, expected %h", now, p3.sub, p3.opw, p3.ext, p3.v ? 128 : 64, r & p3.care, p3.want & p3.care);
			if (p3.lod >= 0) lo4[p3.lod] = p3.want[95:64];
		end
		p3 = p2; p2 = p1; pv = {pv[1:0], go};
		if (go) begin
			p1 = uq.pop_front();
			if (p1.scare != 0) sr = p1;
			if (p1.wr >= 0) due[p1.wr] = now + 2;
			if (p1.op >= 0) begin if (prev >= 0 && close) seen[ix[prev]][ix[p1.op]]++; prev = p1.op; end
			if (p1.ra >= 0) regs[p1.ra / 32][0][p1.ra % 32]++;
			if (p1.rb >= 0) regs[p1.rb / 32][1][p1.rb % 32]++;
			if (p1.wr >= 0) regs[p1.wr / 32][2][p1.wr % 32]++;
			if (p1.st >= 0) regs[p1.st / 32][3][p1.st % 32]++;
			gap = $urandom % 4 == 0 ? int'($urandom % 32'(maxgap + 1)) : 0;
			close = gap == 0;
		end
	end
	uop_t sr;                                        // the store in WB
	task automatic run();                            // ... everything in the queue and in the unit
		idle = 0;
		while (rq.size() > 0 || idle < 10) @(posedge clk);
	endtask

	//----------------------------------------------------------------------
	// operands
	//----------------------------------------------------------------------
	function automatic logic [7:0] corner(int i);
		case (i % 5) 0: return 8'h00; 1: return 8'h01; 2: return 8'h7F; 3: return 8'h80; default: return 8'hFF; endcase
	endfunction
	function automatic vec val();  /*verilator no_inline_task*/
		vec x;
		x = {$urandom, $urandom, $urandom, $urandom};
		case ($urandom % 6)
			0: for (int i = 0; i < 16; i++) x[i] = corner(int'($urandom % 5));
			1: for (int i = 0; i < 16; i++) if ($urandom % 2 == 0) x[i] = corner(int'($urandom % 5));
			2: for (int i = 0; i < 4; i++) x[4*i] = $urandom % 2 == 0 ? 8'hFF : 8'($urandom);                                // alpha
			3: for (int i = 0; i < 8; i++) case ($urandom % 3) 0: {x[2*i], x[2*i+1]} = 16'hF81F; 1: x[2*i] = {8{1'($urandom)}}; default: ; endcase
			4: x = {16{x[0]}};
			default: ;
		endcase
		return x;
	endfunction
	function automatic int pick(int op);             // where a may come from
		if (op inside {V+VO_ST, S_MASK, C_ST, C_LS, C_SS, 2, 3, 5, 36, 37, 38, 42, 63}) return REG;
		if (op == S_IMM) return IMM;
		if (op inside {V+VO_SPLAT, S_SPW, S_SPL, V+VO_PACKUSWB, V+VO_PACKPIX, 6, 7}) return $urandom % 2 == 0 ? REG : MEM;
		return $urandom % 8 == 0 ? IMM : $urandom % 3 == 0 ? MEM : REG;
	endfunction
	function automatic bit pairs(int op);
		return op inside {V+VO_MERGEB, V+VO_MERGEW, V+VO_MERGEL, V+VO_UNPACKBUSW, V+VO_UNPACKPIX};
	endfunction
	task automatic fixed(input string name, input int op, input vec a, b, d, x, y);
		vec o, o2;
		m128(op, a, b, d, o, o2);
		if (o !== x || (pairs(op) && o2 !== y)) $fatal(1, "FAIL ammx128: the model of %s gives %h %h, Apollo's page %h %h", name, o, o2, x, y);
		ins(V+VO_LD, 0, 0, 2, MEM, a); ins(V+VO_LD, 0, 0, 3, MEM, b); ins(V+VO_LD, 0, 0, 4, MEM, d);
		ins(op, 2, 3, 4, op inside {V+VO_PACKUSWB, V+VO_PACKPIX} ? MEM : REG, a);
		run();
	endtask

	initial begin
		int  n, op, a, b, d, miss, last [3];
		bit  s;
		vec  ea, eb, px0;
		if (!$value$plusargs("n=%d", n)) n = 200000;
		for (int i = 0; i < 64; i++) due[i] = 0;
		for (int i = 0; i < 8; i++) begin bl[i] = '0; lo[i] = '0; lo4[i] = '0; end
		for (int i = 0; i < 32; i++) begin V_[i] = '0; E_[i] = '0; end
		for (int i = 0; i < NOPS; i++) ix[nth(i)] = i;
		p1 = mk(0, 4'd0, 16'd0, 16'd0); p2 = p1; p3 = p1; sr = p1;
		repeat (3) @(negedge clk);
		rst = 1'b0;

		// 1. Apollo's examples
		ea  = 128'h0102030405060708F0E0D0C0FF807F00;
		eb  = 128'h10203040506070800102030410FF8001;
		px0 = 128'hF80007E0001FFFFFFFE0F81F07FF8410;
		fixed("VAND",    V+VO_AND,    ea, eb, '0, 128'h00000000000000000000000010800000, '0);
		fixed("VOR",     V+VO_OR,     ea, eb, '0, 128'h1122334455667788F1E2D3C4FFFFFF01, '0);
		fixed("VEOR",    V+VO_EOR,    ea, eb, '0, 128'h1122334455667788F1E2D3C4EF7FFF01, '0);
		fixed("VANDN",   V+VO_ANDN,   ea, eb, '0, 128'h102030405060708001020304007F8001, '0);
		fixed("VNOR",    V+VO_NOR,    ea, eb, '0, 128'hEEDDCCBBAA9988770E1D2C3B000000FE, '0);
		fixed("BSEL",    V+VO_BSEL,   ea, eb, {{8{8'hAA}}, {8{8'h55}}}, 128'hAA8A8AAAAA8A8A2A5455545155805554, '0);
		fixed("VADD.B",  V+VO_ADDB,   ea, eb, '0, 128'h1122334455667788F1E2D3C40F7FFF01, '0);
		fixed("VADD.W",  V+VO_ADDW,   ea, eb, '0, 128'h1122334455667788F1E2D3C4107FFF01, '0);
		fixed("VADDus.B", V+VO_ADDUSB, ea, eb, '0, 128'h1122334455667788F1E2D3C4FFFFFF01, '0);
		fixed("VADDus.W", V+VO_ADDUSW, ea, eb, '0, 128'h1122334455667788F1E2D3C4FFFFFF01, '0);
		fixed("VSUB.B",  V+VO_SUBB,   ea, eb, '0, 128'h0F1E2D3C4B5A697811223344117F0101, '0);
		fixed("VSUB.W",  V+VO_SUBW,   ea, eb, '0, 128'h0F1E2D3C4B5A697810223244117F0101, '0);
		fixed("VSUBus.B", V+VO_SUBUSB, ea, eb, '0, 128'h0F1E2D3C4B5A697800000000007F0101, '0);
		fixed("VSUBus.W", V+VO_SUBUSW, ea, eb, '0, 128'h0F1E2D3C4B5A69780000000000000101, '0);
		fixed("VAVG.B",  V+VO_AVGB,   ea, eb, '0, 128'h09111A222B333C4479716A6288C08001, '0);
		fixed("VMUL88",  V+VO_MUL88,  ea, eb, '0, 128'h1040918193C21704F0C17183F780807F, '0);
		fixed("VMULHW",  V+VO_MULHW,  ea, eb, '0, 128'h0010009101930317FFF0FF71FFF7C080, '0);
		fixed("VMULLW",  V+VO_MULLW,  ea, eb, '0, 128'h40408100C2400400C1C0830080807F00, '0);
		fixed("VMULA",   V+VO_MULA,   128'h401062DC0010203080FFFFFFFF123456, 128'h00FF80B000405060004080FF00778899, '0, 128'h004F82FF0010203000FFFFFF00778899, '0);
		fixed("MERGEB",  V+VO_MERGEB, ea, eb, '0, 128'h10012002300340045005600670078008, 128'h01F002E003D004C010FFFF80807F0100);
		fixed("MERGEW",  V+VO_MERGEW, ea, eb, '0, 128'h10200102304003045060050670800708, 128'h0102F0E00304D0C010FFFF8080017F00);
		fixed("MERGEL",  V+VO_MERGEL, ea, eb, '0, 128'h10203040010203045060708005060708, 128'h01020304F0E0D0C010FF8001FF807F00);
		fixed("UNPACKBUSW", V+VO_UNPACKBUSW, ea, eb, '0, 128'h00010002000300040005000600070008, 128'h00F000E000D000C000FF0080007F0000);
		fixed("UNPACKPIX", V+VO_UNPACKPIX, px0, '0, '0, 128'h00FF00000000FF0000FFFF0000FF00FF, 128'h000000FF00FFFFFF0000FFFF00848284);
		fixed("PACKUSWB", V+VO_PACKUSWB, '0, 128'h0009000A000B000C000D000E7FFF8000, 128'h00010002000300040005000601 << 24 | 128'h00FFFF, 128'h010203040506FF00090A0B0C0D0EFF00, '0);
		fixed("PACKPIX", V+VO_PACKPIX, '0, 128'h00FF00000000FF00000000FF00FFFFFF, 128'h00FFFF0000FF00FF0000FFFF00808080, 128'hFFE0F81FF80007E007FF8410001FFFFF, '0);
		fixed("C2P",     V+VO_C2P,    128'hFE000000000000070102030400000080, '0, '0, 128'h80018000800080008000811081600 << 12 | 128'h1A0, '0);
		fixed("P2C",     V+VO_P2C,    128'h800180008000800080008110816001A0, '0, '0, 128'hFE000000000000070102030400000080, '0);      // (back again)
		fixed("VLSR1",   V+VO_LSR1,   128'h80000000000000018000 << 48 | 128'hF, '0, '0, 128'h4000000000000000C000 << 48 | 128'h7, '0);
		fixed("VLSL1",   V+VO_LSL1,   128'h80000000000000018000 << 48 | 128'hF, '0, '0, 128'h00000000000000030000 << 48 | 128'h1E, '0);
		ins(V+VO_LD, 0, 0, 3, MEM, eb); ins(0, 0, 0, 12, MEM, {32'd0, 32'h1234A53C, 64'd0}); ins(S_MASK, 0, 3, 12, REG, '0);
		run();
		if (sr.be !== 16'b1010_0101_0011_1100) $fatal(1, "FAIL ammx128: the model of STOREMask");

		// 2. every operation: corner values, registers that are the same
		for (int i = 0; i < NOPS; i++)
			for (int k = 0; k < 240; k++) begin
				vec x [3];
				op = nth(i); s = op >= V && op < C_ST;
				a = 4 * int'($urandom % 7); b = a + 1 + int'($urandom % 3); d = 4 * int'($urandom % 7) + 2 * int'($urandom % 2);
				case (k % 12)
					1: d = a;
					2: d = b;
					3: b = a;
					4: begin b = a; d = a; end
					5: d = pairs(op) ? 30 : 31;
					6: d = 2 * int'($urandom % 15) + 1;
					7: d = a > 0 ? a - 1 : 15;
					8: d = b - 1;
					9: begin a = 15; d = 14; end
					10: begin a = 31; b = 16; d = 15; end
					11: begin a = int'($urandom % 8); b = int'($urandom % 8); d = int'($urandom % 8); end
					default: ;
				endcase
				for (int j = 0; j < 3; j++) begin
					x[j] = val();
					if (k >= 24) for (int q = 0; q < 16; q++) x[j][q] = corner(j == 0 ? k / 12 + q : j == 1 ? k / 60 + q / 5 + k : int'($urandom % 5));
				end
				if (s) begin ins(V+VO_LD, 0, 0, a, MEM, x[0]); ins(V+VO_LD, 0, 0, b, MEM, x[1]); ins(V+VO_LD, 0, 0, d, MEM, x[2]); end
				if (!s || op inside {S_MASK, V+VO_SPLAT, S_SPW, S_SPL}) begin ins(1, 0, 0, a, MEM, x[0]); ins(1, 0, 0, b, MEM, x[1]); ins(1, 0, 0, d, MEM, x[2]); end
				ins(op, a, b, d, pick(op), x[0]);
				while (rq.size() > 8) @(posedge clk);
			end
		run();

		// 3. at random, until every pair has been seen
		for (int i = 0; i < 3; i++) last[i] = i;
		for (int i = 0; i < n; i++) begin
			op = nth(int'($urandom % NOPS));
			a = $urandom % 2 == 0 ? last[$urandom % 3] : int'($urandom % 32);
			b = $urandom % 2 == 0 ? last[$urandom % 3] : int'($urandom % 32);
			d = $urandom % 3 == 0 ? last[$urandom % 3] : int'($urandom % 32);
			if (pairs(op) && d == 31) d = 30;
			last[$urandom % 3] = $urandom % 4 == 0 && d < 31 ? d + 1 : d;
			ins(op, a, b, d, pick(op), val());
			while (rq.size() > 8) @(posedge clk);
		end
		run();
		miss = 0;
		for (int i = 0; i < NOPS; i++) for (int j = 0; j < NOPS; j++) if (seen[i][j] == 0) miss++;
		for (int i = 0; i < 2; i++) for (int j = 0; j < 4; j++) for (int k = 0; k < 32; k++) if (regs[i][j][k] == 0) miss += 100000;
		if (miss != 0 && n >= 200000) $fatal(1, "FAIL ammx128: %0d pairs of instructions or registers never came", miss);
		$display("PASS ammx128: %0d instructions, %0d results, %0d store reads, %0d clocks", n, ck, stores, now);
		$finish;
	end
endmodule
