// SPDX-License-Identifier: GPL-2.0-or-later
// top: vlistt
// with: ref/ap68080_ref.cpp ref/ref_fpu.cpp
// The walker of the 128-bit AMMX's register lists (ap68080_vlist.sv) against the reference model.  Its uops run here on registers and a memory: a
// transfer reads or writes at the base plus `off`, the base moves with the last one, and what comes behind the transfers are moves from temporaries.
// Every list, StartReg, Count and mode once with each of +passes=<n> (4) sets of address registers.  Every list also stops at a random
// transfer, as at a fault, and starts again from the beginning: A7, for the exception's frame, and what the address is made
// of must still have their values.
#include "Vvlistt.h"
#include "../../ref/ap68080_ref.h"
#include "../../ref/gen_v128.h"
#include <cstdio>
#include <cstring>
#include <random>
using namespace ap68080;

static std::mt19937 rng(1);
struct Mem : Bus {
	u32 code[4] = {};
	u8  d[0x10000];
	bool read(u32 a, int n, int fc, u32 &v) override {
		if (fc == 6) { v = a - 0x1000 < 16 ? code[(a - 0x1000) >> 2] : 0; if (n < 4) v = v >> 8 * (4 - n - (a & 3)) & ((1u << 8 * n) - 1); return true; }
		v = 0; for (int i = 0; i < n; i++) v = v << 8 | d[(a + i) & 0xFFFF];
		return true;
	}
	bool write(u32 a, int n, int, u32 v) override { for (int i = 0; i < n; i++) d[(a + i) & 0xFFFF] = v >> 8 * (n - 1 - i); return true; }
	u32 l(u32 a) { u32 v; read(a, 4, 5, v); return v; }
};
struct Regs {
	u32 q[32], ab[16];           // D0-D31, lower halves; A0-A7, B0-B7
	Ref::Vec v[32];
	bool operator==(const Regs &) const = default;
};
static Regs regs(const Ref &r) {
	Regs s;
	for (int i = 0; i < 32; i++) { s.q[i] = u32(r.q(i)); s.v[i] = r.vr[i]; }
	for (int i = 0; i < 8; i++) { s.ab[i] = r.r[8 + i]; s.ab[8 + i] = r.w.b[i]; }
	return s;
}

