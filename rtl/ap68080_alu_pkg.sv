// SPDX-License-Identifier: GPL-2.0-or-later
// What the ALU (ap68080_alu.sv) has to do, decoded from operation and size in the clock before EX.
`default_nettype none
package ap68080_alu_pkg;
	import ap68040_pkg::*;
	localparam logic [1:0] R_B = 2'd0, R_SUM = 2'd1, R_LOG = 2'd2, R_OTH = 2'd3;
	typedef struct packed {
		logic        sub, bz, ux;            // adder: subtract; 0 - b instead of b - a; with X
		logic        by, wd;                 // size B, W
		logic  [3:0] lf;                     // logic: the result for {a, b} = 3, 2, 1, 0
		logic        nb, nw, z1, z2;         // its N: bit 7, 15, else 31; its Z: also of byte 1, of the upper half
		logic  [2:0][1:0] rs;                // result: upper half, byte 1, byte 0
		logic        xsum, fsum, flog, fbit, fchk, fccr;     // where the flags come from
		logic        tcc;                    // TRAPcc
		logic        sx, sx15, swp, bit_v, bset, bclr, tas, scc, ea;      // the other results
		logic        dec;                    // DBcc: the adder makes b - 1 (a = 0)
	} actl_t;

	function automatic actl_t alu_ctl(input logic [6:0] op, input logic [1:0] sz);
		logic [2:0] in;                      // the parts of a register that belong to the operand
		alu_ctl    = '0;
		in         = {sz != SZ_B && sz != SZ_W, sz != SZ_B, 1'b1};
		alu_ctl.by = sz == SZ_B;
		alu_ctl.wd = sz == SZ_W;
		alu_ctl.nb = sz == SZ_B;
		alu_ctl.nw = sz == SZ_W;
		{alu_ctl.z2, alu_ctl.z1} = in[2:1];
		alu_ctl.lf = 4'b1010;                // b
		case (op)
			OP_ADD, OP_SUB, OP_ADDX, OP_SUBX, OP_NEG, OP_NEGX, OP_CMP: begin
				alu_ctl.sub  = op != OP_ADD && op != OP_ADDX;
				alu_ctl.bz   = op == OP_NEG || op == OP_NEGX;
				alu_ctl.ux   = op == OP_ADDX || op == OP_SUBX || op == OP_NEGX;
				alu_ctl.fsum = 1'b1;
				alu_ctl.xsum = op != OP_CMP;
				for (int i = 0; i < 3; i++) alu_ctl.rs[i] = in[i] && op != OP_CMP ? R_SUM : R_B;
			end
			OP_MOV, OP_AND, OP_OR, OP_EOR, OP_NOT, OP_CLR: begin
				case (op)
					OP_MOV:  alu_ctl.lf = 4'b1100;
					OP_AND:  alu_ctl.lf = 4'b1000;
					OP_OR:   alu_ctl.lf = 4'b1110;
					OP_EOR:  alu_ctl.lf = 4'b0110;
					OP_NOT:  alu_ctl.lf = 4'b0101;
					default: alu_ctl.lf = 4'b0000;
				endcase
				alu_ctl.flog = 1'b1;
				for (int i = 0; i < 3; i++) alu_ctl.rs[i] = in[i] ? R_LOG : R_B;
			end
			OP_EXT, OP_EXTB, OP_TAS: begin   // N and Z of the part that is extended or tested
				alu_ctl.flog = 1'b1;
				alu_ctl.nb   = op != OP_EXT || sz == SZ_W;
				alu_ctl.nw   = !alu_ctl.nb;
				alu_ctl.z1   = alu_ctl.nw;
				alu_ctl.z2   = 1'b0;
				alu_ctl.sx   = op != OP_TAS;
				alu_ctl.sx15 = alu_ctl.nw;
				alu_ctl.tas  = op == OP_TAS;
				alu_ctl.rs   = op == OP_TAS ? {R_B, R_B, R_OTH} : op == OP_EXTB ? {R_OTH, R_OTH, R_B} : sz == SZ_W ? {R_B, R_OTH, R_B} : {R_OTH, R_B, R_B};
			end
			OP_SWAP: begin
				alu_ctl.flog = 1'b1;
				{alu_ctl.nb, alu_ctl.nw, alu_ctl.z1, alu_ctl.z2} = 4'b0111;
				alu_ctl.swp  = 1'b1;
				alu_ctl.rs   = {3{R_OTH}};
			end
			OP_BTST, OP_BCHG, OP_BCLR, OP_BSET: begin
				alu_ctl.fbit  = 1'b1;
				alu_ctl.bit_v = 1'b1;
				alu_ctl.bset  = op == OP_BSET;
				alu_ctl.bclr  = op == OP_BCLR;
				alu_ctl.rs    = op == OP_BTST ? {3{R_B}} : {3{R_OTH}};
			end
			OP_SCC:    begin alu_ctl.scc = 1'b1; alu_ctl.rs = {R_B, R_B, R_OTH}; end
			OP_EA:     begin alu_ctl.ea  = 1'b1; alu_ctl.rs = {3{R_OTH}}; end
			OP_DBCC:   begin alu_ctl.dec = 1'b1; alu_ctl.sub = 1'b1; alu_ctl.by = 1'b0; alu_ctl.wd = sz != SZ_L; alu_ctl.rs = {sz == SZ_L ? R_SUM : R_B, R_SUM, R_SUM}; end
			OP_TRAPCC: alu_ctl.tcc = 1'b1;
			OP_CHK:    begin alu_ctl.fchk = 1'b1; alu_ctl.sub = 1'b1; end
			OP_CCRLOG: alu_ctl.fccr = 1'b1;
			default: ;
		endcase
	endfunction

	// what issue lets into slot 1 (tools/ucode.py) has no bit operation, Scc, TAS, CHK, TRAPcc, no X and no change of the flags alone
	function automatic actl_t alu_slot1(input actl_t c);
		alu_slot1 = c;
		{alu_slot1.ux, alu_slot1.fbit, alu_slot1.fchk, alu_slot1.fccr, alu_slot1.tcc} = '0;
		{alu_slot1.bit_v, alu_slot1.bset, alu_slot1.bclr, alu_slot1.tas, alu_slot1.scc, alu_slot1.ea} = '0;
	endfunction
	// a condition, of the flags {N,Z,V,C}
	function automatic logic cc(input logic [3:0] cond, f);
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
		cc = t ^ cond[0];
	endfunction
endpackage
`default_nettype wire
