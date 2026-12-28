// SPDX-License-Identifier: GPL-2.0-only
// ap68080_fpu (53 mantissa bits) against its references (doc/VERIFICATION.md section 2a).
// top: fpu53
//   +seeds=<n> (1) +seed=<first> (1) +n=<commands per seed> (20000) +maxerr=<n> (5) +notiming
//   +dump=<file>: the commands and what they must give, for the reference model (ref/ref_fpu53.cpp)
// The new unit gets a random stream as fast as it takes it (forwarding, hazards, both the pipeline and the state
// machine).  What every command must give is worked out first, one command at a time:
//   old   the imported 80-bit FPU: everything of an operation with a precision of its own (single, double, FSGL...),
//         and of an extended one whose result fits in 53 bits; for the others FDADD, FDSUB ... on the same operands
//   x87   this machine's x87 with precision control 53 (24) bits: every result in the normal range
//   soft  exact integer arithmetic below, for extended results that are inexact AND leave the double's exponent range
// Where two apply they must agree.  Compared: every register write in order, outcome and vector, store data, the
// state frame after a trap, FPSR, and at each sync point the FMOVEM image of all registers.
#include "Vfpu53.h"
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <cstring>
#include <vector>
#include <deque>
#include <string>
typedef uint64_t u64; typedef uint32_t u32; typedef unsigned __int128 u128;
static VerilatedContext ctx;
static Vfpu53* t;

//------------------------------------------------------------------ values
struct V { u32 s = 0; int e = 0; u64 m = 0; bool operator==(const V& o) const { return s == o.s && e == o.e && m == o.m; } };
struct W3 { u32 w[3] = {0, 0, 0}; bool operator==(const W3& o) const { return !memcmp(w, o.w, 12); } };   // w[2] = bits 95:64
static W3 img(V v) { W3 r; r.w[2] = v.s << 31 | (u32)v.e << 16; r.w[1] = v.m >> 32; r.w[0] = (u32)v.m; return r; }
static V unimg(const W3& w) { V v; v.s = w.w[2] >> 31; v.e = w.w[2] >> 16 & 0x7FFF; v.m = (u64)w.w[1] << 32 | w.w[0]; return v; }
template <class T> static W3 get3(const T& x) { W3 r; for (int i = 0; i < 3; i++) r.w[i] = x[i]; return r; }
template <class T> static void put3(T& x, const W3& w) { for (int i = 0; i < 3; i++) x[i] = w.w[i]; }
static std::string str(V v) { char b[40]; snprintf(b, 40, "%d:%04x:%016llx", v.s, v.e, (unsigned long long)v.m); return b; }
static std::string str(const W3& w) { char b[40]; snprintf(b, 40, "%08x_%08x_%08x", w.w[2], w.w[1], w.w[0]); return b; }
static const u64 L11 = 0x7FF;
static bool special(V v) { return v.e == 0x7FFF; }
static bool nan_(V v) { return v.e == 0x7FFF && (v.m << 1); }
static bool zero_(V v) { return v.m == 0 && v.e != 0x7FFF; }
static bool normal(V v) { return v.e > 0 && v.e < 0x7FFF && v.m >> 63; }
static bool unsup(V v) { return v.e != 0x7FFF && v.m && !(v.m >> 63); }
static bool incr(int rm, bool s, bool lsb, bool g, bool rs) {
	return rm == 0 ? g && (rs || lsb) : rm == 1 ? false : rm == 2 ? s && (g || rs) : !s && (g || rs);
}
// a 64-bit mantissa into the register format (a NaN is cut, its lost bits kept as a one in the last place)
static V to53(V v, int rm) {
	if (special(v)) { if (v.m & L11) v.m |= 0x800; v.m &= ~L11; return v; }
	bool up = incr(rm, v.s, v.m >> 11 & 1, v.m >> 10 & 1, v.m & 0x3FF);
	v.m &= ~L11;
	if (up) { v.m += 0x800; if (!v.m) { v.m = 1ull << 63; v.e++; } }
	return v;
}

//------------------------------------------------------------------ random
static u64 rs_;
static u64 rnd() { rs_ ^= rs_ << 13; rs_ ^= rs_ >> 7; rs_ ^= rs_ << 17; return rs_ * 0x2545F4914F6CDD1Dull; }
static int R(int n) { return (int)((rnd() >> 20) % n); }

//------------------------------------------------------------------ operations
enum Kind { MV, ADD, SUB, MUL, DIV, SQ, CMP, TST, ABS_, NEG, NOP_ };
static Kind kind(int op) {
	switch (op) {
	case 0x00: case 0x40: case 0x44: return MV;   case 0x18: case 0x58: case 0x5C: return ABS_;
	case 0x1A: case 0x5A: case 0x5E: return NEG;  case 0x38: return CMP; case 0x3A: return TST;
	case 0x22: case 0x62: case 0x66: return ADD;  case 0x28: case 0x68: case 0x6C: return SUB;
	case 0x23: case 0x27: case 0x63: case 0x67: return MUL;
	case 0x20: case 0x24: case 0x60: case 0x64: return DIV; case 0x04: case 0x41: case 0x45: return SQ;
	} return NOP_;
}
static const char* kname[] = {"FMOVE", "FADD", "FSUB", "FMUL", "FDIV", "FSQRT", "FCMP", "FTST", "FABS", "FNEG", "unimplemented"};
static bool dyadic(Kind k) { return k == ADD || k == SUB || k == MUL || k == DIV || k == CMP; }
static int prec(int op, u32 fpcr) {       // 0 extended 1 single 2 double
	if (op == 0x24 || op == 0x27) return 1;
	if (op >= 0x40) return op & 4 ? 2 : 1;
	int p = fpcr >> 6 & 3; return p == 3 ? 2 : p;
}
static int force_d(Kind k) { static const int f[] = {0x44, 0x66, 0x6C, 0x67, 0x64, 0x45, 0, 0, 0x5C, 0x5E}; return f[k]; }
static u32 frame_cmd1(u32 c) { return c >> 13 != 3 && (c & 0x7F) == 4 ? c | 1 : c; }     // (the old unit: also FMOVE.P with k = 4)
static u32 frame_cmd3(u32 c) { return (c & 0x3C3) | (c & 0x38) >> 1 | (c & 4) << 3; }

