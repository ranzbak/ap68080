// SPDX-License-Identifier: GPL-2.0-or-later
// The WinUAE cputest corpus on the reference model alone: takes the place of the simulator in tb/run_cputest.py
// (CPUTEST_SIM=$PWD/build/ref/ref_cputest), with the plusargs, the records and the checks of tb/tb_cputest.sv.
// The monitor program is not needed: the round's registers go straight into the model.
// +expect=<job>: writes the job again with what the core has to give (doc/VERIFICATION.md 2a). The corpus knows results of 64
// mantissa bits; a round whose FP operands or results need more than 53 gets its FP registers, FPSR and what it stores from the model.
#include "ap68080_ref.h"
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>

using namespace ap68080;

namespace {
constexpr u32 CAPV = 0x42100000, STUBS = 0x42110000, ENTRY = STUBS + 0x1000;
u32 tbase, tsize, odd_vector;
std::vector<u8> lmem(32768), tmem, mon(0x2000);

u8 rd8(u32 a) {
	if (a < 0x8000) return lmem[a];
	if (a - tbase < tsize) return tmem[a - tbase];
	if (a - CAPV < 0x400) {
		u32 vec = (a - CAPV) >> 2;
		return (odd_vector && vec >= 4 ? odd_vector : STUBS + vec * 16) >> (24 - 8 * (a & 3));
	}
	if (a - STUBS < mon.size()) return mon[a - STUBS];
	return 0;
}
void wr8(u32 a, u8 v) {
	if (a < 0x8000) lmem[a] = v;
	else if (a - tbase < tsize) tmem[a - tbase] = v;
	else if (a - STUBS < mon.size()) mon[a - STUBS] = v;
}
u32 rdn(u32 a, int n) { u32 v = 0; for (int i = 0; i < n; i++) v = v << 8 | rd8(a + i); return v; }
void wrn(u32 a, int n, u32 v) { for (int i = 0; i < n; i++) wr8(a + i, v >> 8 * (n - 1 - i)); }

struct Mem : Bus {
	bool ack = false;        // an interrupt's vector was read
	bool read(u32 a, int n, int fc, u32 &d) override {
		d = rdn(a, n);
		if (fc == 5 && a - (CAPV + 0x64) < 0x1C) ack = true;
		return true;
	}
	bool write(u32 a, int n, int, u32 d) override { wrn(a, n, d); return true; }
};

std::vector<u8> job;
size_t pos;
u32 get(int n) {
	u32 v = 0;
	while (n--) {
		int c = pos < job.size() ? job[pos++] : -1;
		if (c < 0) { puts("FAIL: unexpected end of the job file"); exit(1); }
		v = v << 8 | c;
	}
	return v;
}
void put(size_t at, u32 v) { for (int i = 0; i < 4; i++) job[at + i] = v >> (24 - 8 * i); }
struct Patch { u32 a; std::vector<u8> b; };
void get_patches(std::vector<Patch> &to) {
	for (int n = get(2); n; n--) {
		Patch p{get(4), {}};
		p.b.resize(get(2));
		for (u8 &x : p.b) x = get(1);
		to.push_back(p);
	}
}
void apply(const std::vector<Patch> &v) { for (auto &p : v) for (size_t i = 0; i < p.b.size(); i++) wr8(p.a + i, p.b[i]); }

struct State {
	u32 r[16], sr, pc, ssp, msp, fpcr, fpsr, fpiar;
	FpReg fp[8];
};
void get_fp(State &s) { for (FpReg &f : s.fp) { f.se = get(4); f.m = get(4); f.m = f.m << 32 | get(4); } }

int jr, mism, errors, ran, skipped, report = 40;
u32 test_idx, round_idx;
State in;
void bad(const std::string &what, u32 want, u32 got) {
	if (mism++ >= report) return;
	printf("MISMATCH j%d t%u r%u %s: expected %08x got %08x (op=", jr, test_idx, round_idx, what.c_str(), want, got);
	for (int i = 0; i < 16; i++) printf("%02x", rd8(in.pc + i));
	printf(" sr=%04x)\n", in.sr & 0xFFFF);
}
bool load(const char *name, std::vector<u8> &to) {
	FILE *f = name ? fopen(name, "rb") : nullptr;
	if (!f) return false;
	size_t n = fread(to.data(), 1, to.size(), f);
	fclose(f);
	return n > 0;
}
}

