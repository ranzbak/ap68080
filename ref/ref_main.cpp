// SPDX-License-Identifier: GPL-2.0-only
// Runs an assembled self-checking program (tb/build/<name>.hex) on the reference model alone.
// ref_main <image.hex> [fp_bits=64] [x080] [trace]
#include "ref_bench.h"

int main(int argc, char **argv) {
	ap68080::Config c;
	c.fp_bits = 64;                 // the imported programs expect a 68040 ...
	c.fint_hw = false;              // ... with FINT in software
	bool trace = false;
	for (int i = 2; i < argc; i++) {
		if (!strcmp(argv[i], "trace")) trace = true;
		else if (!strcmp(argv[i], "x080")) c.x080 = true;
		else if (!strncmp(argv[i], "fp_bits=", 8)) c.fp_bits = atoi(argv[i] + 8);
		else { fprintf(stderr, "ref_main: unknown argument %s\n", argv[i]); return 2; }
	}
	static ap68080::Bench b(c);
	b.trace = trace;
	if (argc < 2 || !b.load(argv[1])) { puts("FAIL: no image"); return 2; }
	b.reset();
	while (b.step()) if (b.steps >= 20000000) { b.msg = "timeout"; break; }
	bool ok = b.result == 1 && !b.errors;
	printf("%s %s steps=%u", ok ? "PASS" : "FAIL", argv[1], b.steps);
	if (!ok) printf(" (%s, test %u, pc=%08x)", b.msg.c_str(), b.getl(0xF100) >> 16, b.cpu.pc);
	puts("");
	return !ok;
}