struct Frame { u32 cmd1 = 0, cmd3 = 0, stag = 0, dtag = 0, flags = 0, grs = 0, w15 = 0, busy = 0; W3 fpt, et, wbt; };
struct Out { int kind = 0, vec = 0; W3 dout; V reg; u32 fpsr = 0; Frame f; };      // kind 0 done 1 unimp 2 unsupp 3 exception
struct Cmd {
	int type = 0;                 // 0 operation, 1 FPCR, 2 register load, 3 sync, 4 FRESTORE that resumes
	int cls = 0, op = 0, fmt = 0, sr = 0, dr = 0, gap = 0;
	bool rq = false;              // FPCR: as a request between the operations (class 100), which nothing waits for
	W3 din; u32 cr = 0;
	V et, fpt; bool et15 = 0, fpt15 = 0;
	Out x; const char* ref = "";
	V a, b;                       // the operands, for the message
	V regs[8]; u32 fpsr = 0;      // a sync's expected state
};

//------------------------------------------------------------------ the old FPU, one command at a time
static u32 o_fpcr = ~0u;
static void otick() { t->eval(); t->clk_o = 1; t->eval(); t->clk_o = 0; t->eval(); }
static void ofail(const char* s) { printf("FAIL fpu53: the old FPU %s\n", s); exit(1); }
static Out old_run(const Cmd& c, int op, V src, V dst, u32 fpcr, u32 fpsr) {
	Out o;
	t->o_fmwe = 1;
	if (c.type == 0 && c.cls != 2) { t->o_dr = c.sr; put3(t->o_din, img(src)); otick(); }
	if (c.cls != 3 && !(c.type == 0 && c.cls != 2 && c.sr == c.dr)) { t->o_dr = c.dr; put3(t->o_din, img(dst)); otick(); }
	t->o_fmwe = 0;
	t->o_crwe = 1;
	if (fpcr != o_fpcr) { t->o_crsel = 2; t->o_crwd = o_fpcr = fpcr; otick(); }
	t->o_crsel = 1; t->o_crwd = fpsr; otick();
	t->o_crwe = 0;
	t->o_cls = c.cls; t->o_fmt = c.fmt; t->o_opm = op; t->o_sr = c.sr; t->o_dr = c.dr;
	put3(t->o_din, c.din);
	if (c.type == 4) {
		W3 e = img(c.et), f = img(c.fpt);
		u32 w[15] = {0, 0, 0, 0, 0, 0, (u32)(frame_cmd1(c.cls << 13 | c.fmt << 10 | c.dr << 7 | op) << 16), 0, 0,
		             f.w[2], f.w[1], f.w[0], e.w[2], e.w[1], e.w[0]};
		t->o_rwe = 1;
		for (int i = 0; i < 15; i++) { t->o_rwf = i; t->o_crwd = w[i]; otick(); }
		t->o_rwe = 0;
		t->o_runimp = 1; t->o_rbusy = 1; t->o_cusave = 0xFE; t->o_ret15 = c.et15; t->o_rfpt15 = c.fpt15;
		otick();
		t->o_runimp = 0;
	}
	else { t->o_req = 1; }
	bool pd = false;
	for (int i = 0; ; i++) {
		t->eval();
		if (pd && t->o_idle) break;
		if (t->o_pdone) pd = true;
		if (t->o_done || t->o_unimp || t->o_unsupp || t->o_exc) {
			o.kind = t->o_unimp ? 1 : t->o_unsupp ? 2 : t->o_exc ? 3 : 0; o.vec = t->o_exc ? t->o_vec : 0; break;
		}
		otick(); t->o_req = 0;
		if (i > 400) ofail("hangs");
	}
	t->o_req = 0;
	o.dout = get3(t->o_dout);
	if (o.kind == 3) { t->o_pcap = 1; otick(); t->o_pcap = 0; }
	if (o.kind) {
		Frame& f = o.f;
		f.cmd1 = t->o_fs_cmd1; f.cmd3 = t->o_fs_cmd3; f.stag = t->o_fs_stag; f.dtag = t->o_fs_dtag; f.flags = t->o_fs_flags;
		f.grs = t->o_fs_grs; f.w15 = t->o_fs_wbte15; f.busy = t->o_fs_busy;
		f.fpt = get3(t->o_fs_fpt); f.et = get3(t->o_fs_et); f.wbt = get3(t->o_fs_wbt);
	}
	otick();
	t->o_sr = c.dr; t->eval();
	o.reg = unimg(get3(t->o_fmrd));
	o.fpsr = t->o_crrd;
	return o;
}

//------------------------------------------------------------------ the host's x87
struct __attribute__((packed)) X80 { u64 m; uint16_t se; };
static V x87(Kind k, V a, V b, int bits, int rm, unsigned& sw) {     // b op a, as the 68k: FPn = FPn op source
	static const int rc[4] = {0, 3, 1, 2};
	if (k == ABS_) a.s = 0;                              // (before the rounding, which may depend on the sign)
	if (k == NEG) a.s ^= 1;
	uint16_t cw = 0x3F | (bits == 24 ? 0 : 0x200) | rc[rm] << 10, old;
	X80 xa = {a.m, (uint16_t)(a.s << 15 | a.e)}, xb = {b.m, (uint16_t)(b.s << 15 | b.e)}, r;
	const double one = 1.0; uint16_t st;
#define X1(ins) asm volatile("fnstcw %[o]\n fldcw %[c]\n fnclex\n fldt %[a]\n" ins "\n fnstsw %[s]\n fstpt %[r]\n fnclex\n fldcw %[o]\n" \
	: [r] "=m"(r), [s] "=m"(st), [o] "=m"(old) : [c] "m"(cw), [a] "m"(xa), [one] "m"(one) : "st")