int main(int argc, char **argv) {
	Config cfg;
	cfg.fint_hw = false;
	cfg.fp_bits = 64;
	int by_corpus = 0, by_model = 0, differ = 0;
	const char *jobf = nullptr, *expect = nullptr, *lf = nullptr, *tf = nullptr;
	int trace_round = -1;
	for (int i = 1; i < argc; i++) {
		if (!strncmp(argv[i], "+job=", 5)) jobf = argv[i] + 5;
		if (!strncmp(argv[i], "+expect=", 8)) expect = argv[i] + 8;
		if (!strncmp(argv[i], "+lmem=", 6)) lf = argv[i] + 6;
		if (!strncmp(argv[i], "+tmem=", 6)) tf = argv[i] + 6;
		if (!strcmp(argv[i], "+x080")) cfg.x080 = true;
		if (!strcmp(argv[i], "+fp53")) cfg.fp_bits = 53;       // on a job that +expect has written
		if (!strcmp(argv[i], "+fint_hw")) cfg.fint_hw = true;
		if (!strncmp(argv[i], "+report=", 8)) report = atoi(argv[i] + 8);
		if (!strncmp(argv[i], "+trace_round=", 13)) trace_round = atoi(argv[i] + 13);
	}
	FILE *jf = jobf ? fopen(jobf, "rb") : nullptr;
	if (!jf) { puts("FAIL: no job"); return 1; }
	for (u8 b[65536]; size_t n = fread(b, 1, sizeof b, jf);) job.insert(job.end(), b, b + n);
	fclose(jf);
	u32 magic = get(4), ver = get(4);
	int jn = get(4);
	tbase = get(4); tsize = get(4); odd_vector = get(4);
	tmem.resize(tsize);
	if (magic != 0x41505232 || ver != 3 || !load(lf, lmem) || !load(tf, tmem)) { puts("FAIL: job, +lmem or +tmem"); return 1; }
	for (int v = 0; v < 256; v++) wrn(STUBS + 16 * v, 4, 0x4E714E73);      // NOP, RTE
	wrn(ENTRY, 2, 0x4E73);
	if (expect) cfg.fp_bits = 53;
	static State ex;
	Ref::Wide wide_regs;     // 68080: the monitor program does not load these, a round finds what the one before left
	for (jr = 0; jr < jn; jr++) {
		if (get(4) != 0x524E4432) { puts("FAIL: record desync"); return 1; }
		test_idx = get(4); round_idx = get(4);
		u32 fl = get(4);
		for (u32 &x : in.r) x = get(4);
		in.sr = get(4); in.pc = get(4); in.ssp = get(4); in.msp = get(4);
		get_fp(in);
		in.fpcr = get(4); in.fpsr = get(4); in.fpiar = get(4);
		int level = get(1);
		std::vector<Patch> now, later;
		get_patches(now);
		apply(now);
		for (int n = get(2); n; n--) {
			u32 a = get(4), kind = get(1), v = rdn(a, 4);
			if (kind == 1) wrn(a, 4, v << 16 | v >> 16);
			else if (kind == 2) wrn(a, 2, v >> 16 == 0x2048 ? 0x4AFC : 0x2048);
		}
		size_t r_at = pos;
		for (u32 &x : ex.r) x = get(4);
		ex.sr = get(4);
		u32 srmask = get(4);
		size_t fp_at = pos;
		get_fp(ex);
		ex.fpcr = get(4); ex.fpsr = get(4); ex.fpiar = get(4);
		int e_exc = get(1);
		ex.pc = get(4);
		int e_trace = get(1);
		get(1);
		u32 tsr = get(2), tsrmask = get(2), tpc = get(4);
		std::vector<u8> fb(get(2)), fm(fb.size());
		for (u8 &x : fb) x = get(1);
		for (u8 &x : fm) x = get(1);
		struct Chk { u32 a; int n; size_t at; u32 v, old; };
		std::vector<Chk> em(get(2));
		for (Chk &c : em) { c.a = get(4); c.n = 1 << get(1); c.at = pos; c.v = get(4); c.old = get(4); }
		get_patches(later);
		get_patches(later);
		if (fl & 2) { skipped++; apply(later); continue; }

		Mem bus;
		auto cpu = std::make_unique<Ref>(bus, cfg);
		if (in.sr & 0x2000) for (int i = 0; i < 32; i++) wr8(in.ssp + i, rd8(in.r[15] + i));
		u32 frm = in.ssp - 8;
		u8 save[8];
		for (int i = 0; i < 8; i++) save[i] = rd8(frm + i);
		wrn(frm, 2, in.sr); wrn(frm + 2, 4, in.pc); wrn(frm + 6, 2, 0);
		cpu->set_sr(0x2700);
		std::copy_n(in.r, 15, cpu->r);
		cpu->set_sp(0, in.r[15]);
		cpu->set_sp(1, frm);
		cpu->set_sp(2, in.msp);
		cpu->vbr = CAPV;
		cpu->w = wide_regs;
		if (fl & 1) {
			for (int i = 0; i < 8; i++) cpu->fp[i] = cpu->fp_to_reg(in.fp[i], true);
			cpu->fpcr = in.fpcr; cpu->fpsr = in.fpsr; cpu->fpiar = in.fpiar;
		}
		cpu->set_ipl(level);
		cpu->pc = ENTRY;
		bool wide = false;                                         // an FP operand or result of more than 53 bits
		u16 cmd = rdn(in.pc + 2, 2);
		bool saw = false, done = false, tb = (in.sr | ex.sr) >> 14 & 3;
		int vec = -1;
		for (int t = 0; t < 2000 && !done; t++) {
			const Step &s = cpu->step();
			if (jr == trace_round) printf("%08x %04x vec=%d sr=%04x a7=%08x -> %08x\n", s.pc, s.opw, s.vec, cpu->sr, cpu->r[15], cpu->pc);
			if (t == 0) for (int i = 0; i < 8; i++) wr8(frm + i, save[i]);
			if (bus.ack) cpu->set_ipl(0);
			if (!s.insn || s.pc - STUBS >= 0x1000 || (s.pc & 15)) continue;     // a stub's NOP: a handler entered
			vec = (s.pc - STUBS) >> 4;
			if (vec != 9) { done = true; break; }
			u32 sp = cpu->r[15], at = rdn(sp + 2, 4);
			if (saw && e_exc != 9) ;                                       // (as tb_cputest.sv, each case)
			else if (e_trace || e_exc == 9) {
				if (e_trace == 2) {
					if ((rdn(sp, 2) ^ tsr) & tsrmask) bad("trace SR", tsr, rdn(sp, 2));
					if (at != tpc) bad("trace PC", tpc, at);
				}
				saw = true;
				if (e_exc == 9) done = true;
			} else if (tb && e_exc && at == STUBS + 16 * e_exc) ;
			else { bad("unexpected trace", 0, rdn(sp, 2)); done = true; }
		}
		wide_regs = cpu->w;
		ran++;
		if (expect && (fl & 1)) {
			int cls = cmd >> 13, m = cmd >> 10 & 7, n = cmd >> 7 & 7, k = cmd & 0x7F;
			auto more = [](u64 v) { return (v & 0x7FF) != 0; };
			for (int i = 0; i < 8; i++) {
				bool in_it = cls > 3 || (cls == 0 && i == m) || (i == n && (cls == 3 || (k & 0x30) == 0x20 || k == 0x38));
				wide |= in_it && more(in.fp[i].m);
				wide |= (ex.fp[i].se != in.fp[i].se || ex.fp[i].m != in.fp[i].m) && more(ex.fp[i].m);
			}
			wide |= cpu->fp_cut;                                   // an extended operand from memory lost bits
			++(wide ? by_model : by_corpus);
			for (int i = 0; i < 8; i++) {
				bool same = ex.fp[i].se == in.fp[i].se && ex.fp[i].m == in.fp[i].m;
				if (wide || same) {
					FpReg v = wide ? cpu->fp[i] : cpu->fp_to_reg(in.fp[i], true);
					ex.fp[i] = v;
					put(fp_at + 12 * i, v.se); put(fp_at + 12 * i + 4, v.m >> 32); put(fp_at + 12 * i + 8, v.m);
				}
			}
			if (wide) {
				put(fp_at + 100, ex.fpsr = cpu->fpsr);
				if (int d = rdn(in.pc, 2) & 0x3F; cls == 3 && d < 8) put(r_at + 4 * d, ex.r[d] = cpu->r[d]);     // FMOVE FPn,Dd
				for (Chk &c : em) { c.v = rdn(c.a, c.n) << (32 - 8 * c.n) >> (32 - 8 * c.n); put(c.at, c.v); }
			}
			differ -= mism;
		}
		if (!done) { printf("FAIL j%d t%u r%u: execution timeout, pc=%08x (op=%04x%04x sr=%04x)\n", jr, test_idx, round_idx, cpu->pc, rdn(in.pc, 2), rdn(in.pc + 2, 2), in.sr & 0xFFFF); errors++; apply(later); continue; }
		if (e_trace && !saw) bad("missing trace", 9, 0);
		if (vec != e_exc) bad("exception", e_exc, vec);
		for (int i = 0; i < 16; i++) {
			u32 v = i < 15 ? cpu->r[i] : cpu->usp();
			if (v != ex.r[i]) bad(std::string(i < 8 ? "D" : "A") + char('0' + i % 8), ex.r[i], v);
		}
		u32 sp = cpu->r[15], fsp = rdn(sp + 6, 2) >> 12 == 1 ? cpu->msp() : sp;
		if ((rdn(fsp, 2) ^ ex.sr) & srmask & 0xFFFF) bad("SR", ex.sr, rdn(fsp, 2));
		if (fb.size()) {
			for (size_t i = 0; i < fb.size(); i++)
				if ((rd8(sp + i) ^ fb[i]) & fm[i]) bad("exception frame byte " + std::to_string(i), fb[i], rd8(sp + i));
		} else if (e_exc == 4 && rdn(sp + 2, 4) != ex.pc) bad("end PC", ex.pc, rdn(sp + 2, 4));
		if (fl & 1) {
			for (int i = 0; i < 8; i++) {
				std::string n = "FP" + std::to_string(i);
				if (cpu->fp[i].se != ex.fp[i].se) bad(n + " sign/exp", ex.fp[i].se, cpu->fp[i].se);
				if (cpu->fp[i].m >> 32 != ex.fp[i].m >> 32) bad(n + " mantissa hi", ex.fp[i].m >> 32, cpu->fp[i].m >> 32);
				if (u32(cpu->fp[i].m) != u32(ex.fp[i].m)) bad(n + " mantissa lo", u32(ex.fp[i].m), u32(cpu->fp[i].m));
			}
			if (cpu->fpcr != ex.fpcr) bad("FPCR", ex.fpcr, cpu->fpcr);
			if (cpu->fpsr != ex.fpsr) bad("FPSR", ex.fpsr, cpu->fpsr);
			if (((fl & 32) || cpu->fpiar != in.fpiar) && cpu->fpiar != ex.fpiar) bad("FPIAR", ex.fpiar, cpu->fpiar);
		}
		for (Chk &c : em) {
			if (rdn(c.a, c.n) != (c.n == 4 ? c.v : c.v & ((1u << 8 * c.n) - 1))) bad("memory write", c.v, rdn(c.a, c.n));
			wrn(c.a, c.n, c.old);
		}
		if (expect && (fl & 1)) differ += mism;
		apply(later);
	}
	if (expect) {
		FILE *o = fopen(expect, "wb");
		if (!o || fwrite(job.data(), 1, job.size(), o) != job.size() || fclose(o)) { puts("FAIL: +expect"); return 1; }
		printf("fp rounds: %d by the corpus, %d by the model, %d mismatches between them\n", by_corpus, by_model, differ);
	}
	printf("cputest options: X080=%d FINT_HW=%d\n", cfg.x080, cfg.fint_hw);
	printf("cputest replay: %d rounds, %d skipped (no oracle), %d mismatches, %d harness errors\n", ran, skipped, mism, errors);
	puts(mism || errors ? "TEST FAILED" : "ALL TESTS PASSED");
	return mism || errors;
}
