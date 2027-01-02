// SPDX-License-Identifier: GPL-2.0-or-later
// Shifts, rotates, BCD, PACK and UNPK (ap68080_units.sv).  Function and flags: ap68040_alu_slow.sv; tb/unit/tb_slow.sv
// compares the two.
//
//   T     the count is still on its way to the operand register: the funnel's amount is formed from it here, and what
//         kind of shift it is
//   T+1   one right funnel for all.  Its input repeats the operand for a rotate, extends it for a shift to the right, and
//         has it 31 bits up for a shift to the left: right by 31 - n is left by n, and 31 - n is the count inverted
//   ROXL, ROXR: T+1 forms the count modulo size + 1 and the funnel's input, the funnel follows in T+2
`default_nettype none
module ap68080_slow
	import ap68040_pkg::*;
(
	input  wire logic        clk,
	// T
	input  wire logic        go,
	input  wire logic  [6:0] op_n,
	input  wire logic  [1:0] sz_n,
	input  wire logic  [5:0] cnt_n,               // bits 5:0 of operand a
	// from T+1 on
	input  wire logic  [6:0] op,
	input  wire logic [31:0] a,                   // a shift by an immediate or a register: bits 5:0
	input  wire logic [11:0] sel,                 // PERM
	input  wire logic  [1:0] pf,                  // ... its flags: of the upper half; else of a long word
	input  wire logic [31:0] b,
	input  wire logic  [4:0] ccr,
	input  wire logic        x_n,                 // X for shifts and rotates, which do not wait for one that is late
	output logic             shift,               // not BCD, PACK, UNPK
	output logic      [31:0] sh_res, bcd_res,
	output logic       [4:0] fl                   // N and Z of a shift: from the ALU's MOVE of the result
);
	logic        asr, rot, left, asl, rox, roxl, by, wd;              // by, wd: size B, W
	logic  [2:0] own;                             // operand byte 0, byte 1, upper half: shifted to the right as they are
	logic  [1:0] sx;                              // byte 1, upper half: the sign instead
	logic  [2:0] rep;                             // a rotate repeats the byte, the word, the long word
	logic  [5:0] ra, rx, nx, nx_q;
	logic  [4:0] ci;                              // the operand's bit that becomes C, unless the count goes beyond the size
	logic [63:0] rxv;
	logic        x_q;                             // X in T+1: ROXL and ROXR need it in T+2, when a uop behind may own the flags
	wire logic   x_in = ccr[4];
	wire logic   msb  = by ? b[7] : wd ? b[15] : b[31];
	// ROXR: count modulo size + 1; ROXL: right by the rest of the way round.  Tables: one LUT per bit and size
	function automatic logic [63:0][5:0] tab(input int m, input bit l);
		for (int i = 0; i < 64; i++) tab[i] = 6'(l && i % m != 0 ? m - i % m : i % m);
	endfunction
	localparam logic [63:0][5:0] R9 = tab(9, 0), R17 = tab(17, 0), R33 = tab(33, 0), L9 = tab(9, 1), L17 = tab(17, 1), L33 = tab(33, 1);
	assign nx = by ? R9[a[5:0]] : wd ? R17[a[5:0]] : R33[a[5:0]];
	assign rx = !roxl ? nx : by ? L9[a[5:0]] : wd ? L17[a[5:0]] : L33[a[5:0]];
	always_ff @(posedge clk) begin
		if (go) begin
			left  <= op_n == OP_ASL || op_n == OP_LSL;
			asl   <= op_n == OP_ASL;
			own   <= {3{op_n inside {OP_ASR, OP_LSR, OP_ROL, OP_ROR}}} & {sz_n == SZ_L, sz_n != SZ_B, 1'b1};
			sx    <= {2{op_n == OP_ASR}} & {sz_n != SZ_L, sz_n == SZ_B};
			rep   <= {3{op_n == OP_ROL || op_n == OP_ROR}} & {sz_n == SZ_L, sz_n == SZ_W, sz_n == SZ_B};
			asr   <= op_n == OP_ASR;
			rot   <= op_n == OP_ROL || op_n == OP_ROR;
			rox   <= op_n == OP_ROXL || op_n == OP_ROXR;
			roxl  <= op_n == OP_ROXL;
			shift <= op_n inside {OP_ASL, OP_LSL, OP_ASR, OP_LSR, OP_ROL, OP_ROR, OP_ROXL, OP_ROXR};
			by    <= sz_n == SZ_B;
			wd    <= sz_n == SZ_W;
			case (op_n)
				OP_ASL, OP_LSL: ra <= cnt_n[5] ? 6'd63 : {1'b0, ~cnt_n[4:0]};
				OP_ROL, OP_ROR: ra <= {1'b0, (op_n == OP_ROL ? 5'd0 - cnt_n[4:0] : cnt_n[4:0]) &
				                             (sz_n == SZ_B ? 5'd7 : sz_n == SZ_W ? 5'd15 : 5'd31)};
				default:        ra <= cnt_n;
			endcase
			ci    <= (op_n inside {OP_ASL, OP_LSL, OP_ROL} ? {sz_n == SZ_W, sz_n == SZ_B, 3'd0} - cnt_n[4:0] : cnt_n[4:0] - 5'd1) &
			         (op_n inside {OP_ROL, OP_ROR} ? {sz_n == SZ_L, sz_n != SZ_B, 3'd7} : 5'd31);
		end
		else if (rox) begin ra <= rx; ci <= rx[4:0] - 5'd1; end
		nx_q <= nx;
		x_q  <= x_n;
		rxv  <= by ? {46'd0, x_n, b[7:0], x_n, b[7:0]} : wd ? {30'd0, x_n, b[15:0], x_n, b[15:0]} :
		        {b[30:0], x_n, b};
	end

	//----------------------------------------------------------------------
	// the funnel
	//----------------------------------------------------------------------
	logic [94:0] rv;
	logic [46:0] f0;
	logic [34:0] f1;
	always_comb begin
		for (int i = 0; i < 95; i++)
			rv[i] = i < 32 ? (own[i / 8 > 2 ? 2 : i / 8] && b[i % 32]) || (i >= 8 && sx[i / 16] && msb) || (i >= 8 && rep[0] && b[i % 8]) ||
			                 (i >= 16 && rep[1] && b[i % 16]) || (i == 31 && left && b[0]) || (rox && rxv[i % 64])
			               : (asr && msb) || (rep[0] && b[i % 8]) || (rep[1] && b[i % 16]) || (rep[2] && b[i % 32]) ||
			                 (i < 63 && left && b[(i + 1) % 32]) || (i < 64 && rox && rxv[i % 64]);
		for (int i = 0; i < 47; i++) f0[i] = rv[i + 16 * int'(ra[5:4])];
		for (int i = 0; i < 35; i++) f1[i] = f0[i + 4 * int'(ra[3:2])];
		for (int i = 0; i < 32; i++)
			sh_res[i] = i < 8 || (i < 16 && !by) || (!by && !wd) ? f1[i + int'(ra[1:0])] : b[i];
	end

	//----------------------------------------------------------------------
	// flags of a shift.  C is the last bit moved out: one bit of the operand, taken with an index from the count
	//   left by n: bit size-n;  right by n: bit n-1;  beyond the size: 0, or the sign
	//   ROL by k = n mod size: bit size-k (k = 0: bit 0);  ROR: bit k-1 (k = 0: bit size-1)
	//   ROXL by m: bit size-m;  ROXR: bit m-1;  m = 0: X;  count 0: C = 0
	//   V of ASL: the bits that pass the sign are not all the same
	//----------------------------------------------------------------------
	logic        c, x, v;
	always_comb begin
		logic  [5:0] n, size;
		logic [31:0] y, bm;
		logic        vl;
		size = by ? 6'd8 : wd ? 6'd16 : 6'd32;
		bm   = b & {{16{!by && !wd}}, {8{!by}}, 8'hFF};
		n    = a[5:0];
		if (rox)                   c = nx_q == 6'd0 ? x_q : b[ci];
		else if (n == 6'd0)        c = 1'b0;
		else if (!rot && n > size) c = asr && msb;
		else                       c = b[ci];
		x  = rox || (n != 6'd0 && !rot) ? c : x_n;
		y  = bm ^ {bm[30:0], 1'b0};
		vl = 1'b0;
		for (int i = 0; i < 32; i++)
			if (6'(i) < size && size - 6'd1 - 6'(i) < n && y[i]) vl = 1'b1;
		v = asl && n != 6'd0 && (n >= size ? bm != 32'd0 : vl);
	end

	//----------------------------------------------------------------------
	// BCD (a byte; a correction acts on the whole byte, the carry comes from the corrected value), PACK, UNPK
	//----------------------------------------------------------------------
	logic  [4:0] bfl;
	always_comb begin
		logic  [4:0] lo;
		logic  [9:0] sum, raw, cor;
		logic  [7:0] ad, sb, l, r;
		logic        ac;
		logic [15:0] pk;
		logic [63:0] ab;
		logic [31:0] pm;
		ab  = {a, b};
		lo  = {1'b0, b[3:0]} + {1'b0, a[3:0]} + {4'd0, x_in};
		sum = {2'd0, b[7:0]} + {2'd0, a[7:0]} + {9'd0, x_in} + (lo > 5'd9 ? 10'd6 : 10'd0);
		ac  = (sum & 10'h3F0) > 10'h090;
		ad  = sum[7:0] + (ac ? 8'h60 : 8'h00);
		l   = op == OP_NBCD ? 8'd0 : b[7:0];
		r   = op == OP_NBCD ? b[7:0] : a[7:0];
		raw = {2'd0, l} - {2'd0, r} - {9'd0, x_in};
		cor = raw - ({1'b0, l[3:0]} < {1'b0, r[3:0]} + {4'd0, x_in} ? 10'd6 : 10'd0);
		sb  = cor[7:0] - (raw[9] ? 8'h60 : 8'h00);
		pk  = (op == OP_PACK ? b[15:0] : {4'd0, b[7:4], 4'd0, b[3:0]}) + a[15:0];
		for (int i = 0; i < 4; i++) pm[8*i +: 8] = ab[{~sel[3*i +: 3], 3'b000} +: 8];
		bcd_res = b;
		bfl     = {x_n, ccr[3:0]};
		case (op)
			OP_ABCD: begin
				bcd_res[7:0] = ad;
				bfl = {ac, ccr[3], ccr[2] && ad == 8'd0, ccr[1], ac};
			end
			OP_SBCD, OP_NBCD: begin
				bcd_res[7:0] = sb;
				bfl = {cor[9], ccr[3], ccr[2] && sb == 8'd0, ccr[1], cor[9]};
			end
			OP_PERM: begin
				bcd_res = pm;
				bfl = {x_n, pm[15] && !pf[1] && !pf[0] || pm[31] && (pf[1] || pf[0]),
				       (pm[31:16] == 16'd0 || (!pf[1] && !pf[0])) && (pm[15:0] == 16'd0 || pf[1]), 2'b00};
			end
			OP_PACK: bcd_res[7:0] = {pk[11:8], pk[3:0]};
			default: bcd_res[15:0] = pk;
		endcase
	end
	assign fl = shift ? {x, 2'b00, v, c} : bfl;
endmodule
`default_nettype wire
