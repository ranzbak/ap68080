// SPDX-License-Identifier: GPL-2.0-or-later
// The decoder and the sequencer (ap68080_decode, ap68080_issue) against the AP68040's (ap68040_decode, ap68040_useq), which
// run on the board.  Both get the same instructions, one after the other, with random stalls.
// The AP68040 delays address register updates and MOVEM goes through temporaries, so the uops themselves differ.  Compared is
// what they do: each stream runs on a small interpreter (run()) that starts every instruction with the same random
// registers.  Equal must be, in order: every access with its address, size, attributes and data; every operation with its
// operands, unless it is a plain move or addition without flags; branches and their targets; serialisation; and at the end
// the registers changed (not the microcode's temporaries), address and length, the T0 trace mark.  For an exception: vector
// and address.
// Every operation word +passes=<n> times (3), then +more=<n> (400000) words of the groups whose extension word matters most.
// Parameter X080=0: a plain 68040.  +only=<n>: print both uop streams of instruction n.  +seed=<n>.
// Where this core differs from the AP68040 on purpose, the bench says so: search "differs".
module tb_useq;
	import ap68040_pkg::*, ap68040_upkg::*;
	import ap68080_pkg::dslot_t, ap68080_pkg::drec_t, ap68080_pkg::brk_t;
	parameter bit X080 = 1'b1;
	logic clk = 1'b0, rst = 1'b1;
	always #5 clk = !clk;
	typedef logic [0:15][15:0] iw_t;
	typedef struct packed {iw_t w; logic [31:0] pc; logic [3:0] len; logic [31:0] target;} ins_t;

	// What must run and what must trap, by doc/ISA.md sections 3 (every row marked "have") and 4: the instruction's words, its vector
	// (0: it runs) in supervisor and user mode, the same for X080=0.  These come first, all in one mode, then in the other
	typedef struct {string name; logic [47:0] w; logic [7:0] s1, u1, s0, u0;} row_t;
	localparam int NR = 276;
	row_t rows [NR] = '{
		'{"MOVIW.L", 48'h323d_8001_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"MOVIW.L to A0", 48'h307d_8001_0000, 8'd4, 8'd4, 8'd4, 8'd4},
		'{"MOVEA.L (A0)+,B1", 48'h1258_0000_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"MOVEA.L A0,B1", 48'h1248_0000_0000, 8'd4, 8'd4, 8'd4, 8'd4},
		'{"MOVE.L B1,D2", 48'h1409_0000_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"LEA (A0),B1", 48'h4350_0000_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"LEA D0,B1", 48'h4340_0000_0000, 8'd4, 8'd4, 8'd4, 8'd4},
		'{"LEA (B1),A0", 48'h41c9_0000_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"ADDQ.L #8,B1", 48'h5009_0000_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"CMP.L B1,D1", 48'hc381_0000_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"PERM A0,D1", 48'h4cc8_16d5_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"MACL A1", 48'h4c09_1020_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"MULU.L A1", 48'h4c09_1000_0000, 8'd4, 8'd4, 8'd4, 8'd4},
		'{"MOVEX.L A0,A1", 48'h0e88_9010_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"MOVEX.L (A0),D1", 48'h0e90_1010_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEH (A0),D1", 48'h0e50_1013_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVE2.L (A0),D2:D3", 48'h0e90_2403_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"CLR8 (A0)+", 48'h0e18_081e_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"CLR32, not built", 48'h0e90_081e_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVES (A0),D1", 48'h0e50_1000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"TOUCH", 48'hf631_1000_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"TOUCH, full extension word", 48'hf631_1120_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"BRA.S+", 48'h6003_0000_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"Bcc.S+", 48'h66f1_0000_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"BSR.S+", 48'h6105_0000_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"DBcc.L", 48'h51c9_fff1_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"ADDIW.L", 48'h06c1_8234_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"ADDIW.L (A0)+", 48'h06d8_8234_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"CMPIW.L", 48'h4e01_8234_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"CMPIW.L (d16,PC)", 48'h4e3a_8234_0010, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"EXTUB.L", 48'h4bc3_0000_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"EXTUW.L", 48'h4dc3_0000_0000, 8'd0, 8'd0, 8'd4, 8'd4},
		'{"MACL", 48'h4c03_1020_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"MACL", 48'h4c03_1021_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"MASAC, one accumulator", 48'h4c03_2420_0000, 8'd4, 8'd4, 8'd0, 8'd0},
		'{"MACL", 48'h4c03_3c20_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"MACL", 48'h4c03_1024_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"MACL", 48'h4c03_242d_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"MOVEC ACC0,D0", 48'h4e7a_081c_0000, 8'd0, 8'd0, 8'd4, 8'd8},
		'{"MOVEC ACC1,A3", 48'h4e7a_b81d_0000, 8'd0, 8'd0, 8'd4, 8'd8},
		'{"MOVEC D0,ACC0", 48'h4e7b_081c_0000, 8'd0, 8'd8, 8'd4, 8'd8},
		'{"MOVEC D0,ACC1", 48'h4e7b_081d_0000, 8'd0, 8'd8, 8'd4, 8'd8},
		'{"MOVEC SFC,D1", 48'h4e7a_1000_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,SFC", 48'h4e7b_1000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC DFC,D1", 48'h4e7a_1001_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,DFC", 48'h4e7b_1001_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC CACR,D1", 48'h4e7a_1002_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,CACR", 48'h4e7b_1002_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC TC,D1", 48'h4e7a_1003_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,TC", 48'h4e7b_1003_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC ITT0,D1", 48'h4e7a_1004_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,ITT0", 48'h4e7b_1004_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC ITT1,D1", 48'h4e7a_1005_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,ITT1", 48'h4e7b_1005_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC DTT0,D1", 48'h4e7a_1006_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,DTT0", 48'h4e7b_1006_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC DTT1,D1", 48'h4e7a_1007_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,DTT1", 48'h4e7b_1007_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC USP,D1", 48'h4e7a_1800_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,USP", 48'h4e7b_1800_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC VBR,D1", 48'h4e7a_1801_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,VBR", 48'h4e7b_1801_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC MSP,D1", 48'h4e7a_1803_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,MSP", 48'h4e7b_1803_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC ISP,D1", 48'h4e7a_1804_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,ISP", 48'h4e7b_1804_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC MMUSR,D1", 48'h4e7a_1805_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,MMUSR", 48'h4e7b_1805_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC URP,D1", 48'h4e7a_1806_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,URP", 48'h4e7b_1806_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC SRP,D1", 48'h4e7a_1807_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVEC D1,SRP", 48'h4e7b_1807_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVEC CAAR,D1", 48'h4e7a_1802_0000, 8'd4, 8'd8, 8'd4, 8'd8},
		'{"MOVEC D1,CAAR", 48'h4e7b_1802_0000, 8'd4, 8'd8, 8'd4, 8'd8},
		'{"MOVEC PCR,D1", 48'h4e7a_1808_0000, 8'd0, 8'd0, 8'd4, 8'd8},          // (the unit refuses it when PCR is hidden: t_pcr)
		'{"MOVEC D1,PCR", 48'h4e7b_1808_0000, 8'd0, 8'd8, 8'd4, 8'd8},
		'{"MOVEC BUSCR,D1", 48'h4e7a_1008_0000, 8'd4, 8'd8, 8'd4, 8'd8},
		'{"MOVEC D1,BUSCR", 48'h4e7b_1008_0000, 8'd4, 8'd8, 8'd4, 8'd8},
		'{"MOVE16 (A0)+,(A1)+", 48'hf620_9000_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"MOVE16 (A2)+,(A2)+", 48'hf622_a000_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"MOVE16 (A1)+,abs", 48'hf601_0012_3457, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"MOVE16 abs,(A1)+", 48'hf609_0012_3457, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"MOVE16 (A1),abs", 48'hf611_0012_3457, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"MOVE16 abs,(A1)", 48'hf619_0012_3457, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"MOVE16 <ea>,<ea> (A0)+,(A1)+", 48'h0ed8_5419_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"... another mode", 48'h0ed0_5419_0000, 8'd4, 8'd4, 8'd0, 8'd0},
		'{"MOVE SR,D0", 48'h40c0_0000_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"MOVE SR,-(A7)", 48'h40e7_0000_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"ORI #$800,SR", 48'h007c_0800_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"ANDI #$F7FF,SR", 48'h027c_f7ff_0000, 8'd0, 8'd0, 8'd0, 8'd8},
		'{"ORI #$801,SR", 48'h007c_0801_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"ANDI #$F7FE,SR", 48'h027c_f7fe_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"EORI #$800,SR", 48'h0a7c_0800_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"MOVE D0,SR", 48'h46c0_0000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"LOAD D1", 48'hfe01_0201_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"LOAD (A1)+", 48'hfe19_0201_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"LOAD #", 48'hfe3c_0201_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STORE D1", 48'hfe01_2004_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STORE (A1)+", 48'hfe19_2004_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STOREM D1", 48'hfe01_1205_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STOREM (A1)+", 48'hfe19_1205_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PACKUSWB D1", 48'hfe01_1206_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PACKUSWB (A1)+", 48'hfe19_1206_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PACK3216 D1", 48'hfe01_1207_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PACK3216 (A1)+", 48'hfe19_1207_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PAND D1", 48'hfe01_1208_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PAND (A1)+", 48'hfe19_1208_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PAND #", 48'hfe3c_1208_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"POR D1", 48'hfe01_1209_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"POR (A1)+", 48'hfe19_1209_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"POR #", 48'hfe3c_1209_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PEOR D1", 48'hfe01_120a_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PEOR (A1)+", 48'hfe19_120a_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PEOR #", 48'hfe3c_120a_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PANDN D1", 48'hfe01_120b_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PANDN (A1)+", 48'hfe19_120b_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PANDN #", 48'hfe3c_120b_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PAVGB D1", 48'hfe01_120c_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PAVGB (A1)+", 48'hfe19_120c_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PAVGB #", 48'hfe3c_120c_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDB D1", 48'hfe01_1210_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDB (A1)+", 48'hfe19_1210_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDB #", 48'hfe3c_1210_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDW D1", 48'hfe01_1211_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDW (A1)+", 48'hfe19_1211_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDW #", 48'hfe3c_1211_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBB D1", 48'hfe01_1212_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBB (A1)+", 48'hfe19_1212_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBB #", 48'hfe3c_1212_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBW D1", 48'hfe01_1213_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBW (A1)+", 48'hfe19_1213_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBW #", 48'hfe3c_1213_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDUSB D1", 48'hfe01_1214_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDUSB (A1)+", 48'hfe19_1214_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDUSB #", 48'hfe3c_1214_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDUSW D1", 48'hfe01_1215_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDUSW (A1)+", 48'hfe19_1215_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDUSW #", 48'hfe3c_1215_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBUSB D1", 48'hfe01_1216_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBUSB (A1)+", 48'hfe19_1216_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBUSB #", 48'hfe3c_1216_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBUSW D1", 48'hfe01_1217_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBUSW (A1)+", 48'hfe19_1217_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PSUBUSW #", 48'hfe3c_1217_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMUL88 D1", 48'hfe01_1218_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMUL88 (A1)+", 48'hfe19_1218_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMUL88 #", 48'hfe3c_1218_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMULH D1", 48'hfe01_121a_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMULH (A1)+", 48'hfe19_121a_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMULH #", 48'hfe3c_121a_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMULL D1", 48'hfe01_121b_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMULL (A1)+", 48'hfe19_121b_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMULL #", 48'hfe3c_121b_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"BFLYW D1", 48'hfe01_121d_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"BFLYW (A1)+", 48'hfe19_121d_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"BFLYW #", 48'hfe3c_121d_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"UNPACK1632 D1", 48'hfe01_021e_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"UNPACK1632 (A1)+", 48'hfe19_021e_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"UNPACK1632 #", 48'hfe3c_021e_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPEQB D1", 48'hfe01_1220_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPEQB (A1)+", 48'hfe19_1220_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPEQB #", 48'hfe3c_1220_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPEQW D1", 48'hfe01_1221_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPEQW (A1)+", 48'hfe19_1221_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPEQW #", 48'hfe3c_1221_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPHIB D1", 48'hfe01_1222_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPHIB (A1)+", 48'hfe19_1222_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPHIB #", 48'hfe3c_1222_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPHIW D1", 48'hfe01_1223_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPHIW (A1)+", 48'hfe19_1223_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPHIW #", 48'hfe3c_1223_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STOREC D1", 48'hfe01_1224_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STOREC (A1)+", 48'hfe19_1224_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STOREILM D1", 48'hfe01_1225_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STOREILM (A1)+", 48'hfe19_1225_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STOREM3 D1", 48'hfe01_1226_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STOREM3 (A1)+", 48'hfe19_1226_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"C2P D1", 48'hfe01_0228_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"C2P (A1)+", 48'hfe19_0228_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"C2P #", 48'hfe3c_0228_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"BSEL D1", 48'hfe01_1229_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"BSEL (A1)+", 48'hfe19_1229_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"BSEL #", 48'hfe3c_1229_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGEB D1", 48'hfe01_122c_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGEB (A1)+", 48'hfe19_122c_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGEB #", 48'hfe3c_122c_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGEW D1", 48'hfe01_122d_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGEW (A1)+", 48'hfe19_122d_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGEW #", 48'hfe3c_122d_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGTB D1", 48'hfe01_122e_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGTB (A1)+", 48'hfe19_122e_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGTB #", 48'hfe3c_122e_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGTW D1", 48'hfe01_122f_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGTW (A1)+", 48'hfe19_122f_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PCMPGTW #", 48'hfe3c_122f_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINSB D1", 48'hfe01_1230_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINSB (A1)+", 48'hfe19_1230_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINSB #", 48'hfe3c_1230_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINSW D1", 48'hfe01_1231_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINSW (A1)+", 48'hfe19_1231_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINSW #", 48'hfe3c_1231_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINUB D1", 48'hfe01_1232_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINUB (A1)+", 48'hfe19_1232_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINUB #", 48'hfe3c_1232_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINUW D1", 48'hfe01_1233_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINUW (A1)+", 48'hfe19_1233_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMINUW #", 48'hfe3c_1233_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXSB D1", 48'hfe01_1234_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXSB (A1)+", 48'hfe19_1234_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXSB #", 48'hfe3c_1234_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXSW D1", 48'hfe01_1235_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXSW (A1)+", 48'hfe19_1235_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXSW #", 48'hfe3c_1235_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXUB D1", 48'hfe01_1236_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXUB (A1)+", 48'hfe19_1236_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXUB #", 48'hfe3c_1236_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXUW D1", 48'hfe01_1237_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXUW (A1)+", 48'hfe19_1237_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PMAXUW #", 48'hfe3c_1237_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"TRANSHI", 48'hfe04_0202_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"TRANSLO", 48'hfe04_0203_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"VPERM", 48'hfe3f_1203_0123, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"AMMX code $0E, not built", 48'hfe01_120e_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"AMMX code $0F, not built", 48'hfe01_120f_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"PMULA", 48'hfe01_1219_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"BFLYB", 48'hfe01_121c_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"MINTERM D0-D3,D2", 48'hfe00_022a_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"MINTERM, b", 48'hfe00_122a_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"MINTERM D1", 48'hfe01_022a_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"MINTERM (A0)", 48'hfe10_022a_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"LOADI (A0),D1", 48'hfe10_1101_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"LOADI, B", 48'hfe90_1101_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"LOADI #", 48'hfe3c_1101_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"SPLATB (A0),D1", 48'hfe10_4101_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"STOREI D1,(A0)", 48'hfe10_1104_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STOREI, D", 48'hfe50_1104_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"STOREI D1,#", 48'hfe3c_1104_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"BFLYB to an odd pair", 48'hfe01_131c_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"C2P, b", 48'hfe01_1228_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"STOREM3, D", 48'hfe50_1226_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"PADDB (B1)+", 48'hff19_1210_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"STORE D1,(B1)", 48'hff11_1004_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"PADDB (xxx).W, A", 48'hff38_1210_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"PADDB (d16,PC), A", 48'hff3a_1210_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"LSLQ", 48'hfe01_1238_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"LSRQ", 48'hfe01_1239_0000, 8'd0, 8'd0, 8'd11, 8'd11},
		'{"AMMX code $3E, not built", 48'hfe01_123e_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"AMMX code $3F, not built", 48'hfe01_123f_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"AMMX code $0D, not built", 48'hfe01_120d_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"AMMX code $1F, not built", 48'hfe01_121f_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"AMMX code $2B, not built", 48'hfe01_122b_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"FINT FP1,FP2", 48'hf200_0501_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"FINT.S D1,FP2", 48'hf201_4501_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"FINT.D (A1)+,FP2", 48'hf219_5501_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"FINTRZ FP1,FP2", 48'hf200_0503_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"FINTRZ.S D1,FP2", 48'hf201_4503_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"FINTRZ.D (A1)+,FP2", 48'hf219_5503_0000, 8'd0, 8'd0, 8'd0, 8'd0},
		'{"PFLUSHN", 48'hf501_0000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"PFLUSH", 48'hf509_0000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"PFLUSHAN", 48'hf510_0000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"PFLUSHA", 48'hf518_0000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"PTESTW", 48'hf549_0000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"PTESTR", 48'hf569_0000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"CINVA", 48'hf4d8_0000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"CPUSHA", 48'hf4f8_0000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"FSAVE", 48'hf327_0000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"FRESTORE", 48'hf35f_0000_0000, 8'd0, 8'd8, 8'd0, 8'd8},
		'{"CINV scope 00", 48'hf4c1_0000_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"CPUSH scope 00", 48'hf4e1_0000_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"68851 word", 48'hf000_0000_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"LPSTOP", 48'hf800_0000_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"line F", 48'hfa00_0000_0000, 8'd11, 8'd11, 8'd11, 8'd11},
		'{"line A", 48'ha123_0000_0000, 8'd10, 8'd10, 8'd10, 8'd10},
		'{"ILLEGAL", 48'h4afc_0000_0000, 8'd4, 8'd4, 8'd4, 8'd4},
		'{"BKPT", 48'h484b_0000_0000, 8'd4, 8'd4, 8'd4, 8'd4},
		'{"TRAP #5", 48'h4e45_0000_0000, 8'd37, 8'd37, 8'd37, 8'd37}};

	//------------------------------------------------------------------ instructions
	int passes, more, only, seed, total, made = 0, ngen = 0;
	longint t0;
	int unsigned rs;
	function automatic int unsigned rnd();
		rs = rs ^ (rs << 13); rs = rs ^ (rs >> 17); rs = rs ^ (rs << 5);
		return rs * 32'h9E3779B1;
	endfunction
	function automatic logic [15:0] w16(); return 16'(rnd() >> 11); endfunction
	function automatic logic one_in(input int unsigned n); return (rnd() >> 7) % n == 0; endfunction
	function automatic iw_t gen(input int k);
		int n;
		iw_t w;
		logic [15:0] op;
		for (int i = 0; i < 16; i++) begin
			w[i] = w16();
			if (one_in(3)) w[i][8] = 1'b0;           // brief index extension words
			if (one_in(12)) w[i] = one_in(2) ? 16'h0000 : 16'hFFFF;
		end
		n = k - 2 * NR;
		if (n < 0) begin
			{w[0], w[1], w[2]} = rows[k % NR].w;
			return w;
		end
		op = 16'(n * 40503);                         // every word once in 65536
		if (n >= passes * 65536) case ((rnd() >> 9) % 12)
			0, 1, 2: op = {10'b1111_0010_00, op[5:0]};       // FPU
			3, 4, 5: op = {7'h7F, op[8:0]};                  // AMMX
			6:       op = {15'b0100_1110_0111_101, op[0]};   // MOVEC
			7:       op = {10'b0100_1100_00, op[5:0]};       // MULx.L, MACL
			8:       op = {10'b0000_1110_11, op[5:0]};       // CAS.L, MOVE16
			9:       op = one_in(2) ? 16'h007C : 16'h027C;   // ORI, ANDI to SR
			10:      op = {8'b0100_1000, 1'b1, op[6:0]} ^ {5'd0, op[8], 10'd0};  // MOVEM
			default: op = {8'b0000_1110, op[7:0]};           // MOVES
		endcase
		if (X080 && op[15:4] == 12'h710) op = 16'h4E71;      // BANK is no instruction of its own: t_x080_bank, t_x080_rnd
		w[0] = op;
		if (op[15:1] == 15'b0100_1110_0111_101 && !one_in(4))
			w[1][11:0] = one_in(5) ? {11'h40E, w[1][0]} : one_in(2) ? {9'h000, w[1][2:0]} : {9'h100, w[1][2:0]};
		if (op == 16'h007C && one_in(2)) w[1] = 16'h0800;
		if (op == 16'h027C && one_in(2)) w[1] = 16'hF7FF;
		if (op[15:6] == 10'b0000_1110_11 && one_in(2)) w[1] = {6'b010101, one_in(2) ? w[1][9:3] : 7'd3, w[1][2:0]};
		if (op[15:6] == 10'b0100_1100_00 && one_in(2)) w[1] = {1'b0, w[1][14:10], 4'd0, 1'b1, w[1][4:2], 1'b0, w[1][0]};
		if (op[15:9] == 7'h7F && !one_in(4)) begin
			logic [0:41][7:0] c;
			c = {8'h01, 8'h04, 8'h05, 8'h24, 8'h25, 8'h26, 8'h06, 8'h07, 8'h02, 8'h03, 8'h1D, 8'h1E, 8'h08, 8'h09, 8'h0A, 8'h0B, 8'h0C,
			     8'h10, 8'h11, 8'h12, 8'h13, 8'h14, 8'h15, 8'h16, 8'h17, 8'h20, 8'h21, 8'h22, 8'h23, 8'h2C, 8'h2D, 8'h2E, 8'h2F, 8'h30,
			     8'h31, 8'h34, 8'h37, 8'h28, 8'h29, 8'h18, 8'h1A, 8'h1B};
			w[1][7:0] = c[(rnd() >> 5) % 42];
			if (one_in(2)) w[1][15:12] = 4'd0;
			if (one_in(3)) w[1][11:8]  = 4'd0;
		end
		return w;
	endfunction

	//------------------------------------------------------------------ the AP68040
	logic        smode = 1'b1, master = 1'b0, run_ref = 1'b0;
	iw_t         cw, nw;
	logic  [3:0] off;
	logic [31:0] pc, npc_;
	logic [15:0] win [8], hd;
	logic  [2:0] consume;
	pd_t         pd0, pd0_n, pd_r;
	logic  [1:0] rq_n, uq_n;
	dinst_t      rq0, rq1;
	logic        rq_pop, rq_pop_e, uq_pop, exc_go = 1'b0;
	logic  [3:0] exc_kind;
	uop_t        uq0;
	logic        have;
	for (genvar i = 0; i < 8; i++) assign win[i] = cw[4'(off + 4'(i))];
	// differs: MOVEC Rc,Rn runs in user mode (C10); the AP68040 decodes these as if in supervisor mode
	wire logic r_sm = smode || (X080 && cw[0] == 16'h4E7A && (cw[1][11:3] == 9'h000 || (cw[1][11:3] == 9'h100 && cw[1][2:0] != 3'd2)));
	wire logic adv = rd.push;
	assign hd = adv ? nw[0] : cw[4'(off + {1'b0, consume})];
	ap68040_predec_pla #(.AMMX(X080)) pdp (.op(hd), .pd(pd_r));
	function automatic logic no_ea(input logic [15:0] o);
		no_ea = (o[15:8] == 8'h0E && o[7:6] != 2'd3 && (o[5:4] == 2'd0 || o[5:0] > 6'h39)) || o[15:3] == 13'h981;
	endfunction
	// (its patterns are made from the same table: MULx.L An and MOVES with a register, a PC relative operand or # is illegal, unless differs())
	always_comb begin
		pd0_n = pd_r;
		if (no_ea(hd)) pd0_n.legal = 1'b0;
	end
	ap68040_decode #(.DUAL(1'b0), .AMMX(X080)) rd (.clk, .nreset(!rst), .flush(1'b0), .ras_rv(1'b0), .m16_un(X080), .ras_rtp('0), .ras_rn('0),
		.ras_rgh('0), .win, .win_flt('0), .win_fdem('0), .win_fatc('0), .win_bt('0), .win_s1('0), .bt_tgt('0), .pd0, .pd0_n,
		.qcnt(have ? 4'd8 : 4'd0), .qpc(pc + {27'd0, off, 1'b0}), .q_odd(1'b0), .smode(r_sm), .consume, .dbg_d(), .dbg_pd(), .consume_t(),
		.d_redir_v(), .d_redir_pc(), .rq_n, .rq0, .rq1, .rq_pop, .rq_pop_e, .bht_we(1'b0), .bht_wa('0), .bht_dis(1'b0), .lp_we(1'b0),
		.lp_wa('0), .lp_tk(1'b0), .lp_mp(1'b0), .jt_we(1'b0), .jt_pc('0), .jt_two(1'b0), .jt_call(1'b0), .jt_tgt('0), .btb_we(), .btb_wi(),
		.btb_wv(), .btb_wtag(), .btb_wslot(), .btb_wkind(), .btb_wtgt(), .ras_o(), .ras_tp_o(), .ras_n_o());
	ap68040_useq #(.DUAL(1'b0), .AMMX(X080)) ru (.clk, .nreset(!rst), .flush(1'b0), .rq_n, .rq0, .rq1, .rq_pop, .rq_pop_e, .smode, .master,
		.trace(1'b0), .exc_go, .exc_pend(1'b0), .exc_kind, .exc_ssp(master ? R_MSP : R_ISP), .uq_n, .uq0, .uq0s(), .uq_pop, .dbg_pu());
	ins_t todo [$];
	int   left = 0;                                  // of this batch
	assign have = left > 0;
	always_ff @(posedge clk) begin
		pd0 <= pd0_n;
		off <= adv ? 4'd0 : 4'(off + {1'b0, consume});
		if (adv) begin
			ins_t x;
			x.w = cw; x.pc = pc; x.len = differs(cw) || no_ea(cw[0]) ? 4'd5 : rd.nrec_q.ilen; x.target = rd.nrec_q.target;
			todo.push_back(x);
			left <= left - 1;
			cw <= nw; pc <= npc_;
			next_();
		end
	end
	task automatic next_();
		nw = gen(ngen); ngen++;
		npc_ = {rnd()} & 32'hFFFF_FFFE;
	endtask

	//------------------------------------------------------------------ this core
	logic        d1_v = 1'b0, stall_d, r_vd, r_v, inj = 1'b0, room = 1'b0, u_v;
	dslot_t      d1, d1_n;
	logic        d1_vn = 1'b0;
	drec_t       rec_d, rec_i, rec;
	logic [31:0] tg;
	ap68080_pkg::uop_t u;
	logic        dec_v;
	brk_t        dec_kind;
	logic [31:1] dec_last, dec_target;
	dslot_t      d1a [1];
	ap68080_pkg::dord_t ro;
	assign d1a[0] = d1;
	ap68080_decode #(.PIPES(1), .X080(X080)) dd (.clk, .rst, .flush(1'b0), .d1_v, .d1(d1a), .stall(stall_d), .d1_nop(stall_d ? d1.opw[15:3] : d1_n.opw[15:3]),
		.smode, .dec_v, .dec_kind, .dec_last, .dec_target, .ras_top(31'h1234_5678), .r_v(r_vd), .r(rec_d), .ro, .tg);
	assign r_v = r_vd || inj;
	assign rec = inj ? rec_i : rec_d;
	logic ix_v = 1'b0;                               // LOADI, STOREI: the units would give the number of a register
	always_ff @(posedge clk) ix_v <= u_v && u.u.op == OP_LATCH && u.u.cond[0];
	ap68080_issue #(.PIPES(1), .X080(X080), .FINT_HW(X080)) di (.empty(), .clk, .rst, .flush(1'b0), .r_v, .r(rec), .ro, .tg, .hold(1'b0), .x_v(1'b0), .x_rt('0), .x_pc('0), .stall(stall_d), .smode, .master, .ix_v, .ix(6'd1), .room, .u_v, .u);
	int gap = 0;
	ins_t fi;
	logic [3:0] fo = 4'd0, fl = 4'd0;                // words given, words of the instruction
	always @(negedge clk) begin
		room = !one_in(4);
		if (!stall_d && !rst) begin
			d1_vn = 1'b0;
			d1_n = '0; d1_n.opw = w16();
			if (gap > 0) gap--;
			else if (fo < fl || todo.size() > 0) begin
				logic [3:0] n;
				if (fo >= fl) begin fi = todo.pop_front(); fo = 4'd0; fl = fi.len; end
				n = fl - fo; if (n > 4'd5) n = 4'd5;
				d1_vn = 1'b1;
				{d1_n.ext, d1_n.opw} = {fi.w[4'(fo + 4)], fi.w[4'(fo + 3)], fi.w[4'(fo + 2)], fi.w[4'(fo + 1)], fi.w[fo]};
				// words after the instruction are not its own
				for (int i = 0; i < 4; i++) if (4'(i + 1) >= n) d1_n.ext[i] = w16();
				d1_n.pc = fi.pc[31:1]; d1_n.len = 3'(n); d1_n.cont = fo != 4'd0; d1_n.more = fl > fo + n;
				fo = fo + n;
				if (!d1_n.more) begin
					logic [15:0] o;
					o = fi.w[0];
					// a branch: predicted or not, the target right or not; D2 corrects fetch and drops what follows
					if (o[15:12] == 4'h6 || {o[15:12], o[7:3]} == 9'b0101_11001 || o[15:7] == 9'b1111_0010_1 ||
					    o[15:3] == 13'b1111_0010_0100_1 || o[15:7] == 9'b0100_1110_1 || o == 16'h4E74 || o == 16'h4E75 || o == 16'h4E77) begin
						d1_n.pred = '{taken: one_in(2), target: one_in(2) ? fi.target[31:1] : 31'(rnd()), known: one_in(2), way: 2'd0};
						gap = 8;
					end
					else if (one_in(4)) gap = int'((rnd() >> 8) % 4);
				end
			end
		end
	end
	always_ff @(posedge clk) if (!stall_d) begin d1 <= d1_n; d1_v <= d1_vn && !rst; end

	//------------------------------------------------------------------ the interpreter
	localparam logic [3:0] E_LD = 1, E_ST = 2, E_OP = 3, E_BR = 4, E_SER = 5, E_REG = 6, E_END = 7, E_EXC = 8;
	typedef struct packed {logic [3:0] k; logic [31:0] a, b, c, d;} ev_t;
	typedef struct {ev_t e [64]; int n;} evs_t;
	evs_t        ev [2];
	ev_t         q [2][$];
	int          nend [2] = '{0, 0}, idx [2] = '{0, 0};
	logic [31:0] rg [2][32], line_ [2][4];
	function automatic logic [31:0] mix(input logic [31:0] x);
		mix = (x ^ (x >> 15)) * 32'h2C1B3C6D; mix = (mix ^ (mix >> 12)) * 32'h297A2D39; mix = mix ^ (mix >> 15);
	endfunction
	function automatic logic [31:0] cut(input logic [31:0] v, input logic [1:0] sz);
		return sz == SZ_B ? {24'd0, v[7:0]} : sz == SZ_W ? {16'd0, v[15:0]} : v;
	endfunction
	task automatic start(input int s);
		for (int i = 0; i < 32; i++) rg[s][i] = mix(32'(idx[s] * 32 + i));
	endtask
	task automatic put(input int s, input logic [3:0] k, input logic [31:0] a, b, c, d);
		ev_t e;
		e.k = k; e.a = a; e.b = b; e.c = c; e.d = d;
		q[s].push_back(e);
	endtask
	logic [1:0][4:0] dq;                             // the last divide's quotient
	logic [1:0][2:0] crl;                            // the control registers of this FMOVEM
	task automatic run(input int s, input uop_t x, input logic ser, input logic [2:0] br);
		logic [31:0] ea, up, a, b, m, res, at;
		logic        plain, andt, dv;
		// differs: the core's CRR of a register that is not in the list writes nothing (the AP68040 cancels the write in EX)
		if (x.op == OP_FPU && x.cond == FC_CHK) crl[s] = x.target[28:26] == 3'd0 ? 3'b001 : x.target[28:26];
		dv = x.d_v && !(x.op == OP_FPU && x.cond == FC_CRR && !x.imm[3] && !crl[s][2 - x.imm[1:0]]);     // (bit 3: alone, no CHK)
		// differs: DIVx.L with Dr = Dq: the core's sequencer drops the remainder (the AP68040's writes it over the quotient)
		if (x.op == OP_DIV) dq[s] = x.d_reg;
		if (s == 0 && x.op == OP_MDRES && x.cond[1] && x.d_reg == dq[0]) dv = 1'b0;
		if (idx[s] == only)
			$display("%s op %0d sz %0d cond %h ccr %b | a %0d r%0d sxw %b upd %b | b %0d r%0d upd %b | imm %h %h | ag %b base %b r%0d idx %b r%0d l %b *%0d disp %h dmv %b %h | pinc %b upd %b r%0d %h upd2 %b r%0d %h | mem %0d sz %0d fc %0d lock %b%b wi %b prog %b dyn %0d.%0d | d %b r%0d | br %0d %h ser %b t0 %b exc %h last %b",
				s == 0 ? "ref" : "new", x.op, x.sz, x.cond, x.ccr_we, x.a_src, x.a_reg, x.a_sxw, x.a_upd, x.b_src, x.b_reg, x.b_upd, x.imm, x.imm_b, x.ag,
				x.base_v, x.base, x.idx_v, x.idx, x.idx_l, x.scale, x.disp, x.dmv, x.dma, x.pinc, x.upd_v, x.upd_reg, x.upd_amt, x.upd2_v, x.upd2_reg,
				x.upd2_amt, x.mem, x.msz, x.mfc, x.mlock, x.mlocke, x.mwi, x.mprog, x.dyn, x.dynk, x.d_v, x.d_reg, br, x.target, ser, x.t0cof, x.exc, x.last);
		if (x.exc != 8'd0) begin
			put(s, E_EXC, {24'd0, x.exc}, x.pc, {31'd0, x.last}, x.exc[7:4] == 4'd2 ? {28'd0, x.ilen} : 32'd0);
			fin(s);
			return;
		end
		// differs: X080=0 masks MOVE16's addresses into temporaries
		andt  = x.op == OP_AND && x.ccr_we == 5'd0 && x.d_reg >= R_T0;
		plain = andt || x.op == OP_MOV || x.op == OP_ADD || x.op == OP_SUB || x.op == OP_EA;
		ea = (x.base_v ? rg[s][x.base] : 32'd0) + (x.idx_v ? (x.idx_l ? rg[s][x.idx] : {{16{rg[s][x.idx][15]}}, rg[s][x.idx][15:0]}) << x.scale : 32'd0) +
		     x.disp + (x.dmv ? {{24{x.dma[7]}}, x.dma} : 32'd0);
		up = x.pinc ? rg[s][x.base] + {{24{x.upd_amt[7]}}, x.upd_amt} : ea;
		at = {x.msz == SZ_Q ? 2'(SZ_L) : x.msz, x.mfc, x.mprog, x.mlock, x.mlocke, x.mwi, x.dyn, x.dynk, 15'd0};
		m  = cut(mix(ea ^ 32'hA5A5_0000), x.msz);
		if (x.mem[0]) begin
			if (x.msz == SZ_Q) for (int i = 0; i < 4; i++) begin        // MOVE16: long words
				logic [31:0] l;
				l = {ea[31:4], 2'(i), 2'b00};
				line_[s][i] = mix(l ^ 32'hA5A5_0000);
				// differs: mlocke without mlock marks the loads of this core's MOVE16, for the frame of a bus error (T023)
				put(s, E_LD, l, at | 32'(s == 0 && !X080) << 24, 0, 0);
			end
			else put(s, E_LD, ea, at, 0, 0);
		end
		case (x.a_src)
			OS_REG:  a = x.a_upd ? up : rg[s][x.a_reg];
			OS_IMM:  a = x.imm;
			OS_MEM:  a = m;
			default: a = 32'd0;
		endcase
		if (x.a_sxw) a = {{16{a[15]}}, a[15:0]};
		case (x.b_src)
			OS_REG:  b = x.b_upd ? up : rg[s][x.b_reg];
			OS_IMM:  b = {{15{x.imm_b[16]}}, x.imm_b};
			OS_MEM:  b = m;
			default: b = 32'd0;
		endcase
		case (x.op)
			OP_MOV:  res = a;
			OP_ADD:  res = b + a;
			OP_SUB:  res = b - a;
			OP_EA:   res = ea;
			OP_AND:  res = andt ? a & b : mix(a ^ {b[24:0], b[31:25]} ^ {19'd0, x.op, x.sz, x.cond});
			default: res = mix(a ^ {b[24:0], b[31:25]} ^ {19'd0, x.op, x.sz, x.cond});
		endcase
		if (plain && x.sz == SZ_B) res = {b[31:8], res[7:0]};
		if (plain && x.sz == SZ_W) res = {b[31:16], res[15:0]};
		if (!plain || x.ccr_we != 5'd0)
			put(s, E_OP, {plain ? 4'd0 : x.cond, x.op, x.sz, x.ccr_we, dv, x.d_reg, 8'd0}, a, b,
			    (x.op == OP_FPU && x.cond == 4'd0) || x.op == OP_AM || (x.op == OP_MUL && x.cond[2]) ? {x.ilen == 4'd1 ? 16'd0 : x.target[31:16], x.target[15:0]} : 32'd0);
		if (x.mem[1]) begin
			if (x.msz == SZ_Q) for (int i = 0; i < 4; i++) put(s, E_ST, {ea[31:4], 2'(i), 2'b00}, at, line_[s][i], 0);
			else put(s, E_ST, ea, at, cut(res, x.msz), 0);
		end
		if (x.upd_v)  rg[s][x.upd_reg] = up;
		if (x.upd2_v) rg[s][x.upd2_reg] = rg[s][x.upd2_reg] + {{24{x.upd2_amt[7]}}, x.upd2_amt};
		if (dv)       rg[s][x.d_reg] = res;
		if (x.op == OP_MOV && x.cond == 4'd12 && x.a_src == OS_REG && x.b_src == OS_REG) rg[s][x.a_reg] = b;     // EXG (uop_t.swp)
		if (ser) put(s, E_SER, 0, 0, 0, 0);
		if (br != BR_NONE)
			put(s, E_BR, {29'd0, br}, br == BR_EA ? ea : br == BR_A ? a : br == BR_B ? b : x.target, 0, 0);
		if (x.last) begin
			for (int i = 0; i < 18; i++) if (rg[s][i] != mix(32'(idx[s] * 32 + i))) put(s, E_REG, 32'(i), rg[s][i], 0, 0);
			put(s, E_END, x.pc, {28'd0, x.ilen}, {31'd0, x.t0cof}, 0);
			fin(s);
		end
	endtask
	task automatic fin(input int s);
		nend[s]++; idx[s]++;
		start(s);
	endtask

	//------------------------------------------------------------------ comparison
	int  bad = 0, nexc = 0;
	int  hist [16];                                  // uops per instruction, 15: or more
	int  since = 0, nuop = 0;
	iw_t iw [1024];                                  // the words of the last instructions, for the message
	logic [NR-1:0] no_row = '0;
	logic [127:0] no_unit = '0;                      // operations the core cannot run yet
	string enames [9] = '{"-", "load", "store", "op", "branch", "serialise", "register", "end", "exception"};
	always_ff @(posedge clk) if (adv) iw[made % 1024] <= cw;
	always_ff @(posedge clk) if (adv) made <= made + 1;
	// differs: what the AP68040 does not have (doc/ISA.md 3.1).  Of these only the vector of the list is looked at here, the rest
	// is for the programs t_x080_* and the lock step
	function automatic logic differs(input iw_t w);
		logic [15:0] o, x;
		o = w[0]; x = w[1];
		case (o[15:12])
			4'h0:    differs = o[11:8] == 4'hE && o[7:6] != 2'd3 &&                                        // CLR8, CLR16; MOVE2; MOVEX, MOVEH
			                   ((x & 16'hFCFF) == 16'h081E || x[10] || x[5:0] inside {6'h10, 6'h11, 6'h13});
			4'h1:    differs = o[5:3] == 3'd1 || o[8:6] == 3'd1;                                           // MOVE.L Bn, MOVEA.L <ea>,Bn
			4'h3:    differs = o[5:0] == 6'h3D;                                                            // MOVIW
			4'h4:    differs = o[8:6] == 3'd5 || o[8:3] == 6'o71 ||                                        // LEA <ea>,Bn, LEA (Bn),An
			                   o[11:4] == 8'hCC || (o[11:6] == 6'h30 && x[5]) ||                           // PERM; MACL with An, banks
			                   (o == 16'h4E7B && x[11:1] == 11'h40E) ||                                    // MOVEC Rn,ACC
			                   (o[15:1] == 15'h273D && x[11:0] == 12'h808);                                // MOVEC with PCR
			4'h5:    differs = o[7:3] == 5'd1;                                                             // ADDQ, SUBQ #,Bn
			4'hC:    differs = o[8:3] == 6'o60;                                                            // CMP.L Bn,Dn
			4'hF:    differs = o[11:3] == 9'o306 ||                                                        // TOUCH
			                   (o[11:3] == 9'o111 && w[2][0]) ||                                           // FDBcc.L
			                   (o[11:3] == 9'o100 && x[15:14] == 2'b01 && x[12:10] == 3'd5) ||             // FMOVE.D and others with Dn
			                   (o[11:9] == 3'd7 && o[5:0] != 6'h3F && ((o[8] && o[5:3] inside {[2:6]}) ||  // AMMX: B registers; new words (T032)
			                    x[7:0] inside {8'h19, 8'h1C, 8'h2A, 8'h38, 8'h39} || (x[7:0] inside {8'h01, 8'h04} && x[15:8] != 8'd0) ||
			                    (x[7:0] == 8'h28 && (x[15:12] != 4'd0 || o[7])) || (x[7:0] == 8'h26 && o[6])));
			default: differs = 1'b0;
		endcase
		if (!X080) differs = 1'b0;
	endfunction
	// differs: FMOVE of FPCR or FPSR alone is one uop, and DISP of FMOVE.B and .W FPn,<ea> has the size of its result (T080).  Without the
	// operations and the numbers they make the rest is the same: accesses, address registers, length.  (FPCR to #: a trap, its store never runs;
	// # to FPCR is in the record, no load; a pointer behind the PC is program space as with every other instruction, the AP68040 has it as data here)
	function automatic logic fp_out(input iw_t w);
		fp_out = w[0][15:6] == 10'b1111_0010_00 && ((w[1][15:14] == 2'b10 && w[1][12:10] inside {3'd4, 3'd2}) || (w[1][15:12] == 4'b0111 && !w[1][10]));
	endfunction
	task automatic strip(ref ev_t l [$], input logic im);
		for (int i = l.size() - 1; i >= 0; i--) begin
			if (l[i].k == E_OP || (im && l[i].k == E_LD)) l.delete(i);
			else if (l[i].k == E_ST) begin l[i].b[16:15] = 0; l[i].c = 0; if (im) l[i].a = 0; end
			else if (l[i].k == E_LD) begin l[i].b[16:15] = 0; l[i].b[26] = 0; end        // (dynk: the AP68040's slot)
			else if (l[i].k == E_REG && l[i].a < 8) l[i].b = 0;
		end
	endtask
	task automatic check();
		while (nend[0] > 0 && nend[1] > 0) begin
			ev_t a, b;
			logic ne, stop;
			ev_t la [$], lb [$];
			ne = 1'b0;
			do begin a = q[0].pop_front(); la.push_back(a); end while (a.k != E_END && a.k != E_EXC);
			do begin b = q[1].pop_front(); lb.push_back(b); end while (b.k != E_END && b.k != E_EXC);
			if (total > 23 && fp_out(iw[(total - 24) % 1024])) begin
				strip(la, iw[(total - 24) % 1024][0][5:0] == 6'h3C); strip(lb, iw[(total - 24) % 1024][0][5:0] == 6'h3C);
			end
			if (la.size() != lb.size()) ne = 1'b1;
			else for (int i = 0; i < la.size(); i++) if (la[i] !== lb[i]) ne = 1'b1;
			if (total > 23 && differs(iw[(total - 24) % 1024])) ne = 1'b0;
			if (a.k == E_EXC) nexc++;
			nend[0]--; nend[1]--;
			total++;
			if (total > 24 && total <= 24 + 2 * NR) begin
				row_t r;
				logic [7:0] v, e;
				r = rows[(total - 25) % NR];
				v = b.k == E_EXC ? b.a[7:0] : 8'd0;
				e = X080 ? (smode ? r.s1 : r.u1) : (smode ? r.s0 : r.u0);
				if (v != e) begin
					bad++;
					$display("%s (%h), %s mode: vector %0d, doc/ISA.md says %0d", r.name, r.w, smode ? "supervisor" : "user", v, e);
				end
			end
			if (ne) begin
				bad++;
				if (bad <= 12) begin
					$display("instruction %0d, %s mode: words %h", total - 1, smode ? "supervisor" : "user", total > 24 ? iw[(total - 25) % 1024][0:10] : '0);
					for (int i = 0; i < la.size() || i < lb.size(); i++) begin
						if (i < la.size()) $display("   ref %-9s %h %h %h %h", enames[la[i].k], la[i].a, la[i].b, la[i].c, la[i].d);
						if (i < lb.size()) $display("   new %-9s %h %h %h %h", enames[lb[i].k], lb[i].a, lb[i].b, lb[i].c, lb[i].d);
					end
				end
			end
		end
	endtask
	always @(posedge clk) if (!rst) begin
		if (uq_pop && uq_n != 2'd0) run(0, uq0, uq0.ser || uq0.op == OP_SRLOG, uq0.br);
		if (u_v) begin
			uop_t x;
			int   k;
			x = di.iu.nu;
			k = idx[1] - 24;
			// this core's serialising uops are branches to the next instruction
			run(1, x, x.ser, x.ser ? BR_NONE : x.br);
			if (x.ser && x.exc == 8'd0 && (x.br != BR_IMM || x.target != x.pc + {27'd0, x.ilen, 1'b0})) begin
				bad++; $display("instruction %0d: a serialising uop goes to %h, not to %h + 2 * %0d", idx[1], x.target, x.pc, x.ilen);
			end
			nuop++;
			// (FMOVEM's stores without a unit get their FP register and long word here: ap68080_iuop.sv, ml; t_fpmove and t_fpstore look at them)
			if (u.wst && x.op == OP_FPU) begin x.target[28:23] = u.u.target[28:23]; x.imm[3:0] = u.u.imm[3:0]; end
			// ... and what leaves is this uop, unless the core cannot run it yet
			if (u.u.exc == ap68080_pkg::EXC_MISS) begin
				no_unit[x.op] = 1'b1;
				if (k >= 0 && k < NR) no_row[k] = 1'b1;
			end
			else if (x.exc == 8'd0 && u.u.exc == 8'd3 && x.target[0] && x.br != BR_NONE) ;        // a branch to an odd address
			else if (u.u.exc != x.exc) begin bad++; $display("instruction %0d: vector %0d leaves as %0d", idx[1], x.exc, u.u.exc); end
			else if (x.exc == 8'd0 && u.u !== x) begin bad++; $display("instruction %0d: the uop is changed on its way out", idx[1]); end
			since++;
			if (x.last || x.exc != 8'd0) begin hist[since > 15 ? 15 : since]++; since = 0; end
		end
		check();
	end
	always @(negedge clk) uq_pop = !one_in(4);

	//------------------------------------------------------------------ batches: the modes change when nothing is on the way
	int quiet, tmo;
	task automatic drain();
		quiet = 0; tmo = 0;
		while (quiet < 24) begin
			@(negedge clk);
			if (left == 0 && rq_n == 0 && uq_n == 0 && todo.size() == 0 && fo >= fl && gap == 0 && !di.h_v && !u_v && nend[0] == nend[1]) quiet++; else quiet = 0;
			tmo++;
			if (tmo > 200000) begin
				$display("FAIL useq: stuck; ref ended %0d, new %0d instructions", idx[0], idx[1]);
				$finish;
			end
		end
		if (q[0].size() != 0 || q[1].size() != 0 || idx[0] != idx[1]) begin
			$display("FAIL useq: uops left over: %0d ref, %0d new events, instructions %0d, %0d", q[0].size(), q[1].size(), idx[0], idx[1]);
			$finish;
		end
	endtask
	initial begin
		int n;
		if (!$value$plusargs("passes=%d", passes)) passes = 3;
		if (!$value$plusargs("more=%d", more)) more = 400000;
		if (!$value$plusargs("only=%d", only)) only = -1;
		if (!$value$plusargs("seed=%d", seed)) seed = 1;
		rs = 32'(seed) * 32'h9E3779B1 | 1;
		total = 0;
		next_(); cw = nw; pc = npc_; next_(); off = 4'd0;
		start(0);
		// the reset routine is the first thing this core runs: the bench skips it
		@(negedge clk); @(negedge clk);
		idx[1] = -1; start(1);
		@(negedge clk) rst = 1'b0;
		while (idx[1] < 0) @(negedge clk);
		q[1].delete(); nend[1] = 0;
		// exception entry: the AP68040 starts these routines from its back end, here a record does
		for (int k = 0; k < 24; k++) begin
			drain();
			smode = 1'b1; master = k[3];
			@(negedge clk);
			exc_kind = 4'(k % 6);
			rec_i = '0;
			case (exc_kind)
				4'd1:    rec_i.rt = UA_EXC_FMT2;
				4'd2:    rec_i.rt = UA_EXC_FMT7;
				4'd3:    rec_i.rt = UA_EXC_IRQ;
				4'd4:    rec_i.rt = UA_EXC_RESET;
				4'd5:    rec_i.rt = UA_EXC_IRQM;
				default: rec_i.rt = UA_EXC_FMT0;
			endcase
			exc_go = 1'b1; inj = 1'b1;
			@(negedge clk) begin exc_go = 1'b0; inj = 1'b0; end
			@(negedge clk);
		end
		drain();
		if (bad != 0) $display("(exception routines: instructions 0 to 23)");
		if (total != 24) begin $display("FAIL useq: %0d of 24 exception routines ended", total); $finish; end
		for (int m = 1; m >= 0; m--) begin
			smode = 1'(m); master = 1'b0;
			left = NR;
			drain();
		end
		n = passes * 65536 + more;
		while (n > 0 && bad < 200) begin
			smode = !one_in(3); master = one_in(2);
			left = n < 256 ? n : 256;
			n -= left;
			drain();
		end
		if (bad != 0) $display("FAIL useq: %0d mismatches in %0d instructions (X080=%0d)", bad, total, X080);
		else begin
			$write("PASS useq: X080=%0d, %0d instructions, %0d of them exceptions, %0d uops; operations without a unit yet:", X080, total, nexc, nuop);
			for (int i = 0; i < 128; i++) if (no_unit[i]) $write(" %0d", i);
			$display("");
		end
		if (nexc > 0) begin
			$write("of the list, no unit yet:");
			for (int i = 0; i < NR; i++) if (no_row[i]) $write(" %s;", rows[i].name);
			$display("");
		end
		$finish;
	end
endmodule
