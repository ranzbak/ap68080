// SPDX-License-Identifier: GPL-2.0-only
// The ALU of a slot: arithmetic, logic, bit operations, condition codes; res = b OP a, flags {X,N,Z,V,C}.
// Function: ap68040_alu.sv, with its comments on undefined flags; tb/unit/tb_alu.sv compares the two.  Different here:
//   - the controls are registers (ap68080_alu_pkg.sv), so an operand goes straight into the adder
//   - Z of a sum comes from the operands, beside the adder: b + a + c = 0 if in every bit position the exclusive or of the
//     two is the or of the two in the position below
//   - CHK has no subtractor of its own: bound < Dn, with equal signs, is Dn - bound > 0
`default_nettype none
module ap68080_alu
	import ap68080_alu_pkg::*;
(
	input  wire actl_t       ac,
	input  wire logic  [3:0] cond,
	input  wire logic [31:0] a, b, ea,
	input  wire logic  [4:0] flags_in,
	output logic      [31:0] res,
	output logic       [4:0] flags_out,
	output logic             cc_true,            // cond, of flags_in
	output logic             trap                // CHK, TRAPcc
);
	wire logic [4:0] f = flags_in;
	always_comb begin
		logic t;
		case (cond[3:1])
			3'd0:    t = 1'b1;                       // T, F
			3'd1:    t = !f[0] && !f[2];             // HI, LS
			3'd2:    t = !f[0];                      // CC, CS
			3'd3:    t = !f[2];                      // NE, EQ
			3'd4:    t = !f[1];                      // VC, VS
			3'd5:    t = !f[3];                      // PL, MI
			3'd6:    t = f[3] == f[1];               // GE, LT
			default: t = !f[2] && f[3] == f[1];      // GT, LE
		endcase
		cc_true = t ^ cond[0];
	end
	function automatic logic pick(input logic b7, w15, l31, by, wd);
		pick = by ? b7 : wd ? w15 : l31;
	endfunction

	//----------------------------------------------------------------------
	// adder: l + (r ^ sub) + c.  Above the operand both are 0, so the bit above it is the carry, or the borrow
	//----------------------------------------------------------------------
	logic [31:0] l, r, e;
	logic [32:0] sum;
	logic        c, sum_c, sum_n, sum_z, sum_v;
	wire logic   an = pick(a[7], a[15], a[31], ac.by, ac.wd);
	wire logic   bn = pick(b[7], b[15], b[31], ac.by, ac.wd);
	always_comb begin
		logic [31:0] x, y, m;
		logic        ln, rn;
		m     = {{16{!ac.by && !ac.wd}}, {8{!ac.by}}, 8'hFF};
		l     = ac.bz ? 32'd0 : b & m;
		r     = (ac.bz ? b : a) & m;
		c     = ac.sub ^ (ac.ux && f[4]);
		sum   = {1'b0, l} + ({1'b0, r} ^ {33{ac.sub}}) + 33'(c);
		sum_c = pick(sum[8], sum[16], sum[32], ac.by, ac.wd);
		sum_n = pick(sum[7], sum[15], sum[31], ac.by, ac.wd);
		ln    = !ac.bz && bn;
		rn    = (ac.bz ? bn : an) ^ ac.sub;
		sum_v = ln == rn && sum_n != ln;
		x     = ac.bz ? 32'd0 : b;
		y     = (ac.bz ? b : a) ^ {32{ac.sub}};
		e     = x ^ y ^ {x[30:0] | y[30:0], c};
		sum_z = e[7:0] == 8'd0 && (ac.by || e[15:8] == 8'd0) && (ac.by || ac.wd || e[31:16] == 16'd0);
	end

	//----------------------------------------------------------------------
	// logic; the others
	//----------------------------------------------------------------------
	logic [31:0] lg, oth;
	logic        lg_n, lg_z, bs;
	always_comb begin
		logic  [4:0] n;
		logic [31:0] bm;
		logic [15:0] dn;
		for (int i = 0; i < 32; i++) lg[i] = ac.lf[{a[i], b[i]}];
		lg_n = pick(lg[7], lg[15], lg[31], ac.nb, ac.nw);
		lg_z = lg[7:0] == 8'd0 && !(ac.z1 && lg[15:8] != 8'd0) && !(ac.z2 && lg[31:16] != 16'd0);
		n    = {a[4:3] & {2{!ac.by}}, a[2:0]};       // the bit number, by the size of the operand
		bs   = b[n];
		bm   = 32'd1 << n;
		dn   = b[15:0] - 16'd1;
		for (int i = 0; i < 32; i++)
			oth[i] = (ac.sx && (ac.sx15 ? b[15] : b[7])) || (ac.swp && b[i ^ 16]) || (ac.ea && ea[i]) || (ac.dec && i < 16 && dn[i % 16]) ||
			         (ac.scc && cc_true) || (ac.tas && (b[i] || i == 7)) ||
			         (ac.bit_v && (bm[i] ? ac.bset || (!ac.bclr && !b[i]) : b[i]));
	end

	//----------------------------------------------------------------------
	// result and flags
	//----------------------------------------------------------------------
	always_comb begin
		logic [4:0] h;
		logic       gt, ct;
		for (int i = 0; i < 32; i++)
			case (ac.rs[i / 16 + (i / 8 > 0 ? 1 : 0)])
				R_SUM:   res[i] = sum[i];
				R_LOG:   res[i] = lg[i];
				R_OTH:   res[i] = oth[i];
				default: res[i] = b[i];
			endcase
		// CHK: b the value, a its bound
		gt   = an != bn ? an : !sum_n && !sum_z;
		ct   = bn || gt;
		trap = (ac.tcc && cc_true) || (ac.fchk && ct);
		for (int i = 0; i < 5; i++)
			h[i] = !ac.fccr ? f[i] : cond[1:0] == 2'd0 ? f[i] & a[i] : cond[1:0] == 2'd1 ? f[i] | a[i] : a[i] ^ (cond[1:0] == 2'd2 && f[i]);
		flags_out[4] = ac.xsum ? sum_c : h[4];
		flags_out[3] = ac.fsum ? sum_n : ac.flog ? lg_n : ac.fchk ? bn : h[3];
		flags_out[2] = ac.fsum ? sum_z && (!ac.ux || f[2]) : ac.flog ? lg_z : ac.fbit ? !bs : h[2];
		flags_out[1] = ac.fsum ? sum_v : !ac.flog && h[1];
		flags_out[0] = ac.fsum ? sum_c : ac.fchk ? (bn ? !an || gt : !an && gt) : !ac.flog && h[0];
	end
endmodule
`default_nettype wire
