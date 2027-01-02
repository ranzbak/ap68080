// SPDX-License-Identifier: GPL-2.0-or-later
// FDIV and FSQRT in every precision and mode: the FPU against the one before T067, one operation at a time.
// top: fdiv_pair
//   +n=<operations> (100000) +seed=<n> (1)
// Compared after each: outcome, vector, all 64 bits of the result as FMOVEM shows it, FPSR, and the whole state frame of a trap.
// Operands: random ones; mantissas with few bits or long runs; quotients and roots that are exact, a tie, or one unit of the
// operand beside such a number, for 53 and for 24 bits; exponents that overflow or underflow, denormal results, special values.
#include "Vfdiv_pair.h"
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <cstring>
#include <map>
#include <string>
typedef uint64_t u64; typedef uint32_t u32; typedef unsigned __int128 u128;
static VerilatedContext ctx;
static Vfdiv_pair* t;
static u64 rs_, clocks;
static u64 rnd() { rs_ ^= rs_ << 13; rs_ ^= rs_ >> 7; rs_ ^= rs_ << 17; return rs_ * 0x2545F4914F6CDD1Dull; }
static int R(int n) { return (int)((rnd() >> 20) % n); }
static void tick() { t->eval(); t->clk = 1; t->eval(); t->clk = 0; t->eval(); clocks++; t->n_req = t->n_fmwe = t->n_crwe = t->n_pcap = t->n_rwe = t->n_runimp = 0; }
struct V { u32 s = 0; int e = 0; u64 m = 0; };                 // m: 64 bits, integer bit first
template <class T> static void put(T& x, V v) { x[2] = v.s << 31 | (u32)v.e << 16; x[1] = v.m >> 32; x[0] = (u32)v.m; }
static u64 man(int bits) {                                      // a mantissa of so many bits, left aligned
	u64 m = rnd(), top = ~0ull << (64 - bits);
	switch (R(7)) {
	case 0: m = R(16) * (1ull << (64 - bits)); break;           // next to a power of two, from above and below
	case 1: m = ~(R(16) * (1ull << (64 - bits))); break;
	case 2: m &= ~0ull << R(63); break;
	case 3: m |= (1ull << R(63)) - 1; break;
	}
	return (m & top) | 1ull << 63;
}
static int expo(bool wide) {
	int k = R(100);
	if (k < 60 || !wide) return 16383 + R(7) - 3;
	if (k < 80) return 16383 + R(121) - 60;
	if (k < 86) return (R(2) ? 16257 : 16510) + R(60) - 30;      // a single's and a double's range
	if (k < 92) return (R(2) ? 15361 : 17406) + R(120) - 60;
	return R(2) ? 32766 - R(70) : 1 + R(70);
}
static V special() {
	V v; v.s = R(2);
	switch (R(5)) {
	case 0: break;                                              // 0
	case 1: v.e = 0x7FFF; break;                                // infinity
	case 2: v.e = 0x7FFF; v.m = rnd() & ~0x7FFull; break;       // a NaN of either kind
	case 3: v.e = R(3); v.m = rnd() >> (1 + R(50)) & ~0x7FFull; break;   // denormal: a trap
	default: v.e = 16383; v.m = 1ull << 63; break;
	}
	return v;
}
// b / a or the root of a lies at a number of `bits` bits (the result's, or one more: a tie), or as close to it as the operands allow
static void hard(bool sq, V& a, V& b, int bits) {
	const u64 one = 1ull << 11;
	if (sq) {
		u64 r = man(bits > 32 && R(2) ? 1 + R(27) : bits) >> 9;                            // (55 bits, so its square fits)
		u128 x = (u128)r * r; int sh = 0; while (!(x >> 127)) { x <<= 1; sh++; }
		a.m = (u64)(x >> 64) & ~(one - 1); a.e = (16383 + 2 * (R(9) - 4)) | 1; if (sh & 1) a.e--;   // (either half of the radicand's range)
		if (R(3)) a.m += R(2) ? one : 0;
		if (!(a.m >> 63)) a.m = 1ull << 63;
	}
	else {
		int k = R(2) ? 53 : 1 + R(30);
		u64 q = man(bits) >> 10; a.m = man(k);
		u128 p = (u128)q * (a.m >> 11);
		while (!(p >> 127)) p <<= 1;
		b.m = (u64)(p >> 64) & ~(one - 1);
		int d = R(4); if (d == 1) b.m += one; if (d == 2) b.m -= one;
		b.m |= 1ull << 63;
	}
}
static const int ops[] = {0x20, 0x04, 0x60, 0x41, 0x64, 0x45, 0x24};
static const char* name(int o) { return o == 0x20 ? "FDIV" : o == 4 ? "FSQRT" : o == 0x60 ? "FSDIV" : o == 0x41 ? "FSSQRT" : o == 0x64 ? "FDDIV" : o == 0x45 ? "FDSQRT" : "FSGLDIV"; }
static long arg(const char* n, long d) { std::string s = std::string(n) + "="; const char* a = ctx.commandArgsPlusMatch(s.c_str()); return *a ? atol(a + s.size() + 1) : d; }

