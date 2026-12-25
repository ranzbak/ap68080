// SPDX-License-Identifier: GPL-2.0-only
// The integer unit, the caches and the exceptions of the reference model (ap68080_ref.h).
// UM = MC68040UM (MC68040RC25A.PDF), PRM = M68000PRM.
#include "ap68080_ref.h"
#include <algorithm>
#include <cstring>

namespace ap68080 {
namespace {
u32 mask(int n) { return n == 4 ? ~0u : (1u << 8 * n) - 1; }
u32 sext(u32 v, int n) { return n == 1 ? u32(int8_t(v)) : n == 2 ? u32(int16_t(v)) : v; }
bool neg(u32 v, int n) { return v >> (8 * n - 1) & 1; }
int size_of(u16 op) { return 1 << (op >> 6 & 3); }          // bits 7..6 = 0, 1, 2
// addressing modes as a set: bit m for modes 0 to 6, bit 7 + r for mode 7
enum {
	DN = 1, AN = 2, IND = 4, INC = 8, DEC = 0x10, D16 = 0x20, IDX = 0x40, ABSW = 0x80, ABSL = 0x100,
	PCD = 0x200, PCX = 0x400, IMM = 0x800,
	CTRL_ALT = IND | D16 | IDX | ABSW | ABSL, CTRL = CTRL_ALT | PCD | PCX,
	MEM_ALT = CTRL_ALT | INC | DEC, DATA_ALT = MEM_ALT | DN, ALT = DATA_ALT | AN,
	ALL = 0xFFF, DATA = ALL & ~AN
};
bool internal_trap(int vec) { return (vec >= 5 && vec <= 7) || vec == 14 || (vec >= 32 && vec < 48); }
}

//--------------------------------------------------------------------------------------------- reset, SR, exceptions
void Ref::set_sr(u16 v) {
	sp[bank(sr)] = r[15];
	sr = v & 0xF71F;
	r[15] = sp[bank(sr)];
}

// UM 8.2.1: the data cache keeps its lines (t_halt 5).  The core empties the instruction cache (doc/MEMORY.md 4).
void Ref::reset() {
	set_sr(0x2700);
	vbr = cacr = 0;
	for (u32 &t : tt) t &= ~0x8000u;
	ic = Cache{};
	stopped = halted = trace_pend = cm_v = false;
	ipl = irq_force = 0;
	nmi = false;
	mask_before = 7;
	fp_reset();
	u32 a = 0, b = 0;
	halted = !brd(0, 4, 5, a) || !brd(4, 4, 5, b);
	r[15] = a;
	pc = b;
	new_vec = 0;
	halted |= b & 1;
}

// Exception processing (UM figure 8-1, 8.4).  An access or address error in the processing of an access error, an
// address error or a reset halts the processor; in that of another exception it is an exception of its own.
void Ref::raise(int vec, int fmt, u32 fpc, u32 addr, const Fault *f) {
	st.vec = vec;
	u16 old = sr;
	bool t1 = internal_trap(vec) && (old & T1);     // a trace of the trapping instruction follows (T0 does not)
	stopped = cm_v = false;
	trace_pend = false;
	set_sr((sr & ~(T1 | T0)) | S);
	auto sys = [&](u32 a, int n, u32 d, bool undefined = false) {
		if (undefined) st.stores.push_back({a, n, d, true, false});
		store({a, n, 5, false, false, true, 0}, d);
	};
	try {
		u32 a = r[15] - (fmt == 7 ? 60 : fmt == 0 ? 8 : 12);
		if (fmt == 7) {
			for (int i = 0; i < 4; i++) {
				const u8 *p = f->line + 4 * i;
				u32 v = f->push ? u32(p[0]) << 24 | p[1] << 16 | p[2] << 8 | p[3] : 0;
				sys(a + 44 + 4 * i, 4, v, !f->push);
			}
			// write-backs: none.  The instruction starts again after RTE, so nothing is left to complete.
			for (int i = 24; i < 44; i += 4) sys(a + i, 4, 0, true);
			sys(a + 20, 4, f->fa);
			sys(a + 16, 4, 0);
			sys(a + 12, 4, u32(f->ssw) << 16);
			sys(a + 8, 4, f->ea, !f->cm);
		} else if (fmt) sys(a + 8, 4, addr);
		sys(a + 6, 2, fmt << 12 | vec * 4);
		sys(a + 2, 4, fpc);
		sys(a, 2, old);
		r[15] = a;
		u32 h = load({vbr + 4 * vec, 4, 5, true, false, true, 0});
		new_vec = vec;
		if (h & 1) {
			if (vec == 2 || vec == 3) throw Halt{};
			raise(3, 2, 4 * vec, h & ~1u);           // PC: the vector offset (cputest corpus, ODD groups)
			return;
		}
		pc = h;
		if (t1) { trace_pend = true; trace_addr = ipc; }
	} catch (const Fault &g) {
		if (vec == 2 || vec == 3) throw Halt{};
		raise(2, 7, fpc, 0, &g);
	}
}

// UM 8.2.9: a frame on the active supervisor stack; from the master state a throwaway frame on the interrupt stack.
void Ref::interrupt(int level) {
	int vec = 24 + level;
	u16 old = sr;
	u32 at = pc;
	bool tp = trace_pend;
	st.vec = vec;
	st.pc = pc;
	stopped = false;
	nmi = nmi && level != 7;
	irq_force = 0;
	auto frame = [&](u16 s, int fmt) {
		r[15] -= 8;
		store({r[15] + 6, 2, 5, false, false, true, 0}, fmt << 12 | vec * 4);
		store({r[15] + 2, 4, 5, false, false, true, 0}, at);
		store({r[15], 2, 5, false, false, true, 0}, s);
	};
	set_sr((sr & ~(T1 | T0)) | S);
	try {
		frame(old, 0);
		if (old & M) {
			set_sr(sr & ~M);
			frame(old | S, 1);
		}
		sr = (sr & ~0x700) | level << 8;
		u32 h = load({vbr + 4 * vec, 4, 5, true, false, true, 0});
		new_vec = vec;
		if (h & 1) raise(3, 2, 4 * vec, h & ~1u);
		else pc = h;
	} catch (const Fault &g) { raise(2, 7, at, 0, &g); }
	// a trace pending at the same boundary comes next, before the handler's first instruction (t_exceptions 142)
	if (new_vec == vec) trace_pend = tp;
}

bool Ref::irq_ok(int level) const {
	return level == 7 ? nmi || (sr >> 8 & 7) != 7 || mask_before != 7 : level > (sr >> 8 & 7) || level > mask_before;
}
bool Ref::inject_irq(int level) {
	if (level == 7) nmi = true;
	if (!irq_ok(level)) return false;
	irq_force = level;
	return true;
}
void Ref::set_ipl(int level) {
	if (level == 7 && ipl != 7) nmi = true;
	ipl = level;
}

const Step &Ref::step() {
	st.stores.clear();
	st.fps.clear();
	st.vec = -1;
	st.insn = false;
	st.pc = pc;
	st.opw = 0;
	if (halted) return st;
	try {
		int lvl = irq_force ? irq_force : nmi ? 7 : ipl;
		if (irq_force || (lvl && (lvl == 7 ? nmi || (sr >> 8 & 7) != 7 : irq_ok(lvl)))) {
			mask_before = 7;
			interrupt(lvl);
			return st;
		}
		mask_before = sr >> 8 & 7;
		if (trace_pend) {
			trace_pend = false;
			raise(9, 2, pc, trace_addr);
			return st;
		}
		if (stopped) return st;
		st.insn = true;
		ipc = pc;
		int nv = new_vec;
		u16 sr0 = sr;
		u32 r0[16];
		std::copy_n(r, 16, r0);
		flow = false;
		cm_now = cm_v;
		cm_v = false;
		try {
			op = fetch();
			st.opw = op;
			new_vec = -1;
			exec();
			if ((sr0 & T1) || ((sr0 & T0) && flow)) {
				trace_pend = true;
				trace_addr = ipc;
				stopped = false;
			}
		} catch (const Fault &f) {
			// the instruction starts again after the handler: it changed no register (UM 8.4.6.7 restart)
			if (new_vec != -1 && (nv == 0 || nv == 2 || nv == 3)) throw Halt{};
			set_sr(sr0);
			std::copy_n(r0, 16, r);
			st.fps.clear();
			raise(2, 7, ipc, 0, &f);
		} catch (const Trap &t) {
			raise(t.vec, t.fmt, t.pc, t.addr);
		}
	} catch (const Halt &) { halted = true; st.vec = 2; }
	berrs.clear();
	return st;
}

//------------------------------------------------------------------------------------------- memory and caches (UM 4)
Ref::Line *Ref::Cache::find(u32 a) {
	for (Line &x : l[a >> 4 & 63]) if (x.v && x.tag == a >> 4) return &x;
	return nullptr;
}

bool Ref::berr_hit(u32 a, int n, bool wr) {
	return std::erase_if(berrs, [&](Berr e) { return e.a - a < u32(n) && e.wr == wr; });
}
bool Ref::brd(u32 a, int n, int fc, u32 &d) {
	if (berr_hit(a, n, false)) return false;
	return bus.read(a, n, fc, d);
}
bool Ref::bwr(u32 a, int n, int fc, u32 d) {
	if (berr_hit(a, n, true)) return false;
	return bus.write(a, n, fc, d);
}

// UM 8.4.6.2.  tt = 1: MOVE16
void Ref::fault(const Acc &x, bool atc) {
	Fault f{};
	int size = x.tt == 1 ? 3 : x.n == 4 ? 0 : x.n;
	f.fa = x.a;
	f.ssw = atc << 10 | x.lock << 9 | x.rd << 8 | size << 5 | x.tt << 3 | x.fc;
	throw f;
}

// UM 3.4: the cache mode (0 write-through, 1 copyback, 2 noncachable serialized, 3 noncachable); no register
// matches: write-through.  A write to a protected region is an access error.
int Ref::mode_of(const Acc &x, bool code) {
	bool su = x.fc & 4;
	for (int i = 0; i < 2; i++) {
		u32 t = tt[i + (code ? 0 : 2)];
		if (!(t & 0x8000) || ((t >> 14 & 1) == 0 && bool(t & 0x2000) != su)) continue;
		if (((x.a ^ t) >> 24) & ~(t >> 16) & 0xFF) continue;
		if ((t & 4) && (!x.rd || x.lock)) fault(x, true);
		return t >> 5 & 3;
	}
	return 0;
}

// Write a dirty line back.  The cache no longer has it, whatever happens (UM 8.4.6.6: the frame has the data).
void Ref::push(Line &x, int) {
	bool d = x.d;
	x.d = false;
	if (!d) return;
	for (int i = 0; i < 4; i++) {
		u32 v = u32(x.b[4 * i]) << 24 | x.b[4 * i + 1] << 16 | x.b[4 * i + 2] << 8 | x.b[4 * i + 3];
		if (!bwr(x.tag * 16 + 4 * i, 4, 0, v)) {
			Fault f{};
			f.fa = x.tag * 16;
			f.ssw = 3 << 5;
			f.push = true;
			std::copy_n(x.b, 16, f.line);
			x.v = false;
			throw f;
		}
	}
}

// Part of a read inside one line
void Ref::rd_part(const Acc &x, int mode, u32 a, int n, u8 *out) {
	Line *h = dc.find(a);
	bool locked = x.lock && mode < 2;
	if (h && (mode >= 2 || locked)) { push(*h, x.fc); h->v = false; h = nullptr; }
	if (h) { std::copy_n(h->b + (a & 15), n, out); return; }
	if (mode < 2 && !locked && !x.noalloc && (cacr & 0x80000000)) {
		// a line fill: the long word of the operand first, then on round the line; an error counts only on a long word
		// the operand needs (UM 7.6.1), but the line is then not kept
		Line n1;
		n1.tag = a >> 4;
		n1.v = true;
		bool ok = true;
		for (int i = 0; i < 4 && ok; i++) {
			int w = ((a >> 2) + i) & 3;
			u32 d;
			ok = brd((a & ~15u) + 4 * w, 4, x.fc, d);
			if (ok) for (int k = 0; k < 4; k++) n1.b[4 * w + k] = d >> (24 - 8 * k);
			else if (w >= int(a >> 2 & 3) && w <= int((a + n - 1) >> 2 & 3)) fault(x, false);
		}
		std::copy_n(n1.b + (a & 15), n, out);
		if (!ok) return;
		Line *set = dc.l[a >> 4 & 63], *v = nullptr;
		for (int i = 0; i < 4; i++) if (!set[i].v) { v = &set[i]; break; }
		if (!v) { v = &set[dc.next]; dc.next = (dc.next + 1) & 3; push(*v, x.fc); }
		*v = n1;
		return;
	}
	while (n) {
		int k = std::min(n, 4 - int(a & 3));
		if (k == 3) k = a & 1 ? 1 : 2;
		u32 d;
		if (!brd(a, k, x.fc, d)) fault(x, false);
		for (int i = 0; i < k; i++) *out++ = d >> 8 * (k - 1 - i);
		a += k;
		n -= k;
	}
}

void Ref::wr_part(const Acc &x, int mode, u32 a, int n, const u8 *in) {
	if (Line *l = ic.find(a)) l->v = false;      // a store into cached code drops the line (doc/ISA.md C18)
	Line *h = dc.find(a);
	bool locked = x.lock && mode < 2;
	if (h && (mode >= 2 || locked)) { push(*h, x.fc); h->v = false; h = nullptr; }
	if (!h && mode == 1 && !locked && !x.noalloc && (cacr & 0x80000000)) {
		u8 dummy;
		rd_part(x, mode, a & ~3u, 1, &dummy);     // allocate
		h = dc.find(a);
	}
	if (h) {
		std::copy_n(in, n, h->b + (a & 15));
		if (mode == 1) { h->d = true; return; }
	}
	while (n) {
		int k = std::min(n, 4 - int(a & 3));
		if (k == 3) k = a & 1 ? 1 : 2;
		u32 d = 0;
		for (int i = 0; i < k; i++) d = d << 8 | in[i];
		if (!bwr(a, k, x.fc, d)) fault(x, false);
		a += k;
		in += k;
		n -= k;
	}
}

u32 Ref::load(const Acc &x) {
	u8 b[4];
	int m = mode_of(x, false), n1 = std::min(x.n, 16 - int(x.a & 15));
	rd_part(x, m, x.a, n1, b);
	if (n1 < x.n) rd_part(x, m, x.a + n1, x.n - n1, b + n1);
	u32 v = 0;
	for (int i = 0; i < x.n; i++) v = v << 8 | b[i];
	return v;
}
void Ref::store(const Acc &x, u32 d) {
	u8 b[4];
	int m = mode_of(x, false), n1 = std::min(x.n, 16 - int(x.a & 15));
	for (int i = 0; i < x.n; i++) b[i] = d >> 8 * (x.n - 1 - i);
	wr_part(x, m, x.a, n1, b);
	if (n1 < x.n) wr_part(x, m, x.a + n1, x.n - n1, b + n1);
	if (st.stores.empty() || !st.stores.back().undefined || st.stores.back().addr != x.a)
		st.stores.push_back({x.a, x.n, d, false, false});
}

// UM 4.4, 7.4.2: the read may hit the cache, a miss allocates nothing; the write invalidates a line it hits
void Ref::move16(u32 from, u32 to) {
	from &= ~15u;
	to &= ~15u;
	u8 b[16];
	Acc x{from, 4, dfcode(), true, false, false, 1};
	int m = mode_of(x, false);
	Line *h = dc.find(from);
	if (h && m >= 2) { push(*h, x.fc); h->v = false; h = nullptr; }
	if (h) std::copy_n(h->b, 16, b);
	else for (int i = 0; i < 4; i++) {
		u32 d;
		if (!brd(from + 4 * i, 4, x.fc, d)) fault(x, false);
		for (int k = 0; k < 4; k++) b[4 * i + k] = d >> (24 - 8 * k);
	}
	x = {to, 4, dfcode(), false, false, false, 1};
	mode_of(x, false);
	if (Line *l = ic.find(to)) l->v = false;
	if (Line *l = dc.find(to)) l->v = false;
	for (int i = 0; i < 4; i++) {
		u32 d = u32(b[4 * i]) << 24 | b[4 * i + 1] << 16 | b[4 * i + 2] << 8 | b[4 * i + 3];
		if (!bwr(to + 4 * i, 4, x.fc, d)) fault(x, false);
		st.stores.push_back({to + 4 * i, 4, d, false, false});
	}
}

// CINV and CPUSH (UM 4.7): line, 4 KB page (doc/ISA.md section 4), all
void Ref::cache_op() {
	int scope = op >> 3 & 3, which = op >> 6 & 3;
	bool pushes = op & 0x20;
	if (!scope) fline();
	super();
	flow = true;
	u32 a = r[8 + (op & 7)];
	auto match = [&](const Line &x) {
		return x.v && (scope == 3 || (scope == 2 ? (x.tag * 16 ^ a) >> 12 == 0 : x.tag == a >> 4));
	};
	if (which & 1) for (auto &set : dc.l) for (Line &x : set) if (match(x)) { if (pushes) push(x, 5); x.v = false; }
	if (which & 2) for (auto &set : ic.l) for (Line &x : set) if (match(x)) x.v = false;
}

void Ref::snoop(u32 a) { if (Line *l = ic.find(a)) l->v = false; }

// One word of code.  A dirty data line holds newer code than memory: it counts (doc/ISA.md C18).
u16 Ref::ifetch(u32 a) {
	Acc x{a, 2, sr & S ? 6 : 2, true, false, false, 0};
	int mode = mode_of(x, true);
	auto word = [&](u32 w, u32 &d) {
		if (Line *h = dc.find(w); h && h->d) {
			const u8 *b = h->b + (w & 15);
			d = u32(b[0]) << 24 | b[1] << 16 | b[2] << 8 | b[3];
			return true;
		}
		return brd(w, 4, x.fc, d);
	};
	x.n = 4;      // SSW: the prefetch reads long words
	u32 d;
	if (mode >= 2 || !(cacr & 0x8000)) {
		if (!word(a & ~3u, d)) fault(x, false);
		return a & 2 ? d : d >> 16;
	}
	Line *h = ic.find(a);
	if (!h) {
		Line n1;
		n1.tag = a >> 4;
		n1.v = true;
		bool ok = true;
		for (int i = 0; i < 4 && ok; i++) {
			int w = ((a >> 2) + i) & 3;
			ok = word((a & ~15u) + 4 * w, d);
			if (ok) for (int k = 0; k < 4; k++) n1.b[4 * w + k] = d >> (24 - 8 * k);
			else if (!i) fault(x, false);
		}
		if (!ok) return n1.b[a & 14] << 8 | n1.b[(a & 14) + 1];
		Line *set = ic.l[a >> 4 & 63];
		h = &set[ic.next];
		for (int i = 3; i >= 0; i--) if (!set[i].v) h = &set[i];
		if (h == &set[ic.next]) ic.next = (ic.next + 1) & 3;
		*h = n1;
	}
	return h->b[a & 14] << 8 | h->b[(a & 14) + 1];
}

//------------------------------------------------------------------------------------- effective addresses (PRM 2)
u32 Ref::index(u32 base) {
	u16 e = fetch();
	u32 x = r[e >> 12];
	if (!(e & 0x800)) x = sext(x, 2);
	x <<= e >> 9 & 3;
	if (!(e & 0x100)) return base + sext(e, 1) + x;
	if (e & 0x80) base = 0;
	if (e & 0x40) x = 0;
	if ((e >> 4 & 3) == 2) base += sext(fetch(), 2);
	else if ((e >> 4 & 3) == 3) base += fetch32();
	int is = e & 7;
	if (!is) return base + x;
	u32 od = 0;
	if ((is & 3) == 2) od = sext(fetch(), 2);
	else if ((is & 3) == 3) od = fetch32();
	return is & 4 ? rd(base, 4) + x + od : rd(base + x, 4) + od;
}

Ref::Ea Ref::ea(int size, int modes) { return ea(op >> 3 & 7, op & 7, size, modes); }
Ref::Ea Ref::ea(int mode, int reg, int size, int modes) {
	int kind = mode < 7 ? mode : 7 + reg;
	if (kind > 11 || !(modes >> kind & 1)) illegal();
	u32 &a = r[8 + reg];
	int step = size == 1 && reg == 7 ? 2 : size;
	switch (kind) {
	case 0: return {Ea::Reg, reg, 0, 0};
	case 1: return {Ea::Reg, 8 + reg, 0, 0};
	case 2: return {Ea::Mem, 0, a, 0};
	case 3: a += step; return {Ea::Mem, 0, a - step, 0};
	case 4: a -= step; return {Ea::Mem, 0, a, 0};
	case 5: { u32 d = sext(fetch(), 2); return {Ea::Mem, 0, a + d, 0}; }
	case 6: return {Ea::Mem, 0, index(a), 0};
	case 7: return {Ea::Mem, 0, sext(fetch(), 2), 0};
	case 8: return {Ea::Mem, 0, fetch32(), 0};
	case 9: { u32 b = pc; return {Ea::Mem, 0, b + sext(fetch(), 2), 0}; }
	case 10: return {Ea::Mem, 0, index(pc), 0};
	default: return {Ea::Imm, 0, 0, size == 4 ? fetch32() : fetch() & mask(size)};
	}
}
u32 Ref::get(const Ea &e, int n, bool lock) {
	if (e.k == Ea::Reg) return r[e.reg] & mask(n);
	if (e.k == Ea::Imm) return e.imm;
	return load({e.a, n, dfcode(), true, lock, false, 0});
}
void Ref::put(const Ea &e, int n, u32 v, bool lock) {
	if (e.k == Ea::Reg) set_d(e.reg, n, v);
	else store({e.a, n, dfcode(), false, lock, false, 0}, v & mask(n));
}
void Ref::set_d(int n, int size, u32 v) {
	if (n >= 8) r[n] = sext(v, size);
	else r[n] = (r[n] & ~mask(size)) | (v & mask(size));
}

//------------------------------------------------------------------------------------------------------ arithmetic
void Ref::nz(u32 v, int n) { flags(N | Z | V | C, (neg(v, n) ? N : 0) | (v & mask(n) ? 0 : Z)); }

u32 Ref::add(u32 a, u32 b, int n, bool ext) {
	u64 s = u64(a & mask(n)) + (b & mask(n)) + (ext && (sr & X));
	u32 v = u32(s) & mask(n);
	bool c = s >> 8 * n, o = neg((a ^ v) & (b ^ v), n);
	int z = ext ? (v ? 0 : sr & Z) : v ? 0 : Z;
	flags(X | N | Z | V | C, (c ? X | C : 0) | (o ? V : 0) | (neg(v, n) ? N : 0) | z);
	return v;
}
u32 Ref::sub(u32 d, u32 s, int n, bool ext, bool cmp) {
	u64 t = u64(d & mask(n)) - (s & mask(n)) - (ext && (sr & X));
	u32 v = u32(t) & mask(n);
	bool c = t >> 63, o = neg((d ^ s) & (d ^ v), n);
	int z = ext ? (v ? 0 : sr & Z) : v ? 0 : Z;
	flags((cmp ? 0 : X) | N | Z | V | C, (c ? X | C : 0) | (o ? V : 0) | (neg(v, n) ? N : 0) | z);
	return v;
}

// type: 0 arithmetic, 1 logical, 2 rotate through X, 3 rotate
u32 Ref::shift(int type, bool left, u32 v, int cnt, int n) {
	int w = 8 * n;
	v &= mask(n);
	bool x = sr & X, c = type == 2 && x, o = false;
	for (int i = 0; i < cnt; i++) {
		bool top = v >> (w - 1) & 1, low = v & 1;
		c = left ? top : low;
		bool in = type == 0 ? !left && top : type == 1 ? false : type == 2 ? x : c;
		v = left ? (v << 1 | in) & mask(n) : v >> 1 | u32(in) << (w - 1);
		if (type != 3) x = c;
		if (type == 0 && left && bool(v >> (w - 1) & 1) != top) o = true;
	}
	flags(X | N | Z | V | C, (x ? X : 0) | (c ? C : 0) | (o ? V : 0) | (neg(v, n) ? N : 0) | (v ? 0 : Z));
	return v;
}

bool Ref::cond(int k) const {
	bool c = sr & C, v = sr & V, z = sr & Z, n = sr & N, t = false;
	switch (k >> 1) {
	case 0: t = true; break;
	case 1: t = !c && !z; break;
	case 2: t = !c; break;
	case 3: t = !z; break;
	case 4: t = !v; break;
	case 5: t = !n; break;
	case 6: t = n == v; break;
	case 7: t = n == v && !z; break;
	}
	return t != bool(k & 1);
}

// An odd target is an address error of the branch (UM 8.2.2)
void Ref::jump(u32 target, u32 frame_pc) {
	if (target & 1) throw Trap{3, 2, frame_pc, target & ~1u};
	pc = target;
	flow = true;
}

//---------------------------------------------------------------------------------------------------- instructions
void Ref::exec() {
	switch (op >> 12) {
	case 0x0: op0(); break;
	case 0x1: case 0x2: case 0x3: op_move(); break;
	case 0x4: op4(); break;
	case 0x5: op5(); break;
	case 0x6: op_bcc(); break;
	case 0x7: {
		if (op & 0x100) illegal();
		u32 v = sext(op, 1);
		r[op >> 9 & 7] = v;
		nz(v, 4);
		break;
	}
	case 0x8: op8(); break;
	case 0x9: case 0xD: op9d(); break;
	case 0xA: throw Trap{10, 0, ipc, 0};
	case 0xB: opb(); break;
	case 0xC: opc(); break;
	case 0xE: ope(); break;
	case 0xF: opf(); break;
	}
}

// Immediate, bit, MOVEP, MOVES, CAS, CHK2
void Ref::op0() {
	int kind = op >> 9 & 7;
	if (op & 0x100) {
		if ((op >> 3 & 7) == 1) movep();
		else bitop(op >> 6 & 3, r[kind], false);
		return;
	}
	if (kind == 4) { u32 b = fetch(); bitop(op >> 6 & 3, b, true); return; }
	if (kind == 7 && (op & 0xC0) != 0xC0) { moves(); return; }
	if ((op & 0xC0) == 0xC0) {
		if (kind < 3) chk2();
		else if (kind == 3) illegal();
		else if ((op & 0x3F) == 0x3C && kind != 5) cas2();
		else cas();
		return;
	}
	int n = size_of(op);
	bool logic = kind == 0 || kind == 1 || kind == 5;
	if (logic && (op & 0x3F) == 0x3C) {              // to CCR, to SR
		if (n == 4) illegal();
		if (n == 2) { super(); flow = true; }
		u16 v = fetch() & (n == 1 ? 0xFF : 0xFFFF), s = n == 1 ? sr & 0xFF : sr;
		v = kind == 0 ? s | v : kind == 1 ? s & v : s ^ v;
		set_sr(n == 1 ? (sr & 0xFF00) | v : v);
		return;
	}
	u32 imm = 0;
	auto legal = [&](int modes) {                    // the operation word decides before anything is read
		int m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
		if (k > 11 || !(modes >> k & 1)) illegal();
	};
	legal(kind == 6 ? DATA & ~IMM : DATA_ALT);
	imm = n == 4 ? fetch32() : fetch() & mask(n);
	Ea e = ea(n, DATA);
	u32 d = get(e, n);
	switch (kind) {
	case 0: d |= imm; nz(d, n); break;
	case 1: d &= imm; nz(d, n); break;
	case 5: d ^= imm; nz(d, n); break;
	case 2: d = sub(d, imm, n, false, false); break;
	case 3: d = add(d, imm, n, false); break;
	case 6: sub(d, imm, n, false, true); return;
	}
	put(e, n, d);
}

void Ref::bitop(int kind, u32 bit, bool imm) {
	bool dn = !(op & 0x38);
	int n = dn ? 4 : 1;
	Ea e = ea(n, kind ? DATA_ALT : imm ? DATA & ~IMM : DATA);
	u32 v = get(e, n), m = 1u << (bit & (dn ? 31 : 7));
	flags(Z, v & m ? 0 : Z);
	if (kind) put(e, n, kind == 1 ? v ^ m : kind == 2 ? v & ~m : v | m);
}

void Ref::movep() {
	u32 a = r[8 + (op & 7)] + sext(fetch(), 2);
	int dn = op >> 9 & 7, n = op & 0x40 ? 4 : 2;
	if (op & 0x80) for (int i = 0; i < n; i++) wr(a + 2 * i, 1, r[dn] >> 8 * (n - 1 - i) & 0xFF);
	else {
		u32 v = 0;
		for (int i = 0; i < n; i++) v = v << 8 | rd(a + 2 * i, 1);
		set_d(dn, n, v);
	}
}

void Ref::moves() {
	int n = size_of(op), m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
	if (k > 8 || !(MEM_ALT >> k & 1)) illegal();
	super();
	u16 e = fetch();
	flow = true;
	Ea a = ea(n, MEM_ALT);
	int fc = e & 0x800 ? dfc : sfc, reg = e >> 12;
	// UM 8.4.6.7: program space is a data reference here; the alternate codes 0, 3, 4, 7 have TT = 10
	int tm = fc == 2 ? 1 : fc == 6 ? 5 : fc;
	Acc x{a.a, n, tm, !(e & 0x800), false, false, tm == 1 || tm == 5 ? 0 : 2};
	if (e & 0x800) store(x, r[reg] & mask(n));
	else set_d(reg, n, load(x));
}

void Ref::cas() {
	int n = 1 << ((op >> 9 & 3) - 1), m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
	if (k > 8 || !(MEM_ALT >> k & 1)) illegal();
	u16 e = fetch();
	flow = true;
	Ea a = ea(n, MEM_ALT);
	u32 d = get(a, n, true);
	sub(d, r[e & 7], n, false, true);
	if (sr & Z) put(a, n, r[e >> 6 & 7], true);
	else {
		put(a, n, d, true);                          // UM 7.4.4: the locked write takes place all the same
		st.stores.back().optional = true;
		set_d(e & 7, n, d);
	}
}

void Ref::cas2() {
	int n = (op >> 9 & 3) == 3 ? 4 : 2;
	u16 e1 = fetch(), e2 = fetch();
	flow = true;
	Acc x1{r[e1 >> 12], n, dfcode(), true, true, false, 0}, x2 = x1;
	x2.a = r[e2 >> 12];
	u32 d1 = load(x1), d2 = load(x2);
	sub(d1, r[e1 & 7], n, false, true);
	if (sr & Z) sub(d2, r[e2 & 7], n, false, true);
	x1.rd = x2.rd = false;
	if (sr & Z) {
		store(x1, r[e1 >> 6 & 7] & mask(n));
		store(x2, r[e2 >> 6 & 7] & mask(n));
	} else {
		store(x2, d2);                               // UM 7.4.4: the second operand is written back
		st.stores.back().optional = true;
		set_d(e1 & 7, n, d1);                        // Dc1 = Dc2: the 68040 keeps operand 2 (cputest corpus); PRM 4-68, the 68020: operand 1
		set_d(e2 & 7, n, d2);
	}
}

// CMP2, CHK2.  Bounds and register as signed or unsigned: the same comparison modulo 2^n.
void Ref::chk2() {
	int n = 1 << (op >> 9 & 3), m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
	if (k > 10 || !(CTRL >> k & 1)) illegal();
	u16 e = fetch();
	Ea a = ea(n, CTRL);
	u32 lo = rd(a.a, n), hi = rd(a.a + n, n), v = r[e >> 12];
	if (e & 0x8000) { lo = sext(lo, n); hi = sext(hi, n); n = 4; }
	else v &= mask(n);
	bool out = ((hi - lo) & mask(n)) < ((v - lo) & mask(n));
	flags(Z | C, (v == lo || v == hi ? Z : 0) | (out ? C : 0));
	if (out && (e & 0x800)) throw Trap{6, 2, pc, ipc};
}

void Ref::op_move() {
	int n = op >> 12 == 1 ? 1 : op >> 12 == 3 ? 2 : 4, dm = op >> 6 & 7, dr = op >> 9 & 7;
	int k = dm < 7 ? dm : 7 + dr;
	if (k > 8 || (k == 1 && n == 1)) illegal();
	Ea s = ea(n, n == 1 ? DATA : ALL);
	u32 v = get(s, n);
	Ea d = ea(dm, dr, n, ALT);
	put(d, n, v);
	if (k != 1) nz(v, n);
}

void Ref::op4() {
	int n = size_of(op), kind = op >> 8 & 15, reg = op & 7;
	if (op & 0x100) {                                // CHK, LEA, EXTB
		if ((op & 0x1C0) == 0x1C0) {
			if ((op & 0xFF8) == 0x9C0) { r[reg] = sext(r[reg], 1); nz(r[reg], 4); return; }
			u32 a = ea(4, CTRL).a;
			r[8 + (op >> 9 & 7)] = a;
			return;
		}
		if ((op & 0x1C0) != 0x180 && (op & 0x1C0) != 0x100) illegal();
		n = op & 0x80 ? 2 : 4;
		Ea e = ea(n, DATA);
		u32 hi = sext(get(e, n), n), v = sext(r[op >> 9 & 7], n);
		bool low = int(v) < 0, high = int(v) > int(hi);
		// undefined in the PRM except N; from the cputest corpus: Z and V stay, C is the unsigned comparison
		flags(N | C, (low ? N : 0) | (v > hi ? C : 0));
		if (low || high) throw Trap{6, 2, pc, ipc};
		return;
	}
	if ((op & 0xC0) == 0xC0) switch (kind) {
	case 0x0: {                                      // MOVE from SR
		int m = op >> 3 & 7, k = m < 7 ? m : 7 + reg;
		if (k > 11 || !(DATA_ALT >> k & 1)) illegal();         // (before the privilege check: t_exceptions 127)
		super();
		Ea e = ea(2, DATA_ALT);
		put(e, 2, sr);
		return;
	}
	case 0x2: { Ea e = ea(2, DATA_ALT); put(e, 2, sr & 0xFF); return; }
	case 0x4: { Ea e = ea(2, DATA); sr = (sr & 0xFF00) | (get(e, 2) & 0x1F); return; }
	case 0x6: {
		int m = op >> 3 & 7, k = m < 7 ? m : 7 + reg;
		if (k > 11 || !(DATA >> k & 1)) illegal();
		super();
		Ea e = ea(2, DATA);
		set_sr(get(e, 2));
		flow = true;
		return;
	}
	case 0xA: {                                      // TAS, ILLEGAL
		Ea e = ea(1, DATA_ALT);
		u32 v = get(e, 1, true);
		nz(v, 1);
		put(e, 1, v | 0x80, true);
		return;
	}
	}
	switch (kind) {
	case 0x0: case 0x2: case 0x4: case 0x6: {
		Ea e = ea(n, DATA_ALT);
		if (kind == 2) { put(e, n, 0); nz(0, n); return; }
		u32 v = get(e, n);
		if (kind == 6) { v = ~v; nz(v, n); }
		else v = sub(0, v, n, kind == 0, false);
		put(e, n, v);
		return;
	}
	case 0xA: { Ea e = ea(n, n == 1 ? DATA : ALL); nz(get(e, n), n); return; }
	case 0x8:
		if ((op & 0xF8) == 0x08) {                   // LINK.L
			u32 d = fetch32(), a = r[8 + reg];
			pushl(reg == 7 ? a - 4 : a);
			r[8 + reg] = r[15];
			r[15] += d;
			return;
		}
		if ((op & 0xC0) == 0x00) {                   // NBCD
			Ea e = ea(1, DATA_ALT);
			put(e, 1, bcd_sub(0, get(e, 1)));
			return;
		}
		if ((op & 0xF8) == 0x40) { r[reg] = r[reg] >> 16 | r[reg] << 16; nz(r[reg], 4); return; }
		if ((op & 0xF8) == 0x48) throw Trap{4, 0, ipc, 0};     // BKPT
		if ((op & 0xC0) == 0x40) { u32 a = ea(4, CTRL).a; pushl(a); return; }
		if ((op & 0xF8) == 0x80) { set_d(reg, 2, sext(r[reg], 1)); nz(r[reg], 2); return; }
		if ((op & 0xF8) == 0xC0) { r[reg] = sext(r[reg], 2); nz(r[reg], 4); return; }
		movem(false);
		return;
	case 0xC:
		if (op & 0x80) movem(true);
		else mul_div_l();
		return;
	case 0xE: break;
	default: illegal();
	}
	if ((op & 0xF0) == 0x40) throw Trap{32 + (op & 15), 0, pc, 0};
	switch (op >> 3 & 31) {
	case 0x0A: {                                     // LINK.W
		u32 d = sext(fetch(), 2), a = r[8 + reg];
		pushl(reg == 7 ? a - 4 : a);
		r[8 + reg] = r[15];
		r[15] += d;
		return;
	}
	case 0x0B: {                                     // UNLK
		u32 a = r[8 + reg], v = rd(a, 4);
		r[15] = a + 4;
		r[8 + reg] = v;
		return;
	}
	case 0x0C: super(); sp[0] = r[8 + reg]; flow = true; return;
	case 0x0D: super(); r[8 + reg] = sp[0]; return;            // (no T0 trace: cputest corpus)
	case 0x0E: break;
	case 0x0F:
		if (reg == 2 || reg == 3) { super(); movec(reg == 3); return; }
		illegal();
	default: {
		if (!(op & 0x80)) illegal();
		bool jsr = !(op & 0x40);
		u32 a = ea(4, CTRL).a;
				// the frame's PC is 2 on, with an index register 6 on (cputest corpus, AE group)
		if (!jsr) { jump(a, ipc + ((op & 0x38) == 0x30 || (op & 0x3F) == 0x3B ? 6 : 2)); return; }
		if (a & 1) throw Trap{3, 2, a, a & ~1u};
		pushl(pc);
		jump(a, a);
		return;
	}
	}
	switch (reg) {
	case 0: super(); bus.reset_out(); return;
	case 1: flow = true; return;                     // NOP
	case 2: super(); set_sr(fetch()); stopped = true; flow = true; return;
	case 3: super(); rte(); return;
	case 4: case 5: case 7: {                        // RTD, RTS, RTR
		u32 a = r[15];
		u16 ccr = sr;
		if (reg == 7) { ccr = rd(a, 2); a += 2; }
		u32 t = rd(a, 4);
		a += 4 + (reg == 4 ? sext(fetch(), 2) : 0);
		sr = (sr & 0xFF00) | (ccr & 0x1F);           // (also when the target is odd; A7 is not: t_exceptions 104, 130)
		jump(t, ipc);
		r[15] = a;
		return;
	}
	case 6: if (sr & V) throw Trap{7, 2, pc, ipc}; return;
	}
}

// UM 8.4: the format word decides; a throwaway frame continues on the stack its SR selects
void Ref::rte() {
	flow = true;
	for (;;) {
		u32 a = r[15];
		Acc x{a + 6, 2, 5, true, false, true, 0};
		u16 f = load(x);
		int fmt = f >> 12;
		if (fmt > 3 && fmt != 7) throw Trap{14, 0, ipc, 0};
		x = {a, 2, 5, true, false, true, 0};
		u16 s = load(x);
		if (fmt == 1) { r[15] = a + 8; set_sr(s); continue; }
		x = {a + 2, 4, 5, true, false, true, 0};
		u32 t = load(x), ea = 0;
		u16 ssw = 0;
		if (fmt == 7) {
			x = {a + 8, 4, 5, true, false, true, 0};
			ea = load(x);
			x = {a + 12, 2, 5, true, false, true, 0};
			ssw = load(x);
		}
		r[15] = a + (fmt == 0 ? 8 : fmt == 7 ? 60 : 12);
		set_sr(s);
		if (t & 1) throw Trap{3, 2, ipc, t & ~1u};
		pc = t;
		// (CP, CU, CT are never set by this model's frames; a handler that sets them is not modelled)
		if (ssw & 0x1000) { cm_v = true; cm_ea = ea; }
		return;
	}
}

u32 Ref::creg_read(int c) {
	switch (c) {
	case 0x000: return sfc;
	case 0x001: return dfc;
	case 0x002: return cacr;
	case 0x004: case 0x005: case 0x006: case 0x007: return tt[c - 4];
	case 0x003: case 0x805: case 0x806: case 0x807: return 0;       // no MMU (doc/ISA.md section 4)
	case 0x800: return usp();
	case 0x801: return vbr;
	case 0x803: return msp();
	case 0x804: return isp();
	}
	illegal();
}
void Ref::creg_write(int c, u32 v) {
	switch (c) {
	case 0x000: sfc = v & 7; break;
	case 0x001: dfc = v & 7; break;
	case 0x002: cacr = v & 0x80008000; break;
	case 0x004: case 0x005: case 0x006: case 0x007: tt[c - 4] = v & 0xFFFFE364; break;
	case 0x003: case 0x805: case 0x806: case 0x807: break;
	case 0x800: set_sp(0, v); break;
	case 0x801: vbr = v; break;
	case 0x803: set_sp(2, v); break;
	case 0x804: set_sp(1, v); break;
	default: illegal();
	}
}
void Ref::movec(bool to) {
	u16 e = fetch();
	if (to) { creg_write(e & 0xFFF, r[e >> 12]); flow = true; }
	else r[e >> 12] = creg_read(e & 0xFFF);
}

void Ref::movem(bool load_) {
	int n = op & 0x40 ? 4 : 2, m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
	if (k > 10 || !((load_ ? CTRL | INC : CTRL_ALT | DEC) >> k & 1)) illegal();
	u16 list = fetch();
	u32 &an = r[8 + (op & 7)];
	u32 a;
	if (m == 3 || m == 4) a = an;
	else {
		a = ea(n, CTRL).a;
		if (cm_now && (m == 6 || (m == 7 && (k == 9 || k == 10)))) a = cm_ea;
	}
	u32 first = a;
	try {
		if (m == 4) {
			// bit 0 is A7.  The base register itself is stored less the operand size (PRM, MC68020 and later).
			for (int i = 0; i < 16; i++) if (list >> i & 1) {
				int x = 15 - i;
				a -= n;
				u32 v = x == 8 + (op & 7) ? an - n : r[x];
				wr(a, n, v & mask(n));
			}
			an = a;
			return;
		}
		u32 v[16];
		for (int i = 0; i < 16; i++) if (list >> i & 1) {
			if (load_) v[i] = sext(rd(a, n), n);
			else wr(a, n, r[i] & mask(n));
			a += n;
		}
		if (load_) for (int i = 0; i < 16; i++) if (list >> i & 1) r[i] = v[i];
		if (m == 3) an = a;
	} catch (Fault &f) {
		f.cm = true;
		f.ea = first;
		if (!f.push) f.ssw |= 0x1000;
		throw;
	}
}

void Ref::mul_div_l() {
	int m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
	if (k > 11 || !(DATA >> k & 1)) illegal();
	u16 e = fetch();
	int dq = e >> 12 & 7, dr = e & 7;
	bool sgn = e & 0x800, wide = e & 0x400;
	u32 s = get(ea(4, DATA), 4);
	if (!(op & 0x40)) {
		u64 p = sgn ? u64(int64_t(int(r[dq])) * int(s)) : u64(r[dq]) * s;
		if (wide) {
			r[dr] = p >> 32;
			r[dq] = u32(p);                          // (one register for both: the low half stays, t_integer 171)
			flags(N | Z | V | C, (p >> 63 ? N : 0) | (p ? 0 : Z));
		} else {
			bool o = sgn ? int64_t(p) != int(p) : p >> 32 != 0;
			r[dq] = u32(p);
			nz(r[dq], 4);
			if (o) sr |= V;
		}
		return;
	}
	if (!s) { flags(C, 0); throw Trap{5, 2, pc, ipc}; }
	u64 d = wide ? u64(r[dr]) << 32 | r[dq] : sgn ? u64(int64_t(int(r[dq]))) : r[dq];
	u64 q, rem;
	bool o;
	if (sgn) {
		if (int64_t(d) == INT64_MIN && s == ~0u) { q = rem = 0; o = true; }
		else {
			q = u64(int64_t(d) / int(s));
			rem = u64(int64_t(d) % int(s));
			o = int64_t(q) != int(q);
		}
	} else { q = d / s; rem = d % s; o = q >> 32; }
	if (o) { flags(V | C, V); return; }              // N and Z undefined: unchanged on the 68040
	r[dr] = u32(rem);
	r[dq] = u32(q);
	nz(r[dq], 4);
}

void Ref::div_w(bool sgn) {
	Ea e = ea(2, DATA);
	u32 s = get(e, 2), &d = r[op >> 9 & 7];
	if (!s) { flags(C, 0); throw Trap{5, 2, pc, ipc}; }
	if (sgn) {
		int64_t q = int64_t(int(d)) / int16_t(s), m = int64_t(int(d)) % int16_t(s);
		if (q != int16_t(q)) { flags(V | C, V); return; }
		d = u32(m) << 16 | (u32(q) & 0xFFFF);
	} else {
		u32 q = d / s, m = d % s;
		if (q >> 16) { flags(V | C, V); return; }
		d = m << 16 | q;
	}
	nz(d, 2);
}

// ADDQ, SUBQ, Scc, DBcc, TRAPcc
void Ref::op5() {
	int c = op >> 8 & 15;
	if ((op & 0xC0) != 0xC0) {
		int n = size_of(op);
		u32 q = op >> 9 & 7 ? op >> 9 & 7 : 8;
		Ea e = ea(n, n == 1 ? DATA_ALT : ALT);
		if (e.k == Ea::Reg && e.reg >= 8) { r[e.reg] += op & 0x100 ? -q : q; return; }
		u32 v = get(e, n);
		put(e, n, op & 0x100 ? sub(v, q, n, false, false) : add(v, q, n, false));
		return;
	}
	if ((op & 0x38) == 0x08) {
		u32 b = pc, t = b + sext(fetch(), 2);
		if (t & 1) throw Trap{3, 2, ipc, t & ~1u};
		if (cond(c)) return;
		u32 v = (r[op & 7] - 1) & 0xFFFF;
		set_d(op & 7, 2, v);
		if (v != 0xFFFF) jump(t, ipc);
		return;
	}
	if ((op & 0x3F) >= 0x3A && (op & 0x3F) <= 0x3C) {
		if ((op & 7) == 2) fetch();
		else if ((op & 7) == 3) fetch32();
		if (cond(c)) throw Trap{7, 2, pc, ipc};
		return;
	}
	Ea e = ea(1, DATA_ALT);
	put(e, 1, cond(c) ? 0xFF : 0);
}

void Ref::op_bcc() {
	u32 b = pc, d = sext(op, 1);
	if (d == 0) d = sext(fetch(), 2);
	else if (d == ~0u) d = fetch32();
	int c = op >> 8 & 15;
	u32 t = b + d;
	if (t & 1) throw Trap{3, 2, ipc, t & ~1u};       // taken or not (UM 8.2.2)
	if (c == 1) pushl(pc);
	else if (c && !cond(c)) return;
	jump(t, ipc);
}

// Decimal arithmetic.  N and V, undefined by the PRM, do not change on the 68040.
u32 Ref::bcd_add(u32 a, u32 b) {
	u32 lo = (a & 15) + (b & 15) + bool(sr & X), v = (a & 0xF0) + (b & 0xF0) + lo;
	if (lo > 9) v += 6;
	bool c = (v & 0x3F0) > 0x90;
	if (c) v += 0x60;
	flags(X | C, c ? X | C : 0);
	if (v & 0xFF) flags(Z, 0);
	return v & 0xFF;
}
u32 Ref::bcd_sub(u32 d, u32 s) {
	int x = bool(sr & X), lo = int(d & 15) - int(s & 15) - x, v = int(d & 0xF0) - int(s & 0xF0) + lo;
	int raw = int(d & 0xFF) - int(s & 0xFF) - x;
	int fix = lo < 0 ? 6 : 0;
	if (raw < 0) v -= 0x60;
	v -= fix;
	bool c = int(d & 0xFF) - int(s & 0xFF) - fix - x < 0;
	flags(X | C, c ? X | C : 0);
	if (v & 0xFF) flags(Z, 0);
	return v & 0xFF;
}

void Ref::op8() {
	int dn = op >> 9 & 7, ry = op & 7, n = size_of(op);
	if ((op & 0xC0) == 0xC0) { div_w(op & 0x100); return; }
	if ((op & 0x1F0) == 0x100) {                     // SBCD
		if (op & 8) {
			int a = 8 + ry, b = 8 + dn;
			u32 s = rd(r[a] -= a == 15 ? 2 : 1, 1), d = rd(r[b] -= b == 15 ? 2 : 1, 1);
			wr(r[b], 1, bcd_sub(d, s));
		} else set_d(dn, 1, bcd_sub(r[dn], r[ry]));
		return;
	}
	if ((op & 0x1F0) == 0x140 || (op & 0x1F0) == 0x180) {      // PACK, UNPK
		bool pack = op & 0x40;
		u32 adj = fetch();
		int from = pack ? 2 : 1, to = pack ? 1 : 2;
		u32 s;
		if (op & 8) {
			int a = 8 + ry;
			if (pack) { r[a] -= 2; s = rd(r[a], 2); }
			else s = rd(r[a] -= a == 15 ? 2 : 1, 1);
		} else s = r[ry] & mask(from);
		u32 v = pack ? s + adj : (s << 4 & 0xF00) | (s & 15);
		v = pack ? (v >> 4 & 0xF0) | (v & 15) : v + adj;
		if (op & 8) { int b = 8 + dn; r[b] -= to == 1 && b == 15 ? 2 : to; wr(r[b], to, v & mask(to)); }
		else set_d(dn, to, v);
		return;
	}
	Ea e = ea(n, op & 0x100 ? MEM_ALT : DATA);
	u32 v = get(e, n) | (r[dn] & mask(n));
	nz(v, n);
	if (op & 0x100) put(e, n, v);
	else set_d(dn, n, v);
}

// ADD, SUB, ADDA, SUBA, ADDX, SUBX
void Ref::op9d() {
	bool plus = op & 0x4000;
	int dn = op >> 9 & 7, ry = op & 7, n = size_of(op);
	auto calc = [&](u32 d, u32 s, bool x) { return plus ? add(d, s, n, x) : sub(d, s, n, x, false); };
	if ((op & 0xC0) == 0xC0) {
		n = op & 0x100 ? 4 : 2;
		u32 v = sext(get(ea(n, ALL), n), n);
		r[8 + dn] += plus ? v : -v;
		return;
	}
	if ((op & 0x130) == 0x100) {
		if (op & 8) {
			int a = 8 + ry, b = 8 + dn, sa = n == 1 && a == 15 ? 2 : n, sb = n == 1 && b == 15 ? 2 : n;
			u32 s = rd(r[a] -= sa, n), d = rd(r[b] -= sb, n);
			wr(r[b], n, calc(d, s, true));
		} else set_d(dn, n, calc(r[dn], r[ry], true));
		return;
	}
	if (op & 0x100) {
		Ea e = ea(n, MEM_ALT);
		put(e, n, calc(get(e, n), r[dn], false));
	} else {
		u32 s = get(ea(n, n == 1 ? DATA : ALL), n);
		set_d(dn, n, calc(r[dn], s, false));
	}
}

// CMP, CMPA, CMPM, EOR
void Ref::opb() {
	int dn = op >> 9 & 7, ry = op & 7, n = size_of(op);
	if ((op & 0xC0) == 0xC0) {
		n = op & 0x100 ? 4 : 2;
		u32 v = sext(get(ea(n, ALL), n), n);
		sub(r[8 + dn], v, 4, false, true);
		return;
	}
	if (!(op & 0x100)) {
		u32 s = get(ea(n, n == 1 ? DATA : ALL), n);
		sub(r[dn], s, n, false, true);
		return;
	}
	if ((op & 0x38) == 8) {
		u32 s = get(ea(3, ry, n, ALL), n), d = get(ea(3, dn, n, ALL), n);
		sub(d, s, n, false, true);
		return;
	}
	Ea e = ea(n, DATA_ALT);
	u32 v = get(e, n) ^ (r[dn] & mask(n));
	nz(v, n);
	put(e, n, v);
}

// AND, MUL.W, ABCD, EXG
void Ref::opc() {
	int dn = op >> 9 & 7, ry = op & 7, n = size_of(op);
	if ((op & 0xC0) == 0xC0) {
		u32 s = get(ea(2, DATA), 2);
		r[dn] = op & 0x100 ? u32(int16_t(s) * int16_t(r[dn])) : s * (r[dn] & 0xFFFF);
		nz(r[dn], 4);
		return;
	}
	if ((op & 0x1F0) == 0x100) {
		if (op & 8) {
			int a = 8 + ry, b = 8 + dn;
			u32 s = rd(r[a] -= a == 15 ? 2 : 1, 1), d = rd(r[b] -= b == 15 ? 2 : 1, 1);
			wr(r[b], 1, bcd_add(d, s));
		} else set_d(dn, 1, bcd_add(r[dn], r[ry]));
		return;
	}
	switch (op & 0x1F8) {
	case 0x140: std::swap(r[dn], r[ry]); return;
	case 0x148: std::swap(r[8 + dn], r[8 + ry]); return;
	case 0x188: std::swap(r[dn], r[8 + ry]); return;
	}
	Ea e = ea(n, op & 0x100 ? MEM_ALT : DATA);
	u32 v = get(e, n) & r[dn] & mask(n);
	nz(v, n);
	if (op & 0x100) put(e, n, v);
	else set_d(dn, n, v);
}

void Ref::ope() {
	if ((op & 0xC0) == 0xC0) {
		if (op & 0x800) { bitfield(); return; }
		Ea e = ea(2, MEM_ALT);
		put(e, 2, shift(op >> 9 & 3, op & 0x100, get(e, 2), 1, 2));
		return;
	}
	int n = size_of(op), c = op >> 9 & 7;
	c = op & 0x20 ? r[c] & 63 : c ? c : 8;
	set_d(op & 7, n, shift(op >> 3 & 3, op & 0x100, r[op & 7], c, n));
}

// Bit fields.  In memory only the bytes of the field are read and written.
void Ref::bitfield() {
	int kind = op >> 8 & 7, m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
	bool writes = kind == 2 || kind == 4 || kind == 6 || kind == 7;
	if (k > 10 || !((writes ? CTRL_ALT | DN : CTRL | DN) >> k & 1)) illegal();
	u16 e = fetch();
	int off = e & 0x800 ? int(r[e >> 6 & 7]) : e >> 6 & 31;
	int w = (((e & 0x20 ? r[e & 7] : e) + 31) & 31) + 1, dn = e >> 12 & 7;
	u32 ones = w == 32 ? ~0u : (1u << w) - 1, f, base = 0;
	u64 all = 0;
	int sh = 0, nb = 0;
	if (!m) {
		off &= 31;
		u32 d = r[op & 7];
		f = (off ? d << off | d >> (32 - off) : d) >> (32 - w);
	} else {
		base = ea(4, CTRL).a + (off >> 3);
		int o = off & 7;
		nb = (o + w + 7) / 8;
		// the pieces the bus unit reads: up to four bytes, then a fifth
		int n1 = std::min(nb, 4);
		for (int i = 0; i < n1;) { int c = n1 - i == 4 ? 4 : n1 - i >= 2 ? 2 : 1; all = all << 8 * c | load({base + i, c, dfcode(), true, false, false, 0}); i += c; }
		if (nb == 5) all = all << 8 | rd(base + 4, 1);
		sh = 8 * nb - o - w;
		f = u32(all >> sh) & ones;
	}
	flags(N | Z | V | C, (f >> (w - 1) & 1 ? N : 0) | (f ? 0 : Z));
	u32 v = f;
	switch (kind) {
	case 0: return;
	case 1: r[dn] = f; return;
	case 3: r[dn] = f >> (w - 1) & 1 ? f | ~ones : f; return;
	case 5: {
		int i = 0;
		while (i < w && !(f >> (w - 1 - i) & 1)) i++;
		r[dn] = (e & 0x800 ? r[e >> 6 & 7] : u32(e >> 6 & 31)) + i;
		return;
	}
	case 2: v = ~f & ones; break;
	case 4: v = 0; break;
	case 6: v = ones; break;
	case 7: v = r[dn] & ones; flags(N | Z, (v >> (w - 1) & 1 ? N : 0) | (v ? 0 : Z)); break;
	}
	if (!m) {
		u32 at = u32(u64(v) << (32 - w)), am = u32(u64(ones) << (32 - w));
		if (off) { at = at >> off | at << (32 - off); am = am >> off | am << (32 - off); }
		r[op & 7] = (r[op & 7] & ~am) | at;
		return;
	}
	all = (all & ~(u64(ones) << sh)) | u64(v) << sh;
	int n1 = std::min(nb, 4);
	for (int i = 0; i < n1;) {
		int c = n1 - i == 4 ? 4 : n1 - i >= 2 ? 2 : 1;
		wr(base + i, c, u32(all >> 8 * (nb - i - c)) & mask(c));
		i += c;
	}
	if (nb == 5) wr(base + 4, 1, all & 0xFF);
}

void Ref::opf() {
	int id = op >> 9 & 7, t = op >> 6 & 7;
	if (id == 1) { fp_general(); return; }
	if (id == 2) {
		if (!(op & 0x100)) { cache_op(); return; }
		if (t == 4 && !(op & 0x20)) { super(); flow = true; return; }        // PFLUSH: nothing to flush
		if (t == 5 && !(op & 0x10) && (op & 0x18) == 0x08) { super(); flow = true; return; }   // PTEST
		fline();
	}
	if (id == 3 && !(op & 0x1C0)) {
		int ay = 8 + (op & 7);
		if ((op & 0x38) == 0x20) {
			u16 e = fetch();
			int ax = 8 + (e >> 12 & 7);
			u32 a = r[ay], b = r[ax];
			move16(a, b);
			r[ay] = a + 16;
			r[ax] = b + 16;
			return;
		}
		if (op & 0x20) fline();
		u32 abs = fetch32();
		move16(op & 8 ? abs : r[ay], op & 8 ? r[ay] : abs);
		if (!(op & 0x10)) r[ay] += 16;
		return;
	}
	if (cfg.x080 && (op & 0x3FF8) == 0x3E00) {               // PADDB Da,Db,Dd
		// shortcut: the low halves of data registers only, T033 brings AMMX and the wide registers
		u16 x = fetch();
		if ((x & 0x88FF) != 0x10) fline();
		u32 a = r[op & 7], b = r[x >> 12];
		r[x >> 8 & 7] = ((a & 0x7F7F7F7F) + (b & 0x7F7F7F7F)) ^ ((a ^ b) & 0x80808080);
		return;
	}
	fline();
}
}  // namespace ap68080
