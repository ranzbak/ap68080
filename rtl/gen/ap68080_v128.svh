// Written by tools/v128.py: do not edit
// v128_dec({B, second word}): ok 0: not in the table, or a fixed field with another value (line F).  Not checked here: the <ea> mode, StartReg + Count,
// d = 31 of a pair, the third word of TEX.  rb, rd: reads V[b], V[d] (STOREMask, TEX and the lists name other registers there); bytes: in memory.
// dn_ea, dn_b, dn_d: this field names a data register: number 0-7 is read from (DATALDM, TEX: written to) the low file, 8-31 the wide file.
typedef enum logic [3:0] { VK_EA_B_D = 0, VK_EA_D = 1, VK_PAIR = 2, VK_STORE = 3, VK_LIST_V = 4, VK_LIST_D = 5, VK_LIST_A = 6, VK_SPLAT = 7, VK_MASK = 8, VK_TEX = 9 } v128_kind_e;
typedef enum logic [5:0] { VO_ST = 0, VO_LD = 1, VO_SPLAT = 2, VO_PACKUSWB = 3, VO_PACKPIX = 4, VO_AND = 5, VO_OR = 6, VO_EOR = 7, VO_ANDN = 8, VO_NOR = 9, VO_BSEL = 10, VO_C2P = 11, VO_P2C = 12, VO_ADDB = 13, VO_ADDW = 14, VO_SUBB = 15, VO_SUBW = 16, VO_ADDUSB = 17, VO_ADDUSW = 18, VO_SUBUSB = 19, VO_SUBUSW = 20, VO_MUL88 = 21, VO_MULA = 22, VO_MULHW = 23, VO_MULLW = 24, VO_UNPACKPIX = 25, VO_UNPACKBUSW = 26, VO_MERGEB = 27, VO_MERGEW = 28, VO_MERGEL = 29, VO_AVGB = 30, VO_LSR1 = 31, VO_LSL1 = 32 } v128_op_e;
typedef struct packed {
	logic ok;
	v128_kind_e kind;
	v128_op_e op;
	logic rb, rd, dn_ea, dn_b, dn_d;
	logic [4:0] bytes;
} v128_t;
function automatic v128_t v128_dec(input logic [16:0] x);
	casez (x)
		17'b?????_????_01000000: v128_dec = {1'b1, VK_LIST_D, VO_ST, 1'b0, 1'b0, 3'b010, 5'd4};  // DATASTM
		17'b?????_????_01000010: v128_dec = {1'b1, VK_LIST_D, VO_LD, 1'b0, 1'b0, 3'b010, 5'd4};  // DATALDM
		17'b?????_????_10000000, 17'b?????_????_11000000: v128_dec = {1'b1, VK_LIST_A, VO_ST, 1'b0, 1'b0, 3'b000, 5'd4};  // ADDRSTM
		17'b?????_????_10000010, 17'b?????_????_11000010: v128_dec = {1'b1, VK_LIST_A, VO_LD, 1'b0, 1'b0, 3'b000, 5'd4};  // ADDRLDM
		17'b00100_????_01000001: v128_dec = {1'b1, VK_SPLAT, VO_SPLAT, 1'b0, 1'b0, 3'b100, 5'd1};  // SPLATB
		17'b01100_????_01000001: v128_dec = {1'b1, VK_SPLAT, VO_SPLAT, 1'b0, 1'b0, 3'b100, 5'd2};  // SPLATW
		17'b01000_????_01000001: v128_dec = {1'b1, VK_SPLAT, VO_SPLAT, 1'b0, 1'b0, 3'b100, 5'd4};  // SPLATL
		17'b?????_????_01000011: v128_dec = {1'b1, VK_LIST_V, VO_LD, 1'b0, 1'b0, 3'b000, 5'd16};  // VLOADM
		17'b?????_????_01000100: v128_dec = {1'b1, VK_MASK, VO_ST, 1'b1, 1'b0, 3'b001, 5'd16};  // STOREMASK
		17'b?????_????_01000101: v128_dec = {1'b1, VK_LIST_V, VO_ST, 1'b0, 1'b0, 3'b000, 5'd16};  // VSTOREM
		17'b?????_????_01000110: v128_dec = {1'b1, VK_STORE, VO_PACKUSWB, 1'b1, 1'b1, 3'b000, 5'd16};  // PACKUSWB
		17'b?????_????_01000111: v128_dec = {1'b1, VK_STORE, VO_PACKPIX, 1'b1, 1'b1, 3'b000, 5'd16};  // PACKPIX
		17'b?????_????_01001000: v128_dec = {1'b1, VK_EA_B_D, VO_AND, 1'b1, 1'b0, 3'b000, 5'd16};  // VAND
		17'b?????_????_01001001: v128_dec = {1'b1, VK_EA_B_D, VO_OR, 1'b1, 1'b0, 3'b000, 5'd16};  // VOR
		17'b?????_????_01001010: v128_dec = {1'b1, VK_EA_B_D, VO_EOR, 1'b1, 1'b0, 3'b000, 5'd16};  // VEOR
		17'b?????_????_01001011: v128_dec = {1'b1, VK_EA_B_D, VO_ANDN, 1'b1, 1'b0, 3'b000, 5'd16};  // VANDN
		17'b?????_????_01001100: v128_dec = {1'b1, VK_EA_B_D, VO_NOR, 1'b1, 1'b0, 3'b000, 5'd16};  // VNOR
		17'b?????_????_01001101: v128_dec = {1'b1, VK_EA_B_D, VO_BSEL, 1'b1, 1'b1, 3'b000, 5'd16};  // BSEL
		17'b00000_????_01001110: v128_dec = {1'b1, VK_EA_D, VO_C2P, 1'b0, 1'b0, 3'b000, 5'd16};  // C2P
		17'b00000_????_01001111: v128_dec = {1'b1, VK_EA_D, VO_P2C, 1'b0, 1'b0, 3'b000, 5'd16};  // P2C
		17'b?????_????_01010000: v128_dec = {1'b1, VK_EA_B_D, VO_ADDB, 1'b1, 1'b0, 3'b000, 5'd16};  // VADD.B
		17'b?????_????_01010001: v128_dec = {1'b1, VK_EA_B_D, VO_ADDW, 1'b1, 1'b0, 3'b000, 5'd16};  // VADD.W
		17'b?????_????_01010010: v128_dec = {1'b1, VK_EA_B_D, VO_SUBB, 1'b1, 1'b0, 3'b000, 5'd16};  // VSUB.B
		17'b?????_????_01010011: v128_dec = {1'b1, VK_EA_B_D, VO_SUBW, 1'b1, 1'b0, 3'b000, 5'd16};  // VSUB.W
		17'b?????_????_01010100: v128_dec = {1'b1, VK_EA_B_D, VO_ADDUSB, 1'b1, 1'b0, 3'b000, 5'd16};  // VADDUS.B
		17'b?????_????_01010101: v128_dec = {1'b1, VK_EA_B_D, VO_ADDUSW, 1'b1, 1'b0, 3'b000, 5'd16};  // VADDUS.W
		17'b?????_????_01010110: v128_dec = {1'b1, VK_EA_B_D, VO_SUBUSB, 1'b1, 1'b0, 3'b000, 5'd16};  // VSUBUS.B
		17'b?????_????_01010111: v128_dec = {1'b1, VK_EA_B_D, VO_SUBUSW, 1'b1, 1'b0, 3'b000, 5'd16};  // VSUBUS.W
		17'b?????_????_01011000: v128_dec = {1'b1, VK_EA_B_D, VO_MUL88, 1'b1, 1'b0, 3'b000, 5'd16};  // VMUL88
		17'b?????_????_01011001: v128_dec = {1'b1, VK_EA_B_D, VO_MULA, 1'b1, 1'b0, 3'b000, 5'd16};  // VMULA
		17'b?????_????_01011010: v128_dec = {1'b1, VK_EA_B_D, VO_MULHW, 1'b1, 1'b0, 3'b000, 5'd16};  // VMULHW
		17'b?????_????_01011011: v128_dec = {1'b1, VK_EA_B_D, VO_MULLW, 1'b1, 1'b0, 3'b000, 5'd16};  // VMULLW
		17'b00000_????_01100000: v128_dec = {1'b1, VK_PAIR, VO_UNPACKPIX, 1'b0, 1'b0, 3'b000, 5'd16};  // UNPACKPIX
		17'b?????_????_01100001: v128_dec = {1'b1, VK_PAIR, VO_UNPACKBUSW, 1'b0, 1'b0, 3'b000, 5'd16};  // UNPACKBUSW
		17'b?????_????_01100010: v128_dec = {1'b1, VK_PAIR, VO_MERGEB, 1'b1, 1'b0, 3'b000, 5'd16};  // MERGEB
		17'b?????_????_01100011: v128_dec = {1'b1, VK_PAIR, VO_MERGEW, 1'b1, 1'b0, 3'b000, 5'd16};  // MERGEW
		17'b?????_????_01100100: v128_dec = {1'b1, VK_PAIR, VO_MERGEL, 1'b1, 1'b0, 3'b000, 5'd16};  // MERGEL
		17'b?????_????_01101000: v128_dec = {1'b1, VK_EA_B_D, VO_AVGB, 1'b1, 1'b0, 3'b000, 5'd16};  // VAVG.B
		17'b00001_????_01110000: v128_dec = {1'b1, VK_EA_D, VO_LSR1, 1'b0, 1'b0, 3'b000, 5'd16};  // VLSR1
		17'b00001_????_01110001: v128_dec = {1'b1, VK_EA_D, VO_LSL1, 1'b0, 1'b0, 3'b000, 5'd16};  // VLSL1
		17'b?????_????_00111110: v128_dec = {1'b1, VK_TEX, VO_LD, 1'b0, 1'b0, 3'b011, 5'd1};  // TEX
		17'b?????_????_00111111: v128_dec = {1'b1, VK_TEX, VO_ST, 1'b0, 1'b0, 3'b011, 5'd1};  // REX
		default: v128_dec = {1'b0, VK_EA_B_D, VO_ST, 1'b0, 1'b0, 3'b0, 5'd0};
	endcase
endfunction
// vmove_dec(first word, second word): one of the moves between CAS and CMP2.  Not checked here: the modes.
typedef struct packed {
	logic ok, cnt;          // cnt: counted, by the data register {w2[11], w2[15:12]}: 0-7 low file, 8-31 wide file
	logic [1:0] mask;       // 1: bytes that are 0, 2: words that are F81F are not written
	logic [4:0] bytes;
} vmove_t;
function automatic vmove_t vmove_dec(input logic [15:0] w1, w2);
	if (w1[5:0] == 6'h3C) vmove_dec = '0;     // CAS2
	else casez ({w1[15:6], w2[15:10]})
		16'b0000111011_010001: vmove_dec = {1'b1, 1'b0, 2'd0, 5'd8};  // VMOVE8
		16'b0000111011_010101: vmove_dec = {1'b1, 1'b0, 2'd0, 5'd16};  // VMOVE16
		16'b0000111011_110001: vmove_dec = {1'b1, 1'b0, 2'd1, 5'd16};  // VMOVE16.BM
		16'b0000111011_110101: vmove_dec = {1'b1, 1'b0, 2'd2, 5'd16};  // VMOVE16.WM
		16'b0000010011_?????1: vmove_dec = {1'b1, 1'b1, 2'd0, 5'd16};  // VMOVE16C
		16'b0000101011_?????1: vmove_dec = {1'b1, 1'b1, 2'd1, 5'd16};  // VMOVE16C.BM
		16'b0000110011_?????1: vmove_dec = {1'b1, 1'b1, 2'd2, 5'd16};  // VMOVE16C.WM
		default: vmove_dec = '0;
	endcase
endfunction
