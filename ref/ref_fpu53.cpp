// SPDX-License-Identifier: GPL-2.0-only
// The model with 53 mantissa bits against the references of tb/unit/tb_fpu53.cpp, which the RTL unit has passed:
//   tb/run_unit.sh fpu53 +seeds=5 +dump=$PWD/build/ref/fpu53.txt && build/ref/ref_fpu53 build/ref/fpu53.txt
// Every line is one instruction with its operands, FPCR and FPSR, and what it must give.
#include "ap68080_ref.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
using namespace ap68080;

struct W3 { u32 w[3]; bool operator==(const W3 &) const = default; };
struct Mem : Bus {
	std::vector<u8> m = std::vector<u8>(0x10000);
	bool read(u32 a, int n, int, u32 &d) override { d = 0; while (n--) d = d << 8 | m[a++ & 0xFFFF]; return true; }
	bool write(u32 a, int n, int, u32 d) override { while (n--) m[a++ & 0xFFFF] = d >> 8 * n; return true; }
	void put(u32 a, u32 d) { write(a, 4, 0, d); }
	u32  get(u32 a) { u32 d; read(a, 4, 0, d); return d; }
};

int main(int argc, char **argv) {
	FILE *f = argc > 1 ? fopen(argv[1], "r") : nullptr;
	if (!f) { puts("usage: ref_fpu53 <dump of tb_fpu53>"); return 2; }
	static Mem mem;
	Ref cpu(mem, Config{.fp_bits = 53, .fint_hw = false});
	u32 v[40];
	unsigned long n = 0, bad = 0, kinds[4] = {}, denorm = 0, open[3] = {};
	auto reg = [](const u32 *w) { return FpReg{u16(w[0] >> 16), u64(w[1]) << 32 | w[2]}; };
	for (;;) {
		for (int i = 0; i < 40; i++) if (fscanf(f, "%x", &v[i]) != 1) goto end;
		{
		const u32 cls = v[0], op = v[1], fmt = v[2], sr = v[3], dr = v[4], fpcr = v[5], fpsr = v[6];
		const u32 kind = v[16], vec = v[17], *fr = v + 25;           // cmd1 cmd3 stag dtag flags grs fpt et wbt
		// the unit bench leaves the source register out of the command words
		if (cls == 0) v[25] |= sr << 10;
		if (cls == 3) { v[25] = (v[25] & ~0x380u) | sr << 7; v[26] = (v[26] & ~0x380u) | sr << 7; }
		n++;
		kinds[kind & 3]++;
		mem.put(0, 0x8000);
		mem.put(4, 0x1000);
		for (int i = 2; i < 64; i++) mem.put(4 * i, 0x2000);
		// FMOVE.L #0,FPCR leaves the state after reset; then the instruction, FNOP, and in the handler FSAVE -(A7)
		mem.put(0x1000, 0xF23C9000); mem.put(0x1004, 0);
		mem.put(0x1008, (cls && fmt != 7 ? 0xF210u : 0xF200u) << 16 | cls << 13 | (cls ? fmt : sr) << 10 | (cls == 3 ? sr : dr) << 7 | op);
		mem.put(0x100C, 0xF2800000);
		mem.put(0x2000, 0xF3274E71);
		cpu.reset();
		cpu.step();
		for (int i = 0; i < 3; i++) mem.put(0x3000 + 4 * i, cls == 2 ? v[7 + i] : 0);
		cpu.r[8] = 0x3000;
		cpu.fp[sr] = reg(v + 10);
		cpu.fp[dr] = reg(v + 13);
		cpu.fpcr = fpcr;
		cpu.fpsr = fpsr;
		const FpReg old = cpu.fp[dr];
		int got = cpu.step().vec;
		const u32 fpsr1 = cpu.fpsr;
		const FpReg res = cpu.fp[dr];
		if (got < 0) got = cpu.step().vec;
		int want = kind == 0 ? -1 : kind == 1 ? 11 : kind == 2 ? 55 : int(vec);
		const char *what = nullptr;
		bool cmp = cls != 3 && (op == 0x38 || op == 0x3A);
		if (got != want) what = "vector";
		else if (fpsr1 != v[18]) what = "FPSR";
		else if (cls != 3 && !(res == (kind || cmp ? old : reg(v + 22)))) what = "result";
		else if (cls == 3 && kind != 1 && kind != 2) {
			static const int size[8] = {4, 4, 12, 12, 2, 8, 1, 12};
			// SNAN and OPERR into an integer: the exception's handler writes the operand (UM 9.7.2.2, 9.7.3.2)
			bool none = kind == 3 && (vec == 52 || vec == 54) && (fmt == 0 || fmt == 4 || fmt == 6);
			for (int i = 0; i < size[fmt] && !none; i++) if (mem.m[0x3000 + i] != u8(v[19 + i / 4] >> (24 - 8 * (i & 3)))) what = "stored";
		}
		W3 fpt{}, et{}, wbt{};
		u32 w[25] = {};
		if (!what && kind) {
			cpu.step();                                          // FSAVE
			u32 a = cpu.r[15];
			int len = (mem.get(a) >> 16 & 0xFF) / 4;
			for (int i = 0; i < len; i++) w[25 - len + i] = mem.get(a + 4 + 4 * i);     // the words of the BUSY frame, UNIMP is its end
			fpt = {w[19], w[20], w[21]}, et = {w[22], w[23], w[24]}, wbt = {w[7], w[8], w[9]};
			W3 xf{fr[6], fr[7], fr[8]}, xe{fr[9], fr[10], fr[11]};
			// a denormal single or double: the manual has exponent 0 (figure 9-9), doc/ARCHITECTURE.md section 9 its value
			if (cls == 2 && (fmt == 1 || fmt == 5) && kind == 2 && !(v[7] << 1 >> (fmt == 1 ? 24 : 21))) { denorm++; xe.w[0] &= 0x80000000; }
			bool packed = cls == 2 && fmt == 3;                  // undefined fields (UM 9.8); DTAG: see doc/VERIFICATION.md
			if (packed) { fpt.w[0] = fpt.w[1] = xf.w[0] = xf.w[1] = et.w[0] = xe.w[0] = 0; w[15] = fr[2] << 29; w[17] = fr[3] << 29; }
			if (w[16] >> 16 != fr[0] || w[13] >> 16 != fr[1]) what = "frame: command words";
			else if (w[15] >> 29 != fr[2] || w[17] >> 29 != fr[3]) what = "frame: tags";
			else if (!(et == xe)) what = "frame: ETEMP";
			else if (!(fpt == xf) && cls != 3) what = "frame: FPTEMP";
		}
		// Where the unit and the manual differ, or the manual is silent (doc/VERIFICATION.md section 3)
		if (what) {
			if (cls == 3 && fmt == 3 && op == 4 && !strcmp(what, "frame: command words")) { open[0]++; continue; }
			if (cls == 2 && kind == 1 && fr[2] >= 4 && !strcmp(what, "frame: ETEMP")) { open[1]++; continue; }
			if ((op == 0x24 || op == 0x27) && (fpsr1 & 0x1000) && !strcmp(what, "result")) { open[2]++; continue; }
		}
		if (what && bad++ < 20) {
			printf("MISMATCH %s: class %x op %02x fmt %x fpcr %04x fpsr %08x  memory %08x_%08x_%08x\n", what, cls, op, fmt, fpcr, fpsr, v[7], v[8], v[9]);
			printf("   source %08x_%08x_%08x destination %08x_%08x_%08x\n", v[10], v[11], v[12], v[13], v[14], v[15]);
			printf("   must be: vector %d fpsr %08x result %08x_%08x_%08x stored %08x_%08x_%08x\n", want, v[18], v[22], v[23], v[24], v[19], v[20], v[21]);
			printf("   model:   vector %d fpsr %08x result %04x_%016llx stored %08x_%08x_%08x\n", got, fpsr1, res.se, (unsigned long long)res.m,
			       mem.get(0x3000), mem.get(0x3004), mem.get(0x3008));
			if (kind) {
				printf("   frame must be: %04x %04x tags %x %x flags %x grs %x fpt %08x_%08x_%08x et %08x_%08x_%08x wbt %08x_%08x_%08x\n",
				       fr[0], fr[1], fr[2], fr[3], fr[4], fr[5], fr[6], fr[7], fr[8], fr[9], fr[10], fr[11], fr[12], fr[13], fr[14]);
				printf("   model:         %04x %04x tags %x %x flags %x        fpt %08x_%08x_%08x et %08x_%08x_%08x wbt %08x_%08x_%08x\n",
				       w[16] >> 16, w[13] >> 16, w[15] >> 29, w[17] >> 29, w[18] >> 20 & 0x7F, fpt.w[0], fpt.w[1], fpt.w[2], et.w[0], et.w[1], et.w[2],
				       wbt.w[0], wbt.w[1], wbt.w[2]);
			}
		}
		}
	}
end:
	printf("%lu instructions: %lu done, %lu unimplemented, %lu data type, %lu exceptions\n", n, kinds[0], kinds[1], kinds[2], kinds[3]);
	printf("known differences, not counted: %lu denormal operand's exponent, %lu FMOVE.P with k = 4, %lu unnormal or denormal operand of an unimplemented instruction, "
	       "%lu overflow of FSGLDIV or FSGLMUL\n", denorm, open[0], open[1], open[2]);
	printf("%s model with 53 bits: %lu mismatches\n", bad || !n ? "FAIL" : "PASS", bad);
	return bad || !n;
}
