// SPDX-License-Identifier: GPL-2.0-or-later
// top: v128dec
// with: ref/ap68080_ref.cpp ref/ref_fpu.cpp
// The decoder of the 128-bit AMMX (ap68080_v128.sv in ap68080_dlane.sv): every second word behind the operation words $FE00 to $FFFF, against
// the reference model (ref/, Config::ammx128: does it trap?) and the table (ref/gen_v128.h: which step routine, which size).
// Of every mode of <ea> one register, +all: all eight.  Parameter AMMX128=0: the 128-bit codes must trap, all others be as before.
// Then every second word behind $04C0, $0AC0, $0CC0 and $0EC0 to ..FF, where VMOVE16 and the others lie between CAS and CMP2: is it one of them, vector 4, how long.
// Behind a BANK prefix none of them is allowed: vector 4, the moves with every second word, the others with one of 17.
// The model runs every instruction, so a difference in the traps of the 64-bit form shows too.  TEX and REX must trap: they are not built.
#include "Vv128dec.h"
#include "../../ref/ap68080_ref.h"
#include "../../ref/gen_v128.h"
#include <cstdio>
#include <deque>
using namespace ap68080;

struct Mem : Bus {
	u32 w[4] = {};
	bool read(u32 a, int n, int fc, u32 &d) override { d = fc == 6 && a - 0x1000 < 16 ? w[(a - 0x1000) >> 2] : fc == 5 && a < 0x400 ? 0x2000 : 0; return n > 0; }
	bool write(u32, int, int, u32) override { return true; }
};
enum K { R, M, Q, BR, BM, BQ, R2, M2, Q2, SR, PS, ST, LLD, LST, LD1, MSK, TX = 18, RX, OTHER = 31 };
// with the wide data path (LSW=16); a list's are the walker's
static const int steps_of[] = {1, 1, 2, 2, 2, 3, 2, 2, 3, 1, 2, 1, -1, -1, 1, 1, -1, -1, 5, 5};

static const v128::Row *row_of(unsigned x, unsigned op) {
	for (auto &r : v128::rows) if (r.code == (x & 0xFF) && (r.b < 0 || unsigned(r.b) == ((op >> 7 & 1) << 4 | x >> 12))) return &r;
	return nullptr;
}
static K routine(const v128::Row &r, unsigned op, unsigned x) {
	using namespace v128;
	const int mode = op >> 3 & 7;
	const bool reg = mode < 2, imm = (op & 0x3F) == 0x3C;
	switch (r.kind) {
	case SPLAT:  return R;
	case MASK:   return MSK;
	case TEX:    return r.op == O_LD ? TX : RX;
	case STORE:  return reg ? SR : PS;
	case PAIR:   return reg ? R2 : imm ? Q2 : M2;
	case LIST_V: if (!(op & 0x40) && !(x & 0xF00)) return r.op == O_LD ? LD1 : ST; [[fallthrough]];
	case LIST_D: case LIST_A: return r.op == O_LD ? LLD : LST;
	default: break;
	}
	const bool two = r.op == O_MUL88 || r.op == O_MULA || r.op == O_MULHW || r.op == O_MULLW || r.op == O_BSEL;
	return two ? (reg ? BR : imm ? BQ : BM) : reg ? R : imm ? Q : M;
}