#define X2(ins) asm volatile("fnstcw %[o]\n fldcw %[c]\n fnclex\n fldt %[b]\n fldt %[a]\n" ins "\n fnstsw %[s]\n fstpt %[r]\n fnclex\n fldcw %[o]\n" \
	: [r] "=m"(r), [s] "=m"(st), [o] "=m"(old) : [c] "m"(cw), [a] "m"(xa), [b] "m"(xb) : "st", "st(1)")
	switch (k) {
	case ADD: X2("faddp"); break;
	case SUB: X2("fsubrp %%st, %%st(1)"); break;     // (AT&T: st(1) = st(1) - st)
	case MUL: X2("fmulp"); break;
	case DIV: X2("fdivrp %%st, %%st(1)"); break;
	case SQ:  X1("fsqrt"); break;
	default:  X1("fmull %[one]"); break;
	}
	sw = st & 0x3F;
	V v; v.s = r.se >> 15; v.e = r.se & 0x7FFF; v.m = r.m;
	return v;
}

//------------------------------------------------------------------ exact integer arithmetic (extended precision)
static V soft(Kind k, V a, V b, int rm, u32& fl) {          // operands normal, not zero; fl: 1 inexact 2 overflow 4 underflow
	V r; int e; u128 v; bool st = false;                     // the value: v / 2^127 * 2^(e - 16383), v's top bit set
	if (k == SUB) a.s ^= 1;
	if (k == ADD || k == SUB) {
		if (a.e > b.e || (a.e == b.e && a.m > b.m)) std::swap(a, b);
		int d = b.e - a.e;
		u128 x = (u128)b.m << 62, y = (u128)a.m << 62;       // (two bits of room)
		if (d > 120) { y = 0; st = true; } else { st = (y & (((u128)1 << d) - 1)) != 0; y >>= d; }
		e = b.e + 2; r.s = b.s;
		if (a.s == b.s) v = x + y; else v = x - y - (st ? 1 : 0);
	}
	else if (k == MUL) { v = (u128)a.m * b.m; e = a.e + b.e - 16383 + 1; r.s = a.s ^ b.s; }
	else if (k == DIV) {
		u128 rem = b.m, q = 0; r.s = a.s ^ b.s; e = b.e - a.e + 16383;
		for (int i = 0; i < 70; i++) { q <<= 1; if (rem >= a.m) { rem -= a.m; q |= 1; } rem <<= 1; }
		v = q << 58; st = rem != 0;
	}
	else { v = (u128)a.m << 64; e = a.e; r.s = a.s ^ (k == NEG); if (k == ABS_) r.s = 0; }
	if (!v) { fl = 0; r.s = rm == 2; return r; }
	while (!(v >> 127)) { v <<= 1; e--; }
	bool tiny = e < 0;
	if (tiny) {
		int d = -e; e = 0;
		if (d > 120) { v = 0; st = true; } else { st |= (v & (((u128)1 << d) - 1)) != 0; v >>= d; }
	}
	bool g = v >> 74 & 1, s = st || (v & (((u128)1 << 74) - 1));
	u64 m = (u64)(v >> 64) & ~L11;
	if (incr(rm, r.s, m >> 11 & 1, g, s)) { m += 0x800; if (!m) { m = 1ull << 63; e++; } }
	fl = ((g || s) ? 1 : 0) | (tiny ? 4 : 0);
	if (e > 32766) {
		fl |= 2;
		if (rm == 1 || (rm == 2 && !r.s) || (rm == 3 && r.s)) { e = 32766; m = ~L11; } else { e = 0x7FFF; m = 0; }
	}
	if (!m && e != 0x7FFF) e = 0;
	r.e = e; r.m = m; return r;
}

