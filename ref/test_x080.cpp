// SPDX-License-Identifier: GPL-2.0-or-later
// Unit tests of the 68080 additions of the reference model (doc/ISA.md sections 3 and 6), one instruction each.
// "manual" marks the example of the instruction's page in the 68080 manual (ApolloKnowledgeBase core/cpu-68080/prm/).
// Every test compares the whole programmer's model and the whole memory: what is not expected to change must not.
// With an argument: prints the tests instead, for tb/tools/gen_x080_rows.py, which makes programs for the core of them.
#include "ap68080_ref.h"
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <initializer_list>

using namespace ap68080;
using W = std::initializer_list<int>;

namespace {
constexpr u32 CODE = 0x1000, HANDLER = 0x2000, BUF = 0x4000, STACK = 0x8000;
struct Mem : Bus {
	u8 m[1 << 16];
	bool read(u32 a, int n, int, u32 &d) override {
		if (a + n > sizeof m) return false;
		d = 0;
		for (int i = 0; i < n; i++) d = d << 8 | m[a + i];
		return true;
	}
	bool write(u32 a, int n, int, u32 d) override {
		if (a + n > sizeof m) return false;
		for (int i = 0; i < n; i++) m[a + i] = d >> 8 * (n - 1 - i);
		return true;
	}
};
struct World {
	u32 r[16];
	Ref::Wide w;
	u16 sr;
	FpReg fp[32];
	u32 fpsr, fpcr;
	Ref::Vec v[32];
	u8 m[1 << 16];
};
World in, out;
Mem mem;
Config cfg{.fp_bits = 53, .fint_hw = true, .x080 = true, .pcr_mode = 1};
const char *name = "", *part = "";
int tests, failed;
bool dump;

// register numbers as AMMX has them: D0-D7 = 0 to 7, E0-E23 = 8 to 31
constexpr int E0 = 8;
void put_q(World &x, int n, u64 v) { if (n < 8) { x.w.hi[n] = v >> 32; x.r[n] = u32(v); } else x.w.e[n - 8] = v; }
void q(int n, u64 v) { put_q(in, n, v); put_q(out, n, v); }
void xq(int n, u64 v) { put_q(out, n, v); }                      // x...: expected
void d(int n, u32 v) { in.r[n] = out.r[n] = v; }
void xd(int n, u32 v) { out.r[n] = v; }
void a(int n, u32 v) { d(8 + n, v); }
void xa(int n, u32 v) { xd(8 + n, v); }
void b(int n, u32 v) { in.w.b[n] = out.w.b[n] = v; }
void xb(int n, u32 v) { out.w.b[n] = v; }
void acc(int n, int64_t v) { in.w.acc[n] = out.w.acc[n] = v; }
void xacc(int n, int64_t v) { out.w.acc[n] = v; }
void put_m(World &x, u32 at, u64 v, int n) { for (int i = 0; i < n; i++) x.m[at + i] = v >> 8 * (n - 1 - i); }
bool set[1 << 16];                                               // memory that the test gives
void m(u32 at, u64 v, int n = 8) { put_m(in, at, v, n); put_m(out, at, v, n); std::fill_n(set + at, n, true); }
void xm(u32 at, u64 v, int n = 8) { put_m(out, at, v, n); }
void sr(int v) { in.sr = out.sr = v; }
void xcc(int ccr) { out.sr = (out.sr & 0xFF00) | ccr; }          // X 16, N 8, Z 4, V 2, C 1

void test(const char *n) {
	name = n;
	std::fill_n(set, sizeof set, false);
	for (int i = 0; i < 16; i++) in.r[i] = 0x10101010 * (i & 7) + 0x01020300 + i;
	in.r[15] = STACK;
	in.w = {};
	for (int i = 0; i < 8; i++) { in.w.hi[i] = 0xD0D0D000 + i; in.w.b[i] = 0xB0B0B000 + i; }
	for (int i = 0; i < 24; i++) in.w.e[i] = 0xE0E1E2E3E4E5E600 + i;
	in.sr = 0x271F;                                              // every flag set: one that is cleared shows
	for (auto &f : in.fp) f = {0x7FFF, 0xFFFFFFFFFFFFF800};
	in.fpsr = in.fpcr = 0;
	for (int i = 0; i < 512; i++) in.v[i / 16][i % 16] = 0xC3 ^ i * 13 ^ i >> 8;
	for (u32 i = 0; i < sizeof in.m; i++) in.m[i] = i * 7 ^ i >> 8;
	put_m(in, 0, u64(STACK) << 32 | CODE, 8);
	for (int v = 2; v < 64; v++) put_m(in, 4 * v, HANDLER + 16 * v, 4);
	out = in;
}

Ref *run(W words) {
	static Ref *cpu;
	delete cpu;
	u32 at = CODE;
	for (int v : words) { m(at, u16(v), 2); at += 2; }
	m(at, 0x4E714E71, 4);
	memcpy(mem.m, in.m, sizeof mem.m);
	cpu = new Ref(mem, cfg);
	cpu->reset();
	cpu->set_sr(in.sr);
	std::memcpy(cpu->r, in.r, sizeof in.r);
	cpu->w = in.w;
	std::memcpy(cpu->fp, in.fp, sizeof in.fp);
	std::copy_n(in.v, 32, cpu->vr);
	cpu->fpsr = in.fpsr;
	cpu->fpcr = in.fpcr;
	cpu->set_sp(1, STACK);
	cpu->pc = CODE;
	return cpu;
}
bool bad;
void eq(const char *what, int n, u64 got, u64 want) {
	if (got == want) return;
	if (!bad) printf("FAIL %s\n", name);
	bad = true;
	printf("     %s%d %llx, expected %llx\n", what, n, (unsigned long long)got, (unsigned long long)want);
}
void compare(const Ref &c, const Step &s, int vec, u32 pc) {
	tests++;
	bad = false;
	eq("vector ", 0, s.vec, vec);
	if (vec < 0) {
		eq("pc ", 0, c.pc, pc);
		eq("sr ", 0, c.sr, out.sr);
		for (int i = 0; i < 0x10000; i++) if (mem.m[i] != out.m[i]) { eq("memory ", i, mem.m[i], out.m[i]); break; }
		for (int i = 8; i < 16; i++) eq("a", i - 8, c.r[i], out.r[i]);
	} else {                                                     // what the frame holds: SR, PC of the instruction
		eq("stacked sr ", 0, mem.m[c.r[15]] << 8 | mem.m[c.r[15] + 1], in.sr);
		eq("stacked pc ", 0, mem.m[c.r[15] + 4] << 8 | mem.m[c.r[15] + 5], pc);
		for (int i = 8; i < 15; i++) eq("a", i - 8, c.r[i], in.r[i]);
	}
	const World &want = vec < 0 ? out : in;
	for (int i = 0; i < 8; i++) { eq("d", i, c.r[i], want.r[i]); eq("d(hi)", i, c.w.hi[i], want.w.hi[i]); eq("b", i, c.w.b[i], want.w.b[i]); }
	for (int i = 0; i < 24; i++) eq("e", i, c.w.e[i], want.w.e[i]);
	for (int i = 0; i < 2; i++) eq("acc", i, c.w.acc[i], want.w.acc[i]);
	for (int i = 0; i < 32; i++) { eq("fp(se)", i, c.fp[i].se, want.fp[i].se); eq("fp", i, c.fp[i].m, want.fp[i].m); }
	for (int i = 0; i < 512; i++) if (c.vr[i / 16][i % 16] != want.v[i / 16][i % 16]) { printf("     byte %d of ", i % 16); eq("v", i / 16, c.vr[i / 16][i % 16], want.v[i / 16][i % 16]); }
	if (vec < 0) eq("fpsr ", 0, c.fpsr, out.fpsr);
	failed += bad;
}
// part|name|x080|vector|pc|words|registers in|out|memory in|out; the registers: SR, A0-A7, B0-B7, ACC0, ACC1, D0-E23
void print(W words, int vec, u32 pc) {
	printf("%s|%s|%d|%d|%x|", part, name, cfg.x080, vec, pc);
	for (int v : words) printf("%04x ", v & 0xFFFF);
	for (const World *x : {&in, &out}) {
		printf("|%x ", x->sr);
		for (int i = 8; i < 16; i++) printf("%x ", x->r[i]);
		for (u32 v : x->w.b) printf("%x ", v);
		for (int64_t v : x->w.acc) printf("%llx ", (unsigned long long)v & 0xFFFFFFFFFFFF);
		for (int i = 0; i < 8; i++) printf("%x%08x ", x->w.hi[i], x->r[i]);
		for (u64 v : x->w.e) printf("%llx ", (unsigned long long)v);
	}
	printf("|");
	for (u32 i = 256; i < sizeof in.m; i++) if (set[i]) printf("%x:%x ", i, in.m[i]);
	printf("|");
	for (u32 i = 256; i < sizeof in.m; i++) if (in.m[i] != out.m[i]) printf("%x:%x ", i, out.m[i]);
	printf("\n");
}
void ok(W words, u32 pc = 0) {
	if (!pc) pc = CODE + 2 * u32(words.size());
	if (dump) return print(words, -1, pc);
	Ref *c = run(words);
	compare(*c, c->step(), -1, pc);
}
void trap(int vec, W words) { if (dump) return print(words, vec, CODE); Ref *c = run(words); compare(*c, c->step(), vec, CODE); }

// Operation word and extension word of an AMMX instruction: vea and registers with their real numbers
struct Vea { int w; };                                           // bit 8 and bits 5 to 0
Vea R(int n) { return {(n >> 4) << 8 | (n >> 3 & 1) << 3 | (n & 7)}; }
constexpr Vea IMMQ{0x3C}, IMMW{0x13C};
int o1(Vea v, int bn, int dn) { return 0xFE00 | v.w | (bn >> 4) << 7 | (dn >> 4) << 6; }
int o2(int bn, int dn, int code) { return (bn & 15) << 12 | (dn & 15) << 8 | code; }
// d = a op b, once with D registers, then memory, B register, immediate, and E registers
void op3(const char *n, int code, u64 va, u64 vb, u64 want, u64 old = 0x0123456789ABCDEF) {
	test(n); q(0, va); q(1, vb); q(2, old); xq(2, want);                                    ok({o1(R(0), 1, 2), o2(1, 2, code)});
	test(n); q(E0 + 9, va); q(E0 + 1, vb); q(E0 + 17, old); xq(E0 + 17, want);              ok({o1(R(17), 9, 25), o2(9, 25, code)});
	test(n); q(E0 + 23, va); q(7, vb); q(E0 + 7, old); xq(E0 + 7, want);                    ok({o1(R(31), 7, 15), o2(7, 15, code)});
	test(n); m(BUF, va); a(3, BUF); xa(3, BUF + 8); q(1, vb); q(2, old); xq(2, want);       ok({o1({0x1B}, 1, 2), o2(1, 2, code)});
	test(n); m(BUF + 1, va); b(5, BUF + 9); xb(5, BUF + 1); q(1, vb); q(2, old); xq(2, want); ok({o1({0x125}, 1, 2), o2(1, 2, code)});
	test(n); q(1, vb); q(2, old); xq(2, want); ok({o1(IMMQ, 1, 2), o2(1, 2, code), int(va >> 48), int(va >> 32), int(va >> 16), int(va)});
	test(n); q(1, vb); q(1, vb); xq(1, want);                                               // the destination is a source
	if (code != 0x29) { q(0, va); ok({o1(R(0), 1, 1), o2(1, 1, code)}); }
}

//------------------------------------------------------------------------------------------------- AMMX
void ammx() {
	part = "ammx";
	// load.md, ammx-format.md
	test("LOAD.W #1234,d1 (manual)"); xq(1, 0x1234123412341234); ok({0xFF3C, 0x0101, 0x1234});
	test("LOAD #quad"); xq(E0 + 23, 0x8001020304050607); ok({0xFE7C, 0x0F01, 0x8001, 0x0203, 0x0405, 0x0607});
	for (int n = 0; n < 32; n++) for (int k = 0; k < 32; k += 5) {
		test("LOAD register"); xq(k, n < 8 ? u64(in.w.hi[n]) << 32 | in.r[n] : in.w.e[n - 8]); ok({o1(R(n), 0, k), o2(0, k, 1)});
	}
	u64 v = 0x8899AABBCCDDEEFF;
	test("LOAD (a0)"); a(0, BUF); m(BUF, v); xq(3, v); ok({0xFE10, 0x0301});
	test("LOAD (a7)+"); m(STACK, v); xq(3, v); xa(7, STACK + 8); ok({0xFE1F, 0x0301});
	test("LOAD -(a1), line crossing"); a(1, BUF + 21); xa(1, BUF + 13); m(BUF + 13, v); xq(3, v); ok({0xFE21, 0x0301});
	test("LOAD -6(a1)"); a(1, BUF + 6); m(BUF, v); xq(3, v); ok({0xFE29, 0x0301, -6});
	test("LOAD 4(a1,d2.w*8)"); a(1, BUF); d(2, 0x7FFF0002); m(BUF + 20, v); xq(3, v); ok({0xFE31, 0x0301, 0x2604});
	test("LOAD abs.w"); m(BUF, v); xq(3, v); ok({0xFE38, 0x0301, BUF});
	test("LOAD abs.l"); m(BUF, v); xq(3, v); ok({0xFE39, 0x0301, 0, BUF});
	test("LOAD d16(pc)"); m(CODE + 4 + 0x100, v); xq(3, v); ok({0xFE3A, 0x0301, 0x100});
	test("LOAD d8(pc,a0.l)"); a(0, 0x200); m(CODE + 4 + 0x210, v); xq(3, v); ok({0xFE3B, 0x0301, 0x8810});
	test("LOAD (b7)+"); b(7, BUF); xb(7, BUF + 8); m(BUF, v); xq(3, v); ok({0xFF1F, 0x0301});
	test("LOAD 2(b0)"); b(0, BUF); m(BUF + 2, v); xq(3, v); ok({0xFF28, 0x0301, 2});
	test("LOAD 2(b0,d1.l)"); b(0, BUF); d(1, 16); m(BUF + 18, v); xq(3, v); ok({0xFF30, 0x0301, 0x1802});
	test("LOAD ([4,a0],8)"); a(0, BUF); m(BUF + 4, BUF + 64, 4); m(BUF + 72, v); xq(3, v); ok({0xFE30, 0x0301, 0x0162, 4, 8});

	// store.md
	test("STORE d1,(a2)"); a(2, BUF); q(1, v); xm(BUF, v); ok({0xFE12, 0x1004});
	test("STORE e17,(b2)+"); b(2, BUF + 3); xb(2, BUF + 11); q(E0 + 17, v); xm(BUF + 3, v); ok({0xFF9A, 0x9004});
	test("STORE d1,-(a7)"); q(1, v); xm(STACK - 8, v); xa(7, STACK - 8); ok({0xFE27, 0x1004});
	test("STORE d1,e2"); q(1, v); xq(E0 + 2, v); ok({0xFE0A, 0x1004});

	// loadi.md, storei.md: numbers 0 to 7 D, 8 to 15 A, 16 to 23 B, 40 to 63 E, modulo 64
	test("LOADI (a0),d1 with 47 (manual)"); a(0, BUF); m(BUF, v); q(1, 47); xq(E0 + 7, v); ok({0xFE10, 0x1101});
	test("LOADI with 64 + 2"); a(0, BUF); m(BUF, v); q(1, 66); xq(2, v); ok({0xFE10, 0x1101});
	test("LOADI with 63, from e8"); a(0, BUF); m(BUF, v); q(E0 + 8, 63); xq(E0 + 23, v); ok({0xFE50, 0x1001});
	test("LOADI with 11: A3"); a(0, BUF); m(BUF, v); q(1, 11); xa(3, u32(v)); ok({0xFE10, 0x1101});
	test("LOADI with 21: B5"); a(0, BUF); m(BUF, v); q(1, 21); xb(5, u32(v)); ok({0xFE10, 0x1101});
	test("LOADI (a0)+ with 8: the value read, not the address"); a(0, BUF); m(BUF, v); q(1, 8); xa(0, u32(v)); ok({0xFE18, 0x1101});
	test("LOADI -(b5) with 21: the same"); b(5, BUF + 8); m(BUF, v); q(1, 21); xb(5, u32(v)); ok({0xFF25, 0x1101});
	test("LOADI (b5)+ with 0"); b(5, BUF); m(BUF, v); q(1, 0); xb(5, BUF + 8); xq(0, v); ok({0xFF1D, 0x1101});
	test("LOADI e8,(e1) with 13: A5"); q(E0 + 8, v); q(E0 + 1, 13); xa(5, u32(v)); ok({0xFF00, 0x1901});
	test("LOADI #quad with 22: B6"); q(1, 22); xb(6, u32(v)); ok({0xFE3C, 0x1101, u16(v >> 48), u16(v >> 32), u16(v >> 16), u16(v)});
	test("LOADI with 15: A7, the stack pointer in use"); a(0, BUF); m(BUF, 0x8899AABB00000000 | (STACK - 64)); q(1, 15); xa(7, STACK - 64); ok({0xFE10, 0x1101});
	test("LOADI with 24: no register"); a(0, BUF); q(1, 24); ok({0xFE10, 0x1101});
	test("STOREI d0,(a1) with 47 (manual)"); a(1, BUF); q(0, 47); q(E0 + 7, v); xm(BUF, v); ok({0xFE11, 0x0104});
	test("STOREI with 64"); a(1, BUF); q(0, 0xD0D0D00000000040); xm(BUF, 0xD0D0D00000000040); ok({0xFE11, 0x0104});
	test("STOREI with 9: A1"); a(1, BUF); q(0, 9); xm(BUF, BUF); ok({0xFE11, 0x0104});
	test("STOREI with 16: B0, from e16"); a(1, BUF); q(E0 + 16, 16); xm(BUF, in.w.b[0]); ok({0xFE91, 0x8104});
	test("STOREI to a register: E2"); q(0, E0 + 5 + 32); q(E0 + 5, v); q(E0 + 2, ~v); xq(E0 + 2, v); ok({0xFE0A, 0x0104});
	test("STOREI A3 to a register"); q(0, 11); q(2, v); xq(2, in.r[11]); ok({0xFE02, 0x0104});
	test("STOREI (a1)+ with 9: the address before"); a(1, BUF); q(0, 9); xm(BUF, BUF); xa(1, BUF + 8); ok({0xFE19, 0x0104});
	test("STOREI -(b1) with 17: the address before"); b(1, BUF + 8); q(0, 17); xm(BUF, BUF + 8); xb(1, BUF); ok({0xFF21, 0x0104});
	test("STOREI -(b1) with 2"); b(1, BUF + 8); q(0, 2); q(2, v); xm(BUF, v); xb(1, BUF); ok({0xFF21, 0x0104});
	test("STOREI with 15: A7"); a(1, BUF); q(0, 15); xm(BUF, STACK); ok({0xFE11, 0x0104});
	test("STOREI with 30: no register, 0"); a(1, BUF); q(0, 30); xm(BUF, 0); ok({0xFE11, 0x0104});

	// storem.md, storeilm.md, storec.md, storem3.md
	u64 s = 0x1122334455667788;
	test("STOREM 7C (manual)"); a(2, BUF); q(E0 + 10, s); q(E0 + 11, 0xFFFFFFFFFFFFFF7C); xm(BUF + 1, 0x2233445566, 5); ok({0xFED2, 0x2305});
	test("STOREM 81"); a(2, BUF); q(0, s); q(1, 0x81); xm(BUF, 0x11, 1); xm(BUF + 7, 0x88, 1); ok({0xFE12, 0x0105});
	test("STOREM 0, (a2)+"); a(2, BUF); xa(2, BUF + 8); q(0, s); q(1, 0x100); ok({0xFE1A, 0x0105});
	test("STOREM to a register: no mask"); q(0, s); q(1, 0x81); xq(2, s); ok({0xFE02, 0x0105});
	test("STOREILM (manual)"); a(2, BUF); q(0, s); q(1, 0x0101000101000001); xm(BUF + 2, 0x33, 1); xm(BUF + 5, 0x6677, 2); ok({0xFE12, 0x0125});
	test("STOREILM only bit 0 counts"); a(2, BUF); q(0, s); q(1, 0xFEFFFFFFFFFFFFFF); xm(BUF, 0x11, 1); ok({0xFE12, 0x0125});
	test("STOREILM to a register"); q(0, s); q(1, ~0ull); xq(E0, s); ok({0xFE08, 0x0125});
	test("STOREC 3 (manual)"); a(2, BUF); q(0, s); q(1, 3); xm(BUF, 0x112233, 3); ok({0xFE12, 0x0124});
	test("STOREC 0"); a(2, BUF); q(0, s); q(1, 0xFFFFFFFF00000000); ok({0xFE12, 0x0124});
	test("STOREC 8"); a(2, BUF); q(0, s); q(1, 8); xm(BUF, s); ok({0xFE12, 0x0124});
	test("STOREC 256 + 1, a long"); a(2, BUF); q(0, s); q(1, 257); xm(BUF, s); ok({0xFE12, 0x0124});
	test("STOREC -1"); a(2, BUF); q(0, s); q(1, 0xFFFFFFFF); ok({0xFE12, 0x0124});
	test("STOREC -25"); a(2, BUF); q(0, s); q(1, 0xFFFFFFE7); ok({0xFE12, 0x0124});
	test("STOREC (a2)+ steps by 8"); a(2, BUF); xa(2, BUF + 8); q(0, s); q(1, 1); xm(BUF, 0x11, 1); ok({0xFE1A, 0x0124});
	test("STOREC -(b2) steps by 8"); b(2, BUF + 8); xb(2, BUF); q(0, s); q(1, 2); xm(BUF, 0x1122, 2); ok({0xFF22, 0x0124});
	test("STOREC to a register: all"); q(0, s); q(1, 0); xq(2, s); ok({0xFE02, 0x0124});
	u64 g = 0xF81F003412008765;
	test("STOREM3 long (manual)"); a(0, BUF); q(0, g); xm(BUF, g >> 32, 4); ok({0xFE10, 0x0026});
	test("STOREM3 byte (manual)"); a(0, BUF); q(0, g); xm(BUF, 0xF81F, 2); xm(BUF + 3, 0x3412, 2); xm(BUF + 6, 0x8765, 2); ok({0xFE10, 0x0126});
	test("STOREM3 word (manual)"); a(0, BUF); q(0, g); xm(BUF + 2, g & 0xFFFFFFFFFFFF, 6); ok({0xFE10, 0x0226});
	test("STOREM3 15 bits (manual)"); a(0, BUF); q(0, g); xm(BUF + 2, 0x00341200, 4); ok({0xFE10, 0x0326});
	test("STOREM3: bits 11 and 10 ignored"); a(0, BUF); q(0, g); xm(BUF + 2, 0x00341200, 4); ok({0xFE10, 0x0F26});
	test("STOREM3 to a register"); q(0, g); xq(1, g); ok({0xFE01, 0x0126});

	// packuswb.md, pack3216.md, unpack1632.md
	test("PACKUSWB (manual)"); a(2, BUF); q(0, 0xF80007E000FE0012); q(1, 0x0001000200034567); xm(BUF, 0x00FFFE12010203FF); ok({0xFE12, 0x0106});
	test("PACKUSWB edges, register"); q(E0 + 4, 0x00FF0100FFFF8000); q(7, 0x7FFF000000800101); xq(E0 + 17, 0xFFFF0000FF0080FF); ok({0xFF09, 0xC706});
	test("PACK3216 (manual)"); q(0, 0x12FF00003400FF00); q(1, 0x56FF00FF780000FF); xq(E0 + 2, 0xF80007E0F81F001F); ok({0xFE0A, 0x0107});
	test("PACK3216 cuts low bits, (a2)+"); a(2, BUF); xa(2, BUF + 8); q(0, 0xFF070307FF080408); q(1, 0x0000000000F8FCF8); xm(BUF, 0x000008210000FFFF); ok({0xFE1A, 0x0107});
	test("UNPACK1632 (manual)"); q(0, 0xF80007E0F81F001F); xq(2, 0x00FF00000000FF00); xq(3, 0x00FF00FF000000FF); ok({0xFE00, 0x021E});
	test("UNPACK1632 repeats the top bits"); a(1, BUF); m(BUF, 0x0821FFFF80108410); xq(E0 + 16, 0x0008040800FFFFFF); xq(E0 + 17, 0x0084008400848284); ok({0xFE51, 0x081E});

	// pand.md, pandn.md, por.md, peor.md, pavgb.md
	u64 la = 0x12FF12FF00FF00FF, lb = 0x1212FFFF0000FFFF;
	op3("PAND (manual)", 0x08, la, lb, 0x121212FF000000FF);
	op3("PANDN (manual)", 0x0B, la, lb, 0x0000ED000000FF00);
	op3("POR", 0x09, la, lb, 0x12FFFFFF00FFFFFF);
	op3("PEOR", 0x0A, la, lb, 0x00EDED0000FFFF00);
	op3("PAVGB (manual)", 0x0C, 0x0123456740506070, 0x005365E8416282A3, 0x013B55A84159718A);
	op3("PAVGB edges", 0x0C, 0xFFFF000001007F80, 0xFFFE000100008081, 0xFFFF000101008081);

	// padd.md, psub.md (codes 15 and 17: unsigned, doc/ISA.md C16)
	u64 pa = 0x0123456789ABCDEF, pb = 0xFC12FF02FF050012;
	op3("PADDB (manual)", 0x10, pa, pb, 0xFD35446988B0CD01);
	op3("PADDW", 0x11, pa, pb, 0xFD35446988B0CE01);
	op3("PADDUSB (manual)", 0x14, pa, pb, 0xFD35FF69FFB0CDFF);
	op3("PADDUSW (manual)", 0x15, pa, pb, 0xFD35FFFFFFFFCE01);
	u64 sa = 0x0123456789AB0412, sb = 0x04120102FF050123;
	op3("PSUBB (manual)", 0x12, sa, sb, 0x03EFBC9B765AFD11);
	op3("PSUBW", 0x13, sa, sb, 0x02EFBB9B755AFD11);
	op3("PSUBUSB (manual)", 0x16, sa, sb, 0x0300000076000011);
	op3("PSUBUSW (manual)", 0x17, sa, sb, 0x02EF0000755A0000);

	// pmul.md, pmula.md
	u64 ma = 0x000200200200FFFF, mb = 0x1234123412341234;
	op3("PMULH (manual)", 0x1A, ma, mb, 0x000000020024FFFF);
	op3("PMULL (manual)", 0x1B, ma, mb, 0x246846806800EDCC);
	op3("PMUL88 (manual)", 0x18, ma, mb, 0x002402462468FFED);
	op3("PMULH edges", 0x1A, 0x80008000FFFF7FFF, 0x80007FFFFFFF7FFF, 0x4000C00000003FFF);
	op3("PMUL88 edges", 0x18, 0x80008000FFFF7FFF, 0x80007FFFFFFF7FFF, 0x000000800000FF00);
	op3("PMULA (manual), alpha 255", 0x19, 0x401062DCFF112233, 0x55FF80B077ABCDEF, 0x004F82FF00ABCDEF);
	op3("PMULA alpha 0 and 254", 0x19, 0x00102030FE000000, 0xFFFFFFFFFFFF8001, 0x0010203000FD7F00);

	// bfly.md
	test("BFLYB (manual)"); a(0, BUF); m(BUF, 0x0404040314040588); q(E0 + 1, 0x00FF7F3374556677); xq(E0 + 6, 0x0403833688596BFF); xq(E0 + 7, 0xFCFB7B30605161EF); ok({0xFE10, 0x9E1C});
	test("BFLYW"); q(0, 0x00017FFF8000FFFF); q(1, 0x0002000180000001); xq(E0 + 22, 0x0003800000000000); xq(E0 + 23, 0x0001800200000002); ok({0xFE40, 0x1E1D});
	test("BFLYW, the pair is the source"); q(2, 0x0001000100010001); q(3, 0x0005000500050005); xq(2, 0x0006000600060006); xq(3, 0x0004000400040004); ok({0xFE02, 0x321D});

	// pcmpccb.md, pcmpccw.md
	u64 ca = 0x01050304FF0070FF, cb = 0x050103FF04708002;
	op3("PCMPGTB (manual)", 0x2E, ca, cb, 0xFF000000FFFF00FF);
	op3("PCMPGEB", 0x2C, ca, cb, 0xFF00FF00FFFF00FF);
	op3("PCMPHIB", 0x22, ca, cb, 0xFF0000FF00FFFF00);
	op3("PCMPEQB", 0x20, ca, cb, 0x0000FF0000000000);
	u64 wa = 0x00018000FFFF7FFF, wb = 0x000100007FFF8000;
	op3("PCMPEQW", 0x21, wa, wb, 0xFFFF000000000000);
	op3("PCMPHIW", 0x23, wa, wb, 0x000000000000FFFF);
	op3("PCMPGEW", 0x2D, wa, wb, 0xFFFFFFFFFFFF0000);
	op3("PCMPGTW", 0x2F, wa, wb, 0x0000FFFFFFFF0000);

	// pminb.md, pminw.md, pmaxb.md, pmaxw.md
	u64 xx = 0x0123456740506070, xy = 0x005365E8416282A3;
	op3("PMAXUB (manual)", 0x36, xx, xy, 0x015365E8416282A3);
	op3("PMAXSB (manual)", 0x34, xx, xy, 0x0153656741626070);
	op3("PMINUB", 0x32, xx, xy, 0x0023456740506070);
	op3("PMINSB", 0x30, xx, xy, 0x002345E8405082A3);
	op3("PMAXUW", 0x37, wa, wb, 0x00018000FFFF8000);
	op3("PMAXSW", 0x35, wa, wb, 0x000100007FFF7FFF);
	op3("PMINUW", 0x33, wa, wb, 0x000100007FFF7FFF);
	op3("PMINSW", 0x31, wa, wb, 0x00018000FFFF8000);

	// c2p.md, bsel.md, minterm.md, lsdq.md, trans.md, vperm.md
	test("C2P (manual)"); q(0, 0xFE00000000000007); xq(1, 0x8080808080818101); ok({0xFE00, 0x0128});
	test("C2P back"); a(1, BUF); m(BUF, 0x8080808080818101); xq(E0 + 23, 0xFE00000000000007); ok({0xFE51, 0x0F28});
	op3("BSEL (manual)", 0x29, 0x0123456789ABCDEF, 0x000FFFC000CFFFF0, 0x55534555559BCDE5, 0x5555555555555555);
	test("MINTERM (manual)"); q(0, 0x0123456789ABCDEF); q(1, 0x000FFFC000CFFFF0); q(2, 0x5555555555555555); q(3, 0xFFFFFFFFFFFFFFE2); xq(6, 0x55534555559BCDE5); ok({0xFE00, 0x062A});
	test("MINTERM 01, 80 bitwise, e20-e23");
	q(E0 + 20, 0xF0F0F0F000000000); q(E0 + 21, 0xCCCCCCCC00000000); q(E0 + 22, 0xAAAAAAAA00000000); q(E0 + 23, 0x81); xq(E0 + 12, 0x81818181FFFFFFFF); ok({0xFF4C, 0x042A});
	op3("LSLQ 12 (manual)", 0x38, 12, 0x0123456789ABCDEF, 0x3456789ABCDEF000);
	op3("LSRQ 12", 0x39, 12, 0xF123456789ABCDEF, 0x000F123456789ABC);
	op3("LSLQ modulo 64", 0x38, 0xFFFFFFFFFFFFFFC0, 0x0123456789ABCDEF, 0x0123456789ABCDEF);
	op3("LSLQ 40", 0x38, 40, 0x0123456789ABCDEF, 0xABCDEF0000000000);
	op3("LSRQ 63", 0x39, 0x3F, 0xF123456789ABCDEF, 1);
	auto trans_in = [] (int n) { q(n, 0xA0A1A2A300112233); q(n + 1, 0xB0B1B2B344556677); q(n + 2, 0xC0C1C2C38899AABB); q(n + 3, 0xD0D1D2D3CCDDEEFF); };
	test("TRANSLO (manual)"); trans_in(0); xq(6, 0x001144558899CCDD); xq(7, 0x22336677AABBEEFF); ok({0xFE00, 0x0603});
	test("TRANSHI"); trans_in(0); xq(4, 0xA0A1B0B1C0C1D0D1); xq(5, 0xA2A3B2B3C2C3D2D3); ok({0xFE00, 0x0402});
	test("TRANSHI e4-e7, over its source"); trans_in(E0 + 4); xq(E0 + 4, 0xA0A1B0B1C0C1D0D1); xq(E0 + 5, 0xA2A3B2B3C2C3D2D3); ok({0xFE0C, 0x0C02});
	test("VPERM (manual)"); q(0, 0x0011223344556677); q(E0 + 1, 0x8899AABBCCDDEEFF); xq(E0 + 6, 0x33221100AABB7788); ok({0xFE3F, 0x9E00, 0x3210, 0xAB78});
	test("VPERM e16,d2,d2"); q(E0 + 16, 0x0011223344556677); q(2, 0x8899AABBCCDDEEFF); xq(2, 0xFFEEDDCCBBAA9988); ok({0xFF3F, 0x2208, 0xFEDC, 0xBA98});

	// what traps: codes without documents, reserved fields, operands the pages exclude
	for (int c = 0; c < 256; c++) {
		static const int built[] = {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1A, 0x1B,
			0x1C, 0x1D, 0x1E, 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x28, 0x29, 0x2A, 0x2C, 0x2D, 0x2E, 0x2F, 0x30, 0x31, 0x32, 0x33, 0x34,
			0x35, 0x36, 0x37, 0x38, 0x39};
		bool have = false;
		for (int x : built) have |= x == c;
		test("AMMX code that traps");
		if (!have) trap(11, {0xFE00, c});
	}
	static const int t[][2] = {
		{0xFE10, 0x4101}, {0xFE10, 0x8101}, {0xFE10, 0xC101}, {0xFE10, 0x2101}, {0xFE90, 0x0101}, {0xFE90, 0x1101},   // SPLAT, reserved
		{0xFE10, 0x0204}, {0xFE50, 0x0004}, {0xFE10, 0x1F04}, {0xFE50, 0x0104},                                        // STORE
		{0xFF38, 0x0004}, {0xFF39, 0x0004}, {0xFE3C, 0x0004}, {0xFE3A, 0x0004}, {0xFE3B, 0x0004}, {0xFF3C, 0x0105}, {0xFE3C, 0x0106}, {0xFE3C, 0x0107},   // no destination
		{0xFE3C, 0x0124}, {0xFE3C, 0x0125}, {0xFE3C, 0x0126}, {0xFE50, 0x0126},
		{0xFE3D, 0x0101}, {0xFE3E, 0x0101}, {0xFF38, 0x0101}, {0xFF39, 0x0101}, {0xFF3A, 0x0101}, {0xFF3B, 0x0101}, {0xFF3D, 0x0101},
		{0xFE01, 0x0402}, {0xFE10, 0x0402}, {0xFE00, 0x0502}, {0xFE80, 0x0402}, {0xFE00, 0x1403}, {0xFE02, 0x0403},   // TRANS
		{0xFE02, 0x042A}, {0xFE10, 0x042A}, {0xFE80, 0x042A}, {0xFE00, 0x142A},                                       // MINTERM
		{0xFE00, 0x111C}, {0xFE00, 0x131D}, {0xFE00, 0x031E}, {0xFE00, 0x121E}, {0xFE80, 0x021E},                     // odd pair, b
		{0xFE00, 0x1128}, {0xFE80, 0x0128}, {0xFE3F, 0x0010}, {0xFE3F, 0x00F0}};
	for (auto &x : t) { test("AMMX word that traps"); trap(11, {x[0], x[1], 0, 0}); }
	test("AMMX in user mode"); sr(0x0000); q(0, 1); q(1, 2); xq(2, 3); ok({0xFE00, 0x1210});
	// a bus error: nothing has changed
	test("LOAD (a0)+, bus error in the second long word"); a(0, 0xFFFC); trap(2, {0xFE18, 0x0301});
	test("LOAD (b1)+, the same: B1 too"); b(1, 0xFFFC); trap(2, {0xFF19, 0x0301});
}

//------------------------------------------------------------------------------------------------- integer
void integer() {
	part = "integer";
	// addiw.md, cmpiw.md, moviw.md, extub-extuw.md
	test("ADDIW.L (manual)"); d(0, 0x00123456); xd(0, 0x0011B457); xcc(0x11); ok({0x06C0, 0x8001});
	test("ADDIW.L overflow, 2(a0)"); a(0, BUF); m(BUF + 2, 0x7FFFFFFF, 4); xm(BUF + 2, 0x80000000, 4); xcc(0x0A); ok({0x06E8, 1, 2});
	test("ADDIW.L a7 as address register"); trap(4, {0x06CF, 1});
	test("ADDIW.L #1,#"); trap(4, {0x06FC, 1});
	test("ADDIW.L to d16(pc)"); trap(4, {0x06FA, 1, 0});
	test("CMPIW.L less"); d(1, 5); xcc(0x19); ok({0x4E01, 6});
	test("CMPIW.L equal, extended"); d(1, 0xFFFF8000); xcc(0x14); ok({0x4E01, 0x8000});
	test("CMPIW.L d16(pc)"); m(CODE + 4 + 0x80, 0x12345678, 4); xcc(0x10); ok({0x4E3A, 1, 0x80});
	test("CMPIW.L #,An"); trap(4, {0x4E08, 1});
	test("MOVIW.L (manual)"); xd(0, 0xFFFF8123); xcc(0x18); ok({0x303D, 0x8123});
	test("MOVIW.L #0,-(a7)"); xa(7, STACK - 4); xm(STACK - 4, 0, 4); xcc(0x14); ok({0x3F3D, 0});
	test("MOVIW.L #,a0"); trap(4, {0x307D, 5});
	test("MOVIW.L #1234,4(a0)"); a(0, BUF); xm(BUF + 4, 0x1234, 4); xcc(0x10); ok({0x317D, 0x1234, 4});
	test("EXTUB.L (manual)"); d(0, 0xABCDEFE3); xd(0, 0xE3); xcc(0x10); ok({0x4BC0});
	test("EXTUB.L zero"); d(7, 0xABCDEF00); xd(7, 0); xcc(0x14); ok({0x4BC7});
	test("EXTUW.L"); d(3, 0x1234FFFF); xd(3, 0xFFFF); xcc(0x10); ok({0x4DC3});
	test("4FC0 is free"); trap(4, {0x4FC0});

	// perm.md
	test("PERM a0,b1 as d1 (manual, without the bank)"); a(0, 0x00112233); d(1, 0x44556677); xd(1, 0x33332255); ok({0x4CC8, 0x16D5});
	test("PERM d2,a3"); d(2, 0x00112233); a(3, 0x44556677); xa(3, 0x77665544); ok({0x4CC2, 0xBFAC});

	// movex.md
	test("MOVEX.L a0,a1 (manual)"); a(0, 0x00112233); xa(1, 0x33221100); ok({0x0E88, 0x9010});
	test("MOVEX.L (a0)+,d2"); a(0, BUF); xa(0, BUF + 4); m(BUF, 0x112233F4, 4); xd(2, 0xF4332211); xcc(0x18); ok({0x0E98, 0x2010});
	test("MOVEX.W d0,d1"); d(0, 0xAAAA1234); d(1, 0x55555555); xd(1, 0x55553412); xcc(0x10); ok({0x0E40, 0x1010});
	test("MOVEX.W d1,-(a0)"); a(0, BUF + 2); xa(0, BUF); d(1, 0xFFFF0000); xm(BUF, 0, 2); xcc(0x14); ok({0x0E60, 0x1810});
	test("MOVEX.L e9,e17"); q(E0 + 9, 0xAABBCCDD01020384); q(E0 + 17, 0x1111111122222222); xq(E0 + 17, 0x1111111184030201); xcc(0x18); ok({0x0E81, 0x12D0});
	test("MOVEX in user mode"); sr(0x1F); d(0, 0x100); xd(0, 1); xcc(0x10); ok({0x0E40, 0x0010});
	test("MOVEX.L #,d0"); xd(0, 0x04030201); xcc(0x10); ok({0x0EBC, 0x0010, 0x0102, 0x0304});
	test("MOVEX.L d0 to d16(pc)"); trap(4, {0x0EBA, 0x0810, 0});
	test("MOVEX with a memory indirect operand"); a(0, BUF); trap(4, {0x0EB0, 0x0010, 0x0161, 0});
	test("MOVEX with a banked address register"); trap(4, {0x0E88, 0x1110});
	test("MOVEX.L d0 to a1 with a bank"); trap(4, {0x0E80, 0x9050});

	// moveh.md
	test("MOVEH d3,(a1)+ (manual)"); a(1, BUF); xa(1, BUF + 2); d(3, 0x12345678); xm(BUF, 0x1234, 2); xcc(0x10); ok({0x0E59, 0x3813});
	test("MOVEH (a0),d3 (manual of 2024)"); a(0, BUF); m(BUF, 0x8123, 2); d(3, 0x55556666); xd(3, 0x81236666); xcc(0x18); ok({0x0E50, 0x3013});
	test("MOVEH (a0),e4"); a(0, BUF); m(BUF, 0, 2); q(E0 + 4, 0x1111222255556666); xq(E0 + 4, 0x1111222200006666); xcc(0x14); ok({0x0E50, 0x4053});

	// move2.md; the flags are those of two MOVEs (new-instructions-core-12893.md)
	u64 v = 0x0123456789ABCDEF;
	test("MOVE2.W (a0),d2:d3 (manual)"); a(0, BUF); m(BUF, v); d(2, 0x55555555); d(3, 0x66666666); xd(2, 0x55550123); xd(3, 0x66664567); xcc(0x10); ok({0x0E50, 0x2403});
	test("MOVE2.W, format of cores to 12880"); a(0, BUF); m(BUF, v); d(2, 0x55555555); d(3, 0x66666666); xd(2, 0x55550123); xd(3, 0x66664567); xcc(0x10); ok({0x0E50, 0x20D1});
	test("MOVE2.L (a0)+,e1:d5"); a(0, BUF); xa(0, BUF + 8); m(BUF, v); xq(E0 + 1, 0xE0E1E2E301234567); xd(5, 0x89ABCDEF); xcc(0x18); ok({0x0E98, 0x1445});
	test("MOVE2.L d2:d3,-(a0)"); a(0, BUF + 8); xa(0, BUF); d(2, 0x80000000); d(3, 0); xm(BUF, 0x8000000000000000); xcc(0x14); ok({0x0EA0, 0x2C03});
	test("MOVE2.B (a0)+,d0:d1"); a(0, BUF); xa(0, BUF + 2); m(BUF, 0x00FF, 2); d(0, 0x11111111); d(1, 0x22222222); xd(0, 0x11111100); xd(1, 0x222222FF); xcc(0x18); ok({0x0E18, 0x0401});
	test("MOVE2.L (a0),a2:a3: no flags"); a(0, BUF); m(BUF, v); xa(2, 0x01234567); xa(3, 0x89ABCDEF); ok({0x0E90, 0xA40B});
	test("MOVE2.W (a0),d2:a3: flags of d2, a3 extended"); a(0, BUF); m(BUF, 0x00008001, 4); xd(2, in.r[2] & 0xFFFF0000); xa(3, 0xFFFF8001); xcc(0x14); ok({0x0E50, 0x240B});
	test("MOVE2.L with a register operand"); trap(4, {0x0E80, 0x2403});
	test("MOVE2.L with #"); trap(4, {0x0EBC, 0x2403, 0, 0});
	test("MOVE2.B to an address register"); a(0, BUF); trap(4, {0x0E10, 0xA403});

	// clr8.md
	test("CLR8 (a0)+"); a(0, BUF); xa(0, BUF + 8); xm(BUF, 0); ok({0x0E18, 0x081E});
	test("CLR16 -(a0)"); a(0, BUF + 17); xa(0, BUF + 1); xm(BUF + 1, 0); xm(BUF + 9, 0); ok({0x0E60, 0x081E});
	test("CLR8 6(a0)"); a(0, BUF); xm(BUF + 6, 0); ok({0x0E28, 0x081E, 6});
	test("CLR8 d0 is not validated"); trap(4, {0x0E00, 0x081E});
	// not built: they do what a 68040 does with them (MOVES)
	test("MOVZ2 in user mode"); sr(0); a(0, BUF); trap(8, {0x0E50, 0x20D2});
	test("CLR32 in user mode"); sr(0); a(0, BUF); trap(8, {0x0E90, 0x081E});
	test("MOVE16 (AMMX) (a0)+,(a0)+"); a(0, BUF); xa(0, BUF + 16); ok({0x0ED8, 0x5418});
	test("MOVEH.L in user mode"); sr(0); a(0, BUF); trap(8, {0x0E90, 0x3013});
	test("MOVES still works"); a(0, BUF); m(BUF, 0x1234, 2); xd(1, (in.r[1] & 0xFFFF0000) | 0x1234); ok({0x0E50, 0x1000});
	test("MOVES ([4,a0],8),d1 too"); a(0, BUF); m(BUF + 4, BUF + 64, 4); m(BUF + 72, 0x1234, 2); xd(1, (in.r[1] & 0xFFFF0000) | 0x1234); ok({0x0E70, 0x1000, 0x0162, 4, 8});

	// touch.md
	test("TOUCH 0(a1,d1.w)"); a(1, 0xF0000000); ok({0xF631, 0x1000});
	test("TOUCH, full extension word"); trap(11, {0xF631, 0x1120, 0});
	test("TOUCH (an)"); trap(11, {0xF629});

	// b-registers.md, movea-bn.md, move-bn.md, lea-bn.md, addq-bn.md, subq-bn.md, cmp-bn.md
	test("MOVEA.L d1,b1"); xb(1, in.r[1]); ok({0x1241});
	test("MOVEA.L #,b7"); xb(7, 0x12345678); ok({0x1E7C, 0x1234, 0x5678});
	test("MOVEA.L (a0)+,b0"); a(0, BUF); xa(0, BUF + 4); m(BUF, 0x89ABCDEF, 4); xb(0, 0x89ABCDEF); ok({0x1058});
	test("MOVEA.L a1,b1"); trap(4, {0x1249});
	test("MOVE.L b1,d0"); xd(0, in.w.b[1]); xcc(0x18); ok({0x1009});
	test("MOVE.L b1,(a0)+"); a(0, BUF); xa(0, BUF + 4); b(1, 0); xm(BUF, 0, 4); xcc(0x14); ok({0x10C9});
	test("LEA 1(a0),b1 (manual)"); a(0, 0x00123456); xb(1, 0x00123457); ok({0x4368, 1});
	test("LEA (b1),a0"); xa(0, in.w.b[1]); ok({0x41C9});
	test("LEA d1,b1"); trap(4, {0x4341});
	test("LEA a1,b1"); trap(4, {0x4349});
	test("ADDQ.L #8,b1 (manual)"); b(1, 0x00123456); xb(1, 0x0012345E); ok({0x5009});
	test("SUBQ.L #1,b7"); b(7, 0); xb(7, ~0u); ok({0x530F});
	test("CMP.L b1,d1 equal"); d(1, 0x100); b(1, 0x100); xcc(0x14); ok({0xC381});
	test("CMP.L b7,d2: d2 - b7"); d(2, 0); b(7, 1); xcc(0x19); ok({0xC587});

	// bcc-s-plus.md, bra-s-plus.md, bsr-s-plus.md, dbcc-l.md
	test("BRA.S+ 128"); ok({0x6001}, CODE + 2 + 128);
	test("BRA.S+ 254"); ok({0x607F}, CODE + 2 + 254);
	test("BRA.S+ -256"); ok({0x6081}, CODE + 2 - 256);
	test("BRA.S+ -132"); ok({0x60FD}, CODE + 2 - 132);
	test("BNE.S+ not taken"); ok({0x6601}, CODE + 2);
	test("BEQ.S+ taken"); ok({0x6703}, CODE + 2 + 130);
	test("BSR.S+"); xa(7, STACK - 4); xm(STACK - 4, CODE + 2, 4); ok({0x6101}, CODE + 130);
	test("BRA.W odd"); trap(3, {0x6000, 0x0101});
	test("BRA.L odd"); trap(3, {0x60FF, 0, 0x0101});
	test("DBF.L borrows from the upper word"); d(0, 0x00010000); xd(0, 0xFFFF); ok({0x51C8, 0x0101}, CODE + 2 + 0x100);
	test("DBF.L ends at -1"); d(0, 0); xd(0, ~0u); ok({0x51C8, 0x0101});
	test("DBF.L with 0000FFFF left goes on"); d(0, 0x20000); xd(0, 0x1FFFF); ok({0x51C8, 0xFF81}, CODE + 2 - 128);
	test("DBEQ.L condition true"); ok({0x57C8, 0x0101});
	test("DBF.W"); d(0, 0x00010000); xd(0, 0x0001FFFF); ok({0x51C8, 0x0100});

	// move16.md: any address
	for (int f = 0; f < 5; f++) for (int from = 0; from < 16; from += 3) for (int to = 0; to < 16; to += 5) {
		test("MOVE16 at any address");
		u32 x = BUF + from, y = BUF + 64 + to;
		for (int i = 0; i < 16; i++) out.m[y + i] = in.m[x + i];
		switch (f) {
		case 0: a(1, x); a(2, y); xa(1, x + 16); xa(2, y + 16); ok({0xF621, 0xA000}); break;
		case 1: a(1, x); xa(1, x + 16); ok({0xF601, 0, int(y)}); break;
		case 2: a(1, y); xa(1, y + 16); ok({0xF609, 0, int(x)}); break;
		case 3: a(1, x); ok({0xF611, 0, int(y)}); break;
		case 4: a(1, y); ok({0xF619, 0, int(x)}); break;
		}
	}
	test("MOVE16 (a1)+,(a1)+"); a(1, BUF + 1); xa(1, BUF + 17); ok({0xF621, 0x9000});
	test("MOVE16 over its source"); a(1, BUF + 1); a(2, BUF + 5); xa(1, BUF + 17); xa(2, BUF + 21); for (int i = 0; i < 16; i++) out.m[BUF + 5 + i] = in.m[BUF + 1 + i]; ok({0xF621, 0xA000});

	// mac.md: 8 bits of overflow, 32 bits, 8 bits below; what is lower is cut before it is added
	auto mac_in = [] { d(1, 0x01020304); d(2, 0x00200030); acc(0, 0); acc(1, 0x00123456789A); };
	test("MAAC ([4,a0],8),d2: <nea> is <ea> (address-modes.md)"); mac_in(); a(0, BUF); m(BUF + 4, BUF + 64, 4); m(BUF + 72, 0x01020304, 4); xacc(0, 0x204090); ok({0x4C30, 0x2020, 0x0162, 4, 8});
	test("MASAC (manual)"); mac_in(); xacc(0, 0x000000204090); xacc(1, 0x00123436380A); ok({0x4C01, 0x2430});
	test("MAAAC"); mac_in(); xacc(0, 0x204090); xacc(1, 0x123476B92A); ok({0x4C01, 0x2030});
	test("MSSAC"); mac_in(); xacc(0, -0x204090); xacc(1, 0x00123436380A); ok({0x4C01, 0x2C30});
	test("MAAC acc0"); mac_in(); xacc(0, 0x204090); ok({0x4C01, 0x2020});
	test("MAAC acc1"); mac_in(); xacc(1, 0x123476B92A); ok({0x4C01, 0x2031});
	test("MSAC acc1"); mac_in(); xacc(1, 0x00123436380A); ok({0x4C01, 0x2C31});
	test("MAAC up"); mac_in(); xacc(0, 0x408121); ok({0x4C01, 0x2024});
	test("MAAC down"); mac_in(); xacc(0, 0x102048); ok({0x4C01, 0x202C});
	test("MAAC largest product, up"); mac_in(); d(1, 0x80000000); d(2, 0x80000000); xacc(0, 0x8000000000); ok({0x4C01, 0x2024});
	test("MAAC negative, rounded down"); mac_in(); d(1, ~0u); d(2, 1); xacc(0, -1); ok({0x4C01, 0x2020});
	test("MAAC wraps at 48 bits"); mac_in(); acc(0, 0x7FFFFFFFFFFF); d(1, 0x1000); d(2, 0x1000); xacc(0, -0x800000000000); ok({0x4C01, 0x2020});
	test("MAAC (a0)+,d2"); mac_in(); a(0, BUF); xa(0, BUF + 4); m(BUF, 0x01020304, 4); xacc(0, 0x204090); ok({0x4C18, 0x2020});
	test("MAAC e9,e18"); mac_in(); q(E0 + 9, 0x7777777701020304); q(E0 + 18, 0x7777777700200030); xacc(0, 0x204090); ok({0x4C01, 0x22E0});
	test("MULU.L is still there"); d(1, 3); d(2, 5); xd(2, 15); xcc(0x10); ok({0x4C01, 0x2000});
	test("MULU.L ignores the bank bits"); d(1, 3); d(2, 5); xd(2, 15); xcc(0x10); ok({0x4C01, 0x23C0});
	static const int badmac[] = {0xA020, 0x2022, 0x2028, 0x2820, 0x2420, 0x2431};      // reserved bits, scale 2, type 2, one accumulator twice
	for (int x : badmac) { test("MAC word that traps"); trap(4, {0x4C01, x}); }

	// movec.md
	test("MOVEC acc0,d0 reads the middle and clears"); acc(0, 0x7F12345678FF); xacc(0, 0); xd(0, 0x12345678); ok({0x4E7A, 0x081C});
	test("MOVEC acc1,a1, user mode"); sr(0); acc(1, -0x100); xacc(1, 0); xa(1, ~0u); ok({0x4E7A, 0x981D});
	test("MOVEC d0,acc1"); d(0, 0x80000001); xacc(1, -0x7FFFFFFF00); ok({0x4E7B, 0x081D});
	test("MOVEC d0,acc1, user mode"); sr(0); trap(8, {0x4E7B, 0x081D});
	test("MOVEC vbr,d0, user mode"); sr(0); xd(0, 0); ok({0x4E7A, 0x0801});
	test("MOVEC of no register, user mode"); sr(0); trap(8, {0x4E7A, 0x0888});
	test("MOVEC of no register"); trap(4, {0x4E7A, 0x0888});
	test("MOVEC pcr,d0, locked"); trap(4, {0x4E7A, 0x0808});
	test("MOVEC pcr,d0, locked, user mode"); sr(0); trap(8, {0x4E7A, 0x0808});
	test("MOVEC d0,pcr, not the key"); d(0, 1); trap(4, {0x4E7B, 0x0808});
	test("MOVEC pcr,d1 after the key"); { d(0, Ref::PCR_KEY); xd(1, 0x04400101); Ref *c = run({0x4E7B, 0x0808, 0x4E7A, 0x1808}); c->step(); compare(*c, c->step(), -1, CODE + 8); }
	test("MOVEC d2,pcr after the key: only ESS"); { d(0, Ref::PCR_KEY); d(2, 0xFFFFFFFE); xd(1, 0x04400100); Ref *c = run({0x4E7B, 0x0808, 0x4E7B, 0x2808, 0x4E7A, 0x1808}); c->step(); c->step(); compare(*c, c->step(), -1, CODE + 12); }

	test("PCR: the RESET instruction locks it"); { d(0, Ref::PCR_KEY); Ref *c = run({0x4E7B, 0x0808, 0x4E70, 0x4E7A, 0x1808}); c->step(); c->step(); int v = c->step().vec; tests++; if (v != 4) { failed++; printf("FAIL %s\n", name); } }
	test("PCR: a reset locks it again"); { d(0, Ref::PCR_KEY); Ref *c = run({0x4E7B, 0x0808, 0x4E7A, 0x1808}); c->step(); c->reset(); c->pc = CODE + 4; int v = c->step().vec; tests++; if (v != 4) { failed++; printf("FAIL %s\n", name); } }

	// move-sr.md, apollo-bit.md
	test("MOVE sr,d0, user mode"); sr(0x081F); xd(0, (in.r[0] & 0xFFFF0000) | 0x081F); ok({0x40C0});
	test("ORI #$800,sr, user mode"); sr(0x001F); out.sr = 0x081F; ok({0x007C, 0x0800});
	test("ANDI #$F7FF,sr, user mode"); sr(0x081F); out.sr = 0x001F; ok({0x027C, 0xF7FF});
	test("ORI #$801,sr, user mode"); sr(0); trap(8, {0x007C, 0x0801});
	test("ANDI #$F7FE,sr, user mode"); sr(0); trap(8, {0x027C, 0xF7FE});
	test("EORI #$800,sr, user mode"); sr(0); trap(8, {0x0A7C, 0x0800});
	test("EORI #$F7FF,sr, user mode"); sr(0); trap(8, {0x0A7C, 0xF7FF});
	test("MOVE d0,sr, user mode"); sr(0); trap(8, {0x46C0});
	test("the Apollo bit goes into the frame"); sr(0x0800); trap(10, {0xA000});
}

//------------------------------------------------------------------------------------------------- BANK (bank.md, integer-unit.md)
void bank() {
	part = "bank";
	const u64 v = 0x1111222233334444;
	test("MOVE.L e1,d0"); q(E0 + 1, v); xd(0, 0x33334444); xcc(0x10); ok({0x7104, 0x2001});
	test("MOVE.L d1,e1"); d(1, 0x80000000); q(E0 + 1, v); xq(E0 + 1, 0x1111222280000000); xcc(0x18); ok({0x7101, 0x2201});
	test("MOVE.W e17,e10"); q(E0 + 17, 0); q(E0 + 10, v); xq(E0 + 10, 0x1111222233330000); xcc(0x14); ok({0x710E, 0x3401});
	test("MOVE.B d1,e16"); d(1, 0xFF); q(E0 + 16, v); xq(E0 + 16, 0x11112222333344FF); xcc(0x18); ok({0x7103, 0x1001});
	test("MOVE.L (a0,d1.l),e1: the index is d1"); a(0, BUF); d(1, 4); m(BUF + 4, 5, 4); q(E0 + 1, v); xq(E0 + 1, 0x1111222200000005); xcc(0x10); ok({0x7101, 0x2230, 0x1800});
	test("MOVE.L e1,(a0)+"); a(0, BUF); xa(0, BUF + 4); q(E0 + 1, v); xm(BUF, 0x33334444, 4); xcc(0x10); ok({0x7104, 0x20C1});
	test("MOVEA.L e1,a0"); q(E0 + 1, v); xa(0, 0x33334444); ok({0x7104, 0x2041});
	test("MOVE.L d16(pc),e0"); m(CODE + 4 + 0x20, 7, 4); xq(E0, 0xE0E1E2E300000007); xcc(0x10); ok({0x7101, 0x203A, 0x20});
	test("MOVEA.L e1,b0"); q(E0 + 1, v); xb(0, 0x33334444); ok({0x7104, 0x1041});
	test("MOVE.L b0,e1"); q(E0 + 1, v); xq(E0 + 1, 0x11112222B0B0B000); xcc(0x18); ok({0x7101, 0x1208});
	test("MOVEQ #-1,e20"); q(E0 + 20, v); xq(E0 + 20, 0x11112222FFFFFFFF); xcc(0x18); ok({0x7103, 0x78FF});
	test("MOVIW.L #5,e1"); q(E0 + 1, v); xq(E0 + 1, 0x1111222200000005); xcc(0x10); ok({0x7105, 0x323D, 5});
	auto one = [&](const char *n, W w, u64 before, u64 after, int cc) { test(n); q(E0 + 1, before); xq(E0 + 1, after); xcc(cc); ok(w); };
	const u64 t = 0x1111222200000003;
	one("ADDI.L #5,e1", {0x7105, 0x0681, 0, 5}, t, 0x1111222200000008, 0);
	one("SUBI.W #4,e1", {0x7105, 0x0441, 4}, t, 0x111122220000FFFF, 0x19);
	one("ORI.B #$80,e1", {0x7105, 0x0001, 0x80}, t, 0x1111222200000083, 0x18);
	one("ANDI.L #2,e1", {0x7105, 0x0281, 0, 2}, t, 0x1111222200000002, 0x10);
	one("EORI.L #3,e1", {0x7105, 0x0A81, 0, 3}, t, 0x1111222200000000, 0x14);
	one("CMPI.L #3,e1", {0x7105, 0x0C81, 0, 3}, t, t, 0x14);
	one("EOR.L d0,e1", {0x7101, 0xB181}, t, 0x1111222200000003 ^ 0x01020300, 0x10);
	one("NOT.L e1", {0x7105, 0x4681}, t, 0x11112222FFFFFFFC, 0x18);
	one("NEG.L e1", {0x7105, 0x4481}, t, 0x11112222FFFFFFFD, 0x19);
	one("NEGX.L e1", {0x7105, 0x4081}, t, 0x11112222FFFFFFFC, 0x19);
	one("TST.L e1", {0x7105, 0x4A81}, t, t, 0x10);
	one("CLR.W e1", {0x7105, 0x4241}, v, 0x1111222233330000, 0x14);
	one("CLR.L e1: AA alone does not reach it", {0x7101, 0x4281}, v, 0x1111222200000000, 0x14);
	one("SWAP e1", {0x7105, 0x4841}, v, 0x1111222244443333, 0x10);
	one("EXT.W e1", {0x7105, 0x4881}, 0x11112222333344F0, 0x111122223333FFF0, 0x18);
	one("EXT.L e1", {0x7105, 0x48C1}, 0x111122223333F000, 0x11112222FFFFF000, 0x18);
	one("EXTB.L e1", {0x7105, 0x49C1}, 0x11112222333344F0, 0x11112222FFFFFFF0, 0x18);
	one("EXTUB.L e1", {0x7105, 0x4BC1}, 0x11112222333344F0, 0x11112222000000F0, 0x10);
	one("EXTUW.L e1", {0x7105, 0x4DC1}, v, 0x1111222200004444, 0x10);
	one("BSET #31,e1", {0x7105, 0x08C1, 31}, t, 0x1111222280000003, 0x1F);
	one("BCLR #0,e1", {0x7105, 0x0881, 0}, t, 0x1111222200000002, 0x1B);
	one("BTST #1,e1", {0x7105, 0x0801, 1}, t, t, 0x1B);
	one("ST e1", {0x7105, 0x50C1}, v, 0x11112222333344FF, 0x1F);
	one("LSL.L #3,e1", {0x7105, 0xE789}, t, 0x1111222200000018, 0);
	one("ROXR.W #1,e1", {0x7105, 0xE251}, 0x1111222233330002, 0x1111222233338001, 0x08);
	test("ASR.L d3,e1"); d(3, 64 + 3); q(E0 + 1, 0x1111222280000000); xq(E0 + 1, 0x11112222F0000000); xcc(0x08); ok({0x7101, 0xE6A1});
	one("BFSET e1{4:8}", {0x7105, 0xEEC1, 0x0108}, 0x1111222200000000, 0x111122220FF00000, 0x14);
	one("BFCLR e1{4:8}", {0x7105, 0xECC1, 0x0108}, 0x11112222FFFFFFFF, 0x11112222F00FFFFF, 0x18);
	one("BFCHG e1{28:8} round the end", {0x7105, 0xEAC1, 0x0708}, 0x111122220000000F, 0x11112222F0000000, 0x18);
	one("BFTST e1{0:32}", {0x7105, 0xE8C1, 0x0000}, v, v, 0x10);
	test("LSL.L e1,d2"); q(E0 + 1, 0xFFFFFFFF00000041); d(1, 2); d(2, 0x40000001); xd(2, 0x80000002); xcc(0x08); ok({0x7104, 0xE3AA});
	test("EOR.L e1,d2"); q(E0 + 1, v); d(2, 0x33334444); xd(2, 0); xcc(0x14); ok({0x7104, 0xB382});
	test("BTST e1,d2"); q(E0 + 1, 32 + 4); d(2, 0x10); xcc(0x1B); ok({0x7104, 0x0302});
	test("BSET d2,e1"); d(2, 0); q(E0 + 1, 0); xq(E0 + 1, 1); ok({0x7101, 0x05C1});
	test("CLR.L e1 with AA alone clears d1"); xd(1, 0); xcc(0x14); ok({0x7104, 0x4281});
	test("PERM a0,e1 (manual)"); a(0, 0x00112233); q(E0 + 1, 0x9999999944556677); xq(E0 + 1, 0x9999999933332255); ok({0x7101, 0x4CC8, 0x16D5});
	test("PERM a0 with a bank is e0"); q(E0, 0x9999999900112233); d(1, 0x44556677); xd(1, 0x33332255); ok({0x7104, 0x4CC8, 0x16D5});
	test("DBF e1"); q(E0 + 1, v); xq(E0 + 1, 0x1111222233334443); ok({0x7105, 0x51C9, 0x40}, CODE + 4 + 0x40);
	test("DBF.L e1"); q(E0 + 1, 0x1111222200000000); xq(E0 + 1, 0x11112222FFFFFFFF); ok({0x7105, 0x51C9, 0x41});
	test("BANK in user mode"); sr(0); q(E0 + 1, v); xd(0, 0x33334444); ok({0x7104, 0x2001});
	test("BANK 0 before MOVE"); xd(0, in.r[1]); xcc(0x10); ok({0x7100, 0x2001});

	static const int t2[][2] = {
		{0x7105, 0xD081}, {0x7105, 0x9081}, {0x7105, 0x8081}, {0x7105, 0xC081}, {0x7105, 0xB081}, {0x7105, 0xD181}, {0x7105, 0x9181},   // add sub or and cmp addx subx
		{0x7105, 0xC0C1}, {0x7105, 0x80C1}, {0x7105, 0x4C01}, {0x7105, 0x4C41}, {0x7105, 0xC101}, {0x7105, 0x8101}, {0x7105, 0x8141},   // mul div abcd sbcd pack
		{0x7105, 0x8181}, {0x7105, 0xC141}, {0x7105, 0xE9C1}, {0x7105, 0xEBC1}, {0x7105, 0xEDC1}, {0x7105, 0xEFC1},                     // unpk exg bfextu/s bfffo bfins
		{0x7105, 0x0841}, {0x7105, 0x5281}, {0x7105, 0x4AC1}, {0x7105, 0x4801}, {0x7105, 0x06C1}, {0x7105, 0x4E01},                     // bchg addq tas nbcd addiw cmpiw: not in the list
		{0x7105, 0xF280}, {0x7105, 0xFE00}, {0x7100, 0x4E71}, {0x7100, 0x7100}, {0x7100, 0x003C}, {0x7100, 0x007C},                     // fpu ammx nop bank ccr sr
		{0x7110, 0x2001}, {0x7140, 0x2001}, {0x7304, 0x2001}, {0x7180, 0x2001},                                                         // CC, SS
		{0x7101, 0x2041}, {0x7104, 0x2009}, {0x7104, 0x2010}, {0x7101, 0x2080}, {0x7105, 0x4290},
		{0x7101, 0x20D8}, {0x7104, 0x1009}, {0x7101, 0x0141}};     // (a0)+ unchanged; b1 with a bank; bchg d0,d1                                      // the bank of an address
	for (auto &x : t2) { test("BANK that traps"); a(0, BUF); trap(4, {x[0], x[1], 0, 0}); }
}

//------------------------------------------------------------------------------------------------- FPU (fmove-dn.md, fmoverz.md, fdbcc-l.md)
void fpu() {
	part = "fpu";
	const FpReg one{0x3FFF, 0x8000000000000000}, third{0xBFFD, 0xAAAAAAAAAAAAA800}, big{0x401E, 0xFFFFFFFF00000000};   // 1, -1/3, 2^32 - 1
	auto f = [](int n, FpReg v) { in.fp[n] = out.fp[n] = v; };
	auto fpsr = [](u32 v) { in.fpsr = out.fpsr = v; };
	const u32 INEX = 0x208, OPERR = 0x2080, SNAN = 0x4080;
	test("FMOVE.D d0,fp1"); q(0, 0x3FF0000000000000); out.fp[1] = one; ok({0xF200, 0x5480});
	test("FMOVE.D d7,fp0, negative"); q(7, 0xBFD5555555555555); out.fp[0] = third; out.fpsr = 1 << 27; ok({0xF207, 0x5400});
	test("FADD.D d0,fp1"); q(0, 0x3FF0000000000000); f(1, one); out.fp[1] = {0x4000, one.m}; ok({0xF200, 0x54A2});
	test("FMOVE.D fp1,d0"); f(1, third); xq(0, 0xBFD5555555555555); ok({0xF200, 0x7480});
	test("FMOVE.D fp1,d0, overflow"); f(1, {0x7000, one.m}); xq(0, 0x7FF0000000000000); out.fpsr = 0x1048; ok({0xF200, 0x7480});
	test("FMOVE.X d0,fp1"); trap(11, {0xF200, 0x4880});
	test("FMOVE.X fp1,d0"); trap(11, {0xF200, 0x6880});
	test("FMOVE.D a0,fp1"); trap(11, {0xF208, 0x5480});

	test("FMOVERZ.L"); f(0, {0xBFFF, 0xF000000000000000}); xd(1, ~0u); out.fpsr = INEX; ok({0xF201, 0x6001});          // -1.875
	test("FMOVE.L for comparison"); f(0, {0xBFFF, 0xF000000000000000}); xd(1, ~0u - 1); out.fpsr = INEX; ok({0xF201, 0x6000});
	test("FMOVERZ.W (a0)"); a(0, BUF); f(0, {0x4000, 0xF000000000000000}); xm(BUF, 3, 2); out.fpsr = INEX; ok({0xF210, 0x7001});
	test("FMOVERZ.B too large"); f(0, {0x4007, one.m}); xd(1, (in.r[1] & ~0xFFu) | 0x7F); out.fpsr = OPERR; ok({0xF201, 0x7801});
	test("FMOVERZ leaves the FPCC"); f(0, one); fpsr(0x0F000000); xd(1, 1); ok({0xF201, 0x6001});
	test("FMOVEURZ.L 2^32 - 1"); f(0, big); xd(1, ~0u); ok({0xF201, 0x6003});
	test("FMOVERZ.L 2^32 - 1"); f(0, big); xd(1, 0x7FFFFFFF); out.fpsr = OPERR; ok({0xF201, 0x6001});
	test("FMOVEURZ.L 2^32"); f(0, {0x401F, one.m}); xd(1, ~0u); out.fpsr = OPERR; ok({0xF201, 0x6003});
	test("FMOVEURZ.L -1/3 is 0"); f(0, third); xd(1, 0); out.fpsr = INEX; ok({0xF201, 0x6003});
	test("FMOVEURZ.L -1"); f(0, {0xBFFF, one.m}); xd(1, 0); out.fpsr = OPERR; ok({0xF201, 0x6003});
	test("FMOVEURZ.W -2"); f(0, {0xC000, one.m}); xd(1, in.r[1] & 0xFFFF0000); out.fpsr = OPERR; ok({0xF201, 0x7003});
	test("FMOVEURZ.B 255"); f(0, {0x4006, 0xFF00000000000000}); xd(1, in.r[1] | 0xFF); ok({0xF201, 0x7803});
	test("FMOVEURZ.L -infinity"); f(0, {0xFFFF, 0}); xd(1, 0); out.fpsr = OPERR; ok({0xF201, 0x6003});
	test("FMOVEURZ.L, signalling NaN"); f(0, {0x7FFF, 0x2000000000000000}); xd(1, 0x60000000); out.fpsr = SNAN; ok({0xF201, 0x6003});

	test("FDBF.L borrows"); d(0, 0x10000); xd(0, 0xFFFF); ok({0xF248, 0, 0x0101}, CODE + 4 + 0x100);
	test("FDBF.L ends"); d(0, 0); xd(0, ~0u); ok({0xF248, 0, 0x0101});
	test("FDBF.W"); d(0, 0x10000); xd(0, 0x1FFFF); ok({0xF248, 0, 0x0100});
	test("FINTRZ in hardware"); f(0, {0xC000, 0xF000000000000000}); out.fp[1] = {0xC000, 0xC000000000000000}; out.fpsr = 1 << 27 | INEX; ok({0xF200, 0x0083});
	test("FINT to nearest"); f(0, {0x4000, 0xA000000000000000}); out.fp[1] = {0x4000, one.m}; out.fpsr = INEX; ok({0xF200, 0x0081});       // 2.5
	test("FINT ignores the FPCR's precision"); in.fpcr = 0x40; f(0, {0x4020, 0xFFFFFFFFE0000000}); out.fp[1] = {0x4020, 0xFFFFFFFFC0000000}; out.fpsr = INEX; ok({0xF200, 0x0083});
	test("FINT of an integer, the same"); in.fpcr = 0x40; f(0, {0x403E, 0xFFFFFFFFC0000001}); out.fp[1] = in.fp[0]; ok({0xF200, 0x0081});
}

//------------------------------------------------------------------------------------------------- FP8 to FP31 (bank-prefix.md; doc/ISA.md 8.24)
void fpu_bank() {
	if (dump) return;                                            // (its rows have no FP registers: tb/tools/gen_fpbank.py has the core's test)
	auto num = [](int v) { FpReg x{u16(v < 0 ? 0xC03E : 0x403E), u64(v < 0 ? -v : v)}; while (v && !(x.m >> 63)) { x.m <<= 1; x.se--; } return v ? x : FpReg{0, 0}; };
	auto f = [&](int n, int v) { in.fp[n] = out.fp[n] = num(v); };
	auto xf = [&](int n, int v) { out.fp[n] = num(v); };
	const u32 NEG = 1 << 27, ZERO = 1 << 26;
	cfg.fpu_bank = 1;
	test("FMOVE fp0,fp9"); f(0, 5); xf(9, 5); ok({0x7101, 0xF200, 0x0080});
	test("FMOVE fp31,fp1"); f(31, 5); xf(1, 5); ok({0x710C, 0xF200, 0x1C80});
	test("FADD fp8,fp17"); f(8, 5); f(17, 7); xf(17, 12); ok({0x7106, 0xF200, 0x00A2});
	test("FSUB fp25,fp3"); f(25, 5); f(3, 7); xf(3, 2); ok({0x710C, 0xF200, 0x05A8});
	test("FDIV fp10,fp18"); f(10, 5); f(18, -35); xf(18, -7); out.fpsr = NEG; ok({0x7106, 0xF200, 0x0920});
	test("FMUL.L d3,fp23"); d(3, 6); f(23, 7); xf(23, 42); ok({0x7102, 0xF203, 0x43A3});
	test("FCMP fp9,fp30"); f(9, 7); f(30, 7); out.fpsr = ZERO; ok({0x7107, 0xF200, 0x0738});
	test("FTST fp31"); f(31, -2); out.fpsr = NEG; ok({0x710C, 0xF200, 0x1C3A});
	test("FMOVERZ.L fp12,d1"); f(12, 9); xd(1, 9); ok({0x7104, 0xF201, 0x6201});
	test("FMOVE.L fp12,d1, BB the same"); f(12, 9); xd(1, 9); ok({0x7105, 0xF201, 0x6200});
	test("FMOVE.L (a1)+,fp16"); a(1, BUF); m(BUF, 77, 4); xa(1, BUF + 4); xf(16, 77); ok({0x7102, 0xF219, 0x4000});
	test("a denormal single is normalised"); a(1, BUF); m(BUF, 1, 4); out.fp[16] = {0x3FFF - 149, 1ull << 63}; ok({0x7102, 0xF211, 0x4400});
	test("a result under the range is 0"); in.fp[8] = out.fp[8] = {0x8001, 1ull << 63}; in.fp[9] = {0x3000, 1ull << 63}; out.fp[9] = {0x8000, 0}; out.fpsr = NEG | ZERO | 0xA28; ok({0x7105, 0xF200, 0x00A3});
	static const int t[][3] = {{0x7101, 0xF200, 0x008E}, {0x7101, 0xF200, 0x0030}, {0x7101, 0xF200, 0x5C00}, {0x7101, 0xF211, 0xD0FF}, {0x7101, 0xF211, 0xF0FF}, {0x7101, 0xF200, 0x9000},
		{0x7101, 0xF200, 0xB000}, {0x7101, 0xF211, 0x4C80}, {0x7104, 0xF211, 0x6C00}, {0x7104, 0xF211, 0x7C00}, {0x7101, 0xF200, 0x4880}, {0x7104, 0xF200, 0x6800}, {0x7101, 0xF281, 2},
		{0x7101, 0xF240, 1}, {0x7101, 0xF280, 0}, {0x7101, 0xF311, 0}, {0x7101, 0xF351, 0}, {0x7105, 0xF200, 0x4080}, {0x7106, 0xF211, 0x6080}, {0x7101, 0xF23A, 0x6000}};
	for (auto &x : t) { test("FPU instruction that has no bank"); a(1, BUF); trap(4, {x[0], x[1], x[2]}); }
	test("three operands, only two"); trap(4, {0x7D01, 0xF200, 0x0423});
	cfg.fpu_bank = 2;
	// fpu/fmul-3op.md: the third number is the second's by xor
	test("FMUL fp1,fp8,fp14"); f(1, 3); f(8, 5); xf(14, 15); ok({0x7D01, 0xF200, 0x0423});
	test("FSUB fp5,fp2,fp0"); f(5, 3); f(2, 10); xf(0, 7); ok({0x7500, 0xF200, 0x1528});
	test("FADD fp4,fp4,fp31"); f(4, 3); xf(31, 6); ok({0x7730, 0xF200, 0x1222});
	test("FDIV.L d4,fp8,fp11"); d(4, 2); f(8, 10); xf(11, 5); ok({0x7701, 0xF204, 0x4020});
	test("third the first: FSUB fp9,fp8,fp9"); f(9, 3); f(8, 10); xf(9, 7); ok({0x7305, 0xF200, 0x0428});
	test("third operand of FCMP"); trap(4, {0x7301, 0xF200, 0x00B8});
	test("third operand of a store"); trap(4, {0x7304, 0xF201, 0x6000});
	test("third operand of MOVE"); trap(4, {0x7304, 0x2001});
	cfg.fpu_bank = 0;
	test("FPU banks off"); trap(4, {0x7101, 0xF200, 0x0080});
}

//------------------------------------------------------------------------------------------------- AMMX in 128 bits (core 13012's pages, T087)
Ref::Vec hex(const char *s) { Ref::Vec v{}; for (u8 &x : v) { while (*s == ' ') s++; sscanf(s, "%2hhx", &x); s += 2; } return v; }
void vr(int n, const Ref::Vec &v) { in.v[n] = out.v[n] = v; }
void xv(int n, const Ref::Vec &v) { out.v[n] = v; }
void mv(u32 at, const Ref::Vec &v) { for (int i = 0; i < 16; i++) m(at + i, v[i], 1); }
void xmv(u32 at, const Ref::Vec &v) { for (int i = 0; i < 16; i++) xm(at + i, v[i], 1); }

void ammx128() {
	if (dump) return;                                            // (its rows have no V registers: tb/asm/t_v128* are the core's tests)
	cfg.ammx128 = true;
	const auto A = hex("0102030405060708 F0E0D0C0FF807F00"), B = hex("1020304050607080 0102030410FF8001");
	// the results that the pages print: code with b = 3 and d = 4, (ea), b, d, d + 1
	static const struct { const char *n; int w; const char *a, *b, *d, *d1; } t[] = {
		{"VAND", 0x3448, 0, 0, "0000000000000000 0000000010800000", 0},
		{"VOR", 0x3449, 0, 0, "1122334455667788 F1E2D3C4FFFFFF01", 0},
		{"VEOR", 0x344A, 0, 0, "1122334455667788 F1E2D3C4EF7FFF01", 0},
		{"VANDN", 0x344B, 0, 0, "1020304050607080 01020304007F8001", 0},
		{"VNOR", 0x344C, 0, 0, "EEDDCCBBAA998877 0E1D2C3B000000FE", 0},
		{"VADD.B", 0x3450, 0, 0, "1122334455667788 F1E2D3C40F7FFF01", 0},
		{"VADD.W", 0x3451, 0, 0, "1122334455667788 F1E2D3C4107FFF01", 0},
		{"VADDUS.B", 0x3454, 0, 0, "1122334455667788 F1E2D3C4FFFFFF01", 0},
		{"VADDUS.W", 0x3455, 0, 0, "1122334455667788 F1E2D3C4FFFFFF01", 0},
		{"VSUB.B", 0x3452, 0, 0, "0F1E2D3C4B5A6978 11223344117F0101", 0},
		{"VSUB.W", 0x3453, 0, 0, "0F1E2D3C4B5A6978 10223244117F0101", 0},
		{"VSUBUS.B", 0x3456, 0, 0, "0F1E2D3C4B5A6978 00000000007F0101", 0},
		{"VSUBUS.W", 0x3457, 0, 0, "0F1E2D3C4B5A6978 0000000000000101", 0},
		{"VAVG.B", 0x3468, 0, 0, "09111A222B333C44 79716A6288C08001", 0},
		{"VMUL88", 0x3458, 0, 0, "1040918193C21704 F0C17183F780807F", 0},
		{"VMULHW", 0x345A, 0, 0, "0010009101930317 FFF0FF71FFF7C080", 0},
		{"VMULLW", 0x345B, 0, 0, "40408100C2400400 C1C0830080807F00", 0},
		{"MERGEB", 0x3462, 0, 0, "1001200230034004 5005600670078008", "01F002E003D004C0 10FFFF80807F0100"},
		{"MERGEW", 0x3463, 0, 0, "1020010230400304 5060050670800708", "0102F0E00304D0C0 10FFFF8080017F00"},
		{"MERGEL", 0x3464, 0, 0, "1020304001020304 5060708005060708", "01020304F0E0D0C0 10FF8001FF807F00"},
		{"UNPACKBUSW", 0x0461, 0, 0, "0001000200030004 0005000600070008", "00F000E000D000C0 00FF0080007F0000"},
		{"UNPACKBUSW, b = 3 as in Apollo's test", 0x3461, 0, 0, "0001000200030004 0005000600070008", "00F000E000D000C0 00FF0080007F0000"},
		{"UNPACKPIX", 0x0460, "F80007E0001FFFFF FFE0F81F07FF8410", 0, "00FF00000000FF00 00FFFF0000FF00FF", "000000FF00FFFFFF 0000FFFF00848284"},
		{"VMULA", 0x3459, "401062DC00102030 80FFFFFFFF123456", "00FF80B000405060 004080FF00778899", "004F82FF00102030 00FFFFFF00778899", 0},
		{"C2P", 0x044E, "FE00000000000007 0102030400000080", 0, "8001800080008000 80008110816001A0", 0},
		{"P2C", 0x044F, "8001800080008000 80008110816001A0", 0, "FE00000000000007 0102030400000080", 0},
		{"VLSR1", 0x1470, "8000000000000001 800000000000000F", 0, "4000000000000000 C000000000000007", 0},
		{"VLSL1", 0x1471, "8000000000000001 800000000000000F", 0, "0000000000000003 000000000000001E", 0},
	};
	for (auto &x : t) {
		const auto a_ = x.a ? hex(x.a) : A, b_ = x.b ? hex(x.b) : B;
		auto want = [&](int d) { xv(d, hex(x.d)); if (x.d1) xv(d + 1, hex(x.d1)); };
		test(x.n); vr(2, a_); vr(3, b_); want(4); ok({0xFE02, x.w});
		test(x.n); vr(26, a_); vr(x.w >> 12 == 3 ? 19 : 3, b_); want(20); ok({(x.w >> 12 == 3 ? 0xFFCA : 0xFF4A), x.w});   // A, B, D set
		test(x.n); vr(3, b_); a(0, BUF + 3); mv(BUF + 3, a_); xa(0, BUF + 19); want(4); ok({0xFE18, x.w});                 // (a0)+, no alignment
		test(x.n); vr(4, a_); vr(3, b_); want(4); ok({0xFE04, x.w});                                                       // d = a
		test(x.n); vr(2, a_); vr(x.w >> 12 == 3 ? 4 : 3, b_); want(4); ok({0xFE02, x.w >> 12 == 3 ? 0x4000 | (x.w & 0xFFF) : x.w});   // d = b
	}
	test("BSEL"); vr(2, A); vr(3, B); in.v[4] = hex("AAAAAAAAAAAAAAAA 5555555555555555"); xv(4, hex("AA8A8AAAAA8A8A2A 5455545155805554")); ok({0xFE02, 0x344D});
	const auto pb = hex("00FF00000000FF00 000000FF00FFFFFF"), pd = hex("00FFFF0000FF00FF 0000FFFF00808080"), pp = hex("FFE0F81FF80007E0 07FF8410001FFFFF");
	test("PACKPIX (a2)"); vr(3, pb); vr(4, pd); a(2, BUF); xmv(BUF, pp); ok({0xFE12, 0x3447});
	test("PACKPIX v5"); vr(3, pb); vr(4, pd); xv(5, pp); ok({0xFE05, 0x3447});
	const auto wb = hex("0009000A000B000C 000D000E7FFF8000"), wd = hex("0001000200030004 000500060100FFFF"), wp = hex("010203040506FF00 090A0B0C0D0EFF00");
	test("PACKUSWB (a2)"); vr(3, wb); vr(4, wd); a(2, BUF); xmv(BUF, wp); ok({0xFE12, 0x3446});
	test("PACKUSWB v21, -(a2)"); vr(19, wb); vr(20, wd); xv(21, wp); ok({0xFFC5, 0x3446});
	test("PACKUSWB -(a2)"); vr(3, wb); vr(4, wd); a(2, BUF + 17); xa(2, BUF + 1); xmv(BUF + 1, wp); ok({0xFE22, 0x3446});

	// splat.md
	auto fill = [](u64 v) { Ref::Vec o; for (int i = 0; i < 16; i++) o[i] = v >> 8 * (7 - i % 8); return o; };
	for (int n = 0; n < 32; n++) {                               // D0-D7, D8-D31
		const int ea = (n & 16) << 4 | (n & 15);
		test("SPLATB Dn"); q(n, 0x1122334455667788); xv(4, fill(0x8888888888888888)); ok({0xFE00 | ea, 0x4441});
		test("SPLATW Dn"); q(n, 0x1122334455667788); xv(4, fill(0x7788778877887788)); ok({0xFE00 | ea, 0xC441});
		test("SPLATL Dn"); q(n, 0x1122334455667788); xv(20, fill(0x5566778855667788)); ok({0xFE40 | ea, 0x8441});
	}
	test("SPLATB (a2)+"); a(2, BUF + 1); m(BUF + 1, 0xAB, 1); xa(2, BUF + 2); xv(4, fill(0xABABABABABABABAB)); ok({0xFE1A, 0x4441});
	test("SPLATW (a2)+"); a(2, BUF + 1); m(BUF + 1, 0xABCD, 2); xa(2, BUF + 3); xv(4, fill(0xABCDABCDABCDABCD)); ok({0xFE1A, 0xC441});
	test("SPLATL -(a2)"); a(2, BUF + 5); m(BUF + 1, 0xABCDEF01, 4); xa(2, BUF + 1); xv(4, fill(0xABCDEF01ABCDEF01)); ok({0xFE22, 0x8441});
	test("SPLATB (a7)+ goes by 2"); out.r[15] = STACK + 2; m(STACK, 0xAB, 1); xv(4, fill(0xABABABABABABABAB)); ok({0xFE1F, 0x4441});

	// storemask.md: bytes 0, 2, 5, 7, 10 to 13
	for (int n : {1, 9, 24}) {
		test("STOREMASK"); vr(3, B); q(n, 0xFFFFFFFFFFFFA53C); a(2, BUF + 5); for (int i : {0, 2, 5, 7, 10, 11, 12, 13}) xm(BUF + 5 + i, B[i], 1); ok({0xFE12 | (n >> 4) << 6, 0x3044 | (n & 15) << 8});
	}
	test("STOREMASK, nothing"); vr(3, B); d(1, 0xFFFF0000); a(2, BUF); xa(2, BUF + 16); ok({0xFE1A, 0x3144});

	// ammx-format.md: the modes
	auto mode = [&](const char *n, W w, u32 at) { test(n); vr(3, B); a(1, BUF); d(2, 0x20); mv(at, A); xv(4, hex(t[0].d)); ok(w); };
	mode("VAND (a1)", {0xFE11, 0x3448}, BUF);
	mode("VAND 7(a1)", {0xFE29, 0x3448, 7}, BUF + 7);
	mode("VAND -5(a1,d2.l)", {0xFE31, 0x3448, 0x28FB}, BUF + 0x1B);
	mode("VAND with a full extension word", {0xFE31, 0x3448, 0x2920, 0x40}, BUF + 0x60);
	mode("VAND $4050.w", {0xFE38, 0x3448, BUF + 0x50}, BUF + 0x50);
	mode("VAND $4050.l", {0xFE39, 0x3448, 0, BUF + 0x50}, BUF + 0x50);
	mode("VAND $3000(pc)", {0xFE3A, 0x3448, 0x3000}, CODE + 4 + 0x3000);
	test("VAND -(a1)"); vr(3, B); a(1, BUF + 16); xa(1, BUF); mv(BUF, A); xv(4, hex(t[0].d)); ok({0xFE21, 0x3448});
	test("VOR #imm: four words for both halves"); vr(3, {}); xv(4, hex("1111222233334444 1111222233334444")); ok({0xFE3C, 0x3449, 0x1111, 0x2222, 0x3333, 0x4444});
	test("user mode"); sr(0); vr(2, A); vr(3, B); xv(4, hex(t[0].d)); ok({0xFE02, 0x3448});

	// vloadm.md
	auto pat = [](int i) { Ref::Vec v; for (int k = 0; k < 16; k++) v[k] = i * 37 + k * 11; return v; };
	test("VLOADM (a0)+,v2-v5"); a(0, BUF + 9); xa(0, BUF + 9 + 64); for (int i = 0; i < 4; i++) { mv(BUF + 9 + 16 * i, pat(i)); xv(2 + i, pat(i)); } ok({0xFE18, 0x2343});
	test("VLOADM (a0),v18-v21"); a(0, BUF); for (int i = 0; i < 4; i++) { mv(BUF + 16 * i, pat(i)); xv(18 + i, pat(i)); } ok({0xFE90, 0x2343});
	test("VLOADM (a0),v31"); a(0, BUF); mv(BUF, pat(1)); xv(31, pat(1)); ok({0xFE90, 0xF043});
	test("VSTOREM v2-v5,(a1)"); a(1, BUF); for (int i = 0; i < 4; i++) { vr(2 + i, pat(i)); xmv(BUF + 16 * i, pat(i)); } ok({0xFE11, 0x2345});
	test("VSTOREM v0-v31,(a0)+"); a(0, BUF); xa(0, BUF + 512); for (int i = 0; i < 32; i++) { vr(i, pat(i)); xmv(BUF + 16 * i, pat(i)); } ok({0xFE58, 0x0F45});
	test("VSTOREM v0-v31,-(a0)"); a(0, BUF + 512); xa(0, BUF); for (int i = 0; i < 32; i++) { vr(i, pat(i)); xmv(BUF + 16 * i, pat(i)); } ok({0xFE60, 0x0F45});
	// datastm.md
	test("DATASTM d0-d3,(a2)+"); a(2, BUF); xa(2, BUF + 16); for (int i = 0; i < 4; i++) xm(BUF + 4 * i, in.r[i], 4); ok({0xFE1A, 0x0340});
	test("DATASTM d0-d31,(a2)"); a(2, BUF); for (int i = 0; i < 32; i++) { q(i, 0xAAAAAAAA00000000 + i * 0x01010101); xm(BUF + 4 * i, i * 0x01010101, 4); } ok({0xFE52, 0x0F40});
	test("DATALDM (a2)+,d8-d25: bits 63-32 stay"); a(2, BUF); xa(2, BUF + 72); for (int i = 0; i < 18; i++) { m(BUF + 4 * i, 0x81000000 + i, 4); q(8 + i, 0xAAAAAAAABBBBBBBB); xq(8 + i, 0xAAAAAAAA81000000 + i); } ok({0xFE5A, 0x8142});
	// addrstm.md
	for (int bd : {0, 0x80, 0x40, 0xC0}) for (int c : {0x80, 0xC0}) {
		test("ADDRSTM a0-a15: B, D and bit 6 do nothing"); a(2, BUF); for (int i = 0; i < 8; i++) { xm(BUF + 4 * i, in.r[8 + i], 4); xm(BUF + 32 + 4 * i, in.w.b[i], 4); } ok({0xFE12 | bd, 0x0F00 | c});
	}
	test("ADDRSTM a8-a15,(a0)+"); a(0, BUF); xa(0, BUF + 32); for (int i = 0; i < 8; i++) xm(BUF + 4 * i, in.w.b[i], 4); ok({0xFE18, 0x8780});
	test("ADDRLDM (a0)+,a8-a15"); a(0, BUF); xa(0, BUF + 32); for (int i = 0; i < 8; i++) { m(BUF + 4 * i, 0x900 + i, 4); xb(i, 0x900 + i); } ok({0xFE18, 0x8782});
	test("ADDRSTM a8,(a9)+: A = 1"); b(1, BUF); xb(1, BUF + 4); xm(BUF, in.w.b[0], 4); ok({0xFF19, 0x8080});
	test("ADDRLDM (a0)+,a0-a1: the base gets the new address"); a(0, BUF); m(BUF, 0x1234, 4); m(BUF + 4, 0x5678, 4); xa(0, BUF + 8); xa(1, 0x5678); ok({0xFE18, 0x0182});
	test("ADDRLDM (a0),a0"); a(0, BUF); m(BUF, 0x1234, 4); xa(0, 0x1234); ok({0xFE10, 0x0082});

	// tex.md: X 3.5, Y 2.25, 16 bytes a line: byte 35
	for (int md : {0xFE2A, 0xFE32}) {
		test("TEX (a2,a3,a4*d0),d1 (manual)"); a(2, BUF); a(3, 0x38000); a(4, 0x24000); d(0, 16); m(BUF + 35, 0x23, 1); xd(1, (in.r[1] & ~0xFFu) | 0x23); ok({md, 0x013E, 0xC00B});
		test("REX d1,(a2,a3,a4*d0) (manual)"); a(2, BUF); a(3, 0x38000); a(4, 0x24000); d(0, 16); d(1, 0x12345677); xm(BUF + 35, 0x77, 1); ok({md, 0x013F, 0xC00B});
	}
	test("TEX (a2,a3,a4*d17),d30"); a(2, BUF); a(3, 0x38000); a(4, 0x24000); q(17, 16); m(BUF + 35, 0x23, 1); xq(30, (in.w.e[22] & ~u64(0xFF)) | 0x23); ok({0xFEEA, 0x1E3E, 0xC00B});

	// move16.md, move16c.md, move16bm-wm.md, move16cbm-wm.md
	const auto X = hex("0011F81F00F81FF8 1F22000033F81F00");
	test("VMOVE16 (a0)+,(a1)+ (manual)"); a(0, BUF + 1); a(1, BUF + 64); xa(0, BUF + 17); xa(1, BUF + 80); mv(BUF + 1, X); xmv(BUF + 64, X); ok({0x0ED8, 0x5419});
	test("VMOVE16 v20,(a0)+ (manual)"); vr(20, X); a(0, BUF); xa(0, BUF + 16); xmv(BUF, X); ok({0x0EC4, 0x5618});
	test("VMOVE16 (a0)+,v20 (manual)"); a(0, BUF); xa(0, BUF + 16); mv(BUF, X); xv(20, X); ok({0x0ED8, 0x5484});
	test("VMOVE8 (a0)+,(a1)+ (manual)"); a(0, BUF + 1); a(1, BUF + 64); xa(0, BUF + 9); xa(1, BUF + 72); m(BUF + 1, 0x0123456789ABCDEF); xm(BUF + 64, 0x0123456789ABCDEF); ok({0x0ED8, 0x4419});
	test("VMOVE16 v9,v31"); vr(9, X); xv(31, X); ok({0x0EC1, 0x55C7});
	test("VMOVE16 16(a0),-(a1)"); a(0, BUF); a(1, BUF + 80); xa(1, BUF + 64); mv(BUF + 16, X); xmv(BUF + 64, X); ok({0x0EE8, 0x5421, 16});
	test("VMOVE16 $4010,v1"); mv(BUF + 16, X); xv(1, X); ok({0x0EF9, 0x5401, 0, BUF + 16});
	test("VMOVE16 (a0)+,(a0)+"); a(0, BUF); xa(0, BUF + 16); ok({0x0ED8, 0x5418});
	auto masked = [&](u32 at, auto f) { for (int i = 0; i < 16; i++) if (f(i)) xm(at + i, X[i], 1); };
	auto byte = [&](int i) { return X[i] != 0; };
	auto wrd = [&](int i) { return i / 2 != 1; };                 // word 1 is F81F on a word's address; the others that look like it are not
	test("VMOVE16.BM (a0)+,(a1)+ (manual)"); a(0, BUF); a(1, BUF + 65); xa(0, BUF + 16); xa(1, BUF + 81); mv(BUF, X); masked(BUF + 65, byte); ok({0x0ED8, 0xC419});
	test("VMOVE16.WM (a0)+,(a1)+ (manual)"); a(0, BUF); a(1, BUF + 65); xa(0, BUF + 16); xa(1, BUF + 81); mv(BUF, X); masked(BUF + 65, wrd); ok({0x0ED8, 0xD419});
	test("VMOVE16.BM to a register: all bytes"); a(0, BUF); mv(BUF, X); xv(1, X); ok({0x0ED0, 0xC401});
	for (u32 n : {0u, 1u, 7u, 15u, 16u, 17u, 0xFFFFFFFFu}) {
		const int k = n > 16 ? 16 : n;
		auto set = [&](const char *s) { test(s); d(0, n); a(0, BUF); a(1, BUF + 64); mv(BUF, X); };
		set("VMOVE16C d0,(a0),(a1) (manual)"); masked(BUF + 64, [&](int i) { return i < k; }); ok({0x04D0, 0x0411});
		set("VMOVE16C.BM (manual)"); masked(BUF + 64, [&](int i) { return i < k && byte(i); }); ok({0x0AD0, 0x0411});
		set("VMOVE16C.WM (manual)"); masked(BUF + 64, [&](int i) { return i < k && wrd(i); }); ok({0x0CD0, 0x0411});
	}
	test("VMOVE16C d17,v2,(a1)"); q(17, 3); vr(2, X); a(1, BUF); masked(BUF, [](int i) { return i < 3; }); ok({0x04C2, 0x1C11});
	// CAS, CAS2, CMP2 and CHK2 stay
	test("CAS.L d1,d2,(a0)"); a(0, BUF); m(BUF, 5, 4); d(1, 5); d(2, 9); xm(BUF, 9, 4); xcc(0x14); ok({0x0ED0, 0x0081});
	test("CAS.B d1,d2,(a0)+"); a(0, BUF); xa(0, BUF + 1); m(BUF, 5, 1); d(1, 5); d(2, 9); xm(BUF, 9, 1); xcc(0x14); ok({0x0AD8, 0x0081});
	test("CAS2.L"); a(0, BUF); a(1, BUF + 4); m(BUF, 5, 4); m(BUF + 4, 6, 4); d(1, 5); d(2, 6); d(3, 7); d(4, 8); xm(BUF, 7, 4); xm(BUF + 4, 8, 4); xcc(0x14); ok({0x0EFC, 0x80C1, 0x9102});
	test("CMP2.L (a0),d1"); a(0, BUF); m(BUF, 1, 4); m(BUF + 4, 9, 4); d(1, 5); xcc(0x1A); ok({0x04D0, 0x1000});
	test("VMOVE16C with (a0)+ is a CAS.B, as before"); a(0, BUF); xa(0, BUF + 1); m(BUF, 5, 1); d(1, 5); d(0, 9); xm(BUF, 9, 1); xcc(0x14); ok({0x0AD8, 0x0401});

	// what traps
	for (int c = 0; c < 0x1000000; c += 0x1000) {                 // all codes with bit 6 set and every b field
		const int code = c >> 12 & 0xFF, bf = c >> 20;
		if (!(code & 0x40)) continue;
		const bool reg = (code >= 0x46 && code <= 0x4D) || (code >= 0x50 && code <= 0x5B) || (code >= 0x61 && code <= 0x64) || code == 0x68;
		if (reg || ((code == 0x4E || code == 0x4F || code == 0x60) && !bf) || ((code == 0x70 || code == 0x71) && bf == 1) || (code == 0x41 && (bf == 4 || bf == 8 || bf == 12))) continue;
		test("code or field that is not in the table, or a list with a register"); trap(11, {0xFE02, bf << 12 | 0x400 | code});
	}
	static const int bad[][3] = {
		{0xFE82, 0x0460}, {0xFE82, 0x044E}, {0xFE82, 0x1470}, {0xFE81, 0x4441},                     // B set in a fixed field
		{0xFE42, 0x3F62}, {0xFE42, 0x0F61},                                                         // a pair from V31
		{0xFF10, 0x3448}, {0xFF38, 0x3448, 0x4000}, {0xFF3C, 0x3448}, {0xFF10, 0x2343}, {0xFF10, 0x2340}, {0xFF38, 0x0080, 0x4000},     // A with an address
		{0xFE3D, 0x3448}, {0xFE3F, 0x3448}, {0xFE3A, 0x3446}, {0xFE3B, 0x3447}, {0xFE3C, 0x3446}, {0xFE3A, 0x2045}, {0xFE3C, 0x2043}, {0xFE3A, 0x3144}, {0xFE3A, 0x0040}, {0xFE3A, 0x0080},
		{0xFE3C, 0x4441}, {0xFE3C, 0x8441}, {0xFE05, 0x3144},                                       // SPLAT #, STOREMASK to V5
		{0xFED0, 0xF143}, {0xFE50, 0x1F45}, {0xFE50, 0x1F40}, {0xFE10, 0x1F80}, {0xFE10, 0x8882},   // lists past the last register
		{0xFE12, 0x013E, 0xC00B}, {0xFE2A, 0x013E, 0x400B}, {0xFE2A, 0x013E, 0xC01B}, {0xFF2A, 0x013E, 0xC00B}, {0xFE12, 0x017E}, {0xFE2A, 0x017E, 0xC00B},
		{0xFE10, 0x0300}};                                                                          // DATASTM with bit 6 clear
	for (auto &x : bad) { test("AMMX in 128 bits that traps"); a(0, BUF); a(2, BUF); a(3, 0); a(4, 0); trap(11, {x[0], x[1], x[2], 0}); }
	test("VLOADM, a bus error in the third register: nothing has changed"); a(0, 0xFFE8); trap(2, {0xFE18, 0x2343});
	test("VAND (a0)+, a bus error in the last long word"); a(0, 0xFFF4); trap(2, {0xFE18, 0x3448});
	static const int bad4[][2] = {{0x0EC4, 0x4618}, {0x0ED8, 0x4484}, {0x04D0, 0x0401}, {0x0EFA, 0x5418}, {0x0ED0, 0x5429}, {0x0ED0, 0x5519}, {0x0EC4, 0x0418}, {0x04C0, 0x1000}};
	for (auto &x : bad4) { test("move that traps"); a(0, BUF); trap(4, {x[0], x[1], 0, 0}); }
	test("DATALDM with bit 6 clear is TRANSHI"); for (int i = 0; i < 4; i++) q(i, 0x1111222233334444 * (i + 1)); xq(4, 0x1111222233334444); xq(5, 0x2222444466668888); ok({0xFE00, 0x0402});
	test("the 64-bit form beside it"); q(1, 0xFF); q(E0 + 2, 0xF0F0); xq(E0 + 3, 0xF0); ok({0xFE01, 0xAB08});

	cfg.ammx128 = false;
	for (int c = 0; c < 256; c++) if (c >= 0x40 || c == 0x3E || c == 0x3F) { test("128 bits off"); trap(11, {0xFE02, 0x0400 | c}); }
	static const int off4[][2] = {{0x0EC4, 0x5618}, {0x0ED8, 0x5484}, {0x0ED0, 0x5419}};
	for (auto &x : off4) { test("128 bits off"); a(0, BUF); trap(4, {x[0], x[1]}); }
	test("128 bits off: VMOVE16 (a0)+,(a1)+ is there"); a(0, BUF + 1); a(1, BUF + 64); xa(0, BUF + 17); xa(1, BUF + 80); mv(BUF + 1, X); xmv(BUF + 64, X); ok({0x0ED8, 0x5419});
	test("128 bits off: VMOVE8 is a CAS.L"); a(0, BUF); m(BUF, 5, 4); d(1, 5); d(0, 9); xa(0, BUF + 4); xm(BUF, 9, 4); xcc(0x14); ok({0x0ED8, 0x4401});
}

//------------------------------------------------------------------------------------------------- the switch off: a 68040
void off() {
	part = "off";
	cfg.x080 = false;
	cfg.fint_hw = false;
	for (int c = 0; c < 256; c++) { test("AMMX, no 68080"); trap(11, {0xFE00, c}); }
	static const int t[][4] = {      // vector, words
		{4, 0x7104, 0x2001, 0}, {4, 0x06C0, 1, 0}, {4, 0x4E01, 1, 0}, {4, 0x303D, 1, 0}, {4, 0x4BC0, 0, 0}, {4, 0x4DC0, 0, 0}, {4, 0x4CC8, 0x16D5, 0},
		{4, 0x0E88, 0x9010, 0}, {4, 0x0E40, 0x1010, 0}, {4, 0x1241, 0, 0}, {4, 0x1009, 0, 0}, {4, 0x4368, 1, 0}, {4, 0x41C9, 0, 0}, {4, 0x5009, 0, 0},
		{4, 0xC381, 0, 0}, {4, 0x4E7A, 0x081C, 0}, {4, 0x4E7A, 0x0808, 0}, {4, 0x4E7B, 0x0808, 0}, {11, 0xF631, 0x1000, 0}, {11, 0xF200, 0x5480, 0},
		{11, 0xF200, 0x7480, 0}, {3, 0x6001, 0, 0}, {3, 0x51C8, 0x0101, 0}, {3, 0xF248, 0, 0x0101}};
	for (auto &x : t) { test("68080 word, no 68080"); trap(x[0], {x[1], x[2], x[3]}); }
	static const int u[][2] = {{0x40C0, 0}, {0x007C, 0x0800}, {0x027C, 0xF7FF}, {0x4E7A, 0x0801}, {0x0E50, 0x2403}, {0x0E18, 0x081E},
		{0x0E58, 0x081E}, {0x0E50, 0x20D1}, {0x0E90, 0x2010}, {0x0E60, 0x1810}, {0x0E59, 0x3813}};
	for (auto &x : u) { test("privileged, no 68080"); sr(0); trap(8, {x[0], x[1]}); }
	cfg.pcr_mode = 2;
	test("PCR always open, no 68080"); trap(4, {0x4E7A, 0x0808});
	cfg.pcr_mode = 1;
	test("SR has no bit 11"); d(0, 0x2F00); out.sr = 0x2700; ok({0x46C0});
	test("MAC word is a MULU.L"); d(1, 3); d(2, 5); xd(2, 15); xcc(0x10); ok({0x4C01, 0x2020});
	test("MOVE16 cuts the addresses"); a(1, BUF + 3); a(2, BUF + 0x45); xa(1, BUF + 19); xa(2, BUF + 0x55); for (int i = 0; i < 16; i++) out.m[BUF + 0x40 + i] = in.m[BUF + i]; ok({0xF621, 0xA000});
	test("FMOVE.L with k-factor bits"); in.fp[0] = out.fp[0] = {0xBFFF, 0xF000000000000000}; xd(1, ~0u - 1); out.fpsr = 0x208; ok({0xF201, 0x6001});
	cfg.x080 = true;
	cfg.fint_hw = true;
}
}

int main(int argc, char **) {
	dump = argc > 1;
	ammx();
	integer();
	bank();
	fpu();
	fpu_bank();
	ammx128();
	off();
	if (dump) return 0;
	printf("%s: %d tests, %d failed\n", failed ? "FAIL" : "PASS", tests, failed);
	return failed != 0;
}
