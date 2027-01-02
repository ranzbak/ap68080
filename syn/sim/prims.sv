// SPDX-License-Identifier: GPL-2.0-or-later
// The Artix-7 primitives of the core's netlist, small and two-state, for Verilator (syn/netlist_regress.sh).
// Written from UG953 and checked against Vivado's own models by syn/test/prims_test.sh.  What is not modelled stops the run
// ($fatal at time 0): no inverted clocks, ECC, cascades, two clocks.
//
// Power-up: registers and RAMs start at their INIT, as the device does after configuration.
// Block RAM: a read of the address that the other port writes in the same clock is not defined unless the writing port is
// READ_FIRST (UG473, "Conflict Avoidance"): such a read gives the complement of the old word here and says so.
`timescale 1ns/1ps
module GND(output G); assign G = 1'b0; endmodule
module VCC(output P); assign P = 1'b1; endmodule
module BUF(output O, input I); assign O = I; endmodule
module INV(output O, input I); assign O = ~I; endmodule
module LUT1 #(parameter [1:0] INIT = 0)(output O, input I0); assign O = INIT[I0]; endmodule
module LUT2 #(parameter [3:0] INIT = 0)(output O, input I0, I1); assign O = INIT[{I1, I0}]; endmodule
module LUT3 #(parameter [7:0] INIT = 0)(output O, input I0, I1, I2); assign O = INIT[{I2, I1, I0}]; endmodule
module LUT4 #(parameter [15:0] INIT = 0)(output O, input I0, I1, I2, I3); assign O = INIT[{I3, I2, I1, I0}]; endmodule
module LUT5 #(parameter [31:0] INIT = 0)(output O, input I0, I1, I2, I3, I4); assign O = INIT[{I4, I3, I2, I1, I0}]; endmodule
module LUT6 #(parameter [63:0] INIT = 0)(output O, input I0, I1, I2, I3, I4, I5); assign O = INIT[{I5, I4, I3, I2, I1, I0}]; endmodule
module LUT6_2 #(parameter [63:0] INIT = 0)(output O5, O6, input I0, I1, I2, I3, I4, I5);
	assign O5 = INIT[{1'b0, I4, I3, I2, I1, I0}];
	assign O6 = INIT[{I5, I4, I3, I2, I1, I0}];
endmodule
module MUXF7(output O, input I0, I1, S); assign O = S ? I1 : I0; endmodule
module MUXF8(output O, input I0, I1, S); assign O = S ? I1 : I0; endmodule
module CARRY4(output [3:0] CO, O, input CI, CYINIT, input [3:0] DI, S);
	wire c0 = CI | CYINIT;
	wire c1 = S[0] ? c0 : DI[0], c2 = S[1] ? c1 : DI[1], c3 = S[2] ? c2 : DI[2], c4 = S[3] ? c3 : DI[3];
	assign CO = {c4, c3, c2, c1};
	assign O  = S ^ {c3, c2, c1, c0};
endmodule
module FDRE #(parameter [0:0] INIT = 0, IS_C_INVERTED = 0, IS_D_INVERTED = 0, IS_R_INVERTED = 0)(output reg Q, input C, CE, D, R);
	initial begin Q = INIT; if (IS_C_INVERTED) $fatal(1, "FDRE: inverted clock"); end
	always @(posedge C) if (R ^ IS_R_INVERTED) Q <= 1'b0; else if (CE) Q <= D ^ IS_D_INVERTED;
endmodule
module FDSE #(parameter [0:0] INIT = 1, IS_C_INVERTED = 0, IS_D_INVERTED = 0, IS_S_INVERTED = 0)(output reg Q, input C, CE, D, S);
	initial begin Q = INIT; if (IS_C_INVERTED) $fatal(1, "FDSE: inverted clock"); end
	always @(posedge C) if (S ^ IS_S_INVERTED) Q <= 1'b1; else if (CE) Q <= D ^ IS_D_INVERTED;
endmodule
module SRL16E #(parameter [15:0] INIT = 0, parameter [0:0] IS_CLK_INVERTED = 0)(output Q, input A0, A1, A2, A3, CE, CLK, D);
	reg [15:0] r;
	initial begin r = INIT; if (IS_CLK_INVERTED) $fatal(1, "SRL16E: inverted clock"); end
	always @(posedge CLK) if (CE) r <= {r[14:0], D};
	assign Q = r[{A3, A2, A1, A0}];
endmodule

// LUT RAM: written at the clock, read at once
module RAM32M #(parameter [63:0] INIT_A = 0, INIT_B = 0, INIT_C = 0, INIT_D = 0, parameter [0:0] IS_WCLK_INVERTED = 0)(
	output [1:0] DOA, DOB, DOC, DOD, input [4:0] ADDRA, ADDRB, ADDRC, ADDRD, input [1:0] DIA, DIB, DIC, DID, input WCLK, WE);
	reg [63:0] a, b, c, d;
	initial begin a = INIT_A; b = INIT_B; c = INIT_C; d = INIT_D; if (IS_WCLK_INVERTED) $fatal(1, "RAM32M: inverted clock"); end
	always @(posedge WCLK) if (WE) begin a[{ADDRD, 1'b0} +: 2] <= DIA; b[{ADDRD, 1'b0} +: 2] <= DIB; c[{ADDRD, 1'b0} +: 2] <= DIC; d[{ADDRD, 1'b0} +: 2] <= DID; end
	assign DOA = a[{ADDRA, 1'b0} +: 2], DOB = b[{ADDRB, 1'b0} +: 2], DOC = c[{ADDRC, 1'b0} +: 2], DOD = d[{ADDRD, 1'b0} +: 2];
endmodule
module RAM64M #(parameter [63:0] INIT_A = 0, INIT_B = 0, INIT_C = 0, INIT_D = 0, parameter [0:0] IS_WCLK_INVERTED = 0)(
	output DOA, DOB, DOC, DOD, input [5:0] ADDRA, ADDRB, ADDRC, ADDRD, input DIA, DIB, DIC, DID, input WCLK, WE);
	reg [63:0] a, b, c, d;
	initial begin a = INIT_A; b = INIT_B; c = INIT_C; d = INIT_D; if (IS_WCLK_INVERTED) $fatal(1, "RAM64M: inverted clock"); end
	always @(posedge WCLK) if (WE) begin a[ADDRD] <= DIA; b[ADDRD] <= DIB; c[ADDRD] <= DIC; d[ADDRD] <= DID; end
	assign DOA = a[ADDRA], DOB = b[ADDRB], DOC = c[ADDRC], DOD = d[ADDRD];
endmodule
module RAM32X1D #(parameter [31:0] INIT = 0, parameter [0:0] IS_WCLK_INVERTED = 0)(
	output DPO, SPO, input A0, A1, A2, A3, A4, D, DPRA0, DPRA1, DPRA2, DPRA3, DPRA4, WCLK, WE);
	reg [31:0] m;
	initial begin m = INIT; if (IS_WCLK_INVERTED) $fatal(1, "RAM32X1D: inverted clock"); end
	always @(posedge WCLK) if (WE) m[{A4, A3, A2, A1, A0}] <= D;
	assign SPO = m[{A4, A3, A2, A1, A0}], DPO = m[{DPRA4, DPRA3, DPRA2, DPRA1, DPRA0}];
endmodule
module RAM64X1D #(parameter [63:0] INIT = 0, parameter [0:0] IS_WCLK_INVERTED = 0)(
	output DPO, SPO, input A0, A1, A2, A3, A4, A5, D, DPRA0, DPRA1, DPRA2, DPRA3, DPRA4, DPRA5, WCLK, WE);
	reg [63:0] m;
	initial begin m = INIT; if (IS_WCLK_INVERTED) $fatal(1, "RAM64X1D: inverted clock"); end
	always @(posedge WCLK) if (WE) m[{A5, A4, A3, A2, A1, A0}] <= D;
	assign SPO = m[{A5, A4, A3, A2, A1, A0}], DPO = m[{DPRA5, DPRA4, DPRA3, DPRA2, DPRA1, DPRA0}];
endmodule

module RAM32X1S #(parameter [31:0] INIT = 0, parameter [0:0] IS_WCLK_INVERTED = 0)(output O, input A0, A1, A2, A3, A4, D, WCLK, WE);
	reg [31:0] m;
	initial begin m = INIT; if (IS_WCLK_INVERTED) $fatal(1, "RAM32X1S: inverted clock"); end
	always @(posedge WCLK) if (WE) m[{A4, A3, A2, A1, A0}] <= D;
	assign O = m[{A4, A3, A2, A1, A0}];
endmodule
module RAM64X1S #(parameter [63:0] INIT = 0, parameter [0:0] IS_WCLK_INVERTED = 0)(output O, input A0, A1, A2, A3, A4, A5, D, WCLK, WE);
	reg [63:0] m;
	initial begin m = INIT; if (IS_WCLK_INVERTED) $fatal(1, "RAM64X1S: inverted clock"); end
	always @(posedge WCLK) if (WE) m[{A5, A4, A3, A2, A1, A0}] <= D;
	assign O = m[{A5, A4, A3, A2, A1, A0}];
endmodule
module RAM128X1D #(parameter [127:0] INIT = 0, parameter [0:0] IS_WCLK_INVERTED = 0)(output DPO, SPO, input [6:0] A, DPRA, input D, WCLK, WE);
	reg [127:0] m;
	initial begin m = INIT; if (IS_WCLK_INVERTED) $fatal(1, "RAM128X1D: inverted clock"); end
	always @(posedge WCLK) if (WE) m[A] <= D;
	assign SPO = m[A], DPO = m[DPRA];
endmodule

// Block RAM: 2**BA data bits in words of 32, with 4 parity bits each.  Ports are low aligned; SDP: one port of twice the width, read by A, written by B
module prims_bram #(
	parameter int BA = 15, RA = 0, RB = 0, WA = 0, WB = 0, REGA = 0, REGB = 0, parameter bit SDP = 0, RFA = 0, RFB = 0, NCA = 0, NCB = 0, CLKB = 1,
	parameter [(1 << BA) - 1:0] INIT = 0, parameter [(1 << (BA - 3)) - 1:0] INITP = 0
)(
	input clka, clkb, ena, enb, rcea, rceb, input [BA-1:0] aa, ab, input [3:0] wea, input [7:0] web,
	input [35:0] dia, dib, output [35:0] doa, dob
);
	localparam int N = 1 << (BA - 5);
	localparam bit W72 = BA == 15;                      // SDP: 72 bits in RAMB36E1, 36 in RAMB18E1
	reg [35:0] m [0:N-1];
	reg [35:0] la, lb, qa, qb;
	int clash = 0;                                      // reads of what the other port writes, see the head of the file
	initial begin
		for (int i = 0; i < N; i++) m[i] = {INITP[4*i +: 4], INIT[32*i +: 32]};
		la = 0; lb = 0; qa = 0; qb = 0;
		if (SDP && (NCA || NCB)) $fatal(1, "block RAM: SDP with NO_CHANGE is not modelled");
		if (SDP && (W72 ? RA != 72 || WB != 72 : RA != 36 || WB != 36)) $fatal(1, "block RAM: SDP with these widths is not modelled");
	end
	function automatic [35:0] rd(input int w, input [35:0] v, input [4:0] a);
		case (w)
			36: rd = v;
			18: rd = {2'b0, v[32 + 2*a[4] +: 2], 16'b0, v[16*a[4] +: 16]};
			9:  rd = {3'b0, v[32 + a[4:3]], 24'b0, v[8*a[4:3] +: 8]};
			4:  rd = {32'b0, v[4*a[4:2] +: 4]};
			2:  rd = {34'b0, v[2*a[4:1] +: 2]};
			1:  rd = {35'b0, v[a]};
			default: rd = '0;
		endcase
	endfunction
	function automatic [35:0] mask(input int w, input [3:0] we, input [4:0] a);     // the bits a write changes, or a read (we = 15) sees
		logic [3:0] b;
		mask = '0;
		b = w == 36 ? we : w == 18 ? 4'(we[1:0]) << (2*a[4]) : w == 9 ? 4'(we[0]) << a[4:3] : 4'd0;
		for (int i = 0; i < 4; i++) if (b[i]) begin mask[8*i +: 8] = '1; mask[32 + i] = 1'b1; end
		if (we[0]) case (w)
			4: mask[4*a[4:2] +: 4] = '1;
			2: mask[2*a[4:1] +: 2] = '1;
			1: mask[a] = 1'b1;
			default: ;
		endcase
	endfunction
	function automatic [35:0] put(input int w, input [35:0] d);     // the write data on every place it can go to
		case (w)
			36: put = d;
			18: put = {{2{d[33:32]}}, {2{d[15:0]}}};
			9:  put = {{4{d[32]}}, {4{d[7:0]}}};
			4:  put = {4'b0, {8{d[3:0]}}};
			2:  put = {4'b0, {16{d[1:0]}}};
			default: put = {4'b0, {32{d[0]}}};
		endcase
	endfunction
	generate if (SDP) begin : g_sdp
		localparam int K = BA - (W72 ? 6 : 5);          // address bits
		wire [K-1:0] ra = aa[BA-1 -: K], wa = ab[BA-1 -: K];
		wire hit = ena && enb && web != 0 && ra == wa && !RFB;
		always @(posedge clka) begin
			if (hit) begin clash <= clash + 1; $display("BLOCK RAM CLASH %m: a read and a write of one address (%h)", ra); end
			if (W72) begin
				if (enb) for (int i = 0; i < 4; i++) begin
					if (web[i])     begin m[{wa, 1'b0}][8*i +: 8] <= dia[8*i +: 8]; m[{wa, 1'b0}][32 + i] <= dia[32 + i]; end
					if (web[4 + i]) begin m[{wa, 1'b1}][8*i +: 8] <= dib[8*i +: 8]; m[{wa, 1'b1}][32 + i] <= dib[32 + i]; end
				end
				if (ena) begin la <= m[{ra, 1'b0}] ^ {36{hit}}; lb <= m[{ra, 1'b1}] ^ {36{hit}}; end
			end
			else begin
				if (enb) for (int i = 0; i < 4; i++) if (web[i]) begin
					m[BA'(wa)][8*i +: 8] <= i < 2 ? dia[8*(i & 1) +: 8] : dib[8*(i & 1) +: 8];
					m[BA'(wa)][32 + i]   <= i < 2 ? dia[32 + (i & 1)] : dib[32 + (i & 1)];
				end
				if (ena) begin
					la <= {2'b0, m[BA'(ra)][33:32], 16'b0, m[BA'(ra)][15:0]}  ^ {2'b0, {2{hit}}, 16'b0, {16{hit}}};
					lb <= {2'b0, m[BA'(ra)][35:34], 16'b0, m[BA'(ra)][31:16]} ^ {2'b0, {2{hit}}, 16'b0, {16{hit}}};
				end
			end
			if (rcea) qa <= la;
			if (rceb) qb <= lb;
		end
	end
	else begin : g_tdp
		wire [35:0] ma = ena ? mask(WA, wea, aa[4:0]) : '0, mb = CLKB && enb ? mask(WB, web[3:0], ab[4:0]) : '0;
		wire same = aa[BA-1:5] == ab[BA-1:5];
		// what each port reads and the other one writes (READ_FIRST: the old word comes out)
		wire [35:0] ca = same && !RFB ? mb & mask(RA, 4'hF, aa[4:0]) : '0, cb = same && !RFA ? ma & mask(RB, 4'hF, ab[4:0]) : '0;
		wire [35:0] oa = m[aa[BA-1:5]], ob = m[ab[BA-1:5]], xa = put(WA, dia), xb = put(WB, dib);
		always @(posedge clka) begin
			if ((ena && ca != 0) || (CLKB && enb && cb != 0) || (same && (ma & mb) != 0)) begin
				clash <= clash + 1; $display("BLOCK RAM CLASH %m: one address (%h) at both ports", aa);
			end
			if (ma != 0) m[aa[BA-1:5]] <= (oa & ~ma) | (xa & ma);
			if (mb != 0) m[ab[BA-1:5]] <= ((same ? (oa & ~ma) | (xa & ma) : ob) & ~mb) | (xb & mb);
			if (ena && !(NCA && ma != 0)) la <= rd(RA, RFA ? oa ^ ca : ((oa ^ ca) & ~ma) | (xa & ma), aa[4:0]);
			if (enb && CLKB && !(NCB && mb != 0)) lb <= rd(RB, RFB ? ob ^ cb : ((ob ^ cb) & ~mb) | (xb & mb), ab[4:0]);
			if (rcea) qa <= la;
			if (rceb) qb <= lb;
		end
	end endgenerate
	assign doa = REGA != 0 ? qa : la, dob = REGB != 0 ? qb : lb;
endmodule

module RAMB36E1 #(
	parameter [255:0] INIT_00 = 0, INIT_01 = 0, INIT_02 = 0, INIT_03 = 0, INIT_04 = 0, INIT_05 = 0, INIT_06 = 0, INIT_07 = 0,
	parameter [255:0] INIT_08 = 0, INIT_09 = 0, INIT_0A = 0, INIT_0B = 0, INIT_0C = 0, INIT_0D = 0, INIT_0E = 0, INIT_0F = 0,
	parameter [255:0] INIT_10 = 0, INIT_11 = 0, INIT_12 = 0, INIT_13 = 0, INIT_14 = 0, INIT_15 = 0, INIT_16 = 0, INIT_17 = 0,
	parameter [255:0] INIT_18 = 0, INIT_19 = 0, INIT_1A = 0, INIT_1B = 0, INIT_1C = 0, INIT_1D = 0, INIT_1E = 0, INIT_1F = 0,
	parameter [255:0] INIT_20 = 0, INIT_21 = 0, INIT_22 = 0, INIT_23 = 0, INIT_24 = 0, INIT_25 = 0, INIT_26 = 0, INIT_27 = 0,
	parameter [255:0] INIT_28 = 0, INIT_29 = 0, INIT_2A = 0, INIT_2B = 0, INIT_2C = 0, INIT_2D = 0, INIT_2E = 0, INIT_2F = 0,
	parameter [255:0] INIT_30 = 0, INIT_31 = 0, INIT_32 = 0, INIT_33 = 0, INIT_34 = 0, INIT_35 = 0, INIT_36 = 0, INIT_37 = 0,
	parameter [255:0] INIT_38 = 0, INIT_39 = 0, INIT_3A = 0, INIT_3B = 0, INIT_3C = 0, INIT_3D = 0, INIT_3E = 0, INIT_3F = 0,
	parameter [255:0] INIT_40 = 0, INIT_41 = 0, INIT_42 = 0, INIT_43 = 0, INIT_44 = 0, INIT_45 = 0, INIT_46 = 0, INIT_47 = 0,
	parameter [255:0] INIT_48 = 0, INIT_49 = 0, INIT_4A = 0, INIT_4B = 0, INIT_4C = 0, INIT_4D = 0, INIT_4E = 0, INIT_4F = 0,
	parameter [255:0] INIT_50 = 0, INIT_51 = 0, INIT_52 = 0, INIT_53 = 0, INIT_54 = 0, INIT_55 = 0, INIT_56 = 0, INIT_57 = 0,
	parameter [255:0] INIT_58 = 0, INIT_59 = 0, INIT_5A = 0, INIT_5B = 0, INIT_5C = 0, INIT_5D = 0, INIT_5E = 0, INIT_5F = 0,
	parameter [255:0] INIT_60 = 0, INIT_61 = 0, INIT_62 = 0, INIT_63 = 0, INIT_64 = 0, INIT_65 = 0, INIT_66 = 0, INIT_67 = 0,
	parameter [255:0] INIT_68 = 0, INIT_69 = 0, INIT_6A = 0, INIT_6B = 0, INIT_6C = 0, INIT_6D = 0, INIT_6E = 0, INIT_6F = 0,
	parameter [255:0] INIT_70 = 0, INIT_71 = 0, INIT_72 = 0, INIT_73 = 0, INIT_74 = 0, INIT_75 = 0, INIT_76 = 0, INIT_77 = 0,
	parameter [255:0] INIT_78 = 0, INIT_79 = 0, INIT_7A = 0, INIT_7B = 0, INIT_7C = 0, INIT_7D = 0, INIT_7E = 0, INIT_7F = 0,
	parameter [255:0] INITP_00 = 0, INITP_01 = 0, INITP_02 = 0, INITP_03 = 0, INITP_04 = 0, INITP_05 = 0, INITP_06 = 0, INITP_07 = 0,
	parameter [255:0] INITP_08 = 0, INITP_09 = 0, INITP_0A = 0, INITP_0B = 0, INITP_0C = 0, INITP_0D = 0, INITP_0E = 0, INITP_0F = 0,
	parameter integer DOA_REG = 0, DOB_REG = 0, READ_WIDTH_A = 0, READ_WIDTH_B = 0, WRITE_WIDTH_A = 0, WRITE_WIDTH_B = 0,
	parameter [35:0] INIT_A = 0, INIT_B = 0, SRVAL_A = 0, SRVAL_B = 0,
	parameter RAM_MODE = "TDP", WRITE_MODE_A = "WRITE_FIRST", WRITE_MODE_B = "WRITE_FIRST", EN_ECC_READ = "FALSE", EN_ECC_WRITE = "FALSE", RAM_EXTENSION_A = "NONE", RAM_EXTENSION_B = "NONE",
	parameter INIT_FILE = "NONE", RDADDR_COLLISION_HWCONFIG = "", RSTREG_PRIORITY_A = "", RSTREG_PRIORITY_B = "", SIM_COLLISION_CHECK = "", SIM_DEVICE = "",
	parameter [0:0] IS_CLKARDCLK_INVERTED = 0, IS_CLKBWRCLK_INVERTED = 0, IS_ENARDEN_INVERTED = 0, IS_ENBWREN_INVERTED = 0,
	parameter [0:0] IS_RSTRAMARSTRAM_INVERTED = 0, IS_RSTRAMB_INVERTED = 0, IS_RSTREGARSTREG_INVERTED = 0, IS_RSTREGB_INVERTED = 0
)(
	output CASCADEOUTA, CASCADEOUTB, DBITERR, SBITERR, output [7:0] ECCPARITY, output [8:0] RDADDRECC,
	input CASCADEINA, CASCADEINB, INJECTDBITERR, INJECTSBITERR,
	output [31:0] DOADO, DOBDO, output [3:0] DOPADOP, DOPBDOP, input [31:0] DIADI, DIBDI, input [3:0] DIPADIP, DIPBDIP,
	input [15:0] ADDRARDADDR, ADDRBWRADDR, input CLKARDCLK, CLKBWRCLK, ENARDEN, ENBWREN, REGCEAREGCE, REGCEB,
	input RSTRAMARSTRAM, RSTRAMB, RSTREGARSTREG, RSTREGB, input [3:0] WEA, input [7:0] WEBWE
);
	localparam bit SDP = RAM_MODE == "SDP", RFA = WRITE_MODE_A == "READ_FIRST", RFB = WRITE_MODE_B == "READ_FIRST",
	               NCA = WRITE_MODE_A == "NO_CHANGE", NCB = WRITE_MODE_B == "NO_CHANGE";    // the port's output stands still while it writes
	initial if ((!RFA && !NCA && WRITE_MODE_A != "WRITE_FIRST") || (!RFB && !NCB && WRITE_MODE_B != "WRITE_FIRST") || INIT_A != 0 || INIT_B != 0 || INIT_FILE != "NONE" ||
	            EN_ECC_READ != "FALSE" || EN_ECC_WRITE != "FALSE" || RAM_EXTENSION_A != "NONE" || RAM_EXTENSION_B != "NONE" ||
	            {IS_CLKARDCLK_INVERTED, IS_CLKBWRCLK_INVERTED, IS_ENARDEN_INVERTED, IS_ENBWREN_INVERTED, IS_RSTRAMARSTRAM_INVERTED, IS_RSTRAMB_INVERTED,
	             IS_RSTREGARSTREG_INVERTED, IS_RSTREGB_INVERTED} != 0) $fatal(1, "RAMB36E1: an option that is not modelled (%m)");
	always @(posedge CLKARDCLK) if (RSTRAMARSTRAM || RSTRAMB || RSTREGARSTREG || RSTREGB) $fatal(1, "RAMB36E1: a reset, not modelled (%m)");
	wire [35:0] a, b;
	prims_bram #(.BA(15), .RA(READ_WIDTH_A), .RB(READ_WIDTH_B), .WA(WRITE_WIDTH_A), .WB(WRITE_WIDTH_B), .REGA(DOA_REG), .REGB(DOB_REG),
		.SDP(SDP), .RFA(RFA), .RFB(RFB), .NCA(NCA), .NCB(NCB), .CLKB(SDP || READ_WIDTH_B != 0 || WRITE_WIDTH_B != 0), .INIT({INIT_7F, INIT_7E, INIT_7D, INIT_7C, INIT_7B, INIT_7A, INIT_79, INIT_78, INIT_77, INIT_76, INIT_75, INIT_74, INIT_73, INIT_72, INIT_71, INIT_70,
		INIT_6F, INIT_6E, INIT_6D, INIT_6C, INIT_6B, INIT_6A, INIT_69, INIT_68, INIT_67, INIT_66, INIT_65, INIT_64, INIT_63, INIT_62, INIT_61, INIT_60,
		INIT_5F, INIT_5E, INIT_5D, INIT_5C, INIT_5B, INIT_5A, INIT_59, INIT_58, INIT_57, INIT_56, INIT_55, INIT_54, INIT_53, INIT_52, INIT_51, INIT_50,
		INIT_4F, INIT_4E, INIT_4D, INIT_4C, INIT_4B, INIT_4A, INIT_49, INIT_48, INIT_47, INIT_46, INIT_45, INIT_44, INIT_43, INIT_42, INIT_41, INIT_40,
		INIT_3F, INIT_3E, INIT_3D, INIT_3C, INIT_3B, INIT_3A, INIT_39, INIT_38, INIT_37, INIT_36, INIT_35, INIT_34, INIT_33, INIT_32, INIT_31, INIT_30,
		INIT_2F, INIT_2E, INIT_2D, INIT_2C, INIT_2B, INIT_2A, INIT_29, INIT_28, INIT_27, INIT_26, INIT_25, INIT_24, INIT_23, INIT_22, INIT_21, INIT_20,
		INIT_1F, INIT_1E, INIT_1D, INIT_1C, INIT_1B, INIT_1A, INIT_19, INIT_18, INIT_17, INIT_16, INIT_15, INIT_14, INIT_13, INIT_12, INIT_11, INIT_10,
		INIT_0F, INIT_0E, INIT_0D, INIT_0C, INIT_0B, INIT_0A, INIT_09, INIT_08, INIT_07, INIT_06, INIT_05, INIT_04, INIT_03, INIT_02, INIT_01, INIT_00}),
		.INITP({INITP_0F, INITP_0E, INITP_0D, INITP_0C, INITP_0B, INITP_0A, INITP_09, INITP_08, INITP_07, INITP_06, INITP_05, INITP_04, INITP_03, INITP_02, INITP_01, INITP_00})) ram (
		.clka(CLKARDCLK), .clkb(CLKBWRCLK), .ena(ENARDEN), .enb(ENBWREN), .rcea(REGCEAREGCE), .rceb(SDP ? REGCEAREGCE : REGCEB),
		.aa(ADDRARDADDR[14:0]), .ab(ADDRBWRADDR[14:0]), .wea(WEA), .web(WEBWE),
		.dia({DIPADIP, DIADI}), .dib({DIPBDIP, DIBDI}), .doa(a), .dob(b));
	assign DOADO = a[31:0], DOBDO = b[31:0], DOPADOP = a[35:32], DOPBDOP = b[35:32];
	assign {CASCADEOUTA, CASCADEOUTB, DBITERR, SBITERR, ECCPARITY, RDADDRECC} = '0;
endmodule

module RAMB18E1 #(
	parameter [255:0] INIT_00 = 0, INIT_01 = 0, INIT_02 = 0, INIT_03 = 0, INIT_04 = 0, INIT_05 = 0, INIT_06 = 0, INIT_07 = 0,
	parameter [255:0] INIT_08 = 0, INIT_09 = 0, INIT_0A = 0, INIT_0B = 0, INIT_0C = 0, INIT_0D = 0, INIT_0E = 0, INIT_0F = 0,
	parameter [255:0] INIT_10 = 0, INIT_11 = 0, INIT_12 = 0, INIT_13 = 0, INIT_14 = 0, INIT_15 = 0, INIT_16 = 0, INIT_17 = 0,
	parameter [255:0] INIT_18 = 0, INIT_19 = 0, INIT_1A = 0, INIT_1B = 0, INIT_1C = 0, INIT_1D = 0, INIT_1E = 0, INIT_1F = 0,
	parameter [255:0] INIT_20 = 0, INIT_21 = 0, INIT_22 = 0, INIT_23 = 0, INIT_24 = 0, INIT_25 = 0, INIT_26 = 0, INIT_27 = 0,
	parameter [255:0] INIT_28 = 0, INIT_29 = 0, INIT_2A = 0, INIT_2B = 0, INIT_2C = 0, INIT_2D = 0, INIT_2E = 0, INIT_2F = 0,
	parameter [255:0] INIT_30 = 0, INIT_31 = 0, INIT_32 = 0, INIT_33 = 0, INIT_34 = 0, INIT_35 = 0, INIT_36 = 0, INIT_37 = 0,
	parameter [255:0] INIT_38 = 0, INIT_39 = 0, INIT_3A = 0, INIT_3B = 0, INIT_3C = 0, INIT_3D = 0, INIT_3E = 0, INIT_3F = 0,
	parameter [255:0] INITP_00 = 0, INITP_01 = 0, INITP_02 = 0, INITP_03 = 0, INITP_04 = 0, INITP_05 = 0, INITP_06 = 0, INITP_07 = 0,
	parameter integer DOA_REG = 0, DOB_REG = 0, READ_WIDTH_A = 0, READ_WIDTH_B = 0, WRITE_WIDTH_A = 0, WRITE_WIDTH_B = 0,
	parameter [17:0] INIT_A = 0, INIT_B = 0, SRVAL_A = 0, SRVAL_B = 0,
	parameter RAM_MODE = "TDP", WRITE_MODE_A = "WRITE_FIRST", WRITE_MODE_B = "WRITE_FIRST", 
	parameter INIT_FILE = "NONE", RDADDR_COLLISION_HWCONFIG = "", RSTREG_PRIORITY_A = "", RSTREG_PRIORITY_B = "", SIM_COLLISION_CHECK = "", SIM_DEVICE = "",
	parameter [0:0] IS_CLKARDCLK_INVERTED = 0, IS_CLKBWRCLK_INVERTED = 0, IS_ENARDEN_INVERTED = 0, IS_ENBWREN_INVERTED = 0,
	parameter [0:0] IS_RSTRAMARSTRAM_INVERTED = 0, IS_RSTRAMB_INVERTED = 0, IS_RSTREGARSTREG_INVERTED = 0, IS_RSTREGB_INVERTED = 0
)(
	output [15:0] DOADO, DOBDO, output [1:0] DOPADOP, DOPBDOP, input [15:0] DIADI, DIBDI, input [1:0] DIPADIP, DIPBDIP,
	input [13:0] ADDRARDADDR, ADDRBWRADDR, input CLKARDCLK, CLKBWRCLK, ENARDEN, ENBWREN, REGCEAREGCE, REGCEB,
	input RSTRAMARSTRAM, RSTRAMB, RSTREGARSTREG, RSTREGB, input [1:0] WEA, input [3:0] WEBWE
);
	localparam bit SDP = RAM_MODE == "SDP", RFA = WRITE_MODE_A == "READ_FIRST", RFB = WRITE_MODE_B == "READ_FIRST",
	               NCA = WRITE_MODE_A == "NO_CHANGE", NCB = WRITE_MODE_B == "NO_CHANGE";    // the port's output stands still while it writes
	initial if ((!RFA && !NCA && WRITE_MODE_A != "WRITE_FIRST") || (!RFB && !NCB && WRITE_MODE_B != "WRITE_FIRST") || INIT_A != 0 || INIT_B != 0 || INIT_FILE != "NONE" ||
	            
	            {IS_CLKARDCLK_INVERTED, IS_CLKBWRCLK_INVERTED, IS_ENARDEN_INVERTED, IS_ENBWREN_INVERTED, IS_RSTRAMARSTRAM_INVERTED, IS_RSTRAMB_INVERTED,
	             IS_RSTREGARSTREG_INVERTED, IS_RSTREGB_INVERTED} != 0) $fatal(1, "RAMB18E1: an option that is not modelled (%m)");
	always @(posedge CLKARDCLK) if (RSTRAMARSTRAM || RSTRAMB || RSTREGARSTREG || RSTREGB) $fatal(1, "RAMB18E1: a reset, not modelled (%m)");
	wire [35:0] a, b;
	prims_bram #(.BA(14), .RA(READ_WIDTH_A), .RB(READ_WIDTH_B), .WA(WRITE_WIDTH_A), .WB(WRITE_WIDTH_B), .REGA(DOA_REG), .REGB(DOB_REG),
		.SDP(SDP), .RFA(RFA), .RFB(RFB), .NCA(NCA), .NCB(NCB), .CLKB(SDP || READ_WIDTH_B != 0 || WRITE_WIDTH_B != 0), .INIT({INIT_3F, INIT_3E, INIT_3D, INIT_3C, INIT_3B, INIT_3A, INIT_39, INIT_38, INIT_37, INIT_36, INIT_35, INIT_34, INIT_33, INIT_32, INIT_31, INIT_30,
		INIT_2F, INIT_2E, INIT_2D, INIT_2C, INIT_2B, INIT_2A, INIT_29, INIT_28, INIT_27, INIT_26, INIT_25, INIT_24, INIT_23, INIT_22, INIT_21, INIT_20,
		INIT_1F, INIT_1E, INIT_1D, INIT_1C, INIT_1B, INIT_1A, INIT_19, INIT_18, INIT_17, INIT_16, INIT_15, INIT_14, INIT_13, INIT_12, INIT_11, INIT_10,
		INIT_0F, INIT_0E, INIT_0D, INIT_0C, INIT_0B, INIT_0A, INIT_09, INIT_08, INIT_07, INIT_06, INIT_05, INIT_04, INIT_03, INIT_02, INIT_01, INIT_00}),
		.INITP({INITP_07, INITP_06, INITP_05, INITP_04, INITP_03, INITP_02, INITP_01, INITP_00})) ram (
		.clka(CLKARDCLK), .clkb(CLKBWRCLK), .ena(ENARDEN), .enb(ENBWREN), .rcea(REGCEAREGCE), .rceb(SDP ? REGCEAREGCE : REGCEB),
		.aa(ADDRARDADDR[13:0]), .ab(ADDRBWRADDR[13:0]), .wea({2'b0, WEA}), .web({4'b0, WEBWE}),
		.dia({2'b0, DIPADIP, 16'b0, DIADI}), .dib({2'b0, DIPBDIP, 16'b0, DIBDI}), .doa(a), .dob(b));
	assign DOADO = a[15:0], DOBDO = b[15:0], DOPADOP = a[33:32], DOPBDOP = b[33:32];
endmodule

// DSP48E1 as a multiplier: P = A * B + (0 | PCIN | PCIN >> 17 | C), one optional register at A, B, C, M and P
module DSP48E1 #(
	parameter integer ACASCREG = 1, ADREG = 1, ALUMODEREG = 1, AREG = 1, BCASCREG = 1, BREG = 1, CARRYINREG = 1, CARRYINSELREG = 1, CREG = 1,
	parameter integer DREG = 1, INMODEREG = 1, MREG = 1, OPMODEREG = 1, PREG = 1,
	parameter AUTORESET_PATDET = "NO_RESET", A_INPUT = "DIRECT", B_INPUT = "DIRECT", SEL_MASK = "MASK", SEL_PATTERN = "PATTERN",
	parameter USE_DPORT = "FALSE", USE_MULT = "MULTIPLY", USE_PATTERN_DETECT = "NO_PATDET", USE_SIMD = "ONE48",
	parameter [47:0] MASK = 48'h3FFFFFFFFFFF, PATTERN = 0,
	parameter [3:0] IS_ALUMODE_INVERTED = 0, parameter [0:0] IS_CARRYIN_INVERTED = 0, IS_CLK_INVERTED = 0, parameter [4:0] IS_INMODE_INVERTED = 0,
	parameter [6:0] IS_OPMODE_INVERTED = 0
)(
	output [29:0] ACOUT, output [17:0] BCOUT, output CARRYCASCOUT, MULTSIGNOUT, OVERFLOW, UNDERFLOW, PATTERNBDETECT, PATTERNDETECT,
	output [3:0] CARRYOUT, output [47:0] P, PCOUT, input [29:0] A, ACIN, input [17:0] B, BCIN, input [47:0] C, PCIN, input [24:0] D,
	input [3:0] ALUMODE, input [2:0] CARRYINSEL, input [4:0] INMODE, input [6:0] OPMODE, input CARRYCASCIN, CARRYIN, MULTSIGNIN, CLK,
	input CEA1, CEA2, CEAD, CEALUMODE, CEB1, CEB2, CEC, CECARRYIN, CECTRL, CED, CEINMODE, CEM, CEP,
	input RSTA, RSTALLCARRYIN, RSTALUMODE, RSTB, RSTC, RSTCTRL, RSTD, RSTINMODE, RSTM, RSTP
);
	reg [29:0] ar = 0; reg [17:0] br = 0; reg [47:0] cr = 0, pr = 0; reg signed [42:0] mr = 0;
	wire [29:0] ai = A_INPUT == "CASCADE" ? ACIN : A;
	wire [17:0] bi = B_INPUT == "CASCADE" ? BCIN : B;
	wire [29:0] af = AREG != 0 ? ar : ai;
	wire signed [24:0] a = af[24:0];
	wire signed [17:0] b = BREG != 0 ? br : bi;
	wire signed [42:0] mi = a * b;
	wire [47:0] m = 48'(MREG != 0 ? mr : mi);
	wire [47:0] z = OPMODE[6:4] == 3'b001 ? PCIN : OPMODE[6:4] == 3'b101 ? {{17{PCIN[47]}}, PCIN[47:17]} :
	                OPMODE[6:4] == 3'b011 ? (CREG != 0 ? cr : C) : 48'd0;
	// X and Y together (UG479 tables 2-7 and 2-8): the product, or A:B with Y = 0 or C.  ALUMODE 0011 is Z - (X + Y)
	wire [47:0] xy = OPMODE[3:0] == 4'b0101 ? m : {af, b} + (OPMODE[3:2] == 2'b11 ? (CREG != 0 ? cr : C) : 48'd0);
	wire [47:0] s = ALUMODE == 4'b0011 ? z - xy : z + xy;
	always @(posedge CLK) begin
		if (RSTA) ar <= 0; else if (CEA2) ar <= ai;
		if (RSTB) br <= 0; else if (CEB2) br <= bi;
		if (RSTC) cr <= 0; else if (CEC)  cr <= C;
		if (RSTM) mr <= 0; else if (CEM)  mr <= mi;
		if (RSTP) pr <= 0; else if (CEP)  pr <= s;
	end
	assign P = PREG != 0 ? pr : s, PCOUT = P, ACOUT = AREG != 0 ? ar : ai, BCOUT = BREG != 0 ? br : bi;
	assign {CARRYCASCOUT, MULTSIGNOUT, OVERFLOW, UNDERFLOW, PATTERNBDETECT, PATTERNDETECT, CARRYOUT} = '0;
	initial #1 if (AREG > 1 || BREG > 1 || ACASCREG != AREG || BCASCREG != BREG || USE_DPORT != "FALSE" || USE_SIMD != "ONE48" ||
	            USE_PATTERN_DETECT != "NO_PATDET" || {IS_ALUMODE_INVERTED, IS_CARRYIN_INVERTED, IS_CLK_INVERTED, IS_INMODE_INVERTED, IS_OPMODE_INVERTED} != 0 ||
	            !(USE_MULT == "MULTIPLY" ? OPMODE[3:0] == 4'b0101 : USE_MULT == "NONE" && (OPMODE[3:0] == 4'b0011 || OPMODE[3:0] == 4'b1111)) ||
	            !(OPMODE[6:4] inside {3'b000, 3'b001, 3'b011, 3'b101}) || (ALUMODE != 0 && ALUMODE != 4'b0011) || CARRYIN || CARRYINSEL != 0 || INMODE != 0)
		$fatal(1, "DSP48E1: an option that is not modelled (%m)");
endmodule
