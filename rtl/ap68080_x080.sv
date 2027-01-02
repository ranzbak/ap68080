// SPDX-License-Identifier: GPL-2.0-or-later
// The 68080's integer additions (doc/ISA.md 3.1): what the operation word and the word behind it say that tools/isa.py's table
// does not.  Combinational, between D1 and R (ap68080_decode.sv).
//
// E and B registers are in the wide file of the AMMX unit: number 8 to 31 is E0 to E23, 0 to 7 is B0 to B7 (the lower halves of
// D0 to D7, whose own are in the integer file).  An instruction that names one or two of them runs on temporaries instead, T4
// for the register x, T5 for y: `ren` says which of its register fields those are, `rd` which must be loaded before it runs,
// `wr` which are written back behind it (tools/ucode.py PRE_*, POST_*).
`default_nettype none
module ap68080_x080
	import ap68040_pkg::*, ap68040_upkg::*, ap68080_pkg::x80_t;
#(
	parameter int FPU_BANK = ap68080_pkg::FPU_BANK,
	parameter bit AMMX128  = ap68080_pkg::AMMX128
)(
	input  wire logic [15:0] op, x,
	input  wire logic        pre,                 // behind a BANK prefix ...
	input  wire logic  [3:0] bank,                // ... with these banks: AA the source's, BB the destination's or the only one's
	input  wire logic  [4:0] third,               // ... CCccc: not 0 names the destination of an FPU instruction, xor BBbbb
	output x80_t             q
);
	typedef enum logic [1:0] {F0, F1, FX, F2} field_t;        // op[2:0], op[11:9], x[14:12]; the second register of MOVE2
	always_comb begin
		logic       dn, an, imm, pcr, fop, ok, eay, l, w, clr, m2, mvx, mvh, out, frb, tob, iw;
		logic [1:0] ba, bb, sz, b1, b2;
		logic [2:0] dm;
		logic [3:0] r1, r2;
		q   = '0;
		ba  = pre ? bank[3:2] : 2'd0;
		bb  = pre ? bank[1:0] : 2'd0;
		dn  = op[5:3] == 3'd0;
		an  = op[5:3] == 3'd1;
		pcr = op[5:1] == 5'b11101;
		imm = op[5:0] == 6'h3C;
		sz  = op[7:6];
		dm  = op[8:6];
		l = sz == 2'd2; w = sz == 2'd1;
		fop = op_in_hw(x[6:0]) || x[6:0] == 7'h01 || x[6:0] == 7'h03;
		if (third != 5'd0 && x[5:3] == 3'b111) fop = 1'b0;             // FCMP, FTST: they write no register
		{ok, eay, clr, m2, mvx, mvh, out, frb, tob, iw} = '0;
		{b1, b2} = '0;
		r1 = x[15:12]; r2 = x[3:0];

		//------------------------------------------------------------------ BANK: the instructions of prm/integer-unit.md
		if (pre) case (op[15:12])
			4'h0:
				if (op[8]) begin                                  // BTST, BCLR, BSET Dn,<ea>
					ok = !an && !w; eay = 1'b1; q.wr[1] = sz != 2'd0;
					q.rd[0] = ba != 2'd0; q.x = {ba, op[11:9]}; q.ren[F1] = q.rd[0];
				end
				else begin
					ok = op[11:9] == 3'd4 ? !w : op[11:9] != 3'd7 && sz != 2'd3 && !imm;
					eay = 1'b1; q.wr[1] = op[11:9] == 3'd4 ? sz != 2'd0 : op[11:9] != 3'd6;
				end
			4'h1, 4'h2, 4'h3: ok = 1'b1;
			4'h4: case (op[11:8])
				4'h0, 4'h2, 4'h4, 4'h6, 4'hA: begin ok = sz != 2'd3; eay = 1'b1; q.wr[1] = op[11:8] != 4'hA; end
				4'h8:             begin ok = dn && sz != 2'd0; eay = 1'b1; q.wr[1] = 1'b1; end    // SWAP, EXT
				4'h9, 4'hB, 4'hD: begin ok = dn && sz == 2'd3; eay = 1'b1; q.wr[1] = 1'b1; end    // EXTB, EXTUB, EXTUW
				4'hC:             ok = op[7:4] == 4'hC;                                           // PERM
				default: ;
			endcase
			4'h5: begin                                               // Scc, DBcc
				ok = sz == 2'd3 && op[5:0] < 6'h3A; eay = 1'b1; q.wr[1] = 1'b1;
				if (an && bb != 2'd0) begin q.k = 1'b1; q.rt = UA_DBCC_E; q.wr[1] = 1'b0; end
			end
			4'h7: begin                                               // MOVEQ
				ok = !op[8]; q.wr[1] = bb != 2'd0; q.y = {bb, op[11:9]}; q.ren[F1] = q.wr[1]; q.rny[F1] = 1'b1;
			end
			4'hB: begin                                               // EOR Dn,<ea>
				ok = op[8] && sz != 2'd3 && !an; eay = 1'b1; q.wr[1] = 1'b1;
				q.rd[0] = ba != 2'd0; q.x = {ba, op[11:9]}; q.ren[F1] = q.rd[0];
			end
			4'hE: if (sz != 2'd3) begin                               // shifts of a register
				ok = 1'b1; q.rd[1] = bb != 2'd0; q.wr[1] = q.rd[1]; q.y = {bb, op[2:0]}; q.ren[F0] = q.rd[1]; q.rny[F0] = 1'b1;
				q.rd[0] = op[5] && ba != 2'd0; q.x = {ba, op[11:9]}; q.ren[F1] = q.rd[0];
			end
			else begin ok = op[11] && !op[8]; eay = 1'b1; q.wr[1] = op[10:9] != 2'd0; end        // BFTST, BFCHG, BFCLR, BFSET
			// FPU: what it does itself, without FMOVEM, control registers and packed numbers (doc/ISA.md 8.24)
			4'hF: if (FPU_BANK != 0 && op[11:6] == 6'b0010_00 && !an) case (x[15:13])
				3'b000:  ok = fop;
				3'b010:  ok = fop && x[11:10] != 2'b11 && !(dn && x[12:10] == 3'd2) && ba == 2'd0;
				3'b011:  ok = x[11:10] != 2'b11 && !(dn && x[12:10] == 3'd2) && !imm && !pcr && third == 5'd0 && (bb == 2'd0 || bb == ba);
				default: ;
			endcase
			default: ;
		endcase
		q.ill = pre && !ok;
		if (eay) begin                                            // the operand in op[5:0] is the register of bank BB
			if (bb != 2'd0 && (dn || (op[15:12] == 4'h5 && an))) begin
				q.rd[1] = 1'b1; q.y = {bb, op[2:0]}; q.ren[F0] = 1'b1; q.rny[F0] = 1'b1;
			end
			else begin
				q.wr[1] = 1'b0;
				if (bb != 2'd0 && !imm) q.ill = 1'b1;
			end
		end

		//------------------------------------------------------------------ MOVE with banks and B registers, MOVIW
		if (op[15:14] == 2'b00 && op[13:12] != 2'b00) begin
			frb = op[13:12] == 2'd1 && an;                        // MOVE.L Bn,<ea>
			tob = op[13:12] == 2'd1 && dm == 3'd1;                // MOVEA.L <ea>,Bn
			iw  = op[13:12] == 2'd3 && op[5:0] == 6'h3D;
			if (frb || (dn && ba != 2'd0)) begin
				q.rd[0] = 1'b1; q.x = {frb ? 2'd0 : ba, op[2:0]}; q.ren[F0] = 1'b1;
			end
			if (ba != 2'd0 && !dn && !imm && !iw) q.ill = 1'b1;
			if (tob || (dm == 3'd0 && bb != 2'd0)) begin
				q.rd[1] = !tob; q.wr[1] = 1'b1; q.y = {tob ? 2'd0 : bb, op[11:9]}; q.ren[F1] = 1'b1; q.rny[F1] = 1'b1;
			end
			if (bb != 2'd0 && dm != 3'd0) q.ill = 1'b1;
		end

		//------------------------------------------------------------------ other B register instructions
		if (!pre) begin
			if (op[15:12] == 4'h4 && dm == 3'd5) begin q.wr[1] = 1'b1; q.y = {2'd0, op[11:9]}; end        // LEA <ea>,Bn
			if ((op[15:12] == 4'h4 && op[8:3] == 6'b111_001) || (op[15:12] == 4'hC && op[8:3] == 6'b110_000)) begin
				q.rd[0] = 1'b1; q.x = {2'd0, op[2:0]}; q.ren[F0] = 1'b1;                                  // LEA (Bn),An; CMP.L Bn,Dn
			end
			if (op[15:12] == 4'h5 && op[7:3] == 5'b00001) begin                                           // ADDQ, SUBQ #,Bn
				q.rd[1] = 1'b1; q.wr[1] = 1'b1; q.y = {2'd0, op[2:0]}; q.ren[F0] = 1'b1; q.rny[F0] = 1'b1;
			end
		end

		//------------------------------------------------------------------ PERM #sel,a,b
		if (op[15:4] == 12'h4CC) begin
			q.rd[0] = ba != 2'd0; q.x = {ba, op[2:0]};    q.ren[F0] = q.rd[0];
			q.rd[1] = bb != 2'd0; q.y = {bb, x[14:12]};   q.ren[FX] = q.rd[1]; q.rny[FX] = 1'b1; q.wr[1] = q.rd[1];
		end

		//------------------------------------------------------------------ the MACL family: MULL with bit 5 of the second word
		if (op[15:6] == 10'b0100_1100_00) begin
			if (x[5]) begin
				q.k = 1'b1; q.rt = UA_MACL;
				q.ill = pre || x[15] || x[1] || x[11:10] == 2'd2 || x[3:2] == 2'd2 || (x[11:10] == 2'd1 && x[4] == x[0]) ||
				        (x[9:8] != 2'd0 && !dn);                          // (doc/ISA.md 8.2)
				q.rd[0] = x[9:8] != 2'd0; q.x = {x[9:8], op[2:0]};   q.ren[F0] = q.rd[0];
				q.rd[1] = x[7:6] != 2'd0; q.y = {x[7:6], x[14:12]};  q.ren[FX] = q.rd[1]; q.rny[FX] = 1'b1;
			end
			else if (an) q.ill = 1'b1;
		end

		//------------------------------------------------------------------ AMMX: a B register as base; the register that has LOADI's
		// or STOREI's number (doc/ISA.md 8.4: bn, dn with bit 0 alone; others trap)
		if (op[15:9] == 7'h7F && op[5:0] != 6'h3F) begin          // (3F: VPERM)
			q.ba = op[8] && op[5:3] != 3'd0 && op[5:3] != 3'd1 && op[5:3] != 3'd7;
			if (q.ba) begin
				q.rd[0] = 1'b1; q.x = {2'd0, op[2:0]}; q.wr[0] = op[5:3] == 3'd3 || op[5:3] == 3'd4;
			end
			q.ix = x[12] && x[7:0] == 8'h01;
			q.y  = q.ix ? {op[6], x[11:8]} : {op[7], x[15:12]};
			q.rd[1] = q.y[4:3] != 2'd0 && (q.ix || (x[8] && x[7:0] == 8'h04)); q.ren[FX] = q.rd[1]; q.rny[FX] = 1'b1;
			if (AMMX128 && x[7:1] == 7'h1F) begin                 // TEX, REX: Dm, and Dn, whose upper bits TEX keeps
				q.rd[0] = {op[7], x[15]} != 2'd0; q.x = {op[7], x[15:12]};
				q.rd[1] = {op[6], x[11]} != 2'd0; q.y = {op[6], x[11:8]};
				q.ren   = '0; q.rny = '0;
				q.ren[FX] = q.rd[0]; q.ren[F1] = q.rd[1]; q.rny[F1] = 1'b1;
				q.wr[1] = q.rd[1] && !x[0];
			end
		end

		//------------------------------------------------------------------ $0E00: MOVES with a reserved second word
		if (op[15:8] == 8'h0E && sz != 2'd3 && !pre) begin
			out = x[11];
			clr = (x & 16'hFCFF) == 16'h081E && !l;
			m2  = x[10] || x[5:0] == 6'h11;
			mvx = !x[10] && x[5:0] == 6'h10 && (l || w);
			mvh = !x[10] && x[5:0] == 6'h13 && w;
			if (!(clr || m2 || mvx || mvh)) q.ill = dn || an || pcr || imm;
			else begin
				q.user = 1'b1; q.noi = 1'b1; q.k = 1'b1;
				q.ill  = (out && (pcr || imm)) || ((clr || m2) && (dn || an || imm)) || ((clr || x[10] || !m2) && x[9:8] != 2'd0 && !dn);
				if (clr) q.rt = w ? UA_CLR16 : UA_CLR8;
				else if (m2) begin
					if (x[10]) begin b1 = x[7:6]; b2 = x[5:4]; end        // the format from core 12898 on; before: no banks
					else r2 = x[9:6];
					if ((r1[3] && (b1 != 2'd0 || sz == 2'd0)) || (r2[3] && (b2 != 2'd0 || sz == 2'd0))) q.ill = 1'b1;
					q.rd  = {b2 != 2'd0, b1 != 2'd0};
					q.x   = {b1, r1[2:0]}; q.ren[FX] = q.rd[0];
					q.y   = {b2, r2[2:0]}; q.ren[F2] = q.rd[1]; q.rny[F2] = 1'b1;
					q.wr  = q.rd & {2{!out}};
					q.m2  = 1'b1; q.r2 = r2;
					q.rt  = out ? UA_M2S : r1[3] ? (r2[3] ? UA_M2L_AA : UA_M2L_AD) : r2[3] ? UA_M2L_DA : UA_M2L_DD;
				end
				else begin
					if (r1[3] && x[7:6] != 2'd0) q.ill = 1'b1;
					q.rd  = {x[7:6] != 2'd0, x[9:8] != 2'd0};
					q.x   = {x[9:8], op[2:0]};  q.ren[F0] = q.rd[0];
					q.y   = {x[7:6], r1[2:0]};  q.ren[FX] = q.rd[1]; q.rny[FX] = 1'b1;
					q.wr  = q.rd & {!out, out};
					q.rt  = out ? (an ? UA_MX_SA : UA_MX_S) : mvh ? (r1[3] ? UA_MH_LA : UA_MH_L) : r1[3] ? UA_MX_LA : UA_MX_L;
					q.pm  = 1'b1;                                 // bytes 0 to 3: the source; 4 to 7: what the destination has
					q.sel = mvh ? (out ? {3'd4, 3'd5, 3'd0, 3'd1} : {3'd2, 3'd3, 3'd6, 3'd7}) :
					        l   ? {3'd3, 3'd2, 3'd1, 3'd0} : {3'd4, 3'd5, 3'd3, 3'd2};
				end
			end
		end

		//------------------------------------------------------------------ BANK: FPU registers 8 to 31
		if (FPU_BANK != 0 && pre) begin
			q.fb.p = 1'b1; q.fb.s = ba; q.fb.b = x[15:13] == 3'b011 ? ba : bb;
			if (third != 5'd0 && op[15:12] != 4'hF) q.ill = 1'b1;
		end
		if (FPU_BANK == 2) q.fb.d = {q.fb.b, x[9:7]} ^ (pre ? third : 5'd0);

		//------------------------------------------------------------------ a double in a data register: its upper half is in the wide file
		if (op[15:6] == 10'b1111_0010_00) q.x = {2'd0, op[2:0]};

		q.lin = op[15:3] == 13'b1111_0110_0011_0 && x[8];             // TOUCH with a full extension word (doc/ISA.md 8.19)
	end
endmodule
`default_nettype wire