int main(int argc, char **argv) {
	VerilatedContext ctx;
	ctx.commandArgs(argc, argv);
	const char *p = ctx.commandArgsPlusMatch("passes=");
	const int passes = *p ? atoi(p + 8) : 4;
	Vvlistt top{&ctx};
	auto clock = [&] { top.clk = 0; top.eval(); top.clk = 1; top.eval(); top.load = top.step = 0; top.eval(); };
	static Mem m, m2;
	static const struct { int ea, em; } modes[] = {{0x10, 2}, {0x18, 3}, {0x20, 4}, {0x28, 5}, {0x30, 6}, {0x39, 8}, {0x3A, 9}, {0x3B, 10}};
	long n = 0, bad = 0, held = 0;
	for (int pass = 0; pass < passes; pass++) for (auto &row : v128::rows) {
		if (row.kind != v128::LIST_V && row.kind != v128::LIST_D && row.kind != v128::LIST_A) continue;
		const bool load = row.op == v128::O_LD, la = row.kind == v128::LIST_A;
		for (auto &md : modes) for (int ba = 0; ba <= (la && md.em <= 6); ba++) for (int s = 0; s < (la ? 16 : 32); s++) for (int c = 0; c < (la ? 16 : 32); c++) {
			if (s + c > (la ? 15 : 31) || (!load && md.em >= 9)) continue;
			const int r = rng() & 7;
			const u16 op = 0xFE00 | ba << 8 | (la ? rng() & 1 : s >> 4) << 7 | (la ? rng() & 1 : c >> 4) << 6 | md.ea | (md.em <= 6 ? r : 0);
			const u16 x  = (s & 15) << 12 | (c & 15) << 8 | row.code;
			u16 e = 0;
			const bool ix = md.em == 6 || md.em == 10, full = ix && rng() % 3 == 0;
			if (ix) e = (rng() & 0xF000) | 0x800 | (full ? 0x110 | (rng() & 0xC0) : 0);
			else if (md.em == 5 || md.em == 9) e = rng() & 0x7F0;
			if (md.em == 8) e = 0;
			Config cf; cf.x080 = cf.ammx128 = true;
			Ref ref(m, cf);
			memset(m.d, 0, 8);                                        // the reset vector
			ref.reset();
			ref.set_sr(0x2700); ref.pc = 0x1000;
			m.code[0] = op << 16 | x; m.code[1] = md.em == 8 ? 0 : e << 16; m.code[2] = 0x40000000;
			if (md.em == 8) m.code[1] = 0x2468;
			for (u32 i = 0; i < sizeof m.d; i += 4) { const u32 v = rng(); memcpy(m.d + i, &v, 4); }
			for (int i = 0; i < 8; i++) { ref.set_q(i, u64(rng()) << 32 | (0x40 * (rng() & 63))); ref.r[8 + i] = 0x3000 + 0x104 * i * 4 + (rng() & 15) * 4; ref.w.b[i] = 0x7000 + 0x100 * i + (rng() & 15) * 4; }
			for (int i = 8; i < 32; i++) ref.set_q(i, u64(rng()) << 32 | rng());
			for (auto &v : ref.vr) for (auto &b : v) b = rng();
			const Regs r0 = regs(ref);
			u64 hi[32]; for (int i = 0; i < 32; i++) hi[i] = ref.q(i) >> 32;
			memcpy(m2.d, m.d, sizeof m.d);
			const int vec = ref.step().vec;
			if (vec != -1) { printf("FAIL vlistt: vector %d in the model at %04x %04x\n", vec, op, x); return 1; }
			const Regs want = regs(ref);

			// the uops
			Regs g = r0;
			const bool bs = full && e & 0x80, is = full && e & 0x40;
			const int bn = ba * 8 + r;
			const int cut = rng() % (c + 1);
			for (int again = 0; again < 2; again++) {
				u32 t[4] = {}, t4 = g.ab[bn];                          // a B register as the base is read into T4 first
				const u32 rb = ba ? t4 : g.ab[r];
				const u32 xn = is ? 0 : ((e & 0x8000 ? g.ab[e >> 12 & 7] : g.q[e >> 12 & 7]));
				u32 base = md.em <= 4 ? rb : md.em == 5 ? rb + int16_t(e) : md.em == 6 ? (bs ? 0 : rb) + xn : md.em == 8 ? 0x2468 : md.em == 9 ? 0x1004 + int16_t(e) : (bs ? 0 : 0x1004) + xn;
				top.op = op; top.x = x; top.m = md.em; top.r = r; top.xr = e >> 12 & 7; top.xa = e >> 15; top.bs = bs; top.is = is; top.ba = ba;
				top.load = 1; clock();
				int i = 0, tr = 0; bool end = false, rs = false; u32 t5 = 0;      // rs: what is stored next has gone to T5
				for (; !end && i < 80; i++) {
					if (!again && tr == cut && top.t) {                    // a fault: its frame goes to A7
						if (g.ab[7] != r0.ab[7] || (md.em <= 6 && !bs && g.ab[bn] != r0.ab[bn])) { if (++bad <= 10) printf("%04x %04x: A7 or the base is gone at a fault in transfer %d\n", op, x, tr); }
						break;
					}
					if (rng() % 4 == 0) { clock(); i--; continue; }        // the queue behind is full
					end = top.last;
					if (top.rs != (top.t && !load && !top.low && row.kind != v128::LIST_V && !rs)) { bad++; printf("%04x %04x: register %d is read first: %d\n", op, x, top.n, top.rs); }
					if (top.rs) { rs = true; if (end) bad++; t5 = la ? g.ab[top.n] : g.q[top.n]; top.step = 1; clock(); continue; }
					auto put = [&](int q, u32 v) { if (la) g.ab[q] = v; else g.q[q] = v; };
					auto get = [&](int q) { return la ? g.ab[q] : g.q[q]; };
					if (top.low != (la ? top.n < 8 : top.n < 8 && row.kind == v128::LIST_D)) { bad++; printf("%04x %04x: register %d in the wrong file\n", op, x, top.n); }
					if (top.t) {
						const u32 a = base + u32(int32_t(top.off << 22) >> 22);
						if (md.em == 3 && top.off != tr * row.bytes) bad++;
						if (row.kind == v128::LIST_V) { if (load) memcpy(&g.v[top.n], m2.d + (a & 0xFFFF), 16); else for (int j = 0; j < 16; j++) m2.d[(a + j) & 0xFFFF] = g.v[top.n][j]; }
						else if (!load) { m2.write(a, 4, 5, rs ? t5 : get(top.n)); rs = false; }
						else if (top.tmp) { t[top.k] = m2.l(a); held++; }
						else if (!top.drop) put(top.n, m2.l(a));
						tr++;
						if (top.lt && (md.em == 3 || md.em == 4)) { const u32 v = base + u32(int32_t(top.amt << 21) >> 21); if (ba) t4 = v; else g.ab[r] = v; }
						if (top.lt != (tr == c + 1)) { bad++; printf("%04x %04x: the last transfer is number %d\n", op, x, tr); }
					} else { if (!top.tmp) bad++; put(top.n, t[top.k]); }
					top.step = 1; clock();
				}
				if (end && ba && (md.em == 3 || md.em == 4)) g.ab[bn] = t4;             // POST_X
				if (again && !end) { bad++; printf("%04x %04x: no end\n", op, x); }
			}
			n++;
			if (!(g == want) || memcmp(m.d, m2.d, sizeof m.d)) {
				if (++bad <= 10) {
					printf("%s %04x %04x %04x: mode %d, A%d, start %d, count %d\n", row.name, op, x, e, md.em, bn, s, c);
					for (int i = 0; i < 16; i++) if (g.ab[i] != want.ab[i]) printf("   address register %d: %08x, expected %08x (was %08x)\n", i, g.ab[i], want.ab[i], r0.ab[i]);
					for (int i = 0; i < 32; i++) if (g.q[i] != want.q[i]) printf("   D%d: %08x, expected %08x\n", i, g.q[i], want.q[i]);
					for (int i = 0, k = 0; i < 0x10000 && k < 4; i += 4) if (m.l(i) != m2.l(i)) { k++; printf("   memory %04x: %08x, expected %08x\n", i, m2.l(i), m.l(i)); }
				}
			}
		}
	}
	printf("%s vlistt: %ld lists, %ld loads held back, %ld wrong\n", bad ? "FAIL" : "PASS", n, held, bad);
	return bad != 0;
}
