// SPDX-License-Identifier: GPL-2.0-or-later
// The FPU of the reference model: MC68040UM section 9, M68000PRM sections 3 and 5, doc/ARCHITECTURE.md section 9.
// A number is mantissa * 2^(exponent - 16383 - 63) with the exponent field as it is, 0 included (the 68000 family's
// extended format has no gap between the denormalised numbers and exponent 1).
#include "ap68080_ref.h"
#include <algorithm>

namespace ap68080 {
using u128 = unsigned __int128;
namespace {
enum { INEX1 = 1 << 8, INEX2 = 1 << 9, DZ = 1 << 10, UNFL = 1 << 11, OVFL = 1 << 12, OPERR = 1 << 13, SNAN = 1 << 14, BSUN = 1 << 15 };
enum { SNG = 1, DBL = 2, EXT = 0 };      // rounding precision
enum { NORM, ZERO, INF, NAN_, DENORM, SDENORM, PACKED = 7 };     // STAG, DTAG (UM table 9-15)
constexpr u64 TOP = 1ull << 63, QUIET = 1ull << 62, ONES = ~0ull;
int exp_of(const FpReg &v) { return v.se & 0x7FFF; }
bool sign_of(const FpReg &v) { return v.se >> 15; }
bool is_nan(const FpReg &v) { return exp_of(v) == 0x7FFF && v.m << 1; }
bool is_snan(const FpReg &v) { return is_nan(v) && !(v.m & QUIET); }
bool is_inf(const FpReg &v) { return exp_of(v) == 0x7FFF && !(v.m << 1); }
bool is_zero(const FpReg &v) { return exp_of(v) != 0x7FFF && !v.m; }
int tag_of(const FpReg &v) { return is_nan(v) ? NAN_ : is_inf(v) ? INF : is_zero(v) ? ZERO : v.m & TOP ? NORM : DENORM; }
FpReg make(bool s, int e, u64 m) { return {u16(s << 15 | (e & 0x7FFF)), m}; }
}

// An intermediate result: sign, exponent, a normalised 128-bit mantissa and what was lost below it
struct Ref::FpOp { bool s; int e; u128 m; bool st; };

void Ref::fp_reset() {
	std::fill_n(fp, 8, fp_nan());
	fpcr = fpsr = fpiar = 0;
	ff = {};
	fp_used = false;
	fp_pend = 0;
}

int Ref::fp_enabled(u32 exc) const {
	u32 e = exc & fpcr;
	static const struct { u32 bit; int vec; } order[] = {
		{BSUN, 48}, {SNAN, 54}, {OPERR, 52}, {OVFL, 53}, {UNFL, 51}, {DZ, 50}, {INEX2, 49}, {INEX1, 49}};
	for (auto &o : order) if (e & o.bit) return o.vec;
	return 0;
}
void Ref::fp_status(u32 exc) {
	fpsr |= exc;
	if (exc & (BSUN | SNAN | OPERR)) fpsr |= 0x80;
	if (exc & OVFL) fpsr |= 0x40;
	if ((exc & UNFL) && (exc & INEX2)) fpsr |= 0x20;
	if (exc & DZ) fpsr |= 0x10;
	if (exc & (OVFL | INEX2 | INEX1)) fpsr |= 8;
}

//------------------------------------------------------------------------------------------------------- rounding
// Rounds x to `bits` mantissa bits in an exponent range (UM 9.4, 9.7.4, 9.7.5); exc gets OVFL, UNFL, INEX2.
FpReg Ref::fp_round(FpOp &x, int bits, int emin, int emax, u32 &exc) {
	if (!x.m && !x.st) return make(x.s, 0, 0);
	int e = x.e;
	u128 m = x.m;
	bool st = x.st;
	if (e < emin) {                          // tiny before rounding
		exc |= UNFL;
		if (fb.z) { exc |= INEX2; return make(x.s, 0, 0); }     // (doc/ISA.md 8.24)
		int d = emin - e;
		st |= d > 127 ? m != 0 : (m & (((u128)1 << d) - 1)) != 0;
		m = d > 127 ? 0 : m >> d;
		e = emin;
	}
	u128 ulp = (u128)1 << (128 - bits), rest = m & (ulp - 1), half = ulp >> 1;
	bool lost = rest || st, up = false;
	m -= rest;
	switch (fpcr >> 4 & 3) {
	case 0: up = rest > half || (rest == half && (st || (m & ulp))); break;
	case 1: break;
	case 2: up = lost && x.s; break;
	case 3: up = lost && !x.s; break;
	}
	if (up) {
		m += ulp;
		if (!m) { m = (u128)1 << 127; e++; }
	}
	if (lost) exc |= INEX2;
	if (e > emax) {
		exc |= OVFL;
		int rm = fpcr >> 4 & 3;
		if (rm == 0 || (rm == 2 && x.s) || (rm == 3 && !x.s)) return make(x.s, 0x7FFF, 0);
		if (emax == 0x7FFE) bits = cfg.fp_bits;                // FSGLMUL, FSGLDIV: all ones (WinUAE roundSigAndPackFloatx80)
		return make(x.s, emax, ~u64(0) << (64 - bits));
	}
	return make(x.s, m ? e : 0, u64(m >> 64));      // (all bits lost: a true zero)
}
FpReg Ref::fp_round_to(FpOp &x, int prec, u32 &exc) {
	if (prec == SNG) return fp_round(x, 24, 0x3F81, 0x407E, exc);
	if (prec == DBL) return fp_round(x, 53, 0x3C01, 0x43FE, exc);
	return fp_round(x, cfg.fp_bits, 0, 0x7FFE, exc);
}

Ref::FpOp Ref::fp_unpack(const FpReg &v) {
	FpOp x{sign_of(v), exp_of(v), (u128)v.m << 64, false};
	if (v.m) while (!(x.m >> 127)) { x.m <<= 1; x.e--; }
	return x;
}

// FMOVEM into a register: to nearest, no status (doc/ARCHITECTURE.md section 9)
FpReg Ref::fp_to_reg(FpReg v, bool nearest) const {
	if (cfg.fp_bits == 64) return v;
	const u64 low = (1ull << (64 - cfg.fp_bits)) - 1;
	u64 rest = v.m & low;
	v.m &= ~low;
	if (!rest) return v;
	if (exp_of(v) == 0x7FFF) { if (is_nan({v.se, v.m | rest})) v.m |= low + 1; return v; }
	int rm = nearest ? 0 : fpcr >> 4 & 3;
	bool up = rm == 0 ? rest > (low + 1) / 2 || (rest == (low + 1) / 2 && (v.m & (low + 1))) :
	          rm == 1 ? false : rm == 2 ? sign_of(v) : !sign_of(v);
	if (up && !(v.m += low + 1)) { v.m = TOP; v.se++; if (exp_of(v) == 0x7FFF) v.m = 0; }
	return v;
}

//------------------------------------------------------------------------------------------------- operands, frames
// A source operand of formats 0 to 6 (L S X P W D B) as the FPU holds it; tag: STAG
FpReg Ref::fp_convert(int fmt, const u32 *w, int &tag) {
	FpReg v;
	if (fmt == 0 || fmt == 4 || fmt == 6) {
		int i = fmt == 0 ? int(w[0]) : fmt == 4 ? int16_t(w[0]) : int8_t(w[0]);
		u64 m = i < 0 ? -int64_t(i) : i;
		int e = m ? 16383 + 63 : 0;
		if (m) while (!(m & TOP)) { m <<= 1; e--; }
		v = make(i < 0, e, m);
	} else if (fmt == 1 || fmt == 5) {
		bool s = w[0] >> 31;
		int bits = fmt == 1 ? 8 : 11, e = w[0] << 1 >> (32 - bits), max = (1 << bits) - 1;
		u64 f = fmt == 1 ? u64(w[0] & 0x7FFFFF) << 40 : (u64(w[0] & 0xFFFFF) << 32 | w[1]) << 11;
		if (e == max) v = make(s, 0x7FFF, f);
		else if (e) v = make(s, e - (max >> 1) + 16383, f | TOP);
		else {
			v = make(s, f ? 16384 - (max >> 1) : 0, f);
			tag = f ? SDENORM : ZERO;
			return v;
		}
	} else v = {u16(w[0] >> 16), u64(w[1]) << 32 | w[2]};
	tag = fmt == 3 ? PACKED : tag_of(v);
	return v;
}

namespace { constexpr u32 E1 = 1 << 26, E3 = 1 << 25, TB = 1 << 20; }

// The frame FSAVE gives (UM figure 9-11, 9-12, table 9-16); the words of the BUSY frame, UNIMP is its end from $34
void Ref::fp_frame(int type, u16 cmd, const FpReg &src, int stag, const FpReg &dst, int dtag, u32 e, u16 plow) {
	ff = {};
	if ((cmd & 0xE07F) == 0x0004 || (cmd & 0xE07F) == 0x4004) cmd |= 1;      // FSQRT (UM 9.8, CMDREG1B)
	ff.type = type;
	ff.w[10] = fpiar;
	ff.w[13] = u32((cmd & 0x3C3) | (cmd & 0x38) >> 1 | (cmd & 4) << 3) << 16;
	ff.w[15] = u32(stag) << 29;
	ff.w[16] = u32(cmd) << 16;
	ff.w[17] = u32(dtag) << 29;
	ff.w[18] = e;
	ff.w[19] = u32(dst.se) << 16;
	ff.w[20] = dst.m >> 32;
	ff.w[21] = u32(dst.m);
	ff.w[22] = u32(src.se) << 16;
	ff.w[23] = src.m >> 32;
	ff.w[24] = u32(src.m);
	if (stag == SDENORM && type == 0x60 && !(fb.p && e == E3)) ff.w[22] -= 1 << 16;                  // $3F80, $3C00 (WinUAE fp_unimp_datatype)
	if ((ff.packed = stag == PACKED)) {                                       // the first word is in FPTEMP (t_fpu 658), no DTAG (WinUAE)
		ff.w[21] = u32(src.se) << 16 | plow;
		ff.w[20] = ff.w[23];
		ff.w[17] = ff.w[19] = ff.w[22] = 0;
	}
}

//--------------------------------------------------------------------------------------------------- arithmetic
// opm: the seven bits of the command word.  Hardware instructions only.
namespace {
int kind_of(int opm) { return opm >= 0x40 ? opm & ~0x44 : opm; }          // FSxxx, FDxxx -> Fxxx
bool dyadic_op(int k) { return k == 0x20 || k == 0x22 || k == 0x23 || k == 0x24 || k == 0x27 || k == 0x28 || k == 0x38; }
}
bool Ref::fp_hardware(int o) const {
	switch (o) {
	case 0x00: case 0x04: case 0x18: case 0x1A: case 0x20: case 0x22: case 0x23: case 0x24: case 0x27: case 0x28: case 0x38: case 0x3A:
	case 0x40: case 0x41: case 0x44: case 0x45: case 0x58: case 0x5A: case 0x5C: case 0x5E: case 0x60: case 0x62: case 0x63:
	case 0x64: case 0x66: case 0x67: case 0x68: case 0x6C: return true;
	case 0x01: case 0x03: return cfg.fint_hw;
	}
	return fp_tr(o);
}
bool Ref::fp_tr(int o) const { return cfg.ftrans_hw && (o == 0x0E || o == 0x0F || o == 0x1D || (o & 0x78) == 0x30); }
bool Ref::fp_unimplemented(int o) const {
	switch (o) {
	case 0x01: case 0x02: case 0x03: case 0x06: case 0x08: case 0x09: case 0x0A: case 0x0C: case 0x0D: case 0x0E: case 0x0F:
	case 0x10: case 0x11: case 0x12: case 0x14: case 0x15: case 0x16: case 0x19: case 0x1C: case 0x1D: case 0x1E: case 0x1F:
	case 0x21: case 0x25: case 0x26: case 0x30: case 0x31: case 0x32: case 0x33: case 0x34: case 0x35: case 0x36: case 0x37:
		return !fp_hardware(o);
	}
	return false;
}

// a + b, a * b, a / b, exact but for the sticky bit, of numbers that are not zero (a + b: one may be)
Ref::FpOp Ref::fp_sum(FpOp a, FpOp b) {
	if (!a.m) a.e = -1 << 20;
	if (!b.m) b.e = -1 << 20;
	if (a.e < b.e || (a.e == b.e && a.m < b.m)) std::swap(a, b);
	int d = a.e - b.e;
	a.m >>= 1;
	b.m >>= 1;
	b.st = d > 127 ? b.m != 0 : (b.m & (((u128)1 << d) - 1)) != 0;
	b.m = d > 127 ? 0 : b.m >> d;
	FpOp x{a.s, a.e + 1, a.s == b.s ? a.m + b.m : a.m - b.m - b.st, b.st};
	if (x.m || x.st) while (!(x.m >> 127)) { x.m <<= 1; x.e--; }
	return x;
}
Ref::FpOp Ref::fp_product(const FpOp &a, const FpOp &b) {
	FpOp x{a.s != b.s, a.e + b.e - 16383 + 1, (u128)u64(a.m >> 64) * u64(b.m >> 64), false};
	if (!(x.m >> 127)) { x.m <<= 1; x.e--; }
	return x;
}
Ref::FpOp Ref::fp_quotient(const FpOp &a, const FpOp &b) {
	u64 ma = a.m >> 64, mb = b.m >> 64;
	int e = a.e - b.e + 16383;
	u128 n = (u128)ma << 64;
	if (ma >= mb) n >>= 1;
	else e--;
	u128 q = n / mb, r1 = n % mb, q2 = (r1 << 64) / mb;
	return {a.s != b.s, e, q << 64 | q2, (r1 << 64) % mb != 0};
}

// Behind BANK: what the core's FPU does itself, on operands that a program could give it (doc/ISA.md 8.24)
bool Ref::fp_bank_ok(u16 x) const {
	int cls = x >> 13, fmt = x >> 10 & 7, m = op >> 3 & 7, ry = op & 7;
	if (cls != 0 && cls != 2 && cls != 3) return false;
	if (cls != 3 && (!fp_hardware(x & 0x7F) || fp_tr(x & 0x7F))) return false;
	if (cls == 0) return m != 1 && (m < 7 || ry < 5);
	return (fmt & 3) != 3 && m != 1 && !(!m && fmt == 2) && (m < 7 || ry < (cls == 3 ? 2 : 5));
}

// src, dst: after the check for unsupported data types.  raw: the source as the frame shows it.  dn: the register written
void Ref::fp_arith(u16 cmd, const FpReg &src, const FpReg &dst, const FpReg &raw, int dn) {
	int opm = cmd & 0x7F;
	int prec = opm < 0x40 ? int(fpcr >> 6 & 3) : opm & 4 ? DBL : SNG, k = kind_of(opm);
	if (opm == 0x41 || opm == 0x45) k = 0x04;
	if (prec == 3) prec = DBL;
	bool two = dyadic_op(k), moves = k == 0 || k == 0x18 || k == 0x1A;
	u32 exc = 0;
	FpReg res;
	FpOp x{};
	bool rounded = false;                    // x is the intermediate result
	bool ss = sign_of(src), sd = sign_of(dst);
	auto round = [&](int p) { rounded = true; res = fp_round_to(x, p, exc); };

	if (is_nan(src) || (two && is_nan(dst))) {
		if (is_snan(src) || (two && is_snan(dst))) exc |= SNAN;
		res = two && is_nan(dst) ? dst : src;                 // PRM 1.6.4: the destination's NaN first
		res.m |= QUIET;
	} else switch (k) {
	case 0x00: case 0x18: case 0x1A: case 0x3A: {
		res = src;
		if (k == 0x18) res.se &= 0x7FFF;
		if (k == 0x1A) res.se ^= 0x8000;
		if (is_zero(src)) res = make(sign_of(res), 0, 0);
		else if (k != 0x3A && !is_inf(src)) { x = fp_unpack(res); round(prec); }
		break;
	}
	case 0x01: case 0x03: {                                   // FINT, FINTRZ: extended, whatever the FPCR's precision (PRM; WinUAE; FPSP)
		res = src;
		if (is_zero(src)) res = make(ss, 0, 0);
		if (is_inf(src) || is_zero(src)) break;
		x = fp_unpack(src);
		int f = 16383 + 63 - x.e;                             // bits of the 64 below the binary point
		if (f <= 0) { res = make(ss, x.e, u64(x.m >> 64)); break; }     // (behind BANK an unnormal comes here)
		int rm = k == 3 ? 1 : fpcr >> 4 & 3;
		u128 ip = f >= 64 ? 0 : (x.m >> 64) >> f, rest = f > 64 ? 1 : (x.m >> 64) - (ip << f), half = f > 64 ? 2 : (u128)1 << (f - 1);
		bool up = rm == 0 ? rest > half || (rest == half && (ip & 1)) : rm == 1 ? false : rest && (rm == 2) == ss;
		if (rest) exc |= INEX2;
		ip += up;
		if (!ip) { res = make(ss, 0, 0); break; }
		x = {ss, 16383 + 127, ip, false};
		while (!(x.m >> 127)) { x.m <<= 1; x.e--; }
		res = make(ss, x.e, u64(x.m >> 64));
		break;
	}
	case 0x04: {
		if (is_zero(src)) { res = make(ss, 0, 0); break; }
		if (ss) { exc |= OPERR; res = fp_nan(); break; }
		if (is_inf(src)) { res = src; break; }
		FpOp a = fp_unpack(src);
		int e = a.e - 16383;
		u128 rad = a.m >> 1, rem = 0, root = 0;                // 1.0 at bit 126
		if (e & 1) { rad <<= 1; e--; }
		for (int i = 0; i < 70; i++) {
			rem = rem << 2 | (rad >> 126);
			rad <<= 2;
			u128 t = root << 2 | 1;
			root <<= 1;
			if (rem >= t) { rem -= t; root |= 1; }
		}
		x = {false, e / 2 + 16383, root << 58, rem != 0};
		round(prec);
		break;
	}
	case 0x22: case 0x28: case 0x38: {                        // FADD, FSUB, FCMP
		if (k != 0x22) ss = !ss;
		if (is_inf(src) || is_inf(dst)) {
			if (is_inf(src) && is_inf(dst) && ss != sd) {
				if (k == 0x38) res = make(sd, 0, 0);
				else { exc |= OPERR; res = fp_nan(); }
			} else if (is_inf(dst)) res = dst;
			else res = make(ss, 0x7FFF, src.m);
			if (k == 0x38) { if (is_inf(dst) && is_inf(src) && ss == sd) res = make(sd, 1, TOP); res.m |= is_inf(res) ? 0 : 0; }
			break;
		}
		if (is_zero(src) && is_zero(dst)) {
			res = make(ss == sd ? ss : k == 0x38 ? sd : (fpcr >> 4 & 3) == 2, 0, 0);
			if (k == 0x38) res = make(sd, 0, 0);
			break;
		}
		FpOp a = fp_unpack(dst), b = fp_unpack(src);
		a.s = sd;
		b.s = ss;
		x = fp_sum(a, b);
		if (!x.m && !x.st) { res = make(k == 0x38 ? false : (fpcr >> 4 & 3) == 2, 0, 0); break; }
		if (k == 0x38) res = make(x.s, 1, TOP);               // only its sign counts
		else round(prec);
		break;
	}
	case 0x23: case 0x27: {
		bool s = ss != sd;
		if (is_inf(src) || is_inf(dst)) {
			if (is_zero(src) || is_zero(dst)) { exc |= OPERR; res = fp_nan(); }
			else res = make(s, 0x7FFF, is_inf(dst) ? dst.m : src.m);
			break;
		}
		if (is_zero(src) || is_zero(dst)) { res = make(s, 0, 0); break; }
		FpOp a = fp_unpack(dst), b = fp_unpack(src);
		if (k == 0x27) { a.m &= (u128)ONES << 104; b.m &= (u128)ONES << 104; }
		x = fp_product(a, b);
		if (k == 0x27) { rounded = true; res = fp_round(x, 24, 0, 0x7FFE, exc); }
		else round(prec);
		break;
	}
	case 0x20: case 0x24: {
		bool s = ss != sd;
		if (is_inf(dst)) {
			if (is_inf(src)) { exc |= OPERR; res = fp_nan(); }
			else res = make(s, 0x7FFF, dst.m);
			break;
		}
		if (is_inf(src)) { res = make(s, 0, 0); break; }
		if (is_zero(src)) {
			if (is_zero(dst)) { exc |= OPERR; res = fp_nan(); }
			else { exc |= DZ; res = make(s, 0x7FFF, 0); }
			break;
		}
		if (is_zero(dst)) { res = make(s, 0, 0); break; }
		x = fp_quotient(fp_unpack(dst), fp_unpack(src));
		if (k == 0x24) { rounded = true; res = fp_round(x, 24, 0, 0x7FFE, exc); }
		else round(prec);
		break;
	}
	}

	u32 cc = sign_of(res) << 27 | is_zero(res) << 26 | is_inf(res) << 25 | is_nan(res) << 24;
	if (k == 0x38) cc &= ~(1u << 25);
	fpsr = (fpsr & 0x00FF00F8) | cc;
	fp_status(exc);
	fp_pend = fp_enabled(exc);
	if (!fp_pend) {
		if (k != 0x38 && k != 0x3A) fp_write(dn, res);
		return;
	}
	// what FSAVE shows of it (UM 9.7, table 9-16)
	bool e3 = !moves && !(exc & (SNAN | OPERR | DZ)) && k != 0x01 && k != 0x03;
	u16 c = opm == 0x04 ? cmd + 1 : cmd;
	FpReg mid = make(x.s, x.e, u64(x.m >> 64));               // unrounded
	FpReg fpt = two ? dst : FpReg{0, 0};
	if (!e3 && rounded) fpt = mid;
	fp_frame(e3 ? 0x60 : 0x30, c, raw, fb.p ? fb.tag : tag_of(raw), fpt, two ? tag_of(dst) : 0, e3 ? E3 : E1);
	if (e3) {
		int bits = k == 0x24 || k == 0x27 || prec == SNG ? 24 : prec == DBL ? 53 : cfg.fp_bits;
		u64 low = bits == 64 ? 0 : ONES >> bits, m = mid.m;
		bool up = false;
		int we = x.e;
		if (!(exc & UNFL)) {
			FpOp y = x;
			u32 dummy = 0;
			FpReg v = fp_round(y, bits, -1 << 24, 1 << 24, dummy);
			up = (v.m & ~low) != (m & ~low);
			if (up && v.m == TOP) we++;
			m = (v.m & ~low) | (m & low);
		}
		u64 below = u64(x.m);
		if (cfg.fp_bits == 53) {                              // doc/ARCHITECTURE.md section 9
			u64 t = mid.m & 0x7FF;
			m = (m & ~0x7FFull) | (t & 0x400) | u64((t & 0x3FF) || below || x.st) << 8 | up;
		} else ff.w[15] |= (u32(below >> 62) << 1 | ((below << 2) || x.st)) << 23;
		ff.w[6] = u32(x.s << 15 | (we & 0x7FFF)) << 16;
		ff.w[7] = m >> 32;
		ff.w[8] = u32(m);
		ff.w[17] |= u32(fp_pend == 51) << 20;                 // WBTE15 (WinUAE)
	}
	if (!e3) ff.w[15] |= (exc & SNAN ? 7 : 1) << 23;
	if (exc & SNAN) ff.w[17] |= 1 << 20;
}

//------------------------------------------------------------------------------------- FSIN, FCOS, FSINCOS, FTAN
// The microprogram of the core (tools/ftrans.py), word by word; what a word means: rtl/ap68080_ftrans.sv.
namespace {
#include "ftrans_rom.h"
}
void Ref::fp_trans(u16 cmd, const FpReg &src, const FpReg &raw, int stag) {
	const int opm = cmd & 0x7F, dn = cmd >> 7 & 7, rm = fpcr >> 4 & 3;
	const bool both = opm >= 0x30, tan = opm == 0x0F;
	const int prec = fpcr >> 7 & 1 ? int(DBL) : fpcr >> 6 & 1;
	u32 exc = 0;
	FpReg res[2];                                             // the sine or tangent, the cosine
	if (is_nan(src)) {
		if (is_snan(src)) exc |= SNAN;
		res[0] = res[1] = {src.se, src.m | QUIET};
	} else if (is_inf(raw)) { exc |= OPERR; res[0] = res[1] = fp_nan(); }
	else if (is_zero(raw)) { res[0] = make(sign_of(src), 0, 0); res[1] = make(false, 16383, TOP); }
	else {
		FpOp x = fp_unpack(src);
		if (is_inf(src)) x.m = (u128)TOP << 64;               // the largest numbers, rounded up: 2^16384
		else if (!x.m) { x.e = -1; x.st = true; }             // not 0, but none of its bits is among the 53
		exc |= INEX2;
		if (x.e < 0x3FC0) {                                   // below 2^-63: x, and 1 less nothing
			u64 low = prec == SNG ? ONES << 40 : ONES << 11;
			res[1] = rm == 1 || rm == 2 ? make(false, 16382, low) : make(false, 16383, TOP);
			if (opm != 0x1D) res[0] = fp_round_to(x, prec, exc);
		} else {
			if (x.e >= 0x4000) x.e &= 0x43FF;
			const int row = x.e >= 0x4000 ? x.e >> 4 & 0x3F : 0;
			FpReg t[32], was[256], q1{0, 0}, q2{0, 0};        // was: each word's result; q1, q2: read from the ROM one and two words ago
			t[8] = {u16(x.s << 15 | x.e), u64(x.m >> 64)};
			int n = 0;
			const u32 mode = fpcr;
			auto run = [&](int at, bool want_tan, FpReg &a, FpReg &b) {
				fpcr = 0;                                     // to nearest
				for (int s = at;; s++) {
					const u64 w = ftrans_prog[s];
					a = t[w >> 8 & 31];
					b = t[w >> 13 & 31];
					if (w >> 35 & 1 && (w >> 18 & 1) == want_tan) break;
					if (w & 1) {
						u32 none = 0;
						FpOp p = fp_unpack(a), r = p, d = fp_unpack(b);
						int k = w >> 1 & 3;
						p.s ^= w >> 3 & 1;
						if (k == 1) r = fp_sum(d, p);
						if (k == 2) { if (p.m && d.m) r = fp_product(p, d); else r.m = 0; }
						if (w >> 5 & 1) {                     // to an integer
							int f = 16383 + 52 - p.e;             // its places in 53 bits
							r = p;
							if (f > 53) r.m = 0;
							else if (f == 53) { bool up = (p.m << 1) != 0; r = {p.s, 16383, up ? (u128)TOP << 64 : 0, false}; }
							else if (f > 0) { u32 e2 = 0; FpReg v = fp_round(r, 53 - f, -1 << 20, 1 << 20, e2); r = fp_unpack(v); }
						}
						was[s & 255] = t[w >> 18 & 31] = fp_round(r, w >> 4 & 1 ? 24 : 53, -1 << 20, 1 << 20, none);
					}
					if (w >> 33 & 1) t[w >> 28 & 31] = q2;
					q2 = q1;
					const int c = w >> 23 & 31, i = n & 127, q = (n >> 7) + ((c & 1) || opm == 0x1D);
					const bool v = c >> 2 & 1, cs = (q ^ v) & 1;
					q1 = ftrans_rom[c >> 3 == 3 ? 512 + 4 * i + 2 * cs + (c >> 1 & 1) : c >> 4 ? 8 * row + (c & 7) : 8 * c + 7];
					if (c >> 3 == 3 && ((q >> 1 & 1) ^ (v && (q & 1)))) q1.se ^= 0x8000;
					if (w >> 34 & 1) n = was[(s - 6) & 255].m >> 11 & 511;
				}
				fpcr = mode;
			};
			const int start = (both || tan) << 9 | (row > 0) << 8;
			FpReg a, b;
			run(start, tan, a, b);
			x = tan ? fp_quotient(fp_unpack(b), fp_unpack(a)) : fp_sum(fp_unpack(b), fp_unpack(a));
			res[both] = fp_round_to(x, prec, exc);
			if (both) {
				run(start | 0xF0, false, a, b);
				x = fp_sum(fp_unpack(b), fp_unpack(a));
				res[0] = fp_round_to(x, prec, exc);
			}
			if (opm == 0x1D) res[1] = res[0];
		}
	}
	const FpReg &r = res[opm == 0x1D];
	fpsr = (fpsr & 0x00FF00F8) | sign_of(r) << 27 | is_zero(r) << 26 | is_inf(r) << 25 | is_nan(r) << 24;
	fp_status(exc);
	fp_pend = fp_enabled(exc);
	if (!(exc & fpcr & (SNAN | OPERR))) {                     // (with INEX2 or UNFL enabled 68040.library writes the registers, too)
		if (both) fp_write(opm & 7, res[1]);
		fp_write(dn, r);
	}
	if (!fp_pend) return;
	fp_frame(0x30, cmd, raw, stag, {0, 0}, 0, E1);
	ff.w[15] |= (exc & SNAN ? 7 : 1) << 23;
	if (exc & SNAN) ff.w[17] |= 1 << 20;
}

//------------------------------------------------------------------------------------------------- instructions
void Ref::fp_datatype(u16 cmd, const FpReg &src, int stag, const FpReg &dst, int dtag, u32 e, u32 addr, u16 plow) {
	fpsr &= ~0xFF00u;
	fp_frame(0x60, cmd, src, stag, dst, dtag, e, plow);
	fp_pend = 0;
	throw Trap{55, 3, pc, addr};
}

void Ref::fp_general() {
	int type = op >> 6 & 7;
	if (type == 4) { fsave(); return; }
	if (type == 5) { frestore(); return; }
	if (type > 5 || (type == 0 && (op & 0x3F) > 0x3C)) fline();
	// a bus error in the middle: as if the instruction had not begun
	FpReg fp0[32];
	std::copy_n(fp, 32, fp0);
	u32 c0 = fpcr, s0 = fpsr, i0 = fpiar;
	FpFrame f0 = ff;
	bool u0 = fp_used;
	int p0 = fp_pend;
	try {
		if (type) fp_cond_insn();
		else fp_command();
	} catch (const Fault &) {
		std::copy_n(fp0, 32, fp);
		fpcr = c0; fpsr = s0; fpiar = i0; ff = f0; fp_used = u0; fp_pend = p0;
		throw;
	}
}

// The exception of an earlier instruction comes before this one (UM 9.7)
void Ref::fp_pending() {
	if (!fp_pend) return;
	int v = fp_pend;
	fp_pend = 0;
	throw Trap{v, 0, ipc, 0};
}

void Ref::fp_command() {
	static const int size[8] = {4, 4, 12, 12, 2, 8, 1, 12};
	u16 x = fetch();
	int cls = x >> 13, fmt = x >> 10 & 7, opm = x & 0x7F, dn = x >> 7 & 7;
	int m = op >> 3 & 7, ry = op & 7;
	// MC68040UM table 8-4: an exception that waits (priority 2) is taken in front of illegal and F-line (priority 3)
	if (cls != 4 && cls != 5) fp_pending();
	if (cls == 1) fline();
	if (cls == 4 || cls == 5) { fp_ctrl(x); return; }
	if (cls >= 6) { fp_movem(x); return; }
	if (cls == 3) { fp_store(x); return; }

	bool constant = cls == 2 && fmt == 7;                     // FMOVECR
	bool soft = constant || fp_unimplemented(opm) || (fp_tr(opm) && cls == 2 && fmt == 3);     // (a packed operand is the library's)
	if (constant && (op & 0x3F)) fline();
	if (!soft && opm >= 0x78) illegal();                      // t_fpu
	if (!soft && !fp_hardware(opm)) fline();
	int n = size[fmt];
	// not a place for this operand: a data register for more than a long word, an address register, an unknown mode
	bool dq = cfg.x080 && fmt == 5 && !m && !soft;            // 68080: a double in a data register (fmove-dn.md)
	bool bad = cls == 2 && !constant && (m == 1 || (m == 0 && n > 4 && !dq) || (m == 7 && ry > 4));
	if (bad && (!soft || (fmt == 3 && !m))) { fpiar = ipc; fline(); }                 // (cputest corpus, FILLG and FPACK)
	fp_pending();
	fp_used = true;
	FpReg src, dst = fp[fb.b + dn];
	const int to = (fb.b + dn) ^ fb.x;                        // the register written
	x = (x & ~0x380) | (to & 7) << 7;                         // (what a frame says)
	int stag = 0;
	u32 addr = 0, w[3] = {};
	if (cls == 0) { src = fp[fb.s + fmt]; stag = tag_of(src); }
	else if (!constant && !bad) {
		if (dq) { w[0] = this->w.hi[ry]; w[1] = r[ry]; }
		else if (m == 0) w[0] = r[ry];
		else if (m == 7 && ry == 4) {
			if (n < 4) w[0] = fetch();
			else for (int i = 0; i < n / 4; i++) w[i] = fetch32();
		} else {
			addr = ea(n, 0x7FC).a;
			if (n < 4) w[0] = rd(addr, n);
			else for (int i = 0; i < n / 4; i++) w[i] = rd(addr + 4 * i, 4);
		}
		src = fp_convert(fmt, w, stag);
	} else { src = {0, 0}; stag = ZERO; }
	fpiar = ipc;
	if (soft) {
		if (!bad) fp_frame(0x30, x, src, stag, dst, tag_of(dst), stag == PACKED ? E1 : 0, u16(w[0]));
		fp_pend = 0;
		if (!constant && !bad) fpsr &= ~0xFF00u;                // t_fpu 158, t_fbsun 9
		throw Trap{11, 2, pc, addr};
	}
	bool two = dyadic_op(kind_of(opm));
	const bool tr = fp_tr(opm);
	if ((stag >= DENORM && !tr && !fb.p) || (two && tag_of(dst) == DENORM)) fp_datatype(x, src, stag, dst, tag_of(dst), stag == PACKED ? E1 : 0, addr, u16(w[0]));
	fpsr &= ~0xFF00u;
	ff = {};
	bool ext = cls == 2 && fmt == 2;
	fp_cut |= ext && !(fp_to_reg(src, false) == src);
	const FpReg s = ext ? fp_to_reg(src, false) : src;
	fb.tag = stag;
	if (tr) fp_trans(x, s, src, stag);
	else fp_arith(x, s, dst, src, to);
}

// FMOVE FPn,<ea>
void Ref::fp_store(u16 x) {
	static const int size[8] = {4, 4, 12, 12, 2, 8, 1, 12};
	int fmt = x >> 10 & 7, n = size[fmt], m = op >> 3 & 7, ry = op & 7;
	bool pack = fmt == 3 || fmt == 7, reg = pack && !m;      // packed to a register: the data type comes first (corpus)
	bool dq = cfg.x080 && fmt == 5 && !m;
	if (!reg && (m == 1 || (m == 0 && n > 4 && !dq) || (m == 7 && ry > 1))) fline();
	fp_pending();
	fp_used = true;
	FpReg v = fp[fb.b + (x >> 7 & 7)];
	int tag = tag_of(v);
	Ea e = reg ? Ea{Ea::Reg, ry, 0, 0} : ea(n, 0x1FD);
	u32 addr = e.k == Ea::Mem ? e.a : 0;
	if (e.k == Ea::Mem) {              // an access error (priority 1) goes before what the FPU has to say (UM table 8-4)
		Acc a{addr, std::min(n, 4), dfcode(), false, false, false, 0};
		mode_of(a, false);
		mode_of(a, false, a.n - 1);
	}
	fpiar = ipc;
	if (pack || tag == DENORM) fp_datatype(x, v, tag, v, tag, pack ? E1 | TB : TB, addr);
	fpsr &= ~0xFF00u;
	ff = {};
	u32 exc = 0, w[3] = {};
	if (is_snan(v)) exc |= SNAN;
	bool write = true;
	FpReg mid = v;
	if (fmt == 2) { w[0] = u32(v.se) << 16; w[1] = v.m >> 32; w[2] = u32(v.m); exc = 0; }
	else if (fmt == 1 || fmt == 5) {
		int bits = fmt == 1 ? 8 : 11, max = (1 << bits) - 1;
		FpReg o = v;
		if (is_nan(v)) o.m |= QUIET;
		else if (!is_inf(v)) { FpOp y = fp_unpack(v); o = fp_round_to(y, fmt == 1 ? SNG : DBL, exc); }
		int ex = exp_of(o) == 0x7FFF ? max : !(o.m & TOP) ? 0 : exp_of(o) - 16383 + (max >> 1);
		if (fmt == 1) w[0] = u32(sign_of(o)) << 31 | ex << 23 | (o.m >> 40 & 0x7FFFFF);
		else { w[0] = u32(sign_of(o)) << 31 | ex << 20 | (o.m >> 43 & 0xFFFFF); w[1] = u32(o.m >> 11); }
	} else {
		// 68080: FMOVERZ truncates, FMOVEURZ gives an unsigned integer too (fmoverz.md)
		bool rz = cfg.x080 && (x & 0x7D) == 1, uns = rz && (x & 2);
		u32 max = ~0u >> (32 - 8 * n + !uns), low = uns ? 0 : max + 1;       // low: the magnitude of the smallest
		if (is_nan(v)) {
			exc |= OPERR;
			w[0] = (v.m | QUIET) >> (64 - 8 * n);
			if (exc & SNAN) exc &= ~OPERR;
		} else {
			FpOp y = fp_unpack(v);
			int f = 16383 + 63 - y.e;                         // mantissa bits below the binary point
			u128 rest = 0, half = 1, ip;
			u64 mm = y.m >> 64;
			if (f >= 64) { ip = 0; rest = !mm ? 0 : f == 64 ? mm : 1; half = f == 64 ? (u128)TOP : 2; if (f > 64 && mm) half = 2; }
			else if (f > 0) { ip = mm >> f; rest = mm & ((1ull << f) - 1); half = (u128)1 << (f - 1); }
			else ip = is_zero(v) ? 0 : (u128)1 << 64;         // 2^63 and more
			int rm = rz ? 1 : fpcr >> 4 & 3;
			ip += rm == 0 ? rest > half || (rest == half && (ip & 1)) : rm == 1 ? 0 : rest && (rm == 2) == y.s;
			if (is_inf(v) || ip > (y.s ? low : max)) { exc |= OPERR; w[0] = y.s ? low : max; }
			else { if (rest) exc |= INEX2; w[0] = y.s ? -u32(ip) : u32(ip); }
		}
		write = !fp_enabled(exc & (SNAN | OPERR));
	}
	fp_status(exc);
	if (write) {
		if (dq) set_q(ry, u64(w[0]) << 32 | w[1]);
		else if (e.k == Ea::Reg) set_d(e.reg, n, w[0]);
		else if (n < 4) wr(addr, n, w[0] & ((1u << 8 * n) - 1));
		else if (n == 8) store_q(addr, u64(w[0]) << 32 | w[1]);
		else for (int i = 0; i < n / 4; i++) wr(addr + 4 * i, 4, w[i]);
	}
	if (int vec = fp_enabled(exc)) {
		fp_frame(0x30, x, exc & SNAN ? FpReg{v.se, v.m | QUIET} : v, tag, mid, tag, E1 | TB);       // table 9-16
		ff.w[15] |= (exc & SNAN ? 7 : 1) << 23;                // (GRS, WBTE15: not in the manual, as WinUAE)
		if (vec == 54 || vec == 51) ff.w[17] |= 1 << 20;
		throw Trap{vec, 3, pc, addr};
	}
}

// FMOVE and FMOVEM of FPCR, FPSR, FPIAR.  No register selected means FPIAR (t_fpu).
// Only a store to memory is a T0 trace point, here and in FMOVEM of FP registers (cputest corpus).
void Ref::fp_ctrl(u16 x) {
	int list = x >> 10 & 7, m = op >> 3 & 7, ry = op & 7;
	bool out = x & 0x2000;
	if (!list) list = 1;                       // (bits 9-0 are reserved and ignored, as in the core and the AP68040)
	int n = (list & 1) + (list >> 1 & 1) + (list >> 2);
	if ((m == 0 && n > 1) || (m == 1 && list != 1) || (m == 7 && ry > (out ? 1 : 4))) fline();
	fp_pending();
	fp_used = true;
	u32 *reg[3] = {&fpcr, &fpsr, &fpiar};
	static const u32 keep[3] = {0xFFFF, 0x0FFFFFF8, 0xFFFFFFFF};
	u32 v[3], a = 0;
	bool imm = m == 7 && ry == 4;
	if (m > 1 && !imm) a = ea(4 * n, 0x7FC).a;
	for (int i = 0; i < 3; i++) if (list & 4 >> i) {
		if (out) { if (m < 2) r[8 * m + ry] = *reg[i]; else wr(a, 4, *reg[i]); }
		else v[i] = m < 2 ? r[8 * m + ry] : imm ? fetch32() : rd(a, 4);
		a += 4;
	}
	if (!out) for (int i = 0; i < 3; i++) if (list & 4 >> i) *reg[i] = v[i] & keep[i];
	flow = out && m > 1;
}

void Ref::fp_movem(u16 x) {
	int m = op >> 3 & 7, ry = op & 7;
	bool out = x & 0x2000, dyn = x & 0x800, post = x & 0x1000;
	int k = m < 7 ? m : 7 + ry;
	if (k > 10 || !((out ? 0x1F4 : 0x7EC) >> k & 1)) fline();
	if (x & 0x700) fline();
	fp_pending();
	fp_used = true;
	int list = (dyn ? r[x >> 4 & 7] : x) & 0xFF, n = __builtin_popcount(list);
	bool down = m == 4;
	u32 a = down || m == 3 ? r[8 + ry] : ea(12, 0x7E4).a;
	flow = out;
	if (!out) {
		FpReg v[8];
		for (int i = 0; i < 8; i++) if (list & 0x80 >> i) {
			u32 w[3];
			for (u32 &q : w) { q = rd(a, 4); a += 4; }
			v[i] = fp_to_reg({u16(w[0] >> 16), u64(w[1]) << 32 | w[2]}, true);
		}
		for (int i = 0; i < 8; i++) if (list & 0x80 >> i) fp_write(i, v[i]);
		if (m == 3) r[8 + ry] = a;
		return;
	}
	// The walk through the registers and their long words depends on the mode in the command word, the direction in
	// memory on the effective address; they fit each other in legal programs only (t_fpu 168-177).
	// -(An): from the lowest address up; an access error's address is the first byte of the lowest register.
	const u32 end = a - 12 * n;
	const bool up = down && !post;
	if (up) a = end;
	for (int j = 0; j < 8; j++) if (int i = up ? 7 - j : j; list & 0x80 >> i) {
		const FpReg &v = fp[post ? i : 7 - i];
		u32 w[3] = {u32(v.se) << 16, u32(v.m >> 32), u32(v.m)};
		if (up) {
			for (u32 q : w) { wr(a, 4, q); a += 4; }
			continue;
		}
		if (!post) std::swap(w[0], w[2]);
		for (u32 q : w) {
			if (down) a -= 4;
			wr(a, 4, q);
			if (!down) a += 4;
		}
	}
	if (down) r[8 + ry] = end;
}

//------------------------------------------------------------------------------------------------- conditionals
bool Ref::fp_cond(int p) {
	bool n = fpsr >> 27 & 1, z = fpsr >> 26 & 1, u = fpsr >> 24 & 1, t = false;
	if ((p & 0x10) && u) {
		fp_status(BSUN);
		if (fp_enabled(BSUN)) throw Trap{48, 0, ipc, 0};
	}
	switch (p & 7) {                                          // PRM table 3-21
	case 0: t = false; break;
	case 1: t = z; break;
	case 2: t = !(u || z || n); break;
	case 3: t = z || !(u || n); break;
	case 4: t = n && !(u || z); break;
	case 5: t = z || (n && !u); break;
	case 6: t = !(u || z); break;
	case 7: t = !u; break;
	}
	if (p & 8) switch (p & 7) {
	case 0: t = u; break;
	case 1: t = u || z; break;
	case 2: t = u || !(n || z); break;
	case 3: t = u || z || !n; break;
	case 4: t = u || (n && !z); break;
	case 5: t = u || z || n; break;
	case 6: t = !z; break;
	case 7: t = true; break;
	}
	return t;
}

// (a conditional leaves the FPU in the null state: MC68040UM 9.8, t_ec040 113)
void Ref::fp_cond_insn() {
	int type = op >> 6 & 7, m = op >> 3 & 7, ry = op & 7;
	if (type >= 2) {                                          // FBcc
		u32 b = pc, d = type == 3 ? fetch32() : u32(int16_t(fetch()));
		fp_pending();
		if ((b + d) & 1) throw Trap{3, 2, ipc, (b + d) & ~1u};
		if (fp_cond(op & 0x1F)) jump(b + d, ipc);
		return;
	}
	int k = m < 7 ? m : 7 + ry;
	bool trap = m == 7 && ry >= 2 && ry <= 4;
	if (!trap && m != 1 && k > 8) fline();
	u16 p = fetch();
	if (trap) { if (ry == 2) fetch(); else if (ry == 3) fetch32(); }
	u32 b = pc, d = m == 1 ? u32(int16_t(fetch())) : 0;
	fp_pending();
	if (m == 1) {                                             // FDBcc
		flow = true;
		bool all = cfg.x080 && (d & 1);                       // 68080: 32 bits of Dn count (fdbcc-l.md)
		d -= all;
		if ((b + d) & 1) throw Trap{3, 2, ipc, (b + d) & ~1u};
		if (fp_cond(p & 0x1F)) return;
		u32 end = all ? ~0u : 0xFFFF, v = (r[ry] - 1) & end;
		set_d(ry, all ? 4 : 2, v);
		if (v != end) jump(b + d, ipc);
	} else if (trap) {
		if (fp_cond(p & 0x1F)) throw Trap{7, 2, pc, ipc};
	} else {
		const u32 an = r[8 + ry];
		Ea e = ea(1, 0x1FD);
		if (e.k == Ea::Mem) mode_of({e.a, 1, dfcode(), false, false, false, 0}, false);     // an access error goes before BSUN (UM table 8-4)
		bool t;
		try { t = fp_cond(p & 0x1F); } catch (const Trap &) { r[8 + ry] = an; throw; }
		put(e, 1, t ? 0xFF : 0);
	}
}

//----------------------------------------------------------------------------------------------- FSAVE, FRESTORE
void Ref::fsave() {
	int m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
	if (k > 8 || !(0x1F4 >> k & 1)) fline();
	super();
	flow = true;
	int n = !fp_used || !ff.type ? 4 : ff.type + 4;
	u32 a = ea(n, 0x1F4).a;
	u32 id = !fp_used ? 0 : 0x41000000u | u32(ff.type) << 16;
	for (int i = n / 4 - 1; i > 0; i--) {
		int k = (ff.type == 0x30 ? 12 : 0) + i;
		wr(a + 4 * i, 4, ff.w[k]);
		// STAG, FPTEMP but its last word, and ETEMP's exponent are undefined for a packed operand (UM 9.8)
		if (ff.packed && (k == 15 || k == 19 || k == 20 || k == 22)) st.stores.back().undefined = true;
	}
	wr(a, 4, id);
	ff = {};
	fp_pend = 0;
}

void Ref::frestore() {
	int m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
	if (k > 10 || !(0x7EC >> k & 1)) fline();
	super();
	flow = true;
	u32 a = m == 3 ? r[8 + (op & 7)] : ea(4, 0x7EC).a, id = rd(a, 4);
	FpFrame f;
	f.type = id >> 16 & 0xFF;
	if (!(id >> 24)) {
		fp_reset();
		if (m == 3) r[8 + (op & 7)] = a + 4;
		return;
	}
	if (id >> 24 != 0x41 || (f.type != 0 && f.type != 0x30 && f.type != 0x60)) throw Trap{14, 0, ipc, 0};
	int n = f.type ? f.type / 4 + 1 : 1;
	for (int i = 1; i < n; i++) f.w[(f.type == 0x30 ? 12 : 0) + i] = rd(a + 4 * i, 4);
	if (m == 3) r[8 + (op & 7)] = a + 4 * n;
	ff = f;
	fp_used = true;
	fp_pend = f.w[18] & (E1 | E3) ? fp_enabled(fpsr) : 0;
	u16 cmd = f.w[16] >> 16;
	if (f.type != 0x60 || f.w[2] >> 24 != 0xFE || (cmd >> 13 != 0 && cmd >> 13 != 2)) return;
	// UM 9.8: the exception handler has prepared the operands and has the FPU carry out the instruction
	if ((cmd & 0x7F) == 5) cmd--;
	if (!fp_hardware(cmd & 0x7F) || fp_tr(cmd & 0x7F)) return;
	auto operand = [&](int w, bool e15) {
		FpReg v{u16(f.w[w] >> 16), u64(f.w[w + 1]) << 32 | f.w[w + 2]};
		int e = exp_of(v);
		if (e15 && e >= 0x4000) {                             // a negative exponent
			int d = 0x8000 - e;
			v = make(sign_of(v), 0, d > 63 ? 0 : v.m >> d);
		}
		return v;
	};
	FpReg s = operand(22, f.w[15] >> 28 & 1), d = operand(19, f.w[17] >> 28 & 1);
	fpsr &= ~0xFF00u;
	ff = {};
	fp_arith(cmd, s, d, s, cmd >> 7 & 7);
}
}  // namespace ap68080
