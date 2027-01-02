// SPDX-License-Identifier: GPL-2.0-or-later
// The memory and the test registers of tb/tb_ap68080.sv (its header describes them) for the model alone.
// One step() of the model counts as one clock.
#pragma once
#include "ap68080_ref.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <string>

namespace ap68080 {
class Bench : public Bus {
public:
	explicit Bench(Config c = {}) : cpu(*this, c), m(1 << 20), x080(c.x080), fint(c.fint_hw), ftrans(c.ftrans_hw), pcr(c.pcr_mode), bank(c.fpu_bank), ammx128(c.ammx128) {}
	Ref  cpu;
	int  result = 0;                // 0 running, 1 passed, 2 failed
	int  errors = 0;
	u32  steps = 0;
	bool trace = false;
	bool amiga = false;             // $F180
	bool cached(u32 a, bool code) override { return !amiga || a >> 24 == 1 || (code && a >> 12 != 0xDFF); }
	u32  wtea_a = 0x8000;
	std::string msg;
	std::function<void()> on_reset;                 // tb/lockstep.cpp
	std::function<void(const Step &)> on_step;

	bool load(const char *hex) {    // one 16-bit word per line, from address 0 (tb/bin2hex.py)
		FILE *f = fopen(hex, "r");
		if (!f) return false;
		unsigned w;
		for (u32 a = 0; a + 1 < m.size() && fscanf(f, "%x", &w) == 1; a += 2) { m[a] = w >> 8; m[a + 1] = w; }
		fclose(f);
		setl(0xF160, 7 << 16);      // +cap=7
		setl(0xF2E8, 2 | x080 << 3 | fint << 4 | pcr << 5 | ftrans << 7 | bank << 13 | ammx128 << 17);     // reset empties the instruction cache; one pipe; bit 3: 68080 extensions; 4: FINT; 5, 6: PCR_MODE; 7: FSIN; 13, 14: FPU_BANK; 17: AMMX128
		return true;
	}
	void reset() {
		amiga = false;
		stepc = skew = irq_exc = trst = delay = 0;
		ipl = rst7 ? 7 : 0;
		pulse = rst7 == 255 ? 0 : rst7;
		berr = true;
		setl(0xF2E0, 0);
		fberr = dtea = snoop = four = many = false;
		pk_dly = pk_wait = pk_cnt = 0;
		cpu.set_ipl(ipl);
		if (on_reset) on_reset();
		cpu.reset();
	}
	// false: the program is over
	bool step() {
		if (cpu.halted) {
			if (resets >= halt_arm) { msg = "halted"; return false; }
			fbk = 0;
			count_reset();
		} else if (trst == 1) count_reset();
		setl(0xF2AC, steps++);
		if (trst) trst--;
		if (delay && !--delay) ipl = 2;
		if (pulse && !--pulse) ipl = 0;
		if (stepc && !--stepc) ipl = next;
		if (skew && !--skew) ipl = skew_lvl;
		if (pk_wait) pk_wait--;
		else for (; pk_cnt; pk_cnt--, pk_addr += 16) {
			setl(pk_addr & 0xFFFFC, pk_data);
			if (snoop) cpu.snoop(pk_addr);
		}
		// The programs that arm $F154 count on a processor that reads ahead: the one-shot error is spent on a word the
		// stream will reach by itself, unless a jump gets there first (t_exceptions 138 to 141).
		if (fberr && fberr_a - (cpu.pc & 0xFFFF) > 0 && fberr_a - (cpu.pc & 0xFFFF) <= 16) fberr = false;
		cpu.set_ipl(ipl);
		const Step &s = cpu.step();
		if (trace) {
			printf("%7u %08x %04x vec=%d sr=%04x", steps, s.pc, s.opw, s.vec, cpu.sr);
			for (int i = 0; i < 16; i++) printf("%s%08x", i == 0 ? " d " : i == 8 ? " a " : " ", cpu.r[i]);
			for (auto &w : s.stores) printf(" [%08x.%d]=%x", w.addr, w.size, w.data);
			for (auto &w : s.fps) printf(" fp%d=%04x.%016llx", w.reg, w.val.se, (unsigned long long)w.val.m);
			printf(" fpcr=%04x fpsr=%08x", cpu.fpcr, cpu.fpsr);
			puts("");
		}
		if (on_step) on_step(s);
		return !result;
	}
	u32 getl(u32 a) const { return u32(m[a]) << 24 | m[a + 1] << 16 | m[a + 2] << 8 | m[a + 3]; }
	void setl(u32 a, u32 v) { for (int i = 0; i < 4; i++) m[a + i] = v >> (24 - 8 * i); }

