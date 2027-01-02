// SPDX-License-Identifier: GPL-2.0-or-later
// Lock step (doc/VERIFICATION.md section 3): every instruction the core commits is executed by the reference model
// (ref/) too, and registers, SR, PC, stores, FP registers and exceptions are compared.  The first difference ends the
// run.  Sources of commits:
//   - the core, through tb/lock_tap.sv, which calls lock_* below from tb_ap68080.sv;
//   - LOCK_SELF: a second instance of the model (tb/run_lock.sh +self), to test the comparison itself.
// +corrupt=reg|wide|v|sr|pc|stdata|staddr|fp flips one bit in what the source reported, at the first commit that has such a
// value from commit +corrupt_at=<n> on (default 100): the run must end in LOCK FAIL there.
#include "../ref/ref_bench.h"
#include <algorithm>
#include <cstdarg>
#include <deque>
#include <map>
#include <optional>
#ifndef LOCK_SELF
#include "svdpi.h"
#endif

namespace ap68080 {
// One commit: commit_t of ap68080_pkg.sv, sizes in bytes.  An instruction may have several.
struct Commit {
	u32  pc = 0;
	u16  opw = 0, sr = 0;
	bool reg_we = false, upd_we = false, store = false, exc = false, fp_we = false;
	int  rnum = 0, upd_reg = 0, st_size = 0, vec = 0, fp_reg = 0;
	u64  val = 0, val_hi = 0, st_data = 0, st_hi = 0;      // (16 bytes: with the upper halves)
	u32  st_be = 0xFFFF;            // bit 15: the operand's first byte is written, and so on
	u32  upd_val = 0, st_addr = 0;
	FpReg fp;
	int  last = -1;                 // 1: ends its instruction, 0: does not, -1: the source does not say
};

// The memory of tb_ap68080.sv for the model.  What the bench's registers answer comes from the core's bus.
struct LockMem : Bus {
	std::vector<u8> m = std::vector<u8>(1 << 20);
	Ref *cpu = nullptr;
	u32 pk_data = 0;
	int pk_n = 1;
	bool pk_snoop = false;
	bool amiga = false;             // $F180
	std::map<u32, u8> lost;         // stores to places without memory whose bus error has not been taken: the core may forward them
	bool forward = true;            // it did: this instruction has no access error
	bool cached(u32 a, bool code) override { return !amiga || a >> 24 == 1 || (code && a >> 12 != 0xDFF); }

	static bool map(u32 a, u32 &p) { p = a >> 12 == 0xDFF ? a & 0xFFFF : a & 0xFFFFF; return !(a & 0xFCF00000) || (a >> 26 == 0 && a >> 24 && (a >> 20 & 15) == 15) || a >> 12 == 0xDFF; }
	bool read(u32 a, int n, int, u32 &d) override {
		u32 p;
		d = 0;
		if (!map(a, p)) {
			bool any = false;           // (some of its bytes: the cache asks for whole long words)
			for (int i = 0; i < n; i++) { auto l = lost.find(a + i); any |= l != lost.end(); d = d << 8 | (l == lost.end() ? 0 : l->second); }
			return any && forward;
		}
		for (int i = 0; i < n; i++) d = d << 8 | m[p + i];
		return true;
	}
	bool write(u32 a, int n, int, u32 d) override {
		u32 p;
		if (!map(a, p)) { for (int i = 0; i < n; i++) lost[a + i] = d >> 8 * (n - 1 - i); return false; }
		for (int i = 0; i < n; i++) m[p + i] = d >> 8 * (n - 1 - i);
		// the bench's writes into the memory behind the core (shortcut: at once; $F2FC's delay is ignored)
		u16 v = n == 4 ? d >> 16 : d;
		switch (a & 0xFFFE) {
		case 0xF130: m[0x3500] = v >> 8; m[0x3501] = v; m[0x3502] = m[0x3503] = 0; break;
		case 0xF180: amiga = v & 1; break;
		case 0xF2F4: pk_data = d; break;
		case 0xF2FC: pk_n = v & 8 ? 64 : v & 4 ? 4 : 1; pk_snoop = v & 2; break;
		case 0xF2F0:
			for (int k = 0; k < pk_n; k++, d += 16) {
				for (int i = 0; i < 4; i++) m[(d & 0xFFFFC) + i] = pk_data >> (24 - 8 * i);
				if (pk_snoop) cpu->snoop(d);
			}
			break;
		}
		return true;
	}
};

class Lock {
public:
	Lock(Config c, u16 sr_mask_) : cpu(mem, c), sr_mask(sr_mask_) { mem.cpu = &cpu; }
	LockMem mem;
	Ref  cpu;
	std::string corrupt;            // +corrupt=
	bool amiga = false;             // +amiga
	u64  corrupt_at = 100, commits = 0, insns = 0;
	bool failed = false, corrupted = false;
	size_t fp_tail = 1;             // FP writes that may still be under way when the program ends
	std::vector<u32> berrs;         // where the core's reads got bus errors since the last access error
	std::optional<Ref::AccErr> frame;              // ... or the frame of a store's or a fetch's

