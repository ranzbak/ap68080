// SPDX-License-Identifier: GPL-2.0-or-later
// Prints for each of the 65536 operation words what the model makes of it in supervisor mode, with extension words of
// zero: 4, 10 or 11 for that vector, 0 for an instruction.  ref/check_decode.py compares it with tools/isa.py.
#include "ap68080_ref.h"
#include <cstdio>

int main() {
	struct Mem : ap68080::Bus {
		unsigned op = 0;
		bool read(ap68080::u32 a, int n, int fc, ap68080::u32 &d) override {
			d = fc == 6 && a == 0x1000 ? op << 16 : fc == 5 && a < 0x400 ? 0x2000 : 0;
			return n > 0;
		}
		bool write(ap68080::u32, int, int, ap68080::u32) override { return true; }
	} m;
	for (m.op = 0; m.op < 65536; m.op++) {
		ap68080::Ref r(m);
		r.set_sr(0x2700);
		r.r[15] = 0x8000;
		r.pc = 0x1000;
		int v = r.step().vec;
		printf("%d\n", v == 4 || v == 10 || v == 11 ? v : 0);
	}
}