	bool read(u32 a, int n, int fc, u32 &d) override {
		bool code = fc == 2 || fc == 6;
		u32 p, w = a & 0xFFFC;
		if (!map(a, p) || (berr && !code && (a & 0xFFFF) == 0xF140) || (code && fberr && w == (fberr_a & 0xFFFC)) ||
		    (code && fbk && (a & ~3u) == (fbk & 0xFFFCu)) || (dtea && !code && w == (dtea_a & 0xFFFC)) || bel(a)) {
			if ((a & 0xFFFF) == 0xF140) berr = false;
			if (code) fberr = false;
			else if (w == (dtea_a & 0xFFFC)) dtea = false;
			if (trace) printf("        BERR read %08x fc=%d\n", a, fc);
			return false;
		}
		d = 0;
		for (int i = 0; i < n; i++) d = d << 8 | m[p + i];
		if (irq_exc == 2 && fc == 5 && a == cpu.vbr + 0x80) { ipl = 2; irq_exc = 0; }
		device(a, n, true, code);
		if (!code) {
			if (w == 0xF178) setl(0xF178, getl(0xF178) + 1);
			if ((a & 0xFFFF) == 0xF2B0) setl(0xF2B4, getl(0xF2B4) + 1);
			watch(a, fc, 0xF2D8);
		}
		return true;
	}
	bool write(u32 a, int n, int fc, u32 d) override {
		u32 p, w = a & 0xFFFF;
		if (!map(a, p) || (berr && w == 0xF140) || (wtea && a == wtea_a) || bel(a)) {
			if (w == 0xF140) berr = false;
			if (a == wtea_a) wtea = false;
			if (trace) printf("        BERR write %08x fc=%d\n", a, fc);
			return false;
		}
		for (int i = 0; i < n; i++) m[p + i] = d >> 8 * (n - 1 - i);
		watch(a, fc, 0xF2DC);
		device(a, n, false, false);
		if (irq_exc == 1 && fc == 5) { ipl = 2; irq_exc = 0; }
		if (w < 0xF100 || w >= 0xF300) return true;
		u16 v = n == 4 ? d >> 16 : d;
		if (n == 4 && w == 0xF294) setl(0xF2A8, d);
		if (n == 4 && w == 0xF2F4) pk_data = d;
		if ((w & 0xFFFC) == 0xF120 && fc != 1) { errors++; printf("FAIL: write to F120 with FC=%d, expected 1\n", fc); }
		switch (w & 0xFFFE) {
		case 0xF102:
			result = v == 0x600D ? 1 : 2;
			if (result == 2) msg = "the program reports a failure";
			break;
		case 0xF104: printf("  log %08x\n", d); break;
		case 0xF110: ipl = v & 7; break;
		case 0xF130: setl(0x3500, u32(v) << 16); break;
		case 0xF142: berr = true; break;
		case 0xF144: irq_exc = v & 3; break;
		case 0xF148: delay = v + 1; break;       // on the core the write leaves some instructions later
		case 0xF14C: ipl = v & 7; pulse = v >> 8; break;
		case 0xF150: ipl = v & 7; next = v >> 4 & 7; stepc = v >> 8; break;
		case 0xF154: fberr = v; fberr_a = v; break;
		case 0xF156: fbk = v; break;
		case 0xF158: halt_arm = v; break;
		case 0xF15E: dtea = true; dtea_a = v; break;
		case 0xF168: trst = v; break;
		case 0xF146: rst7 = v & 0xFF; break;
		case 0xF14A: skew_lvl = v & 7; skew = v >> 8; pulse = skew + 2 * (v >> 4 & 15); break;
		case 0xF16E: skew_lvl = v >> 4 & 7; skew = v >> 8; break;
		case 0xF17C: wtea = true; break;
		case 0xF298: setl(0xF29C, getl(0xF2DC)); break;
		case 0xF2FC: pk_dly = v >> 8; many = v & 8; four = v & 4; snoop = v & 2; break;
		case 0xF180: amiga = v & 1; break;
		case 0xF188: setl(0xF188, 0); break;
		case 0xF2F0: pk_addr = d; pk_cnt = many ? 64 : four ? 4 : 1; pk_wait = pk_dly; break;
		}
		return true;
	}

private:
	std::vector<u8> m;
	bool x080, fint, ftrans;
	int  pcr, bank;
	bool ammx128;
	bool berr = true, fberr = false, dtea = false, wtea = false, snoop = false, four = false, many = false;
	u16  fberr_a = 0, dtea_a = 0, fbk = 0;
	int  ipl = 0, pulse = 0, stepc = 0, next = 0, skew = 0, skew_lvl = 0, irq_exc = 0, trst = 0, delay = 0, rst7 = 0;
	int  halt_arm = 0, resets = 0, pk_dly = 0, pk_wait = 0, pk_cnt = 0;
	u32  pk_data = 0, pk_addr = 0;

	bool bel(u32 a) const { return getl(0xF2E0) && !((a ^ getl(0xF2E0)) & ~3u); }
	static bool map(u32 a, u32 &p) {
		p = a >> 12 == 0xDFF ? a & 0xFFFF : a & 0xFFFFF;
		return !(a & 0xFCF00000) || (a >> 26 == 0 && a >> 24 && (a >> 20 & 15) == 15) || a >> 12 == 0xDFF;
	}
	void watch(u32 a, int fc, u32 counter) {
		if ((fc == 0 || fc == 1 || fc == 5) && a >= getl(0xF2D0) && a < getl(0xF2D4)) setl(counter, getl(counter) + 1);
	}
	void device(u32 a, int n, bool rd, bool code) {
		if (a >> 12 != 0xDFF) return;
		if (code) { setl(0xF184, getl(0xF184) + 1); return; }
		if ((a >> 9 & 7) != 2) return;
		if (n == 2 && a & 1) { device(a, 1, rd, code); device(a + 1, 1, rd, code); return; }
		u32 k = getl(0xF188), be = (n == 4 ? 15 : n == 2 ? 12 : 8) >> (a & 3);
		if (k < 64) setl(0xF300 + 4 * k, u32(rd) << 31 | be << 24 | (a & 0xFFFF));
		setl(0xF188, k + 1);
	}
	void count_reset() {
		resets++;
		m[0xF15A] = resets >> 8;
		m[0xF15B] = resets;
		cpu.reset_req();
		reset();
	}
};
}  // namespace ap68080