	bool load(const char *hex) {
		FILE *f = fopen(hex, "r");
		if (!f) return false;
		unsigned w;
		for (u32 a = 0; a + 1 < mem.m.size() && fscanf(f, "%x", &w) == 1; a += 2) { mem.m[a] = w >> 8; mem.m[a + 1] = w; }
		fclose(f);
		return true;
	}
	void reset() {
		open = false;
		boot = true;
		cpu.reset_req();                // (the bench always raises rst_req first)
		mem.amiga = amiga;
		cpu.reset();
		sync();
	}
	// The core's bus read a long word, or got a bus error.  A register of the bench ($F100 to $F3FF) reads the same in
	// the model from now on (shortcut: two reads of one counting register in flight at once would need a queue).
	void bus(u32 a, u32 d, bool rd, bool err) {
		u32 p;
		if (!rd && !err) put(a, d);     // an address register that an access error puts back
		else if (err) { if (rd) berrs.push_back(a); }
		else if (LockMem::map(a & ~3u, p) && p % 0x10000 >= 0xF100 && p % 0x10000 < 0xF400)
			for (int i = 0; i < 4; i++) mem.m[p + i] = d >> (24 - 8 * i);
	}
	// false: a difference, the run is over
	bool commit(Commit c) {
		if (failed) return false;
		// without `last`: an instruction is over when a commit of another address follows, or when it jumps to itself
		if (open && cur.last == -1 && (c.pc != cur.pc || self)) if (!check()) return false;
		commits++;
		boot &= c.pc == 0;
		if (boot) {                     // the reset routine: its register writes are compared with the first instruction
			if (c.reg_we) put(c.rnum, c.val);
			return true;
		}
		spoil(c);
		if (!open) {
			stores.clear();
			open = true;
			self = false;
			exc = false;
			irq = 0;
			cur = c;
			first_commit = commits;
			// one-uop instructions that may jump to themselves: every commit is an instruction.
			// shortcut: a guess for a port without `last`; wrong for one with several uops (JSR to itself)
			self = c.opw == 0x60FE || c.opw == 0x4E75 || (c.opw & 0xFFF8) == 0x4ED0 || ((c.opw & 0xF0F8) == 0x50C8 && dbf_self(c.pc));
		}
		else if (c.pc != cur.pc) bad("  %-14s %18x inside this instruction\n", "pc", c.pc);
		cur.sr = c.sr;
		cur.last = c.last;
		if (c.upd_we) put(c.upd_reg, c.upd_val);
		if (c.reg_we && c.rnum >= 32) { if (!v_write(c.rnum - 32, c.val_hi, c.val)) return false; }
		else if (c.reg_we) put(c.rnum, c.val);
		if (c.store) for (int i = 0; i < c.st_size; i++) if (c.st_be >> (15 - i) & 1) {
			const int k = c.st_size - 1 - i;       // bytes behind this one
			stores[c.st_addr + i] = k < 8 ? c.st_data >> 8 * k : c.st_hi >> 8 * (k - 8);
		}
		if (c.fp_we && !fp_write(c.fp_reg, c.fp)) return false;
		if (c.exc) { exc = true; cur.vec = c.vec; if (c.vec == 20 || (c.vec > 24 && c.vec < 32)) { irq = c.vec == 20 ? 4 : c.vec - 24; irq_vec = c.vec; } }
		return c.last == 1 ? check() : true;
	}
	bool fp_write(int reg, FpReg v) {
		if (failed || boot) return !failed;
		if (spoil_now("fp")) { v.m ^= 1 << 11; spoiled(); }
		fp_core.push_back({{reg, v}, 0});
		return fp_match(FP_LATE);
	}
	// a write of the AMMX unit's register file: 0 to 7 the upper halves of D0-D7 (we 2) and B0-B7 (we 1), 8 to 31 E0-E23
	bool wide_write(int n, int we, u64 v) {
		if (failed || boot) return !failed;
		if (spoil_now("wide")) { v ^= 0x0000010000000100; spoiled(); }
		if (n >= 8) wide_push(wd_core[n], n, (we & 2 ? v : u64(wd_core[n].last)) >> 32 << 32 | u32(we & 1 ? v : u64(wd_core[n].last)));
		else {
			if (we & 2) wide_push(wd_core[n], n, v >> 32);
			if (we & 1) wide_push(wd_core[32 + n], 32 + n, u32(v));
		}
		return !failed;
	}
	// V0-V31: with a commit (rnum 32 to 63) or, if the unit writes them later, by lock_v
	bool v_write(int n, u64 hi, u64 lo) {
		if (failed || boot) return !failed;
		if (spoil_now("v")) { lo ^= 1 << 8; spoiled(); }
		wide_push(wd_core[40 + n], 40 + n, u128(hi) << 64 | lo);
		return !failed;
	}
	// a long word of the core's memory at the end of a program that has written its caches back
	void mem_word(u32 a, u32 d) {
		u32 m;
		mem.read(a, 4, 5, m);
		if (m != d && a % 0x10000 < 0xF000 && !cpu.halted) bad("  memory %08x %17x %18x\n", a, d, m);
	}
	bool end() {
		if (open && cur.last == -1) check();
		if (!failed) fp_match(fp_tail);
		if (!failed) wide_late(0);
		if (!failed && !corrupt.empty() && !corrupted) { printf("LOCK FAIL: nothing to corrupt from commit %llu on\n", (unsigned long long)corrupt_at); failed = true; }
		if (!failed && !insns) { puts("LOCK FAIL: no commit seen"); failed = true; }
		if (n_early) printf("V registers that a VLOADM had loaded before its access error: %llu\n", (unsigned long long)n_early);
		if (!failed) printf("LOCK PASS %llu instructions, %llu commits\n", (unsigned long long)insns, (unsigned long long)commits);
		return !failed;
	}
	void sync() { for (int i = 0; i < 18; i++) shadow[i] = model(i); }

private:
	u16  sr_mask;
	u32  shadow[18] = {};           // the core's registers: D0-D7, A0-A6, USP, ISP, MSP (numbers of ap68040_pkg.sv)
	Commit cur;
	bool open = false, self = false, exc = false, boot = true;
	int  irq = 0, irq_vec = 0;      // the level of an interrupt, its vector; the exception may end as another one (its vector is odd)
	u64  first_commit = 0;
	std::map<u32, u8> stores;

