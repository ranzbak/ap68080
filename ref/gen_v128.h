// Written by tools/v128.py: do not edit
#pragma once
namespace ap68080::v128 {
enum Kind { EA_B_D, EA_D, PAIR, STORE, LIST_V, LIST_D, LIST_A, SPLAT, MASK, TEX };
enum Op { O_ST, O_LD, O_SPLAT, O_PACKUSWB, O_PACKPIX, O_AND, O_OR, O_EOR, O_ANDN, O_NOR, O_BSEL, O_C2P, O_P2C, O_ADDB, O_ADDW, O_SUBB, O_SUBW, O_ADDUSB, O_ADDUSW, O_SUBUSB, O_SUBUSW, O_MUL88, O_MULA, O_MULHW, O_MULLW, O_UNPACKPIX, O_UNPACKBUSW, O_MERGEB, O_MERGEW, O_MERGEL, O_AVGB, O_LSR1, O_LSL1 };
struct Row { const char *name; int code, b; Kind kind; Op op; int bytes; };       // b: B and bits 15-12, -1: a register, -2: ignored
inline constexpr Row rows[] = {
	{"DATASTM", 0x40, -1, LIST_D, O_ST, 4},
	{"DATALDM", 0x42, -1, LIST_D, O_LD, 4},
	{"ADDRSTM", 0x80, -1, LIST_A, O_ST, 4},
	{"ADDRSTM", 0xC0, -1, LIST_A, O_ST, 4},
	{"ADDRLDM", 0x82, -1, LIST_A, O_LD, 4},
	{"ADDRLDM", 0xC2, -1, LIST_A, O_LD, 4},
	{"SPLATB", 0x41, 4, SPLAT, O_SPLAT, 1},
	{"SPLATW", 0x41, 12, SPLAT, O_SPLAT, 2},
	{"SPLATL", 0x41, 8, SPLAT, O_SPLAT, 4},
	{"VLOADM", 0x43, -1, LIST_V, O_LD, 16},
	{"STOREMASK", 0x44, -1, MASK, O_ST, 16},
	{"VSTOREM", 0x45, -1, LIST_V, O_ST, 16},
	{"PACKUSWB", 0x46, -1, STORE, O_PACKUSWB, 16},
	{"PACKPIX", 0x47, -1, STORE, O_PACKPIX, 16},
	{"VAND", 0x48, -1, EA_B_D, O_AND, 16},
	{"VOR", 0x49, -1, EA_B_D, O_OR, 16},
	{"VEOR", 0x4A, -1, EA_B_D, O_EOR, 16},
	{"VANDN", 0x4B, -1, EA_B_D, O_ANDN, 16},
	{"VNOR", 0x4C, -1, EA_B_D, O_NOR, 16},
	{"BSEL", 0x4D, -1, EA_B_D, O_BSEL, 16},
	{"C2P", 0x4E, 0, EA_D, O_C2P, 16},
	{"P2C", 0x4F, 0, EA_D, O_P2C, 16},
	{"VADD.B", 0x50, -1, EA_B_D, O_ADDB, 16},
	{"VADD.W", 0x51, -1, EA_B_D, O_ADDW, 16},
	{"VSUB.B", 0x52, -1, EA_B_D, O_SUBB, 16},
	{"VSUB.W", 0x53, -1, EA_B_D, O_SUBW, 16},
	{"VADDUS.B", 0x54, -1, EA_B_D, O_ADDUSB, 16},
	{"VADDUS.W", 0x55, -1, EA_B_D, O_ADDUSW, 16},
	{"VSUBUS.B", 0x56, -1, EA_B_D, O_SUBUSB, 16},
	{"VSUBUS.W", 0x57, -1, EA_B_D, O_SUBUSW, 16},
	{"VMUL88", 0x58, -1, EA_B_D, O_MUL88, 16},
	{"VMULA", 0x59, -1, EA_B_D, O_MULA, 16},
	{"VMULHW", 0x5A, -1, EA_B_D, O_MULHW, 16},
	{"VMULLW", 0x5B, -1, EA_B_D, O_MULLW, 16},
	{"UNPACKPIX", 0x60, 0, PAIR, O_UNPACKPIX, 16},
	{"UNPACKBUSW", 0x61, -2, PAIR, O_UNPACKBUSW, 16},
	{"MERGEB", 0x62, -1, PAIR, O_MERGEB, 16},
	{"MERGEW", 0x63, -1, PAIR, O_MERGEW, 16},
	{"MERGEL", 0x64, -1, PAIR, O_MERGEL, 16},
	{"VAVG.B", 0x68, -1, EA_B_D, O_AVGB, 16},
	{"VLSR1", 0x70, 1, EA_D, O_LSR1, 16},
	{"VLSL1", 0x71, 1, EA_D, O_LSL1, 16},
	{"TEX", 0x3E, -1, TEX, O_LD, 1},
	{"REX", 0x3F, -1, TEX, O_ST, 1},
};
struct Move { const char *name; int w1, w2, mask2; int bytes, skip; };            // first word >> 6; second word >> 10 and the bits of it that count
inline constexpr Move moves[] = {
	{"VMOVE8", 0x3B, 0x11, 0x3F, 8, 0},
	{"VMOVE16", 0x3B, 0x15, 0x3F, 16, 0},
	{"VMOVE16.BM", 0x3B, 0x31, 0x3F, 16, 1},
	{"VMOVE16.WM", 0x3B, 0x35, 0x3F, 16, 2},
	{"VMOVE16C", 0x13, 0x01, 0x01, 16, 0},
	{"VMOVE16C.BM", 0x2B, 0x01, 0x01, 16, 1},
	{"VMOVE16C.WM", 0x33, 0x01, 0x01, 16, 2},
};
}  // namespace ap68080::v128
