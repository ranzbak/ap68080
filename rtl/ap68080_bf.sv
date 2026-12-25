// SPDX-License-Identifier: GPL-2.0-only
// Bit fields (ap68080_units.sv).  Function and flags: ap68040_backend.sv.
//
//   BFSET, cond 0   offset and width into registers; the result is the offset in bytes.  cond 1: the result is the byte behind
//                   the long word, as the last BF left it
//   BF              cond 2:0 as in the operation word (TST EXTU CHG EXTS CLR FFO SET INS).  cond 3: the field is in memory, b has the
//                   nb bytes that hold it, right-justified, the last one of 3 or 5 in `tail`; else in the register b
//
// {b, tail} is a ring: 40 bits for memory, the upper 32 for a register.  One rotator to the left works on it, one turn a clock:
//   phase 0   BFINS only: the new field to the top
//   phase 1   the field to the top
//   phase 2   the field changed and everything back to its place, or the field on to the bottom (BFEXTU, BFEXTS); flags, leading zeros
//   phase 3   res and fl are valid
`default_nettype none
module ap68080_bf
	import ap68040_pkg::*;
(
	input  wire logic        clk,
	// T
	input  wire logic        go,
	input  wire logic  [3:0] cond_n,
	// from T+1 on
	input  wire logic        set_v,               // T+1 of a BFSET
	input  wire logic        set,                 // the uop is BFSET, not BF
	input  wire logic  [3:0] cond,
	input  wire logic [31:0] a, b,
	input  wire logic  [7:0] tail,
	output logic       [2:0] nb,                  // bytes that hold the field in memory, two clocks after BFSET's T
	output logic      [31:0] res,
	output logic       [3:0] fl                   // N Z V C
);
	logic [31:0] off, top, ins;                   // top: ones where the field is once it is at the top
	logic  [4:0] w;                               // 0: 32
	logic  [5:0] mf, mb;                          // memory: to the top, back
	logic  [5:0] n;
	logic  [1:0] ph;
	logic        r40, neg, zero;
	logic  [5:0] lz;
	logic [39:0] x, y;
	logic  [7:0] lo;
	wire logic   ext = !cond[2] && cond[0];       // EXTU, EXTS
	wire logic   is_ins = cond[2:0] == 3'd7;

	function automatic logic [39:0] rotl(input logic [39:0] v, input logic [5:0] k, input logic r);
		rotl = v;
		for (int s = 0; s < 6; s++) if (k[s]) begin
			logic [39:0] p;
			p = rotl;
			for (int i = 0; i < 40; i++) begin
				if (r)           rotl[i] = p[(i + 40 - (1 << s)) % 40];
				else if (i >= 8) rotl[i] = p[8 + (i + 24 - (1 << s) % 32) % 32];
			end
		end
	endfunction

	always_ff @(posedge clk) begin
		if (set_v && !cond[0]) begin
			off <= a;
			w   <= b[4:0];
			nb  <= 3'((7'(a[2:0]) + 7'({b[4:0] == 5'd0, b[4:0]}) + 7'd7) >> 3);
			for (int i = 0; i < 32; i++) top[31-i] <= b[4:0] == 5'd0 || 5'(i) < b[4:0];
		end
		mf <= {1'b0, nb == 3'd1 || nb == 3'd2 || nb == 3'd3, nb == 3'd1, off[2:0]};
		mb <= 6'd40 - mf;
	end
	always_ff @(posedge clk) begin
		logic [1:0] p;
		logic       m, e;                         // in memory; EXTU, EXTS
		m  = go ? cond_n[3] : cond[3];
		e  = go ? !cond_n[2] && cond_n[0] : ext;
		p  = go ? {1'b0, cond_n[2:0] != 3'd7} : ph + 2'(ph != 2'd3);
		ph <= p;
		r40 <= m && p != 2'd0 && !(p == 2'd2 && e);
		case (p)
			2'd0:    n <= {1'b0, 5'd0 - w};
			2'd1:    n <= m ? mf : {1'b0, off[4:0]};
			default: n <= e ? {1'b0, w} : m ? mb : {1'b0, 5'd0 - off[4:0]};
		endcase
	end
	always_comb begin
		y = ph == 2'd0 ? {a, 8'd0} : {b, tail};
		if (ph[1]) begin
			y = x;
			for (int i = 0; i < 32; i++) case (cond[2:0])
				3'd2:    y[i+8] = x[i+8] ^ top[i];
				3'd4:    y[i+8] = x[i+8] && !top[i];
				3'd6:    y[i+8] = x[i+8] || top[i];
				3'd7:    y[i+8] = top[i] ? ins[i] : x[i+8];
				default: ;
			endcase
		end
	end

	// leading zeros of the field, by nibbles
	logic [31:0] f;
	logic  [7:0] nz;
	logic  [7:0][1:0] np;
	logic  [4:0] pos;
	always_comb begin
		f   = (is_ins ? ins : x[39:8]) & top;
		pos = 5'd0;
		for (int k = 0; k < 8; k++) begin
			nz[k] = |f[31-4*k -: 4];
			np[k] = f[31-4*k] ? 2'd0 : f[30-4*k] ? 2'd1 : f[29-4*k] ? 2'd2 : 2'd3;
		end
		for (int k = 7; k >= 0; k--) if (nz[k]) pos = {3'(k), np[k]};
	end
	always_ff @(posedge clk) begin
		if (ph != 2'd3) x <= rotl(y, n, r40);
		if (ph == 2'd1) ins <= x[39:8];
		if (ph == 2'd2) begin
			neg  <= is_ins ? ins[31] : x[39];
			zero <= nz == 8'd0;
			lz   <= nz == 8'd0 ? {w == 5'd0, w} : {1'b0, pos};
		end
		if (ph == 2'd3 && !set && cond[3]) lo <= x[7:0];
	end
	always_comb begin
		if (set)                   res = cond[0] ? {24'd0, lo} : {{3{a[31]}}, a[31:3]};
		else if (cond[2:0] == 3'd5) res = off + {26'd0, lz};
		else for (int i = 0; i < 32; i++) res[i] = ext && !top[31-i] ? cond[1] && neg : x[i+8];
		fl = {neg, zero, 2'b00};
	end
endmodule
`default_nettype wire