	u32 model(int i) const { return i < 15 ? cpu.r[i] : i == 15 ? cpu.usp() : i == 16 ? cpu.isp() : cpu.msp(); }
	void put(int n, u64 v) { if (n < 18) shadow[n] = u32(v); }         // (18 to 31: the microcode's temporaries)
	bool dbf_self(u32 pc) const { u32 p; return LockMem::map(pc + 2, p) && mem.m[p] == 0xFF && mem.m[p + 1] == 0xFE; }

	bool spoil_now(const char *what) const { return corrupt == what && !corrupted && commits >= corrupt_at; }
	void spoiled() {
		corrupted = true;
		printf("corrupt: %s at commit %llu\n", corrupt.c_str(), (unsigned long long)commits);
	}
	void spoil(Commit &c) {
		if (spoil_now("reg") && c.reg_we && c.rnum < 18) c.val ^= 1 << 7;
		else if (spoil_now("pc")) c.pc ^= 2;
		else if (spoil_now("stdata") && c.store) c.st_data ^= 1;
		else if (spoil_now("staddr") && c.store) c.st_addr ^= 4;
		else return;
		spoiled();
	}
	// FP register writes are compared in their order, not with their instruction: the core's FPU ends an operation after
	// the instruction has committed.  FP_LATE: how many may be under way
	struct FpW { Step::FpWrite w; u32 pc; };
	std::deque<FpW> fp_core, fp_model;
	static constexpr size_t FP_LATE = 16;
	bool fp_match(size_t late) {
		for (; !fp_core.empty() && !fp_model.empty(); fp_core.pop_front(), fp_model.pop_front()) {
			const FpW c = fp_core.front(), m = fp_model.front();
			if (c.w.reg == m.w.reg && c.w.val == m.w.val) continue;
			bad("  FP register    fp%d %04x.%016llx, model fp%d %04x.%016llx (pc %08x)\n", c.w.reg, c.w.val.se, (unsigned long long)c.w.val.m,
			    m.w.reg, m.w.val.se, (unsigned long long)m.w.val.m, m.pc);
			return false;
		}
		// (a write of the core comes at most in the instruction that is still open)
		if (fp_model.size() > late || fp_core.size() > FP_LATE)
			bad("  FP register    %zu writes more in the %s, first fp%d (pc %08x)\n", std::max(fp_model.size(), fp_core.size()),
			    fp_core.empty() ? "model" : "core", (fp_core.empty() ? fp_model : fp_core).front().w.reg, fp_core.empty() ? fp_model.front().pc : cur.pc);
		return !failed;
	}

