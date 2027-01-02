// SPDX-License-Identifier: GPL-2.0-or-later
// The integer unit, the caches and the exceptions of the reference model (ap68080_ref.h).
// UM = MC68040UM (MC68040RC25A.PDF), PRM = M68000PRM.
#include "ap68080_ref.h"
#include "gen_v128.h"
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
	sr = v & (cfg.x080 ? 0xFF1F : 0xF71F);      // bit 11: the Apollo bit (apollo-bit.md)
	r[15] = sp[bank(sr)];
}

// doc/MEMORY.md section 4, "Resets": before the pins' reset and in the RESET instruction the data cache is written back and emptied;
// a reset empties both caches and writes nothing.  (A 68040 keeps its data cache in both, UM 8.2.1.)
void Ref::reset_req() { for (auto &set : dc.l) for (Line &x : set) { push(x, 5); x.v = false; } }

void Ref::reset() {
	set_sr(0x2700);
	vbr = cacr = 0;
	for (u32 &t : tt) t &= ~0x8000u;
	ic = dc = Cache{};
	stopped = halted = trace_pend = false;
	acc_errs.clear();
	irq_force = 0;
	nmi = false;                    // ipl stays: level 7 on the pins since before the reset is no edge
	mask_before = 7;
	pcr_open = false;
	pcr_ess = true;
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
	stopped = false;
	trace_pend = false;
	set_sr((sr & ~(T1 | T0)) | S);
	auto sys = [&](u32 a, int n, u32 d, bool undefined = false) {
		if (undefined) st.stores.push_back({a, n, d, true, false});
		store({a, n, 5, false, false, true, 0}, d);
	};
	const size_t errs = acc_errs.size();
	try {
		u32 a = r[15] - (fmt == 7 ? 60 : fmt == 0 ? 8 : 12);
		if (fmt == 7) {
			for (int i = 0; i < 4; i++) {
				const u8 *p = f->line + 4 * i;
				u32 v = f->push || f->wb1s ? u32(p[0]) << 24 | p[1] << 16 | p[2] << 8 | p[3] : 0;
				sys(a + 44 + 4 * i, 4, v, !f->push && !(f->wb1s && !i));
			}
			// write-backs: none but a store's that has left its instruction.  A load's instruction starts again after RTE
			for (int i = 24; i < 44; i += 4) sys(a + i, 4, f->fa, i < 40 || !f->wb1s);
			sys(a + 20, 4, f->fa);
			sys(a + 16, 4, f->wb1s);
			sys(a + 12, 4, u32(f->ssw) << 16);
			sys(a + 8, 4, 0, true);
		} else if (fmt) sys(a + 8, 4, addr);
		sys(a + 6, 2, fmt << 12 | vec * 4);
		sys(a + 2, 4, fpc);
		sys(a, 2, old);
		if ((vec == 2 || vec == 3) && acc_errs.size() > errs) throw Halt{};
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
	int vec = irq_force ? irq_vec : 24 + level;
	u16 old = sr;
	u32 at = pc;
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
}

bool Ref::irq_ok(int level) const {
	return level == 7 ? nmi || (sr >> 8 & 7) != 7 || mask_before != 7 : level > (sr >> 8 & 7) || level > mask_before;
}
bool Ref::inject_irq(int level, int vector) {
	if (level == 7) nmi = true;
	if (!irq_ok(level)) return false;
	irq_force = level;
	irq_vec = vector;
	return true;
}
void Ref::set_ipl(int level) {
	nmi = level == 7 && (nmi || ipl != 7);          // a request that goes away before it is taken is none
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
		// a trace comes before an interrupt that waits at the same boundary; that one follows at once (UM 8.2.6, table 8-4, 8.3)
		if (trace_pend) {
			trace_pend = false;
			raise(9, 2, pc, trace_addr);
			return st;
		}
		if (!acc_errs.empty()) {
			const AccErr e = acc_errs.back();
			acc_errs.pop_back();
			Fault f{};
			f.fa = e.fa; f.ssw = e.ssw; f.wb1s = e.wb1s;
			f.push = !(f.ssw & 0x100) && !f.wb1s;
			for (int i = 0; i < 16; i++) f.line[i] = e.pd[i / 4] >> (24 - 8 * (i % 4));
			raise(2, 7, pc, 0, &f);
			return st;
		}
		int lvl = irq_force ? irq_force : nmi ? 7 : ipl;
		if (irq_force || (lvl && (lvl == 7 ? nmi || (sr >> 8 & 7) != 7 : irq_ok(lvl)))) {
			mask_before = 7;
			interrupt(lvl);
			return st;
		}
		mask_before = sr >> 8 & 7;
		if (stopped) return st;
		st.insn = true;
		ipc = pc;
		int nv = new_vec;
		sr0 = sr;
		const u16 t = sr & (T1 | T0);
		std::copy_n(r, 16, r0);
		Wide w0 = w;
		ba = bb = eb = 0;
		fb = {};
		no_ind = false;
		flow = false;
		try {
			op = fetch();
			st.opw = op;
			new_vec = -1;
			exec();
			if ((t & T1) || ((t & T0) && flow)) {
				trace_pend = true;
				trace_addr = ipc;
				stopped = false;
			}
		} catch (const Fault &f) {
			// the instruction starts again after the handler: it changed no register that it needs (UM 8.4.6.7 restart)
			if (new_vec != -1 && (nv == 0 || nv == 2 || nv == 3)) throw Halt{};
			set_sr(sr0);
			std::copy_n(r0, 16, r);
			for (int i = 0; i < 16; i++) if (f.done >> i & 1) r[i] = f.v[i];
			w = w0;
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

bool Ref::berr_hit(u32 a, int n) {
	return std::erase_if(berrs, [&](u32 e) { return e - a < u32(n); });
}
bool Ref::brd(u32 a, int n, int fc, u32 &d) {
	if (berr_hit(a, n)) return false;
	return bus.read(a, n, fc, d);
}

// UM 8.4.6.2.  tt = 1: MOVE16; ma: a protected region begins inside the operand, whose first byte FA names all the same
void Ref::fault(const Acc &x, bool atc, bool ma) {
	Fault f{};
	const bool line = x.tt == 1 && x.rd;     // a MOVE16's store is reported as a long word of its own (doc/ISA.md C23)
	int size = line ? 3 : x.n == 4 ? 0 : x.n;
	f.fa = line ? x.a & ~15u : x.a;
	f.ssw = ma << 11 | atc << 10 | x.lock << 9 | (x.rd && !(x.wi && atc)) << 8 | size << 5 | line << 3 | x.fc;
	throw f;
}

// UM 3.4: the cache mode (0 write-through, 1 copyback, 2 noncachable serialized, 3 noncachable); no register
// matches: write-through.  A write to a protected region is an access error.  Data outside of fast RAM is never cached, nor is code of a device.
// off: of the part of a misaligned operand that lies in the next line; each part has its region's mode and protection (UM 8.4.6.2, MA).
int Ref::mode_of(const Acc &x, bool code, int off) {
	u32 a = x.a + off;
	bool su = x.fc & 4, nc = !bus.cached(a, code);
	for (int i = 0; i < 2; i++) {
		u32 t = tt[i + (code ? 0 : 2)];
		if (!(t & 0x8000) || ((t >> 14 & 1) == 0 && bool(t & 0x2000) != su)) continue;
		if (((a ^ t) >> 24) & ~(t >> 16) & 0xFF) continue;
		if ((t & 4) && (!x.rd || x.lock || x.wi)) fault(x, true, off);   // (in front of the read: doc/MEMORY.md section 3)
		return nc ? 2 : t >> 5 & 3;
	}
	return nc ? 2 : 0;
}

// Write a dirty line back.  It is clean then, whatever happens (UM 8.4.6.6: the frame has the data).
void Ref::push(Line &x, int) {
	bool d = x.v && x.d;
	x.d = false;
	if (!d) return;
	u32 pd[4];
	bool bad = false;
	for (int i = 0; i < 4; i++) {
		u32 v = u32(x.b[4 * i]) << 24 | x.b[4 * i + 1] << 16 | x.b[4 * i + 2] << 8 | x.b[4 * i + 3];
		pd[i] = v;
		if (!bus.write(x.tag * 16 + 4 * i, 4, 0, v)) bad = true;
	}
	if (bad) acc_errs.push_back({x.tag * 16, 3 << 5, 0, {pd[0], pd[1], pd[2], pd[3]}});
}

// Part of a read inside one line
void Ref::rd_part(const Acc &x, int mode, u32 a, int n, u8 *out) {
	if (berr_hit(a, n)) fault(x, false);   // (also of a line that is here: the core's lines are not the same)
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
			ok = bus.read((a & ~15u) + 4 * w, 4, x.fc, d);        // (an injected error waits for its operand)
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

// false: a bus error.  The rest is written, and the cache has all of it
bool Ref::wr_part(const Acc &x, int mode, u32 a, int n, const u8 *in) {
	bool ok = true;
	if (Line *l = ic.find(a)) l->v = false;      // a store into cached code drops the line (doc/ISA.md C18)
	Line *h = dc.find(a);
	bool locked = x.lock && mode < 2;
	if (h && (mode >= 2 || locked)) { push(*h, x.fc); h->v = false; h = nullptr; }
	if (!h && mode == 1 && !locked && !x.noalloc && (cacr & 0x80000000)) {
		u8 dummy;
		try { rd_part(x, mode, a & ~3u, 1, &dummy); } catch (const Fault &) {}     // allocate; with an error it goes to the bus
		h = dc.find(a);
	}
	if (h) {
		std::copy_n(in, n, h->b + (a & 15));
		if (mode == 1) { h->d = true; return true; }
	}
	while (n) {
		int k = std::min(n, 4 - int(a & 3));
		if (k == 3) k = a & 1 ? 1 : 2;
		u32 d = 0;
		for (int i = 0; i < k; i++) d = d << 8 | in[i];
		ok &= bus.write(a, k, x.fc, d);
		a += k;
		in += k;
		n -= k;
	}
	return ok;
}

u32 Ref::load(const Acc &x) {
	u8 b[4];
	int n1 = std::min(x.n, 16 - int(x.a & 15)), m = mode_of(x, false), m2 = n1 < x.n && m < 2 ? mode_of(x, false, n1) : m;
	rd_part(x, m, x.a, n1, b);
	if (n1 < x.n && m >= 2) m2 = mode_of(x, false, n1);      // (a noncachable first half is read before the second is looked at)
	if (n1 < x.n) rd_part(x, m2, x.a + n1, x.n - n1, b + n1);
	u32 v = 0;
	for (int i = 0; i < x.n; i++) v = v << 8 | b[i];
	return v;
}
// A posted store: the exception comes at the next boundary, and the handler completes the write (UM 8.4.6, normal write physical bus error)
void Ref::store_error(u32 a, int n, u16 ssw, u32 d) {
	ssw |= (n == 4 ? 0 : n) << 5;
	acc_errs.push_back({a, ssw, u16(0x80 | (ssw & 0x7F)), {std::rotr(d << (32 - 8 * n), 8 * (a & 3))}});
}
void Ref::store(const Acc &x, u32 d) {
	u8 b[4];
	int n1 = std::min(x.n, 16 - int(x.a & 15)), m = mode_of(x, false), m2 = n1 < x.n ? mode_of(x, false, n1) : m;
	for (int i = 0; i < x.n; i++) b[i] = d >> 8 * (x.n - 1 - i);
	bool ok = wr_part(x, m, x.a, n1, b);
	if (n1 < x.n) ok &= wr_part(x, m2, x.a + n1, x.n - n1, b + n1);
	if (!ok) store_error(x.a, x.n, x.fc | x.lock << 9, d);
	if (st.stores.empty() || !st.stores.back().undefined || st.stores.back().addr != x.a)
		st.stores.push_back({x.a, x.n, d, false, false});
}

// UM 4.4, 7.4.2: the read may hit the cache, a miss allocates nothing; the write invalidates a line it hits
void Ref::move16(u32 from, u32 to, bool whole) {
	if (cfg.x080 && ((from | to) & 15)) {        // 68080: any address (move16.md); all is read before the first write
		u32 d[4];
		for (int i = 0; i < 4; i++) d[i] = load({from + 4 * i, 4, dfcode(), true, false, true, 1});
		if (whole) for (int i = 0; i < 4; i++) {        // VMOVE16 is one store: if a part is protected, nothing is written.  MOVE16 is four, one after the other
			Acc x{to + 4 * i, 4, dfcode(), false, false, true, 1};
			mode_of(x, false);
			if (int n1 = 16 - (x.a & 15); n1 < 4) mode_of(x, false, n1);
		}
		for (int i = 0; i < 4; i++) store({to + 4 * i, 4, dfcode(), false, false, true, 1}, d[i]);
		return;
	}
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
		if (!bus.write(to + 4 * i, 4, x.fc, d)) store_error(to + 4 * i, 4, x.fc, d);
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
	if (is && no_ind) illegal();
	if (!(is & 3)) return base + x;                 // (4 is reserved: no indirection, as in the core and the AP68040)
	u32 od = 0;
	if ((is & 3) == 2) od = sext(fetch(), 2);
	else if ((is & 3) == 3) od = fetch32();
	return is & 4 ? rd(base, 4) + x + od : rd(base + x, 4) + od;
}

Ref::Ea Ref::ea(int size, int modes) { return ea(op >> 3 & 7, op & 7, size, modes); }
Ref::Ea Ref::ea(int mode, int reg, int size, int modes) {
	int kind = mode < 7 ? mode : 7 + reg;
	if (kind > 11 || !(modes >> kind & 1) || (eb && kind && kind != 11)) illegal();
	u32 &a = r[8 + reg];
	int step = size == 1 && reg == 7 ? 2 : size;
	switch (kind) {
	case 0: return {Ea::Reg, banked(reg, eb), 0, 0};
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
u32 Ref::get(const Ea &e, int n, bool lock, bool wi) {
	if (e.k == Ea::Reg) return gr(e.reg) & mask(n);
	if (e.k == Ea::Imm) return e.imm;
	return load({e.a, n, dfcode(), true, lock, false, 0, wi});
}
void Ref::put(const Ea &e, int n, u32 v, bool lock) {
	if (e.k == Ea::Reg) set_d(e.reg, n, v);
	else store({e.a, n, dfcode(), false, lock, false, 0}, v & mask(n));
}
void Ref::set_d(int n, int size, u32 v) {
	if (n >= 40) w.b[n - 40] = v;
	else if (n >= 16) w.e[n - 16] = (w.e[n - 16] & ~u64(mask(size))) | (v & mask(size));
	else if (n >= 8) r[n] = sext(v, size);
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
		if (op & 0x100) { if (!cfg.x080) illegal(); bank_prefix(); break; }
		u32 v = sext(op, 1);
		set_d(banked(op >> 9 & 7, bb), 4, v);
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
		else bitop(op >> 6 & 3, gr(banked(kind, ba)), false);
		return;
	}
	if (kind == 4) { u32 b = fetch(); bitop(op >> 6 & 3, b, true); return; }
	auto legal = [&](int modes) {                    // the operation word decides before anything is read
		int m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
		if (k > 11 || !(modes >> k & 1)) illegal();
	};
	if (kind == 7 && (op & 0xC0) != 0xC0) { moves(); return; }
	if ((op & 0xC0) == 0xC0) {
		if (vmove()) return;
		if (kind < 3) chk2();
		else if (kind == 3) {                        // ADDIW.L (addiw.md)
			if (!cfg.x080) illegal();
			legal(DATA_ALT);
			u32 imm = sext(fetch(), 2);
			Ea e = ea(4, DATA_ALT);
			put(e, 4, add(modify(e, 4), imm, 4, false));
		}
		else if ((op & 0x3F) == 0x3C && kind != 5) cas2();
		else cas();
		return;
	}
	int n = size_of(op);
	bool logic = kind == 0 || kind == 1 || kind == 5;
	if (logic && (op & 0x3F) == 0x3C) {              // to CCR, to SR
		if (n == 4) illegal();
		if (n == 2) {
			// 68080: a user program may set and clear the Apollo bit, by these two words only (apollo-bit.md)
			if (!(cfg.x080 && ((kind == 0 && ifetch(pc) == 0x0800) || (kind == 1 && ifetch(pc) == 0xF7FF)))) super();
			flow = true;
		}
		u16 v = fetch() & (n == 1 ? 0xFF : 0xFFFF), s = n == 1 ? sr & 0xFF : sr;
		v = kind == 0 ? s | v : kind == 1 ? s & v : s ^ v;
		set_sr(n == 1 ? (sr & 0xFF00) | v : v);
		return;
	}
	u32 imm = 0;
	legal(kind == 6 ? DATA & ~IMM : DATA_ALT);
	imm = n == 4 ? fetch32() : fetch() & mask(n);
	Ea e = ea(n, DATA);
	u32 d = modify(e, n, kind != 6);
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
	u32 v = modify(e, n, kind), m = 1u << (bit & (dn ? 31 : 7));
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
	if (cfg.x080 && move080()) return;
	int n = size_of(op), m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
	if (k > 8 || !(MEM_ALT >> k & 1)) illegal();
	super();
	u16 e = fetch();
	flow = true;
	Ea a = ea(n, MEM_ALT);
	int fc = e & 0x800 ? dfc : sfc, reg = e >> 12;
	// UM 8.4.6.7: program space is a data reference here; the alternate codes 0, 3, 4, 7 go to memory
	// as data too, and the bus and the frame show 1 or 5 (doc/ISA.md 4.1)
	Acc x{a.a, n, (fc & 4) | 1, !(e & 0x800), false, false, 0};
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
	// 68080: MOVIW.L #,<ea>; MOVE.B with an address register is MOVE.L with a B register (moviw.md, movea-bn.md, move-bn.md)
	bool iw = cfg.x080 && (op & 0xF03F) == 0x303D, to_b = cfg.x080 && n == 1 && k == 1, from_b = cfg.x080 && n == 1 && (op & 0x38) == 8;
	if (k > 8 || (k == 1 && ((n == 1 && !to_b) || iw || from_b || bb)) || (k && bb) || (from_b && ba)) illegal();
	int modes = n == 1 ? DATA : ALL;
	if (iw || to_b || from_b) n = 4;
	eb = ba;
	u32 v = iw ? sext(fetch(), 2) : from_b ? w.b[op & 7] : get(ea(n, modes), n);
	eb = bb;
	Ea d = to_b ? Ea{Ea::Reg, 40 + dr, 0, 0} : ea(dm, dr, n, ALT);
	put(d, n, v);
	if (k != 1) nz(v, n);
}

void Ref::op4() {
	int n = size_of(op), kind = op >> 8 & 15, reg = op & 7, x = banked(reg, eb);      // x: the data register of the one-register forms
	if (op & 0x100) {                                // CHK, LEA, EXTB
		if ((op & 0x1C0) == 0x1C0) {
			if ((op & 0xFF8) == 0x9C0) { u32 v = sext(gr(x), 1); set_d(x, 4, v); nz(v, 4); return; }
			if (cfg.x080 && ((op & 0xFF8) == 0xBC0 || (op & 0xFF8) == 0xDC0)) {      // EXTUB, EXTUW (extub-extuw.md)
				u32 v = gr(x) & mask(op & 0x200 ? 1 : 2);
				set_d(x, 4, v);
				nz(v, 4);
				return;
			}
			if (cfg.x080 && (op & 0x38) == 8) { r[8 + (op >> 9 & 7)] = w.b[reg]; return; }        // LEA (Bn),An (lea-bn.md)
			u32 a = ea(4, CTRL).a;
			r[8 + (op >> 9 & 7)] = a;
			return;
		}
		if (cfg.x080 && (op & 0x1C0) == 0x140) { w.b[op >> 9 & 7] = ea(4, CTRL).a; return; }     // LEA <ea>,Bn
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
		if (!cfg.x080) super();                      // (move-sr.md)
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
		u32 v = modify(e, n);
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
			put(e, 1, bcd_sub(0, modify(e, 1)));
			return;
		}
		if ((op & 0xF8) == 0x40) { u32 v = gr(x) >> 16 | gr(x) << 16; set_d(x, 4, v); nz(v, 4); return; }
		if ((op & 0xF8) == 0x48) throw Trap{4, 0, ipc, 0};     // BKPT
		if ((op & 0xC0) == 0x40) { u32 a = ea(4, CTRL).a; pushl(a); return; }
		if ((op & 0xF8) == 0x80) { set_d(x, 2, sext(gr(x), 1)); nz(gr(x), 2); return; }
		if ((op & 0xF8) == 0xC0) { set_d(x, 4, sext(gr(x), 2)); nz(gr(x), 4); return; }
		movem(false);
		return;
	case 0xC:
		if (cfg.x080 && (op & 0xF0) == 0xC0) perm();
		else if (op & 0x80) movem(true);
		else mul_div_l();
		return;
	case 0xE:
		if (cfg.x080 && !(op & 0xC0)) {              // CMPIW.L (cmpiw.md)
			int m = op >> 3 & 7;
			if (m == 1 || (m == 7 && reg > 3)) illegal();
			u32 imm = sext(fetch(), 2);
			sub(get(ea(4, DATA & ~IMM), 4), imm, 4, false, true);
			return;
		}
		break;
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
		if (reg == 2 || reg == 3) { if (!cfg.x080 || reg == 3) super(); movec(reg == 3); return; }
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
	case 0: super(); reset_req(); pcr_open = false; bus.reset_out(); return;      // (PCR: for a reboot by software)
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
		if (fmt == 1) { r[15] = a + 8; set_sr(s); std::copy_n(r, 16, r0); sr0 = sr; continue; }     // (a fault from here on starts at the next frame)
		x = {a + 2, 4, 5, true, false, true, 0};
		u32 t = load(x);
		if (fmt == 7) {                                  // (part of EA, and the SSW: read, not used)
			x = {a + 10, 4, 5, true, false, true, 0};
			load(x);
		}
		r[15] = a + (fmt == 0 ? 8 : fmt == 7 ? 60 : 12);
		set_sr(s);
		if (t & 1) throw Trap{3, 2, ipc, t & ~1u};
		pc = t;
		// (CP, CU, CT and CM are never set by this model's frames; a handler that sets them is not modelled)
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
	case 0x808:
		if (cfg.x080 && (cfg.pcr_mode == 2 || pcr_open)) return 0x04400100 | pcr_ess;
		break;
	case 0x81C: case 0x81D:                                          // ACC0, ACC1: the middle 32 bits; reading clears (mac.md)
		if (!cfg.x080) break;
		u32 v = u32(w.acc[c & 1] >> 8);
		w.acc[c & 1] = 0;
		return v;
	}
	super();                                                         // (on a 68080 a user program gets here: movec.md)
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
	case 0x808:                                                      // only ESS can change; the rest is decision D4's proposal
		if (!cfg.x080 || !(cfg.pcr_mode == 2 || (cfg.pcr_mode == 1 && (pcr_open || v == PCR_KEY)))) illegal();
		pcr_open = true;
		pcr_ess = v & 1;
		break;
	case 0x81C: case 0x81D:
		if (!cfg.x080) illegal();
		w.acc[c & 1] = int64_t(int(v)) * 256;
		break;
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
	else a = ea(n, CTRL).a;
	u32 v[16];
	int i = 0;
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
		for (; i < 16; i++) if (list >> i & 1) {
			if (load_) v[i] = sext(rd(a, n), n);
			else wr(a, n, r[i] & mask(n));
			a += n;
		}
		if (load_) for (int i = 0; i < 16; i++) if (list >> i & 1) r[i] = v[i];
		if (m == 3) an = a;
	} catch (Fault &f) {
		// UM: SSW CM, and RTE goes on with the address in the frame.  Here the instruction starts again, so what gives its address
		// keeps its value; the registers before the one that failed have been loaded
		if (load_) {
			u16 x = ifetch(ipc + 4);
			bool full = x & 0x100, idx = m == 6 || k == 10;
			f.done = list & ((1 << i) - 1);
			if (m != 7 && !(idx && full && x & 0x80)) f.done &= ~(0x100 << (op & 7));
			if (idx && !(full && x & 0x40)) f.done &= ~(1 << (x >> 12));
			std::copy_n(v, 16, f.v);
		}
		throw;
	}
}

void Ref::mul_div_l() {
	if (cfg.x080 && !(op & 0x40) && (ifetch(pc) & 0x20)) { mac(); return; }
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
		if (cfg.x080 && (op & 0xF8) == 8) { w.b[op & 7] += op & 0x100 ? -q : q; return; }      // ADDQ.L #,Bn (addq-bn.md)
		Ea e = ea(n, n == 1 ? DATA_ALT : ALT);
		if (e.k == Ea::Reg && e.reg >= 8) { r[e.reg] += op & 0x100 ? -q : q; return; }
		u32 v = modify(e, n);
		put(e, n, op & 0x100 ? sub(v, q, n, false, false) : add(v, q, n, false));
		return;
	}
	if ((op & 0x38) == 0x08) {
		u32 b = pc, t = b + sext(fetch(), 2);
		int n = cfg.x080 && (t & 1) ? 4 : 2;         // 68080: bit 0 of the displacement: all of Dn counts (dbcc-l.md)
		if (n == 4) t--;
		if (t & 1) throw Trap{3, 2, ipc, t & ~1u};
		if (cond(c)) return;
		int x = banked(op & 7, eb);
		u32 v = (gr(x) - 1) & mask(n);
		set_d(x, n, v);
		if (v != mask(n)) jump(t, ipc);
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
	else if (cfg.x080 && (d & 1)) d ^= 0x81;         // 68080: 128 further (bcc-s-plus.md)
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
	u32 v = modify(e, n, op & 0x100) | (r[dn] & mask(n));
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
		put(e, n, calc(modify(e, n), r[dn], false));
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
	u32 v = modify(e, n) ^ (gr(banked(dn, ba)) & mask(n));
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
	case 0x180: if (cfg.x080) { sub(r[dn], w.b[ry], 4, false, true); return; }          // CMP.L Bn,Dn (cmp-bn.md)
	}
	Ea e = ea(n, op & 0x100 ? MEM_ALT : DATA);
	u32 v = modify(e, n, op & 0x100) & r[dn] & mask(n);
	nz(v, n);
	if (op & 0x100) put(e, n, v);
	else set_d(dn, n, v);
}

void Ref::ope() {
	if ((op & 0xC0) == 0xC0) {
		if (op & 0x800) { bitfield(); return; }
		Ea e = ea(2, MEM_ALT);
		put(e, 2, shift(op >> 9 & 3, op & 0x100, modify(e, 2), 1, 2));
		return;
	}
	int n = size_of(op), c = op >> 9 & 7, x = banked(op & 7, eb);
	c = op & 0x20 ? gr(banked(c, ba)) & 63 : c ? c : 8;
	set_d(x, n, shift(op >> 3 & 3, op & 0x100, gr(x), c, n));
}

// Bit fields.  In memory only the bytes of the field are read and written.
void Ref::bitfield() {
	int kind = op >> 8 & 7, m = op >> 3 & 7, k = m < 7 ? m : 7 + (op & 7);
	bool writes = kind == 2 || kind == 4 || kind == 6 || kind == 7;
	if (k > 10 || !((writes ? CTRL_ALT | DN : CTRL | DN) >> k & 1) || (eb && k)) illegal();
	u16 e = fetch();
	int off = e & 0x800 ? int(r[e >> 6 & 7]) : e >> 6 & 31;
	int w = (((e & 0x20 ? r[e & 7] : e) + 31) & 31) + 1, dn = e >> 12 & 7;
	u32 ones = w == 32 ? ~0u : (1u << w) - 1, f, base = 0;
	u64 all = 0;
	int sh = 0, nb = 0;
	if (!m) {
		off &= 31;
		u32 d = gr(banked(op & 7, eb));
		f = (off ? d << off | d >> (32 - off) : d) >> (32 - w);
	} else {
		base = ea(4, CTRL).a + (off >> 3);
		int o = off & 7;
		nb = (o + w + 7) / 8;
		// the pieces the bus unit reads: up to four bytes, then a fifth
		int n1 = std::min(nb, 4);
		for (int i = 0; i < n1;) { int c = n1 - i == 4 ? 4 : n1 - i >= 2 ? 2 : 1; all = all << 8 * c | load({base + i, c, dfcode(), true, false, false, 0, writes}); i += c; }
		if (nb == 5) all = all << 8 | load({base + 4, 1, dfcode(), true, false, false, 0, writes});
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
		int x = banked(op & 7, eb);
		set_d(x, 4, (gr(x) & ~am) | at);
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
		if (op & 0x20) {
			if (cfg.x080 && (op & 0x18) == 0x10 && !(fetch() & 0x100)) return;     // TOUCH d8(An,Xn): a hint (touch.md)
			fline();
		}
		u32 abs = fetch32();
		move16(op & 8 ? abs : r[ay], op & 8 ? r[ay] : abs);
		if (!(op & 0x10)) r[ay] += 16;
		return;
	}
	if (id == 7 && cfg.x080) { ammx(); return; }
	fline();
}

//------------------------------------------------------------------------- 68080: BANK, PERM, the $0E00 group, MAC
// Pages of the 68080 manual, ApolloKnowledgeBase core/cpu-68080/prm/.  A bank selects E0-E23 in place of D0-D7.

// bank.md; the instructions it may precede: integer-unit.md.  AA: the source, BB: the destination or the only register.
void Ref::bank_prefix() {
	const int third = (op >> 1 & 0x18) | (op >> 9 & 7);     // CCccc: the destination of three operands, by xor (bank-prefix.md)
	if ((op & 0xC0) || (third && cfg.fpu_bank < 2)) illegal();       // longer instructions: no document says what they do
	ba = op >> 2 & 3;
	eb = bb = op & 3;
	op = fetch();
	if (third && op >> 12 != 0xF) illegal();
	int kind = op >> 9 & 7, size = op >> 6 & 3, mode = op >> 3 & 7, k = op >> 8 & 15;
	bool ok = false;
	switch (op >> 12) {
	case 0x0:
		if (op & 0x100) ok = mode != 1 && size != 1;                        // BTST, BCLR, BSET
		else ok = kind == 4 ? size != 1 : kind != 7 && size != 3 && (op & 0x3F) != 0x3C;
		break;
	case 0x1: case 0x2: case 0x3: ok = true; break;
	case 0x4: {
		int f = op & 0xFF8;
		ok = (size != 3 && (k == 0 || k == 2 || k == 4 || k == 6 || k == 0xA)) || f == 0x840 || f == 0x880 || f == 0x8C0 ||
		     f == 0x9C0 || f == 0xBC0 || f == 0xDC0 || (f & 0xFF0) == 0xCC0;
		break;
	}
	case 0x5: ok = size == 3 && (op & 0x3F) < 0x3A; break;
	case 0x7: ok = !(op & 0x100); break;
	case 0xB: ok = (op & 0x100) && size != 3 && mode != 1; break;           // EOR
	case 0xE: ok = size != 3 || ((op & 0x800) && !(op & 0x100)); break;     // BFTST, BFCHG, BFCLR, BFSET
	case 0xF:
		if ((ok = cfg.fpu_bank && (op & 0xFC0) == 0x200)) {
			u16 x = ifetch(pc);
			const int cls = x >> 13;
			fb = {true, cls != 3, 8 * ba, 8 * (cls == 3 ? ba : bb), third};
			ok = fp_bank_ok(x) && !(third && (cls == 3 || (x & 0x38) == 0x38)) && !(ba && cls == 2) && !(bb && cls == 3 && bb != ba);
			ba = bb = eb = 0;                                                  // (an address and a data register are the usual ones)
		}
		break;
	}
	if (!ok) illegal();
	exec();
}

// perm.md: bytes 0 to 3 are the source's, 4 to 7 the destination's
void Ref::perm() {
	u16 e = fetch();
	auto reg = [](int n, int bank) { return bank ? banked(n & 7, bank) : n; };
	int d = reg(e >> 12, bb);
	u64 both = u64(gr(reg(op & 15, ba))) << 32 | gr(d);
	u32 v = 0;
	for (int i = 9; i >= 0; i -= 3) v = v << 8 | (both >> (56 - 8 * (e >> i & 7)) & 0xFF);
	set_d(d, 4, v);
}

// <nea> (address-modes.md): <ea>, and a bank for a data register
Ref::Ea Ref::nea(int size, int bank, bool dest, bool mem_only) {
	int m = op >> 3 & 7, modes = (dest ? ALT : ALL) & (mem_only ? ~(DN | AN | IMM) : ~0);
	if (m && bank) illegal();
	Ea e = ea(size, modes);
	if (!m) e.reg = banked(e.reg, bank);
	return e;
}

// movex.md, moveh.md, move2.md, clr8.md.  What none of them describes is a MOVES, as on the 68040 (doc/ISA.md C15).
bool Ref::move080() {
	u16 e = ifetch(pc);
	int n = size_of(op), a = e >> 8 & 3, b = e >> 6 & 3, low = e & 0x3F;
	bool out = e & 0x800;
	no_ind = true;                                   // the $0E00 forms have no ([...]) (new-instructions-core-12893.md)
	auto reg = [&](int x, int bank) { if (x >= 8 && (bank || n == 1)) illegal(); return banked(x, bank); };
	if ((e & 0xFCFF) == 0x081E && n < 4) {           // CLR8, CLR16
		fetch();
		u32 at = nea(8 * n, a, true, true).a;
		for (int i = 0; i < 8 * n; i += 4) wr(at + i, 4, 0);
		return true;
	}
	if ((e & 0x400) || low == 0x11) {                // MOVE2; without bit 10: the format of the cores up to 12880
		bool now = e & 0x400;
		int r1 = reg(e >> 12, now ? b : 0), r2 = now ? reg(e & 15, e >> 4 & 3) : reg(e >> 6 & 15, 0);
		fetch();
		if (!now) a = 0;
		u32 v1 = gr(r1) & mask(n), v2 = gr(r2) & mask(n), at = nea(2 * n, a, out, true).a;
		if (out) { wr(at, n, v1); wr(at + n, n, v2); }
		else {
			v1 = rd(at, n);
			v2 = rd(at + n, n);
			set_d(r1, n, v1);
			set_d(r2, n, v2);
		}
		// the flags of two MOVEs, one after the other
		if (out || r1 < 8 || r1 > 15) nz(v1, n);
		if (out || r2 < 8 || r2 > 15) nz(v2, n);
		return true;
	}
	if ((low != 0x10 || n == 1) && (low != 0x13 || n != 2)) return no_ind = false;
	int x = reg(e >> 12, b), to;
	fetch();
	Ea m = nea(n, a, out, false);
	u32 v = out ? gr(x) : get(m, n);
	if (low == 0x13) {                               // MOVEH: the upper word of the register
		if (out) put(m, 2, v >>= 16);
		else set_d(x, 4, v << 16 | (gr(x) & 0xFFFF));
	} else {                                         // MOVEX: bytes the other way round
		v = n == 4 ? __builtin_bswap32(v) : __builtin_bswap16(v);
		if (out) put(m, n, v);
		else set_d(x, n, v);
	}
	to = !out ? x : m.k == Ea::Reg ? m.reg : 0;
	if (to < 8 || to > 15) nz(v, n);
	return true;
}

// mac.md: a signed 64-bit product, of which the accumulator takes what is left of bit 24
void Ref::mac() {
	u16 e = fetch();
	int type = e >> 10 & 3, scale = e >> 2 & 3, a = e & 1, b = e >> 4 & 1;
	if ((e & 0x8002) || type == 2 || scale == 2 || (type == 1 && a == b)) illegal();
	int64_t s = int(get(nea(4, e >> 8 & 3, false, false), 4));
	__int128 p = (__int128)(s * int(gr(banked(e >> 12 & 7, e >> 6 & 3)))) << 1;
	int64_t v = int64_t(p >> (scale == 1 ? 24 : scale == 3 ? 26 : 25));
	auto acc = [&](int n, bool minus) { w.acc[n] = int64_t(u64(w.acc[n] + (minus ? -v : v)) << 16) >> 16; };
	acc(a, type == 3);
	if (b != a) acc(b, type != 0);
}

//---------------------------------------------------------------------------------------------------- 68080: AMMX
// ammx-format.md and the page of each instruction.  An encoding that no page describes: vector 11, before anything is done.
namespace {
template<class F> u64 lanes(int bits, u64 a, u64 b, F f) {
	u64 o = 0, ones = ~0ull >> (64 - bits);
	for (int s = 0; s < 64; s += bits) o |= (u64(f(int64_t(a >> s & ones), int64_t(b >> s & ones))) & ones) << s;
	return o;
}
u32 rgb565_to_888(u32 p) {                           // unpack1632.md: the top bits again below
	u32 r = p >> 11 & 31, g = p >> 5 & 63, b = p & 31;
	return (r << 3 | r >> 2) << 16 | (g << 2 | g >> 4) << 8 | (b << 3 | b >> 2);
}
u64 rgb888_to_565(u32 p) { return (p >> 8 & 0xF800) | (p >> 5 & 0x7E0) | (p >> 3 & 0x1F); }      // pack3216.md
const v128::Row *v128_row(int b, int code) {          // b: B and bits 15-12 of the second word; null: no such instruction
	static const auto first = [] {
		std::array<u8, 256> t;
		t.fill(0xFF);
		for (int i = std::size(v128::rows); i--;) t[v128::rows[i].code] = i;
		return t;
	}();
	for (size_t i = first[code]; i < std::size(v128::rows) && v128::rows[i].code == code; i++)
		if (v128::rows[i].b < 0 || v128::rows[i].b == b) return &v128::rows[i];
	return nullptr;
}
}

void Ref::store_q(u32 a, u64 v, int m) {
	if (m < 0) {
		if (cfg.lsw16) { u8 b[8]; for (int i = 0; i < 8; i++) b[i] = v >> 8 * (7 - i); wr_v(a, b, 8); return; }
		wr(a, 4, v >> 32); wr(a + 4, 4, u32(v)); return;
	}
	for (int i = 0; i < 2; i++, a += 4) {            // (the core reads and writes all eight bytes, a long word at a time)
		u32 k = 0;
		for (int j = 0; j < 4; j++) k = k << 8 | (m & 0x80 >> (4 * i + j) ? 0xFF : 0);
		wr(a, 4, (rd(a, 4) & ~k) | (u32(v >> 32 * (1 - i)) & k));
	}
}

void Ref::ammx() {
	u16 x = fetch();
	if (cfg.ammx128 && (op & 0x3F) != 0x3F) if (auto *t = v128_row((op >> 3 & 16) | x >> 12, x & 0xFF)) { ammx128(x, *t); return; }
	int code = x & 0xFF, mode = op >> 3 & 7, ry = op & 7, bn = (op >> 3 & 16) | x >> 12, dn = (op >> 2 & 16) | (x >> 8 & 15);
	bool hi = op & 0x100, reg = mode < 2;
	int vn = hi << 4 | (op & 15);                     // <vea> as a register
	if ((op & 0x3F) == 0x3F) {                        // vperm.md
		if (x & 0xF0) fline();
		u64 a = q(hi << 4 | (x & 15)), b = q(bn), o = 0;
		u32 sel = fetch32();
		for (int i = 28; i >= 0; i -= 4) o = o << 8 | ((sel >> i & 8 ? b : a) >> (56 - 8 * (sel >> i & 7)) & 0xFF);
		set_q(dn, o);
		return;
	}
	bool quad = !(op & 0x33) && !bn, pair = !(dn & 1);                      // quad: D0, D4, E0, ... E20
	bool dest = (code >= 4 && code <= 7) || (code >= 0x24 && code <= 0x26);
	bool ok = mode < 7 || (dest ? !hi && ry < 2 : ry == 4 || (!hi && ry < 4));
	switch (code) {
	case 0x01: ok &= bn < 2; break;                                         // LOAD, LOADI
	case 0x04: ok &= dn < 2; break;                                         // STORE, STOREI
	case 0x02: case 0x03: ok &= quad && pair; break;
	case 0x2A: ok &= quad; break;
	case 0x1C: case 0x1D: ok &= pair; break;
	case 0x1E: ok &= pair && !bn; break;
	case 0x26: ok &= dn < 16; break;
	case 0x28: ok &= !bn; break;
	case 0x05: case 0x06: case 0x07: case 0x08: case 0x09: case 0x0A: case 0x0B: case 0x0C:
	case 0x10: case 0x11: case 0x12: case 0x13: case 0x14: case 0x15: case 0x16: case 0x17:
	case 0x18: case 0x19: case 0x1A: case 0x1B: case 0x20: case 0x21: case 0x22: case 0x23: case 0x24: case 0x25: case 0x29:
	case 0x2C: case 0x2D: case 0x2E: case 0x2F: case 0x30: case 0x31: case 0x32: case 0x33: case 0x34: case 0x35: case 0x36: case 0x37:
	case 0x38: case 0x39: break;
	default: ok = false;
	}
	if (!ok) fline();

	auto address = [&]() -> u32 {
		if (mode == 7) return ea(8, CTRL).a;
		u32 &an = hi ? w.b[ry] : r[8 + ry];
		switch (mode) {
		case 2: return an;
		case 3: return (an += 8) - 8;
		case 4: return an -= 8;
		case 5: return an + sext(fetch(), 2);
		default: return index(an);
		}
	};
	const u64 b = q(bn), d = q(dn);
	if (dest) {
		u64 v = b;
		int m = -1;                                                         // no mask
		auto when = [&](int bytes, auto f) {                                // the lanes for which f holds are written
			m = 0;
			for (int i = 0; i < 8; i++) m = m << 1 | bool(f(u32(b >> (64 - 8 * bytes * (i / bytes + 1))) & mask(bytes)));
		};
		switch (code) {
		case 0x04:
			if (dn) {                                                       // storei.md
				int n = b & 63;
				v = n < 8 ? q(n) : n < 16 ? r[n] : n < 24 ? w.b[n - 16] : n < 40 ? 0 : w.e[n - 40];
			}
			break;
		case 0x05: m = d & 0xFF; break;                                     // storem.md
		case 0x24: m = int(d) <= 0 ? 0 : int(d) > 7 ? 0xFF : 0xFF00 >> int(d) & 0xFF; break;      // storec.md
		case 0x25: m = 0; for (int i = 56; i >= 0; i -= 8) m = m << 1 | !(d >> i & 1); break;     // storeilm.md
		case 0x26:                                                          // storem3.md
			switch (x >> 8 & 3) {
			case 0: when(4, [](u32 p) { return p >> 31; }); break;
			case 1: when(1, [](u32 p) { return p != 0; }); break;
			case 2: when(2, [](u32 p) { return p != 0xF81F; }); break;
			case 3: when(2, [](u32 p) { return !(p >> 15); }); break;
			}
			break;
		case 0x06: case 0x07: {
			v = 0;
			for (u64 s : {b, d}) {
				if (code == 0x07) v = v << 32 | rgb888_to_565(s >> 32) << 16 | rgb888_to_565(u32(s));
				else for (int i = 48; i >= 0; i -= 16) v = v << 8 | std::clamp<int>(int16_t(s >> i), 0, 255);      // packuswb.md
			}
			break;
		}
		}
		if (reg) set_q(vn, v);
		else store_q(address(), v, m);
		return;
	}

	u64 a;
	if (reg) a = q(vn);
	else if (mode == 7 && ry == 4) {
		if (hi) a = fetch() * 0x0001000100010001ull;
		else { a = u64(fetch32()) << 32; a |= fetch32(); }
	} else { u32 at = address(); a = u64(rd(at, 4)) << 32; a |= rd(at + 4, 4); }

	int bits = code & 1 ? 16 : 8, max = (1 << bits) - 1;
	auto sg = [&](int64_t v) { return int(v << (64 - bits) >> (64 - bits)); };
	u64 o = 0;
	switch (code) {
	case 0x01:
		if (bn) {                                                           // loadi.md
			int n = d & 63;
			if (n < 8) set_q(n, a);
			else if (n < 16) r[n] = u32(a);
			else if (n < 24) w.b[n - 16] = u32(a);
			else if (n >= 40) w.e[n - 40] = a;
			return;
		}
		o = a;
		break;
	case 0x02: case 0x03: {                                                 // trans.md
		u64 o2 = 0;
		int s = code == 0x02 ? 48 : 16;
		for (int i = 0; i < 4; i++) { o = o << 16 | (q(vn + i) >> s & 0xFFFF); o2 = o2 << 16 | (q(vn + i) >> (s - 16) & 0xFFFF); }
		set_q(dn + 1, o2);
		break;
	}
	case 0x08: o = a & b; break;
	case 0x09: o = a | b; break;
	case 0x0A: o = a ^ b; break;
	case 0x0B: o = ~a & b; break;                                           // pandn.md
	case 0x0C: o = lanes(8, a, b, [](int64_t p, int64_t q) { return (p + q + 1) >> 1; }); break;
	case 0x10: case 0x11: o = lanes(bits, a, b, [](int64_t p, int64_t q) { return q + p; }); break;
	case 0x12: case 0x13: o = lanes(bits, a, b, [](int64_t p, int64_t q) { return q - p; }); break;
	case 0x14: case 0x15: o = lanes(bits, a, b, [&](int64_t p, int64_t q) { return std::min<int64_t>(q + p, max); }); break;
	case 0x16: case 0x17: o = lanes(bits, a, b, [](int64_t p, int64_t q) { return std::max<int64_t>(q - p, 0); }); break;
	case 0x18: case 0x1A: case 0x1B:                                        // pmul.md
		o = lanes(16, a, b, [&](int64_t p, int64_t q) { return int16_t(p) * int16_t(q) >> (code == 0x18 ? 8 : code == 0x1A ? 16 : 0); });
		break;
	case 0x19:                                                              // pmula.md
		for (int s : {32, 0}) {
			u32 p = a >> s, t = b >> s, alpha = p >> 24, v = t & 0xFFFFFF;
			if (alpha != 255) v = u32(lanes(8, p & 0xFFFFFF, t & 0xFFFFFF, [&](int64_t c, int64_t e) { return std::min<int64_t>(c + (alpha * e >> 8), 255); }));
			o |= u64(v) << s;
		}
		break;
	case 0x1C: case 0x1D:                                                   // bfly.md
		o = lanes(bits, a, b, [](int64_t p, int64_t q) { return q + p; });
		set_q(dn + 1, lanes(bits, a, b, [](int64_t p, int64_t q) { return q - p; }));
		break;
	case 0x1E:
		o = u64(rgb565_to_888(a >> 48)) << 32 | rgb565_to_888(a >> 32 & 0xFFFF);
		set_q(dn + 1, u64(rgb565_to_888(a >> 16 & 0xFFFF)) << 32 | rgb565_to_888(a & 0xFFFF));
		break;
	case 0x20: case 0x21: o = lanes(bits, a, b, [](int64_t p, int64_t q) { return -(q == p); }); break;      // pcmpccb.md, pcmpccw.md
	case 0x22: case 0x23: o = lanes(bits, a, b, [](int64_t p, int64_t q) { return -(q > p); }); break;
	case 0x2C: case 0x2D: o = lanes(bits, a, b, [&](int64_t p, int64_t q) { return -(sg(q) >= sg(p)); }); break;
	case 0x2E: case 0x2F: o = lanes(bits, a, b, [&](int64_t p, int64_t q) { return -(sg(q) > sg(p)); }); break;
	case 0x28: for (int i = 0; i < 64; i++) o |= (a >> i & 1) << (i % 8 * 8 + i / 8); break;                 // c2p.md
	case 0x29: o = (a & b) | (d & ~b); break;                               // bsel.md
	case 0x2A:                                                              // minterm.md
		for (int i = 0; i < 64; i++) o |= (q(vn + 3) >> ((q(vn) >> i & 1) << 2 | (q(vn + 1) >> i & 1) << 1 | (q(vn + 2) >> i & 1)) & 1) << i;
		break;
	case 0x30: case 0x31: o = lanes(bits, a, b, [&](int64_t p, int64_t q) { return std::min(sg(p), sg(q)); }); break;
	case 0x32: case 0x33: o = lanes(bits, a, b, [](int64_t p, int64_t q) { return std::min(p, q); }); break;
	case 0x34: case 0x35: o = lanes(bits, a, b, [&](int64_t p, int64_t q) { return std::max(sg(p), sg(q)); }); break;
	case 0x36: case 0x37: o = lanes(bits, a, b, [](int64_t p, int64_t q) { return std::max(p, q); }); break;
	case 0x38: o = b << (a & 63); break;                                    // lsdq.md (its table; the decoder sheet has them swapped)
	case 0x39: o = b >> (a & 63); break;
	}
	set_q(dn, o);
}

//---------------------------------------------------------------------------------------- 68080: AMMX in 128 bits (T087)
// ammx-format.md of core 13012 and the page of each instruction; the codes: tools/v128.py.  V registers are 16 bytes, byte 0 at the
// lowest address.  What traps, and what Apollo leaves open: plan/in-progress/T087-design.md section 2.
void Ref::rd_v(u32 a, u8 *p, int n) {
	for (int k = std::min(n, 4); n > 0; n -= k, a += k) for (u32 d = rd(a, k), i = k; i--;) *p++ = d >> 8 * i;
}
// bit i of on: byte i is written.  Protection is looked at before the first byte, and for all bytes of the operand, written or not: the frame has the
// first long word that is protected, as the core has it
void Ref::wr_v(u32 a, const u8 *p, int n, u32 on) {
	for (int i = 0; i < n; i += 4) {
		Acc x{a + i, 4, dfcode(), false, false, false, 0};
		mode_of(x, false);
		if (int n1 = 16 - (x.a & 15); n1 < 4) mode_of(x, false, n1);
	}
	for (int i = 0, k; i < n; i += k) {
		k = n - i >= 4 && (on >> i & 15) == 15 ? 4 : 1;
		u32 d = 0;
		for (int j = 0; j < k; j++) d = d << 8 | p[i + j];
		if (on >> i & 1) wr(a + i, k, d);
	}
}

void Ref::ammx128(u16 x, const v128::Row &t) {
	using namespace v128;
	const int mode = op >> 3 & 7, ry = op & 7, k = mode < 7 ? mode : 7 + ry;
	const bool hi = op & 0x100, mem = k >= 2 && k <= 10;
	int bn = (op >> 3 & 16) | x >> 12, dn = (op >> 2 & 16) | (x >> 8 & 15);
	const bool list = t.kind == LIST_V || t.kind == LIST_D || t.kind == LIST_A;
	const bool to_ea = t.kind == STORE || t.op == O_ST;
	if (t.kind == LIST_A) { bn &= 15; dn &= 15; }           // addrstm.md: the same registers with B = 1 or D = 1

	bool ok = k <= 11 && !(mem && hi && (t.kind != LIST_A || mode == 7)) && !(to_ea && k >= 9) && !(k == 11 && hi);
	if (list) ok &= mem && bn + dn < (t.kind == LIST_A ? 16 : 32);
	if (t.kind == MASK) ok &= mem;
	if (t.kind == SPLAT) ok &= k != 11;
	if (t.kind == PAIR) ok &= dn < 31;
	if (t.kind == TEX) ok &= mode == 5 || mode == 6;
	if (!ok) fline();

	auto data = [](int n) { return n < 8 ? n : n + 8; };    // D0-D7, D8-D31 as gr() and set_d() number them
	if (t.kind == TEX) {                                    // tex.md
		const u16 e = fetch();
		if ((e & 0x8FF8) != 0x8008) fline();
		auto whole = [&](int n) { return u32(int(r[8 + (n & 7)]) >> 16); };
		const u32 at = r[8 + ry] + whole(e) + whole(e >> 12) * gr(data(bn));
		if (t.op == O_LD) set_d(data(dn), 1, rd(at, 1));
		else wr(at, 1, gr(data(dn)) & 0xFF);
		return;
	}

	u32 *base = nullptr, moved = 0;                         // the address register moves last
	auto address = [&](int n) -> u32 {
		if (mode == 7) return ea(n, CTRL).a;
		u32 &an = hi ? w.b[ry] : r[8 + ry];
		const int by = n == 1 && ry == 7 && !hi ? 2 : n;
		switch (mode) {
		case 2: return an;
		case 3: base = &an; moved = an + by; return an;
		case 4: base = &an; return moved = an - by;
		case 5: return an + sext(fetch(), 2);
		default: return index(an);
		}
	};
	auto done = [&] { if (base) *base = moved; };

	if (list) {                                             // vloadm.md, datastm.md, addrstm.md: the first register at the lowest address
		const int regs = dn + 1;
		const u32 at = address(regs * t.bytes);
		auto num = [&](int i) { return t.kind == LIST_D ? data(bn + i) : bn + i < 8 ? 8 + bn + i : 32 + bn + i; };    // A0-A7, B0-B7
		if (t.kind == LIST_V) {
			std::array<Vec, 32> v;
			if (to_ea) for (int i = 0; i < regs; i++) wr_v(at + 16 * i, vr[bn + i].data(), 16);
			else {
				for (int i = 0; i < regs; i++) rd_v(at + 16 * i, v[i].data(), 16);
				std::copy_n(v.begin(), regs, vr + bn);
			}
		} else {
			u32 v[32];
			if (to_ea) for (int i = 0; i < regs; i++) wr(at + 4 * i, 4, gr(num(i)));
			else {
				for (int i = 0; i < regs; i++) v[i] = rd(at + 4 * i, 4);
				for (int i = 0; i < regs; i++) set_d(num(i), 4, v[i]);
			}
		}
		done();
		return;
	}

	const Vec b = vr[bn], d = vr[dn];
	const int vn = hi << 4 | (op & 15);                     // <ea> as a register
	Vec a{}, o{}, o2{};
	auto word = [](const Vec &v, int i) { return v[2 * i] << 8 | v[2 * i + 1]; };
	auto set_word = [](Vec &v, int i, int q) { v[2 * i] = q >> 8; v[2 * i + 1] = q; };

	if (t.kind == MASK) {                                   // storemask.md: bit 15 is byte 0's
		u32 m = gr(data(dn)), on = 0;
		for (int i = 0; i < 16; i++) on |= (m >> (15 - i) & 1) << i;
		wr_v(address(16), b.data(), 16, on);
		done();
		return;
	}
	if (t.kind == STORE) {
		if (t.op == O_PACKUSWB)                             // packuswb.md: the words of d first
			for (int i = 0; i < 16; i++) o[i] = std::clamp<int>(int16_t(word(i < 8 ? d : b, i % 8)), 0, 255);
		else for (int i = 0; i < 8; i++) {                  // packpix.md: two pixels each of d, b, d, b
			const u8 *p = &(i & 2 ? b : d)[(i & 4 ? 8 : 0) + (i & 1 ? 4 : 0)];
			set_word(o, i, p[1] >> 3 << 11 | p[2] >> 2 << 5 | p[3] >> 3);
		}
		if (!mem) vr[vn] = o;
		else wr_v(address(16), o.data(), 16);
		done();
		return;
	}
	if (t.kind == SPLAT) {                                  // splat.md
		const u32 v = mem ? rd(address(t.bytes), t.bytes) : gr(data(vn));
		for (int i = 0; i < 16; i++) o[i] = v >> 8 * (t.bytes - 1 - i % t.bytes);
		vr[dn] = o;
		done();
		return;
	}

	if (k == 11) for (int i = 0; i < 8; i += 2) { const u16 q = fetch(); a[i] = a[i + 8] = q >> 8; a[i + 1] = a[i + 9] = q; }    // both halves
	else if (mem) rd_v(address(16), a.data(), 16);
	else a = vr[vn];
	auto bytes = [&](auto f) { for (int i = 0; i < 16; i++) o[i] = f(int(a[i]), int(b[i])); };
	auto words = [&](auto f) { for (int i = 0; i < 8; i++) set_word(o, i, f(word(a, i), word(b, i))); };
	auto merge = [&](int n) {                               // merge.md: b0 a0 b1 a1 ...
		for (int i = 0; i < 32; i++) (i < 16 ? o : o2)[i % 16] = (i / n % 2 ? a : b)[i / (2 * n) * n + i % n];
	};
	switch (t.op) {
	case O_AND:    bytes([](int p, int q) { return p & q; }); break;                       // vlogic.md
	case O_OR:     bytes([](int p, int q) { return p | q; }); break;
	case O_EOR:    bytes([](int p, int q) { return p ^ q; }); break;
	case O_ANDN:   bytes([](int p, int q) { return ~p & q; }); break;
	case O_NOR:    bytes([](int p, int q) { return ~(p | q); }); break;
	case O_BSEL:   for (int i = 0; i < 16; i++) o[i] = (a[i] & b[i]) | (d[i] & ~b[i]); break;        // bsel.md
	case O_ADDB:   bytes([](int p, int q) { return p + q; }); break;                       // vadd.md
	case O_ADDW:   words([](int p, int q) { return p + q; }); break;
	case O_ADDUSB: bytes([](int p, int q) { return std::min(p + q, 0xFF); }); break;
	case O_ADDUSW: words([](int p, int q) { return std::min(p + q, 0xFFFF); }); break;
	case O_SUBB:   bytes([](int p, int q) { return q - p; }); break;                       // vsub.md
	case O_SUBW:   words([](int p, int q) { return q - p; }); break;
	case O_SUBUSB: bytes([](int p, int q) { return std::max(q - p, 0); }); break;
	case O_SUBUSW: words([](int p, int q) { return std::max(q - p, 0); }); break;
	case O_AVGB:   bytes([](int p, int q) { return (p + q + 1) >> 1; }); break;            // vavg.md
	case O_MUL88:  words([](int p, int q) { return int16_t(p) * int16_t(q) >> 8; }); break;          // vmul.md
	case O_MULHW:  words([](int p, int q) { return int16_t(p) * int16_t(q) >> 16; }); break;
	case O_MULLW:  words([](int p, int q) { return int16_t(p) * int16_t(q); }); break;
	case O_MULA:                                            // vmula.md; the alpha of the result is 0
		for (int i = 0; i < 16; i++) if (const int alpha = a[i & ~3]; i % 4) o[i] = alpha == 255 ? b[i] : std::min(a[i] + (alpha * b[i] >> 8), 255);
		break;
	case O_C2P:                                             // c2p.md: word n has bit 7 - n of the 16 bytes
		for (int n = 0; n < 8; n++) for (int i = 0; i < 16; i++) o[2 * n + i / 8] |= (a[i] >> (7 - n) & 1) << (7 - i % 8);
		break;
	case O_P2C:
		for (int n = 0; n < 8; n++) for (int i = 0; i < 16; i++) o[i] |= (a[2 * n + i / 8] >> (7 - i % 8) & 1) << (7 - n);
		break;
	case O_LSR1:   for (int i = 0; i < 16; i++) o[i] = a[i] >> 1 | (i ? a[i - 1] << 7 : 0); break;    // vshift.md: one number of 128 bits
	case O_LSL1:   for (int i = 0; i < 16; i++) o[i] = a[i] << 1 | (i < 15 ? a[i + 1] >> 7 : 0); break;
	case O_MERGEB: merge(1); break;
	case O_MERGEW: merge(2); break;
	case O_MERGEL: merge(4); break;
	case O_UNPACKBUSW: for (int i = 0; i < 16; i++) set_word(i < 8 ? o : o2, i % 8, a[i]); break;    // packuswb.md
	case O_UNPACKPIX:                                       // packpix.md: d has pixels 1, 2, 5, 6 and d + 1 has 3, 4, 7, 8
		for (int i = 0; i < 8; i++) {
			const u32 p = rgb565_to_888(word(a, i));
			u8 *q = &(i & 2 ? o2 : o)[(i & 4 ? 8 : 0) + (i & 1 ? 4 : 0)];
			q[1] = p >> 16; q[2] = p >> 8; q[3] = p;
		}
		break;
	default: break;                                         // (the kinds above)
	}
	vr[dn] = o;
	if (t.kind == PAIR) vr[dn + 1] = o2;
	done();
}

// move16.md, move16c.md, move16bm-wm.md, move16cbm-wm.md: the moves that share their first word with CAS and CMP2, which have bit 10 of the
// second word clear.  Without the 128-bit form the core has one of them, VMOVE16 (An)+,(Am)+.  false: a CAS, CMP2 or CHK2
bool Ref::vmove() {
	const int sm = op >> 3 & 7, sk = sm < 7 ? sm : 7 + (op & 7);
	if (!cfg.x080 || (op & 0x3F) == 0x3C || (!cfg.ammx128 && !(MEM_ALT >> sk & 1))) return false;
	if (std::none_of(std::begin(v128::moves), std::end(v128::moves), [&](auto &m) { return m.w1 == op >> 6; })) return false;
	const u16 e = ifetch(pc);
	const v128::Move *t = nullptr;
	for (auto &m : v128::moves) if (m.w1 == op >> 6 && (e >> 10 & m.mask2) == m.w2) t = &m;
	const bool move16_ = t && t->w1 == 0x3B && t->w2 == 0x15;
	if (!t || (!cfg.ammx128 && !move16_)) return false;
	const int aa = e >> 8 & 3, bb_ = e >> 6 & 3, dm = e >> 3 & 7, dr = e & 7, n = t->bytes;
	const bool counted = t->mask2 == 1;
	const int step = counted ? 0 : INC | DEC;
	bool ok = ((DN | IND | D16 | ABSL | step) >> sk & 1) && ((DN | IND | step) >> dm & 1) && !(sm && aa) && !(dm && bb_);
	if (!cfg.ammx128) ok &= sm == 3 && dm == 3;
	if (!ok) { if (move16_) illegal(); return false; }
	if ((n == 8 && !(sm && dm)) || (counted && !dm)) illegal();     // no page says what happens to the rest of the register
	fetch();

	u32 &ad = r[8 + dr], to = dm == 4 ? ad - n : ad, from = 0;      // both addresses from the registers as they were
	const u32 next = dm == 3 ? ad + n : to;
	if (sm) from = ea(n, ALL).a;
	if (dm == 3 || dm == 4) ad = next;
	if (sm && dm && !counted && !t->skip && n == 16) { move16(from, to, cfg.ammx128); return true; }
	Vec v;
	if (sm) rd_v(from, v.data(), n); else v = vr[aa << 3 | (op & 7)];
	if (!dm) { vr[bb_ << 3 | dr] = v; return true; }        // (not masked)
	const int cn = (e >> 11 & 1) << 4 | e >> 12;
	const u32 limit = counted ? std::min<u32>(gr(cn < 8 ? cn : cn + 8), 16) : n;
	u32 on = 0;
	for (u32 i = 0; i < limit; i++)
		if (t->skip == 0 || (t->skip == 1 ? v[i] != 0 : (v[i & ~1] << 8 | v[i | 1]) != 0xF81F)) on |= 1 << i;
	wr_v(to, v.data(), n, on);
	return true;
}
}  // namespace ap68080