int main(int argc, char** argv) {
	ctx.commandArgs(argc, argv);
	t = new Vfdiv_pair{&ctx};
	long n = arg("n", 100000), seed = arg("seed", 1);
	rs_ = 0x9E3779B97F4A7C15ull * (seed + 1);
	t->nreset = 0; for (int i = 0; i < 4; i++) tick();
	t->nreset = 1; tick(); tick();
	std::map<std::string, std::map<std::pair<int, int>, long>> took;     // operation and outcome: clocks new, old
	long inexact = 0, trapped = 0, small = 0, big = 0; int errors = 0;
	u32 cr = 0;
	for (long i = 0; i < n && errors < 5; i++) {
		int op = ops[R(7)], rm = R(4), p = R(3);
		bool sq = (op & 0x20) == 0, frame = !R(40);
		int res = op == 0x24 || op == 0x60 || op == 0x41 || (op < 0x40 && p == 1) ? 24 : 53;
		V a, b;
		a.m = man(R(4) ? 53 : 24); b.m = man(R(4) ? 53 : 24); a.e = expo(true); b.e = expo(true); a.s = !R(sq ? 20 : 2); b.s = R(2);
		if (R(3) == 0) hard(sq, a, b, res + R(3));
		if (!R(20)) a = special();
		if (!R(20)) b = special();
		t->n_crwe = 1; t->n_crsel = 2; t->n_crwd = cr = (R(8) ? 0 : (u32)R(256) << 8) | p << 6 | rm << 4; tick();
		t->n_crwe = 1; t->n_crsel = 1; t->n_crwd = 0; tick();
		int fmt = 2, cls = 0, sr = 0, dr = 1;
		t->n_fmwe = 1; t->n_fmsel = 0; put(t->n_din, a); tick();
		t->n_fmwe = 1; t->n_fmsel = 1; put(t->n_din, b); tick();
		if (frame) {                                               // a BUSY frame that the FPSP asks to execute
			bool sp = a.e == 0x7FFF || b.e == 0x7FFF;
			u32 w[15] = {0, 0, 0, 0, 0, 0, (u32)(1 << 7 | op | (op == 4)) << 16, 0, 0, b.s << 31 | (u32)b.e << 16, (u32)(b.m >> 32), (u32)b.m,
			             a.s << 31 | (u32)a.e << 16, (u32)(a.m >> 32), (u32)a.m};
			for (int k = 0; k < 15; k++) { t->n_rwe = 1; t->n_rwf = k; t->n_crwd = w[k]; tick(); }
			t->n_ret15 = !sp && !R(3); t->n_rfpt15 = !sp && !R(3);
		}
		else if (R(4) == 0) {                                      // the source from memory
			cls = 2; int f[] = {0, 1, 2, 4, 5, 6}; fmt = f[R(6)];
			if (fmt == 2) { if (!R(4)) a.m |= rnd() & 0x7FF; put(t->n_din, a); }
			else if (fmt == 1) { t->n_din[2] = a.s << 31 | (u32)(a.e - 16256 & 255) << 23 | (u32)(a.m << 1 >> 41); }
			else if (fmt == 5) { t->n_din[2] = a.s << 31 | (u32)(a.e - 15360 & 2047) << 20 | (u32)(a.m << 1 >> 44); t->n_din[1] = (u32)(a.m >> 11); }
			else t->n_din[2] = R(2) ? (u32)rnd() : R(1000) << (fmt == 0 ? 0 : fmt == 4 ? 16 : 24);
		}
		t->n_crsel = 1;
		while (t->idle != 3) tick();
		tick();
		t->n_cls = cls; t->n_fmt = fmt; t->n_sr = sr; t->n_dr = dr; t->n_opm = op;
		if (frame) { t->n_runimp = 1; t->n_rbusy = 1; } else { t->n_req = 1; t->n_rbusy = 0; }
		int at[2] = {0, 0}, k = 0;
		do {
			tick(); k++;
			for (int u = 0; u < 2; u++) if (t->fin >> u & 1) at[u] = k;
			if (k > 600) { printf("FAIL fdiv_pair: %s hangs (operation %ld)\n", name(op), i); return 1; }
		} while (!at[0] || !at[1]);
		auto differ = [] { return memcmp(&t->st[0], &t->st[1], sizeof t->st[0]) != 0; };
		tick(); tick();
		bool bad = differ();
		if (t->kind == 1) { t->n_pcap = 1; tick(); tick(); tick(); bad |= differ(); }   // an enabled exception: its frame
		t->n_sr = 1; tick(); tick();
		bad |= differ();
		took[name(op) + std::string(cls ? fmt == 0 || fmt == 4 || fmt == 6 ? " integer" : " memory" : frame ? " frame" : "")][{at[0], at[1]}]++;
		if (bad) {
			errors++;
			printf("MISMATCH operation %ld: %s class %d format %d FPCR %04x%s  a %d:%04x:%016llx  b %d:%04x:%016llx\n", i, name(op), cls, fmt, cr, frame ? " (frame)" : "",
			       a.s, a.e, (unsigned long long)a.m, b.s, b.e, (unsigned long long)b.m);
			for (int u = 0; u < 2; u++) { printf(u ? "  old " : "  new "); for (int w = 21; w >= 0; w--) printf("%08x%s", t->st[u][w], w ? "_" : "\n"); }
		}
		inexact += (t->fpsr >> 9) & 1; trapped += t->kind != 0; small += (t->fpsr >> 11) & 1; big += (t->fpsr >> 12) & 1;
	}
	for (auto& [k, v] : took) { printf("  %-16s", k.c_str()); int c = 0; for (auto& [x, m] : v) if (m * 20 > n / 100 && ++c < 8) printf("  %d (was %d): %ld", x.first, x.second, m); puts(""); }
	bool ok = !errors && inexact && trapped && small && big;
	printf("%s fdiv_pair: %d mismatches, %ld operations; %ld inexact, %ld trapped, %ld underflows, %ld overflows\n", ok ? "PASS" : "FAIL", errors, n, inexact, trapped, small, big);
	return !ok;
}