	// Registers of the wide file: the values each one takes, one after the other, are compared, whenever they come.  WIDE_LATE:
	// how many instructions one may be behind (or, as the commit port is, in front)
	using u128 = unsigned __int128;
	struct WideW { u128 v; u64 insn; u32 pc; };
	static constexpr int WIDE_N = 72;                       // upper halves of D0-D7, E0-E23, B0-B7, V0-V31
	struct WideReg { std::deque<WideW> q; u128 last = 0; } wd_core[WIDE_N], wd_model[WIDE_N];
	static constexpr u64 WIDE_LATE = 32;
	std::map<int, u128> early; u32 early_pc = 1; u64 n_early = 0;     // V registers that a VLOADM had loaded before its access error
	void wide_push(WideReg &r, int i, u128 v) {
		if (v == r.last) return;
		r.last = v;
		r.q.push_back({v, insns, cur.pc});
		std::deque<WideW> &c = wd_core[i].q, &m = wd_model[i].q;
		for (; !c.empty() && !m.empty(); c.pop_front(), m.pop_front())
			if (c.front().v != m.front().v) { wide_bad(i, &c.front(), &m.front()); return; }
	}
	void wide_bad(int i, const WideW *c, const WideW *m) {
		char n[24], a[40] = "not written", b[40] = "not written";
		if (i < 8) snprintf(n, sizeof n, "d%d 63-32", i); else snprintf(n, sizeof n, i < 32 ? "e%d" : i < 40 ? "b%d" : "v%d", i < 32 ? i - 8 : i < 40 ? i - 32 : i - 40);
		auto hex = [&](char *t, u128 v) { snprintf(t, 40, i < 40 ? "%llx" : "%016llx%016llx", (unsigned long long)(i < 40 ? v : v >> 64), (unsigned long long)v); };
		if (c) hex(a, c->v);
		if (m) hex(b, m->v);
		bad("  %-14s %18s %18s (pc %08x)\n", n, a, b, (m ? m : c)->pc);
	}
	static u128 vreg(const Ref &c, int i) { u128 v = 0; for (u8 b : c.vr[i]) v = v << 8 | b; return v; }
	void wide_step() {
		for (int i = 0; i < 8; i++) { wide_push(wd_model[i], i, cpu.w.hi[i]); wide_push(wd_model[32 + i], 32 + i, cpu.w.b[i]); }
		for (int i = 0; i < 24; i++) wide_push(wd_model[8 + i], 8 + i, cpu.w.e[i]);
		// VLOADM that ends in an access error has loaded the registers in front of it (doc/ISA.md 3.2a).  The handler sees them: the model takes them over, from a VLOADM
		// and for its registers only, and when the instruction runs again it must load the same
		if (exc && cur.vec == 2) {
			u32 p; int first = 32, last = -1;
			if ((cur.opw & 0xFE00) == 0xFE00 && LockMem::map(cur.pc + 2, p) && mem.m[p + 1] == 0x43) { first = (cur.opw >> 3 & 16) | mem.m[p] >> 4; last = first + ((cur.opw >> 2 & 16) | (mem.m[p] & 15)); }
			early.clear(); early_pc = cur.pc;
			for (int i = 0; i < 32; i++) {
				WideReg &c = wd_core[40 + i], &m = wd_model[40 + i];
				if (c.q.empty() || !m.q.empty()) continue;
				if (i < first || i > last) { wide_bad(40 + i, &c.q.back(), nullptr); return; }
				early[i] = m.last = c.last; c.q.clear();
				for (int k = 0; k < 16; k++) cpu.vr[i][k] = u8(c.last >> 8 * (15 - k));
			}
			n_early += early.size();
		}
		else if (!exc && cur.pc == early_pc) {
			for (auto &[i, v] : early) if (vreg(cpu, i) != v) { const WideW c{v, insns, cur.pc}, m{vreg(cpu, i), insns, cur.pc}; wide_bad(40 + i, &c, &m); }
			early.clear();
		}
		for (int i = 0; i < 32; i++) wide_push(wd_model[40 + i], 40 + i, vreg(cpu, i));
		if (!failed) wide_late(WIDE_LATE);
	}
	void wide_late(u64 n) {
		for (int i = 0; i < WIDE_N; i++) {
			if (!wd_core[i].q.empty() && wd_core[i].q.front().insn + n < insns + !n) wide_bad(i, &wd_core[i].q.front(), nullptr);
			if (!wd_model[i].q.empty() && wd_model[i].q.front().insn + n < insns + !n) wide_bad(i, nullptr, &wd_model[i].q.front());
		}
	}