//------------------------------------------------------------------ what a command must give
static u64 n_ref[4], n_kind[11], n_both, n_soft, n_out[4], n_skip;
static u32 pack_fpsr(u32 old, V r, u32 fl) {
	u32 f = old & 0x00FF00F8;
	f |= (r.s << 27) | (u32)zero_(r) << 26 | (u32)(special(r) && !nan_(r)) << 25;
	if (fl & 1) f |= 0x200 | 8;
	if (fl & 2) f |= 0x1000 | 0x40 | 8;
	if (fl & 4) f |= 0x800 | ((fl & 1) ? 0x20 : 0);
	return f;
}
static bool x87_ok(V v) { return normal(v) || (v.e == 0 && v.m == 0); }
static bool predict(Cmd& c, V regs[8], u32 fpcr, u32 fpsr) {         // false: nothing can judge it
	Kind k = kind(c.op); int rm = fpcr >> 4 & 3;
	Cmd oc = c;
	bool xmem = c.type == 0 && c.cls == 2 && c.fmt == 2;
	V src = regs[c.sr], dst = regs[c.dr], raw = unimg(c.din);
	if (c.type == 4) { src = c.et; dst = c.fpt; }
	else if (xmem) {
		src = raw;
		if (!unsup(raw) && k != NOP_) { src = to53(raw, rm); if (special(src) != special(raw)) return false; oc.din = img(src); }
	}
	else if (c.cls == 2 && c.fmt == 1) {
		u32 w = c.din.w[2]; int e = w >> 23 & 255; u64 f = w & 0x7FFFFF;
		src.s = w >> 31; src.e = e == 255 ? 0x7FFF : e + 16256 + !e; src.m = (u64)(e && e != 255) << 63 | f << 40;
	}
	else if (c.cls == 2 && c.fmt == 5) {
		u64 w = (u64)c.din.w[2] << 32 | c.din.w[1]; int e = w >> 52 & 2047; u64 f = w << 12 >> 12;
		src.s = w >> 63; src.e = e == 2047 ? 0x7FFF : e + 15360 + !e; src.m = (u64)(e && e != 2047) << 63 | f << 11;
	}
	else if (c.cls == 2 && (c.fmt == 0 || c.fmt == 4 || c.fmt == 6)) {
		int64_t i = c.fmt == 0 ? (int32_t)c.din.w[2] : c.fmt == 4 ? (int16_t)(c.din.w[2] >> 16) : (int8_t)(c.din.w[2] >> 24);
		src = V(); if (i) { src.s = i < 0; src.m = i < 0 ? -i : i; src.e = 16383 + 63; while (!(src.m >> 63)) { src.m <<= 1; src.e--; } }
	}
	if (src.m == 0 && src.e != 0x7FFF && c.cls == 2 && c.fmt != 2) src.e = 0;
	c.a = src; c.b = dst;
	bool arith = c.cls != 3 && (k <= SQ || k == ABS_ || k == NEG);
	bool ext = arith && prec(c.op, fpcr) == 0;
	int cmd = c.cls << 13 | c.fmt << 10 | c.dr << 7 | c.op;
	c.x = old_run(oc, c.op, src, dst, fpcr, fpsr);
	c.ref = "old";
	int ref = 0;
	bool trapped = c.x.kind == 1 || c.x.kind == 2;
	auto exact = [&] {                                     // (after an overflow to infinity the lost bits do not show)
		if (c.x.fpsr & 0x1200) return false;
		V r = c.x.kind == 3 ? old_run(oc, c.op, src, dst, fpcr & 0xFF, fpsr).reg : c.x.reg;   // (trapped: the result not written)
		return special(r) || !(r.m & L11);
	};
	if (ext && !trapped && !exact()) {
		Out o2 = old_run(oc, force_d(k), src, dst, fpcr, fpsr);
		if (!(o2.fpsr & 0x1800) && !(fpsr & 0)) { c.x = o2; c.ref = "old FD.."; }
		else ref = -1;
	}
	// the x87, where its operands and result are normal numbers of the precision's range
	bool den = c.type == 4 && ((c.et15 && c.et.e >> 14) || (c.fpt15 && c.fpt.e >> 14));   // the frame's operand is denormalised first
	bool fin = !trapped && arith && !den && x87_ok(src) && (!dyadic(k) || x87_ok(dst)) && !(k == DIV && zero_(src)) && !(k == SQ && src.s && !zero_(src));
	if (fin) {
		V a = src, b = dst; unsigned sw;
		int p = prec(c.op, fpcr);
		if (c.op == 0x27) { a.m &= ~0ull << 40; b.m &= ~0ull << 40; }
		V r = x87(k, a, b, p == 1 ? 24 : 53, rm, sw);
		int lo = 1, hi = 32766;
		if (p == 1 && c.op != 0x24 && c.op != 0x27) lo = 16258, hi = 16509;
		if (p == 2) lo = 15362, hi = 17405;
		if (!(sw & 0x1F & ~2) && (zero_(r) || (r.e > lo && r.e < hi))) {
			u32 f = pack_fpsr(fpsr, r, sw >> 5 & 1);
			if (ref == 0) {
				n_both++;
				if (c.x.fpsr != f || (c.x.kind == 0 && !(c.x.reg == r))) {
					printf("the references disagree: %s op %02x fpcr %04x  %s, %s\n  old %s fpsr %08x\n  x87 %s fpsr %08x\n",
					       kname[k], c.op, fpcr, str(src).c_str(), str(dst).c_str(), str(c.x.reg).c_str(), c.x.fpsr, str(r).c_str(), f);
					printf("FAIL fpu53: the references disagree\n"); exit(1);
				}
				n_ref[1]++;
			}
			else { ref = 1; c.ref = "x87"; c.x = Out(); c.x.reg = r; c.x.fpsr = f; }
		}
	}
	bool sft = fin && ext && k != SQ && normal(src) && (!dyadic(k) || normal(dst));
	u32 fl; V sr;
	if (sft) sr = soft(k, src, dst, rm, fl);
	if (sft && ref >= 0 && c.x.kind == 0) {                            // the model itself, checked where another reference judges
		V o = c.x.reg; o.m &= ~L11; n_soft++;
		if (!(o == sr) || c.x.fpsr != pack_fpsr(fpsr, sr, fl)) {
			printf("the references disagree: %s op %02x fpcr %04x  %s, %s\n  %s %s fpsr %08x\n  soft %s fpsr %08x\n", kname[k], c.op, fpcr,
			       str(src).c_str(), str(dst).c_str(), c.ref, str(o).c_str(), c.x.fpsr, str(sr).c_str(), pack_fpsr(fpsr, sr, fl));
			printf("FAIL fpu53: the references disagree\n"); exit(1);
		}
	}
	if (ref == -1) {
		if (!sft) return false;
		V r = sr;
		ref = 2; c.ref = "soft"; c.x = Out(); c.x.reg = r; c.x.fpsr = pack_fpsr(fpsr, r, fl);
	}
	if (ref > 0 && (c.x.fpsr & fpcr & 0xFF00)) return false;           // an enabled exception wants a frame
	n_ref[ref]++;
	if (k != CMP && k != TST && c.cls != 3) { if (special(c.x.reg)) c.x.reg.m &= ~L11; }
	if (c.op == 0x24 || c.op == 0x27) if (c.x.reg.e == 0x7FFE && !~c.x.reg.m) c.x.reg.m &= ~L11;    // the largest number
	if (c.x.kind) {
		c.x.f.cmd1 = frame_cmd1(cmd); c.x.f.cmd3 = frame_cmd3(frame_cmd1(cmd));
		if (xmem && !unsup(raw) && k != NOP_) c.x.f.et = img(raw);
		// a denormal single or double in memory: its value, in extended format. The old unit puts words 0 and 1 of the
		// memory image there, without bits 15..0 of the first: the operand is lost
		if (c.type == 0 && c.cls == 2 && (c.fmt == 1 || c.fmt == 5) && unsup(src)) {
			V et = src;
			if (c.x.kind == 2) et.e--;                       // $3F80, $3C00 (WinUAE)
			c.x.f.et = img(et);
		}
		// the old unit normalises the operand of an unimplemented instruction, where an extended one can leave the format
		if (c.x.kind == 1 && xmem && unsup(raw)) c.x.f.et = img(raw);
	}
	return true;
}