int main(int argc, char **argv) {
	VerilatedContext ctx;
	ctx.commandArgs(argc, argv);
	const bool all = *ctx.commandArgsPlusMatch("all");
	Vv128dec top{&ctx};
	const bool on = (top.eval(), top.on);
	struct Want { u16 op, x; bool trap, v; int k, sz, vec = -2, len = 0, pre = 0; bool tex = false; u16 x2 = 0; };          // vec: of the moves
	std::deque<Want> q;
	Mem m;
	Config c; c.x080 = true; c.ammx128 = on;
	Ref ref(m, c);
	ref.reset();
	long n = 0, nmove = 0, n128 = 0, ntrap = 0, bad = 0, used[20] = {};
	auto clock = [&] {
		top.clk = 0; top.eval(); top.clk = 1; top.eval();
		if (!top.r_v) return;
		if (q.empty()) { puts("FAIL v128dec: a record too many"); exit(1); }
		const Want w = q.front(); q.pop_front();
		if (w.vec != -2) {
			const int vec = top.exc ? top.exc : -1;
			n++; nmove += w.v && vec < 0; ntrap += vec > 0;
			if ((vec != w.vec || (vec < 0 && ((top.k != 31) != w.v || (w.len && top.ilen != w.len)))) && ++bad <= 20)
				printf("%04x %04x: exc %d routine %d length %d; expected %d, a move %d, length %d\n", w.op, w.x, top.exc, top.k, top.ilen, w.vec, w.v, w.len);
			return;
		}
		const bool trap = top.exc == 11;
		const bool err = trap != w.trap || (top.exc && !trap) || (w.trap ? 0 : bool(top.r_128) != w.v) ||
			((w.v || w.tex) && (top.k != w.k || top.pre != w.pre || (w.len && top.ilen != w.len) || (w.sz >= 0 && top.sz != w.sz) || (steps_of[w.k] > 0 && top.steps != steps_of[w.k])));
		n++; n128 += w.v; ntrap += trap; if (w.v || w.tex) used[w.k]++;
		if (err && ++bad <= 20) printf("%04x %04x %04x: exc %d 128 %d routine %d steps %d size %d; expected trap %d, 128 %d, routine %d, size %d\n", w.op, w.x, w.x2, top.exc, top.r_128, top.k, top.steps, top.sz, w.trap, w.v, w.k, w.sz);
	};
	// BANK, and the instruction in the next clock
	auto behind_bank = [&](unsigned op, unsigned x) {
		m.w[0] = 0x71040000 | op; m.w[1] = x << 16; m.w[2] = 0;
		ref.set_sr(0x2700); ref.pc = 0x1000;
		const int vec = ref.step().vec;
		if (vec != 4) { printf("FAIL v128dec: vector %d in the model at 7104 %04x %04x\n", vec, op, x); exit(1); }
		q.push_back({u16(op), u16(x), false, false, 0, -1, vec, 0});
		top.v = 1; top.part = 0; top.x2 = 0; top.op = 0x7104; top.x = op; clock();
		top.op = op; top.x = x; clock();
		if ((op & 0x3F) == 0x3C && op >= 0xFE00) { top.part = 1; clock(); }
	};
	auto one = [&](unsigned op, unsigned x, unsigned x2) {
			m.w[0] = op << 16 | x; m.w[1] = x2 << 16;
			for (int i = 0; i < 16; i++) ref.r[i] = i < 8 ? 0 : 0x8000;
			ref.set_sr(0x2700); ref.pc = 0x1000;
			const int vec = ref.step().vec;
			Want w{u16(op), u16(x), vec == 11, false, 0, -1}; w.x2 = x2;
			if (vec >= 0 && vec != 11) { printf("FAIL v128dec: vector %d in the model at %04x %04x\n", vec, op, x); exit(1); }
			const v128::Row *r = on && (op & 0x3F) != 0x3F ? row_of(x, op) : nullptr;
			if (r && !w.trap && r->kind == v128::TEX) {           // (not the 128-bit form's record: its registers are D0-D31)
				w.k = routine(*r, op, x); w.len = 3; w.tex = true;
				w.pre = ((op & 0x80) || (x & 0x8000)) | ((op & 0x40) || (x & 0x0800)) << 1;
			}
			else if (r && !w.trap) { w.pre = op >> 8 & 1 && (op >> 3 & 7) > 1; w.v = true; w.k = routine(*r, op, x); if (r->kind == v128::SPLAT) w.sz = r->bytes == 1 ? 0 : r->bytes == 2 ? 1 : 2; }
			q.push_back(w);
			top.v = 1; top.op = op; top.x = x; top.x2 = x2; top.part = 0; clock();
			if ((op & 0x3F) == 0x3C) { top.part = 1; clock(); }
	};
	for (unsigned op = 0xFE00; op < 0x10000; op++) {
		if (!all && (op >> 3 & 7) < 7 && (op & 7) != 2) continue;
		for (unsigned x = 0; x < 0x10000; x++) {
			// (the third word of TEX and REX: right, with any two registers, or 0)
			one(op, x, (x & 0xFE) == 0x3E && (x >> 8) % 5 ? 0x8008 | (x >> 4 & 0x7000) | (x >> 8 & 7) : 0);
			if (x % 17 == 0) behind_bank(op, x);
		}
	}
	// every third word (but the full extension words that make 6 words or more: this bench has no second part for them)
	for (unsigned op : {0xFE2A, 0xFE32, 0xFEAA, 0xFEF2, 0xFF2A}) for (unsigned x : {0x123E, 0xA53F}) for (unsigned x2 = 0; x2 < 0x10000; x2++)
		if ((op >> 3 & 7) != 6 || !(x2 & 0x100) || (x2 >> 4 & 3) + (x2 & 3) < 5) one(op, x, x2);
	top.x2 = 0;
	for (unsigned o : {0x04C0, 0x0AC0, 0x0CC0, 0x0EC0}) for (unsigned op = o; op < o + 0x40; op++) {
		if (!all && (op >> 3 & 7) < 7 && (op & 7) != 2) continue;
		for (unsigned x = 0; x < 0x10000; x++) {
			m.w[0] = op << 16 | x; m.w[1] = m.w[2] = 0;
			for (int i = 0; i < 16; i++) ref.r[i] = i < 8 ? 0x50005001 : 0x8000;
			ref.set_sr(0x2700); ref.pc = 0x1000;
			const int vec = ref.step().vec;
			// (a CAS, CMP2 or CHK2 of these values sets C)
			Want w{u16(op), u16(x), false, !(ref.sr & 31), 0, -1, vec == 6 ? -1 : vec, int(ref.pc - 0x1000) / 2};
			if (vec == 6) w.v = false, w.len = 0;
			q.push_back(w);
			top.v = 1; top.op = op; top.x = x; top.part = 0; clock();
			behind_bank(op, x);
		}
	}
	top.v = 0;
	for (int i = 0; i < 10; i++) clock();
	if (!q.empty()) bad++;
	for (int k = 0; k < 20; k++) if (on && !used[k] && k != 16 && k != 17) { printf("routine %d never came\n", k); bad++; }
	printf("%s v128dec AMMX128=%d: %ld instructions, %ld of the 128-bit form, %ld moves, %ld traps, %ld wrong\n", bad ? "FAIL" : "PASS", on, n, n128, nmove, ntrap, bad);
	return bad != 0;
}