	void bad(const char *fmt, ...) {
		if (!failed) {
			printf("LOCK FAIL at commit %llu (instruction %llu), pc %08x, operation word %04x\n",
			       (unsigned long long)first_commit, (unsigned long long)insns, cur.pc, cur.opw);
			printf("  %-14s %18s %18s\n", "", "core", "model");
		}
		failed = true;
		va_list ap;
		va_start(ap, fmt);
		vprintf(fmt, ap);
		va_end(ap);
	}

	bool check() {
		open = false;
		insns++;
		if (spoil_now("sr")) { cur.sr ^= 0x10; spoiled(); }     // here: only the last commit's SR counts
		const Ref::AccErr was = frame.value_or(Ref::AccErr{});
		const bool stored = frame.has_value(), lost = !mem.lost.empty();
		if (exc && cur.vec == 2) {
			for (u32 a : berrs) cpu.inject_berr(a);
			berrs.clear();
			cpu.set_access_error(frame ? &*frame : nullptr);
			frame.reset();
		} else cpu.set_access_error(nullptr);
		if (irq && !cpu.inject_irq(irq, irq_vec))
			bad("  interrupt      level %d: not allowed here, the model's SR is %04x\n", irq, cpu.sr);
		mem.forward = !exc || cur.vec != 2;
		const Step &s = cpu.step();
		if (cur.vec == 2 && exc && was.wb1s) for (u32 i = 0; i < 8; i++) mem.lost.erase((was.fa & ~3u) + i);
		// the model stops at the first write of a double fault's frame, the core when all are out: nothing may commit after this
		if (cpu.halted && exc) return fp_match(FP_LATE);
		// MOVEM, MOVE2 and FMOVEM.X that end in an access error, an earlier store's too, have loaded the registers in front of it
		// (doc/ISA.md 4.1): RTE does all again.  (The model has not begun if it is a store's, and
		// does not load what the core had from a store that failed.)
		u32 xw;
		if (exc && cur.vec == 2 && LockMem::map(cur.pc + 2, xw)) {
			xw = mem.m[xw] << 8 | mem.m[xw + 1];
			const u32 list = (cur.opw & 0xFF80) == 0x4C80 ? xw : cur.opw >> 8 == 0x0E && !(xw & 0x800) && (xw & 0x400 || (xw & 0x3F) == 0x11) ? 0xFF : 0;
			if (stored || lost) for (int i = 0; i < 15; i++) if (list >> i & 1) cpu.r[i] = shadow[i];
			if (cur.opw >> 6 == 0xF200 >> 6 && xw >> 13 == 6 && fp_match(FP_LATE) && fp_model.empty())
				for (; !fp_core.empty(); fp_core.pop_front()) cpu.fp[fp_core.front().w.reg] = fp_core.front().w.val;
		}
		if (cur.pc != s.pc) bad("  %-14s %18x %18x\n", "pc", cur.pc, s.pc);
		else if (s.insn && cur.opw != s.opw && s.vec < 0) bad("  %-14s %18x %18x\n", "operation word", cur.opw, s.opw);
		if ((exc ? cur.vec : -1) != s.vec) bad("  %-14s %18d %18d\n", "exception", exc ? cur.vec : -1, s.vec);
		if ((cur.sr ^ cpu.sr) & sr_mask) bad("  %-14s %18x %18x\n", "sr", cur.sr & sr_mask, cpu.sr & sr_mask);
		for (int i = 0; i < 18; i++) if (shadow[i] != model(i)) {
			static const char *const n[18] = {"d0", "d1", "d2", "d3", "d4", "d5", "d6", "d7", "a0", "a1", "a2", "a3", "a4", "a5", "a6", "usp", "isp", "msp"};
			bad("  %-14s %18x %18x\n", n[i], shadow[i], model(i));
		}
		wide_step();
		// stores as bytes: the core may split and order them as it likes inside an instruction
		std::map<u32, std::pair<u8, bool>> want;
		for (auto &w : s.stores) for (int i = 0; i < w.size; i++) {
			if (w.optional && !stores.count(w.addr + i)) continue;
			want[w.addr + i] = {u8(w.data >> 8 * (w.size - 1 - i)), w.undefined};
		}
		for (auto &[a, v] : stores) {
			auto it = want.find(a);
			if (it == want.end()) bad("  store %08x %18x %18s\n", a, v, "none");
			else if (!it->second.second && it->second.first != v) bad("  store %08x %18x %18x\n", a, v, it->second.first);
			else if (it->second.second) { u32 p; if (LockMem::map(a, p)) { mem.m[p] = v; cpu.poke(a, v); } }     // undefined: the core's value counts
		}
		for (auto &[a, v] : want) if (!stores.count(a) && !v.second) bad("  store %08x %18s %18x\n", a, "none", v.first);
		for (auto &w : s.fps) fp_model.push_back({w, cur.pc});
		return fp_match(FP_LATE);
	}
};
}  // namespace ap68080