//------------------------------------------------------------------ random commands
static bool odd_;                 // half of the operands are infinities, NaNs and zeros
static V rval() {
	V v; int k = odd_ && R(2) ? (R(5) ? 92 + R(5) : 72) : R(100);
	v.s = R(2); v.m = rnd() | 1ull << 63;
	if (k < 72) v.e = 16383 + (R(2) ? R(7) - 3 : R(121) - 60);
	else if (k < 78) { v.e = 0; v.m = 0; if (!R(8)) v.e = R(0x7FFF); }
	else if (k < 83) v.e = 16383 + R(2100) - 1050;
	else if (k < 86) v.e = (R(2) ? 16257 : 16510) + R(60) - 30;
	else if (k < 89) v.e = (R(2) ? 15361 : 17406) + R(120) - 60;
	else if (k < 92) v.e = R(2) ? 32766 - R(70) : R(70);
	else if (k < 94) { v.e = 0x7FFF; v.m = R(2) ? 0 : 1ull << 63; return v; }
	else if (k < 97) { v.e = 0x7FFF; if (R(2)) v.m &= ~(1ull << 62); if (R(2)) v.m &= ~(1ull << 63); if (!(v.m << 1)) v.m |= 1ull << 40; return v; }
	else { v.e = R(3) ? 0 : R(0x7FFF); v.m &= ~(1ull << 63); v.m >>= R(50); return v; }
	switch (R(9)) {            // significands: short, long runs of ones or zeros, ties at 53 and at 24 bits
	case 0: v.m &= ~0ull << 40; break;
	case 1: v.m &= ~0ull << (11 + R(52)); break;
	case 2: v.m |= (1ull << (11 + R(52))) - 1; break;
	case 3: v.m = (v.m & ~0ull << 40) | 1ull << 39 | (R(2) ? 0 : 1ull << 11) | (R(3) ? 0 : 1ull << 40); break;
	case 4: v.m = v.m ? 1ull << 63 | (u64)R(4) << 11 : 0; break;
	default: break;
	}
	return v;
}
static W3 rmem(int f) {
	W3 w; u64 q;
	V v = rval();
	switch (f) {
	case 1: { int e = v.e == 0x7FFF ? 255 : v.e - 16256; if (!v.m) e = 0; if (e < 0) e = R(10) ? 1 : 0; if (e > 255) e = 254;
	          w.w[2] = v.s << 31 | (u32)e << 23 | (u32)(v.m << 1 >> 41); break; }
	case 5: { int e = v.e == 0x7FFF ? 2047 : v.e - 15360; if (!v.m) e = 0; if (e < 0) e = R(10) ? 1 : 0; if (e > 2047) e = 2046;
	          q = (u64)v.s << 63 | (u64)e << 52 | (v.m << 1 >> 12); w.w[2] = q >> 32; w.w[1] = (u32)q; break; }
	case 2: w = img(v); break;                              // up to 64 mantissa bits
	case 3: w.w[2] = rnd(); w.w[1] = rnd(); w.w[0] = rnd(); break;
	case 4: w.w[2] = (u32)(R(2) ? rnd() : R(300)) << 16; break;
	case 6: w.w[2] = (u32)rnd() << 24; break;
	case 7: break;
	default: w.w[2] = R(2) ? (u32)rnd() : R(1000) - 500; break;
	}
	return w;
}
static const int pipe_ops[] = {0x00, 0x40, 0x44, 0x22, 0x62, 0x66, 0x28, 0x68, 0x6C, 0x23, 0x63, 0x67, 0x18, 0x58, 0x5C, 0x1A, 0x5A, 0x5E,
                               0x38, 0x3A, 0x22, 0x28, 0x23, 0x22, 0x28, 0x23, 0x00};
static const int seq_ops[] = {0x20, 0x20, 0x04, 0x27, 0x24, 0x60, 0x64, 0x41, 0x45, 0x04, 0x0E};
static const int fmts[] = {1, 5, 2, 0, 4, 6, 5, 2};

static FILE* dumpf;
static void dump(const Cmd& c, const V regs[8], u32 fpcr, u32 fpsr) {
	auto w3 = [](const W3& w) { fprintf(dumpf, " %x %x %x", w.w[2], w.w[1], w.w[0]); };
	const Out& x = c.x; const Frame& f = x.f;
	fprintf(dumpf, "%x %x %x %x %x %x %x", c.cls, c.op, c.fmt, c.sr, c.dr, fpcr, fpsr);
	w3(c.din); w3(img(regs[c.sr])); w3(img(regs[c.dr]));
	fprintf(dumpf, " %x %x %x", x.kind, x.vec, x.fpsr);
	w3(x.dout); w3(img(x.reg));
	fprintf(dumpf, " %x %x %x %x %x %x", f.cmd1, f.cmd3, f.stag, f.dtag, f.flags, f.grs);
	w3(f.fpt); w3(f.et); w3(f.wbt);
	fputc('\n', dumpf);
}
static std::vector<Cmd> gen(int n, V regs[8], u32& fpcr, u32& fpsr) {
	std::vector<Cmd> v;
	int left = 1 + R(25), flavour = R(4), last = 0;    // flavour 0: pipeline operations only, on ordinary values where possible
	odd_ = !R(3);
	auto sync = [&] { Cmd c; c.type = 3; memcpy(c.regs, regs, sizeof c.regs); c.fpsr = fpsr; v.push_back(c); };
	auto load = [&](int r) { Cmd c; c.type = 2; c.dr = r; V x = rval(); c.din = img(x); regs[r] = to53(x, 0); v.push_back(c); };
	for (int i = 0; i < 8; i++) load(i);
	while ((int)v.size() < n) {
		if (--left < 0) { sync(); odd_ = !R(3); left = 1 + R(odd_ ? 5 : 25); flavour = odd_ ? R(2) : R(4); continue; }
		int k = R(100);
		Cmd c; c.gap = R(4) ? 0 : R(6);
		if (k < 3 || (k > 94 && !flavour)) {
			c.type = 1; c.cr = (R(5) ? 0 : (u32)R(256) << 8) | (R(3) ? 0 : (u32)R(4) << 6) | (u32)R(4) << 4;
			c.rq = R(4); fpcr = c.cr; v.push_back(c); continue;
		}
		if (k < 12) { load(R(8)); continue; }
		if (k == 12) {             // a BUSY frame that the FPSP asks to execute
			c.type = 4; c.cls = 0; c.dr = R(8);
			do c.op = R(2) ? pipe_ops[R(20)] : seq_ops[R(10)]; while (0);
			c.et = to53(rval(), 0); c.fpt = to53(rval(), 0);
			if (unsup(c.et)) c.et.m |= 1ull << 63;
			if (unsup(c.fpt)) c.fpt.m |= 1ull << 63;
			c.et15 = !special(c.et) && !R(3); c.fpt15 = !special(c.fpt) && !R(3);
			if (c.et15 && R(2)) c.et.e = 0x7FFF - R(70);
			if (c.fpt15 && R(2)) c.fpt.e = 0x7FFF - R(70);
			if (c.et.e == 0x7FFF && c.et15) c.et.e--;
			if (c.fpt.e == 0x7FFF && c.fpt15) c.fpt.e--;
		}
		else if (k < 22) {
			c.cls = 3; c.fmt = !flavour ? R(4) * 2 : R(20) ? fmts[R(8)] : 3; if (!flavour && c.fmt == 2) c.fmt = 0; c.sr = R(8); c.dr = R(8); c.op = c.fmt == 3 ? R(128) : 0;
		}
		else {
			c.op = (!flavour || R(10) < 8) ? pipe_ops[R(27)] : seq_ops[R(11)];
			c.sr = R(3) ? R(8) : last;
			c.dr = R(2) ? last : R(8);
			if (!R(4)) { c.cls = 2; c.fmt = (!flavour || R(30)) ? fmts[R(8)] : R(8); c.din = rmem(c.fmt); }
		}
		if (!predict(c, regs, fpcr, fpsr)) { n_skip++; continue; }
		if (dumpf && c.type == 0) dump(c, regs, fpcr, fpsr);
		Kind kk = c.cls == 3 ? MV : kind(c.op);
		n_kind[kk]++; n_out[c.x.kind]++;
		if (c.x.kind == 0 && c.cls != 3 && kk != CMP && kk != TST && kk != NOP_) { regs[c.dr] = c.x.reg; last = c.dr; }
		fpsr = c.x.fpsr;
		v.push_back(c);
		// a register that holds an unusual value is soon replaced, or every operation would be a special case
		if (c.x.kind == 0 && c.cls != 3 && R(3) && !(normal(regs[c.dr]) && abs(regs[c.dr].e - 16383) < 200)) load(c.dr);
	}
	sync();
	return v;
}