using namespace ap68080;

#ifdef LOCK_SELF
//------------------------------------------------------------------------------------------ the model against itself
struct Source : Bench {                 // tb_ap68080.sv with the model as the core
	using Bench::Bench;
	Lock *lock = nullptr;
	bool read(u32 a, int n, int fc, u32 &d) override {
		u32 w = getl(a >> 12 == 0xDFF ? a & 0xFFFC : a & 0xFFFFC);
		bool ok = Bench::read(a, n, fc, d);
		if (!ok || (fc != 2 && fc != 6)) lock->bus(a, w, true, !ok);
		return ok;
	}
	bool write(u32 a, int n, int fc, u32 d) override {
		bool ok = Bench::write(a, n, fc, d);
		if (!ok) lock->bus(a, 0, false, true);
		return ok;
	}
};

int main(int argc, char **argv) {
	std::string corrupt, image;
	u64 at = 100;
	Config c{.fint_hw = false, .x080 = true};
	for (int i = 1; i < argc; i++) {
		if (!strncmp(argv[i], "+corrupt=", 9)) corrupt = argv[i] + 9;
		else if (!strncmp(argv[i], "+corrupt_at=", 12)) at = strtoull(argv[i] + 12, nullptr, 0);
		else if (!strncmp(argv[i], "+prog=", 6)) image = argv[i] + 6;
		else if (!strncmp(argv[i], "+fp_bits=", 9)) c.fp_bits = atoi(argv[i] + 9);
		else if (!strcmp(argv[i], "+x080=0")) c.x080 = false;
		else if (!strcmp(argv[i], "+ftrans")) c.ftrans_hw = true;
		else if (!strcmp(argv[i], "+ammx128")) c.ammx128 = true;
		else if (sscanf(argv[i], "+fpu_bank=%d", &c.fpu_bank) == 1) ;
		else if (!strncmp(argv[i], "+pcr_mode=", 10)) c.pcr_mode = atoi(argv[i] + 10);
	}
	static Source src(c);
	static Lock lock(c, 0xFFFF);
	src.lock = &lock;
	lock.corrupt = corrupt;
	lock.corrupt_at = at;
	if (!src.load(image.c_str()) || !lock.load(image.c_str())) { puts("LOCK FAIL: no image"); return 1; }
	bool go = true;
	src.on_reset = [&] { lock.reset(); };
	src.reset();
	src.on_step = [&](const Step &s) {
		if (!s.insn && s.vec < 0) return;                       // stopped
		Commit k;
		k.pc = s.pc;
		k.opw = s.opw;
		k.last = 0;
		for (auto &w : s.stores) {
			if (w.optional) continue;
			k.store = true, k.st_addr = w.addr, k.st_size = w.size, k.st_data = w.data;
			go &= lock.commit(k);
		}
		k.store = false;
		for (auto &w : s.fps) {
			k.fp_we = true, k.fp_reg = w.reg, k.fp = w.val;
			go &= lock.commit(k);
		}
		k.fp_we = false;
		static u32 old[18];
		u32 now[18];
		std::copy_n(src.cpu.r, 15, now);
		now[15] = src.cpu.usp(), now[16] = src.cpu.isp(), now[17] = src.cpu.msp();
		for (int i = 0; i < 18; i++) if (now[i] != old[i]) {
			k.reg_we = true, k.rnum = i, k.val = old[i] = now[i];
			go &= lock.commit(k);
		}
		static Ref::Wide was;
		const Ref::Wide &w = src.cpu.w;
		for (int i = 0; i < 8; i++) if (w.hi[i] != was.hi[i] || w.b[i] != was.b[i]) go &= lock.wide_write(i, 3, u64(w.hi[i]) << 32 | w.b[i]);
		for (int i = 0; i < 24; i++) if (w.e[i] != was.e[i]) go &= lock.wide_write(8 + i, 3, w.e[i]);
		was = w;
		static Ref::Vec vwas[32];
		for (int i = 0; i < 32; i++) if (src.cpu.vr[i] != vwas[i]) {
			u64 h[2] = {};
			for (int k = 0; k < 16; k++) h[k / 8] = h[k / 8] << 8 | src.cpu.vr[i][k];
			go &= lock.v_write(i, h[0], h[1]);
			vwas[i] = src.cpu.vr[i];
		}
		k.reg_we = false;
		k.exc = s.vec >= 0;
		k.vec = s.vec;
		k.sr = src.cpu.sr;
		k.last = 1;
		go &= lock.commit(k);
	};
	while (go && src.steps < 20000000 && src.step()) ;
	if (!lock.failed) printf("%s %s\n", src.result == 1 && !src.errors ? "PASS" : "FAIL", image.c_str());
	return lock.end() && src.result == 1 ? 0 : 1;
}
#else
//------------------------------------------------------------------------------------------ the core: tb/lock_tap.sv
static Lock *lock;
extern "C" {
void lock_init(const char *image, const char *corrupt, int corrupt_at, int sr_mask, svBit x080, svBit fint_hw, svBit ftrans_hw, int fpu_bank, int pcr_mode, svBit amiga, svBit ammx128, svBit lsw16) {
	Config c{.fp_bits = 53, .fint_hw = bool(fint_hw), .ftrans_hw = bool(ftrans_hw), .x080 = bool(x080), .ammx128 = bool(ammx128), .lsw16 = bool(lsw16), .fpu_bank = fpu_bank, .pcr_mode = pcr_mode};
	lock = new Lock(c, u16(sr_mask));
	lock->corrupt = corrupt;
	lock->corrupt_at = corrupt_at;
	lock->amiga = amiga;
	if (!lock->load(image)) { puts("LOCK FAIL: no image"); lock->failed = true; }
}
void lock_reset() { lock->reset(); }
void lock_bus(int a, int d, svBit rd, svBit err) { lock->bus(a, d, rd, err); }
void lock_frame(int fa, int ssw, int wb1s, int d0, int d1, int d2, int d3) { lock->frame = Ref::AccErr{u32(fa), u16(ssw), u16(wb1s), {u32(d0), u32(d1), u32(d2), u32(d3)}}; }
void lock_end() { lock->end(); }
void lock_mem(int a, int d) { lock->mem_word(a, d); }
svBit lock_fp(int reg, int se, long long m) { return lock->fp_write(reg, {u16(se), u64(m)}); }
svBit lock_wide(int reg, int we, long long v) { return lock->wide_write(reg, we, u64(v)); }
svBit lock_v(int n, long long hi, long long lo) { return lock->v_write(n, u64(hi), u64(lo)); }
svBit lock_commit(int pc, int opw, int sr, svBit last_v, svBit last,
                  svBit reg_we, int rnum, long long val, long long val_hi, svBit upd_we, int upd_reg, int upd_val,
                  svBit store, int st_addr, int st_size, long long st_data, long long st_hi, int st_be,
                  svBit exc, int vec) {
	Commit k;
	k.pc = pc, k.opw = opw, k.sr = sr, k.last = last_v ? last : -1;
	k.reg_we = reg_we, k.rnum = rnum, k.val = val, k.val_hi = val_hi;
	k.upd_we = upd_we, k.upd_reg = upd_reg, k.upd_val = upd_val;
	k.store = store, k.st_addr = st_addr, k.st_size = 1 << st_size, k.st_data = st_data, k.st_hi = st_hi, k.st_be = st_be;
	k.exc = exc, k.vec = vec;
	return lock->commit(k);
}
}
#endif