//------------------------------------------------------------------ the new FPU
static u64 clocks, n_pipe, n_fsm, n_writes; static int errors, maxerr = 5;
struct Wr { V v; int r, cmd; };
static void idle_in() { t->n_req = t->n_fmwe = t->n_crwe = t->n_pcap = t->n_fsack = t->n_rwe = t->n_runimp = 0; }
static void tick() { t->eval(); t->clk = 1; t->eval(); t->clk = 0; t->eval(); clocks++; idle_in(); }
static void say(const Cmd& c, int i, const char* what, const std::string& got, const std::string& want) {
	errors++;
	printf("MISMATCH command %d (%s, class %d op %02x fmt %d FP%d,FP%d%s) %s: got %s, %s gives %s\n", i, kname[c.cls == 3 ? MV : kind(c.op)],
	       c.cls, c.op, c.fmt, c.sr, c.dr, c.type == 4 ? ", resumed" : "", what, got.c_str(), c.ref, want.c_str());
	printf("   source %s  destination %s  memory %s\n", str(c.a).c_str(), str(c.b).c_str(), str(c.din).c_str());
}
static std::string hex(u32 x) { char b[12]; snprintf(b, 12, "%08x", x); return b; }
// WBTEMP: the new unit has 53 bits, guard, round and sticky; the old one 64 bits and three more
static bool same_wb(const W3& n, const W3& o) {
	if (n.w[2] != o.w[2]) return false;
	int64_t d = (int64_t)(unimg(n).m - unimg(o).m);
	int64_t w = d << 24 >> 24;                             // (a carry out of the old one's low 40 bits is lost there)
	return llabs(d) <= 2048 || ((unimg(n).m ^ unimg(o).m) >> 40 == 0 && llabs(w) <= 2048);
}
static void check_frame(const Cmd& c, int i) {
	const Frame& x = c.x.f;
	u32 got = t->fs_cmd1 << 16 | t->fs_cmd3, want = x.cmd1 << 16 | x.cmd3;
	if (got != want) say(c, i, "frame command words", hex(got), hex(want));
	bool e3 = x.flags == 2, mvf = c.x.kind == 3 && !e3 && !(x.flags & 1) && c.x.vec != 54 && c.x.vec != 52 && c.x.vec != 50;
	got = t->fs_stag << 24 | t->fs_dtag << 20 | t->fs_flags << 16 | t->fs_wbte15 << 8 | t->fs_busy << 4 | (e3 ? 0 : t->fs_grs);
	want = x.stag << 24 | x.dtag << 20 | x.flags << 16 | x.w15 << 8 | x.busy << 4 | (e3 ? 0 : x.grs);
	if (got != want) say(c, i, "frame tags, flags, WBTE15, BUSY, GRS", hex(got), hex(want));
	W3 et = get3(t->fs_et), fpt = get3(t->fs_fpt), wbt = get3(t->fs_wbt);
	if (!(et == x.et)) say(c, i, "frame ETEMP", str(et), str(x.et));
	if (mvf ? !same_wb(fpt, x.fpt) : !(fpt == x.fpt)) say(c, i, "frame FPTEMP", str(fpt), str(x.fpt));
	if (e3 && !same_wb(wbt, x.wbt)) say(c, i, "frame WBTEMP", str(wbt), str(x.wbt));
}
static void settle() { while (t->pbusy || !t->idle) tick(); }
static void run_new(const std::vector<Cmd>& v) {
	std::deque<Wr> q;
	std::deque<int> sq;                                    // stores of integers in the pipeline: `done` and the data come with P5
	bool done = false;                                     // `done` for the command that waits
	auto stored = [&](int i) {
		const Cmd& c = v[i];
		W3 d = get3(t->dout), x = c.x.dout;
		if (!(c.fmt & 1) && c.fmt != 2) { int k = c.fmt == 6 ? 24 : c.fmt == 4 ? 16 : 0; d.w[1] = d.w[0] = 0; d.w[2] = d.w[2] << k >> k; x.w[2] >>= k; }
		if (!(d == x)) say(c, i, "stored", str(d), str(x));
	};
	auto clock = [&] {                                     // one clock, and the register write it shows
		tick();
		done = t->done;
		if (done && !sq.empty()) { stored(sq.front()); sq.pop_front(); done = false; }
		if (t->w_we) {
			V g; g.s = t->w_wd[2] >> 4 & 1; g.e = (t->w_wd[2] & 15) << 11 | t->w_wd[1] >> 21; g.m = ((u64)t->w_wd[1] << 32 | t->w_wd[0]) << 11;
			n_writes++; (t->w_x ? n_fsm : n_pipe)++;
			if (q.empty()) { errors++; printf("MISMATCH a register write that nothing asked for: FP%d %s\n", t->w_wa, str(g).c_str()); return; }
			Wr x = q.front(); q.pop_front();
			if (x.r != t->w_wa || !(x.v == g)) say(v[x.cmd], x.cmd, "result", "FP" + std::to_string(t->w_wa) + " " + str(g), "FP" + std::to_string(x.r) + " " + str(x.v));
		}
	};
	idle_in();
	for (int i = 0; i < (int)v.size() && errors < maxerr; i++) {
		const Cmd& c = v[i];
		for (int g = 0; g < c.gap; g++) clock();
		if (c.type == 1 && c.rq) {
			t->n_cls = t->n_fmt = 4; t->n_crwd = c.cr; t->n_req = 1;
			int k = 0;
			do { clock(); if (++k > 400) { say(c, i, "FPCR", "not taken", "taken"); return; } } while (!t->pdone);
			continue;
		}
		if (c.type != 0) { if (i && v[i - 1].type != 2) clock(); while (t->pbusy || !t->idle) clock(); }   // (pbusy shows a clock after pdone)
		if (c.type == 1) { t->n_crwe = 1; t->n_crsel = 2; t->n_crwd = c.cr; clock(); continue; }
		if (c.type == 2) {
			t->n_fmwe = 1; t->n_fmsel = c.dr; put3(t->n_din, c.din);
			q.push_back({to53(unimg(c.din), 0), c.dr, i}); clock(); continue;
		}
		if (c.type == 3) {
			clock(); clock();
			if (!sq.empty()) { say(v[sq.front()], sq.front(), "stored", "nothing", "something"); sq.clear(); }
			if (!q.empty()) { say(v[q.front().cmd], q.front().cmd, "result", "no write", str(q.front().v)); q.clear(); }
			t->n_crsel = 1;
			for (int r = 0; r < 8; r++) {
				t->n_sr = r; clock();
				W3 g = get3(t->fm_rdata);
				if (!(g == img(c.regs[r]))) { errors++; printf("MISMATCH before command %d: FMOVEM of FP%d gives %s, must be %s\n", i, r, str(g).c_str(), str(img(c.regs[r])).c_str()); }
			}
			if (t->cr_rdata != c.fpsr) { errors++; printf("MISMATCH before command %d (op %02x): FPSR %08x, must be %08x\n", i, i ? v[i - 1].op : 0, t->cr_rdata, c.fpsr);
				if (i) { const Cmd& p = v[i - 1]; printf("   it: class %d fmt %d, source %s, destination %s, %s gives %s\n", p.cls, p.fmt, str(p.a).c_str(), str(p.b).c_str(), p.ref, str(p.x.reg).c_str()); } }
			continue;
		}
		t->n_cls = c.cls; t->n_fmt = c.fmt; t->n_sr = c.sr; t->n_dr = c.dr; t->n_opm = c.op;
		put3(t->n_din, c.din);
		if (c.type == 4) {
			W3 e = img(c.et), f = img(c.fpt);
			u32 w[15] = {0, 0, 0, 0, 0, 0, (u32)(frame_cmd1(c.cls << 13 | c.fmt << 10 | c.dr << 7 | c.op) << 16), 0, 0,
			             f.w[2], f.w[1], f.w[0], e.w[2], e.w[1], e.w[0]};
			for (int k = 0; k < 15; k++) { t->n_rwe = 1; t->n_rwf = k; t->n_crwd = w[k]; clock(); }
			t->n_cls = 3;                                        // (what the request registers have is an older command's: a store)
			t->n_runimp = 1; t->n_rbusy = 1; t->n_cusave = 0xFE; t->n_ret15 = c.et15; t->n_rfpt15 = c.fpt15;
		}
		else t->n_req = 1;
		bool wr = c.x.kind == 0 && c.cls != 3 && kind(c.op) != CMP && kind(c.op) != TST;
		if (wr) q.push_back({c.x.reg, c.dr, i});
		int k = 0; bool end = false;
		do {
			clock();
			end = t->pdone || done || t->unimp || t->unsupp || t->exc_req;
			if (++k > 400) { say(c, i, "outcome", "nothing", "one"); return; }
		} while (!end);
		int kd = t->unimp ? 1 : t->unsupp ? 2 : t->exc_req ? 3 : 0;
		if (kd != c.x.kind || (kd == 3 && t->exc_vec != c.x.vec))
			say(c, i, "outcome (0 done 1 unimplemented 2 data type 3 exception, vector)", std::to_string(kd) + ", " + std::to_string(kd == 3 ? t->exc_vec : 0),
			    std::to_string(c.x.kind) + ", " + std::to_string(c.x.vec));
		if (c.cls == 3 && t->pdone) sq.push_back(i);
		else if (c.cls == 3 && (kd == 0 || kd == 3)) stored(i);
		if (kd) {
			if (kd == 3) { t->n_pcap = 1; clock(); clock(); clock(); }
			if (errors < maxerr) check_frame(c, i);
			if (R(2)) { t->n_fsack = 1; clock(); }
		}
	}
}

//------------------------------------------------------------------ clocks per instruction
static u64 span(int cls, int op, int fmt, V a, V b, int n, bool dep) {
	W3 w = img(a);
	settle(); t->n_crwe = 1; t->n_crsel = 2; t->n_crwd = 0; tick();
	for (int i = 0; i < 8; i++) { t->n_fmwe = 1; t->n_fmsel = i; put3(t->n_din, img(i == 0 ? a : b)); tick(); }
	tick(); tick(); tick();
	u64 c0 = clocks;
	t->n_cls = cls; t->n_fmt = fmt; t->n_opm = op;
	if (cls == 2 && fmt == 0) w.w[2] = 1234567;
	put3(t->n_din, w);
	for (int i = 0; i < n; i++) {
		t->n_sr = 0; t->n_dr = dep ? 1 : 1 + i % 7; t->n_req = 1;
		do tick(); while (!(t->pdone || t->done || t->unimp || t->unsupp || t->exc_req));
	}
	return clocks - c0;
}
static void timing() {
	V a, b; a.e = 16383; a.m = 0xC90FDAA22168C000ull; b.e = 16384; b.m = 0xADF85458A2BB4800ull;
	V h = a, f, q; h.e = 17000; f.e = q.e = 0x7FFF; q.m = ~L11;
	struct { const char* n; int cls, op, fmt; } l[] = {{"FMOVE.X FPm,FPn", 0, 0x00, 0}, {"FMOVE.D <ea>,FPn", 2, 0, 5}, {"FMOVE.L <ea>,FPn", 2, 0, 0},
		{"FADD.X FPm,FPn", 0, 0x22, 0}, {"FSUB.X FPm,FPn", 0, 0x28, 0}, {"FMUL.X FPm,FPn", 0, 0x23, 0}, {"FCMP.X FPm,FPn", 0, 0x38, 0},
		{"FTST.X FPm", 0, 0x3A, 0}, {"FADD.S <ea>,FPn", 2, 0x22, 1}, {"FADD.D <ea>,FPn", 2, 0x22, 5}, {"FADD.L <ea>,FPn", 2, 0x22, 0}, {"FSGLMUL.X FPm,FPn", 0, 0x27, 0}, {"FDIV.X FPm,FPn", 0, 0x20, 0}, {"FSQRT.X FPm,FPn", 0, 0x04, 0},
		{"FMOVE.X FPm,<ea>", 3, 0, 2}, {"FMOVE.D FPm,<ea>", 3, 0, 5}, {"FMOVE.S FPm,<ea>", 3, 0, 1}, {"FMOVE.L FPm,<ea>", 3, 0, 0}};
	printf("clocks per instruction: independent / each needs the one before / an operand of exponent 2^617 / infinite / a NaN, and dependent\n");
	for (auto& x : l)
		printf("  %-18s %5.1f %5.1f %5.1f %5.1f %5.1f %5.1f\n", x.n, span(x.cls, x.op, x.fmt, a, b, 100, false) / 100.0, span(x.cls, x.op, x.fmt, a, b, 100, true) / 100.0,
		       span(x.cls, x.op, x.fmt, h, b, 100, false) / 100.0, span(x.cls, x.op, x.fmt, f, b, 100, false) / 100.0,
		       span(x.cls, x.op, x.fmt, q, b, 100, false) / 100.0, span(x.cls, x.op, x.fmt, q, b, 100, true) / 100.0);
	settle(); tick(); tick();
}

static long arg(const char* name, long d) {
	std::string s = std::string(name) + "=";
	const char* a = ctx.commandArgsPlusMatch(s.c_str());
	return *a ? atol(a + s.size() + 1) : d;
}
int main(int argc, char** argv) {
	ctx.commandArgs(argc, argv);
	t = new Vfpu53{&ctx};
	long seeds = arg("seeds", 1), first = arg("seed", 1), n = arg("n", 20000);
	maxerr = arg("maxerr", 5);
	if (const char* a = ctx.commandArgsPlusMatch("dump="); *a) dumpf = fopen(a + 6, "w");
	t->nreset = 0; idle_in();
	for (int i = 0; i < 4; i++) { tick(); otick(); }
	t->nreset = 1; tick(); otick(); tick();
	if (!*ctx.commandArgsPlusMatch("notiming")) timing();
	u64 total = 0;
	for (long s = first; s < first + seeds && errors < maxerr; s++) {
		rs_ = 0x9E3779B97F4A7C15ull * (s + 1);
		V regs[8]; u32 fpcr = 0, fpsr = 0;
		settle();
		t->n_rst = 1; tick(); t->n_rst = 0; tick(); tick();
		for (auto& r : regs) r = V{0, 0x7FFF, ~L11};
		for (long done = 0; done < n && errors < maxerr; ) {
			auto v = gen((int)std::min(n - done, 5000L), regs, fpcr, fpsr);
			run_new(v);
			done += v.size(); total += v.size();
		}
		if (errors) printf("(seed %ld)\n", s);
	}
	if (dumpf) fclose(dumpf);
	printf("%llu commands (%llu skipped: no reference), %llu clocks; register writes %llu by the pipeline, %llu by the state machine and FMOVEM\n",
	       (unsigned long long)total, (unsigned long long)n_skip, (unsigned long long)clocks, (unsigned long long)n_pipe, (unsigned long long)n_fsm);
	for (int k = 0; k < 11; k++) printf("%s %llu  ", kname[k], (unsigned long long)n_kind[k]);
	printf("\noutcomes: %llu done, %llu unimplemented, %llu data type, %llu exceptions\n", (unsigned long long)n_out[0], (unsigned long long)n_out[1],
	       (unsigned long long)n_out[2], (unsigned long long)n_out[3]);
	printf("decided by: old %llu, x87 %llu (of these %llu by both, which agree), soft %llu (and agrees in %llu more)\n", (unsigned long long)n_ref[0], (unsigned long long)n_ref[1],
	       (unsigned long long)n_both, (unsigned long long)n_ref[2], (unsigned long long)n_soft);
	bool ok = !errors && n_ref[0] && n_ref[1] && n_ref[2];
	printf("%s fpu53: %d mismatches, %llu commands (decided by: old %llu, x87 %llu, soft %llu)\n", ok ? "PASS" : "FAIL", errors, (unsigned long long)total,
	       (unsigned long long)n_ref[0], (unsigned long long)n_ref[1], (unsigned long long)n_ref[2]);
	return !ok;
}
