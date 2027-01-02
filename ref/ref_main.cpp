// SPDX-License-Identifier: GPL-2.0-or-later
// Runs an assembled self-checking program (tb/build/<name>.hex) on the reference model alone.
// ref_main <image.hex> [fp_bits=53] [pcr_mode=0|1|2] [x080] [ammx128] [fint] [ftrans] [fpu_bank=0|1|2] [trace]
#include "ref_bench.h"

int main(int argc, char **argv) {
	ap68080::Config c;
	c.fint_hw = false;              // FINT in software, as on a 68040
	bool trace = false;
	for (int i = 2; i < argc; i++) {
		if (!strcmp(argv[i], "trace")) trace = true;
		else if (!strcmp(argv[i], "x080")) c.x080 = true;
		else if (!strcmp(argv[i], "ammx128")) c.ammx128 = true;
		else if (!strcmp(argv[i], "fint")) c.fint_hw = true;
		else if (!strcmp(argv[i], "ftrans")) c.ftrans_hw = true;
		else if (!strncmp(argv[i], "pcr_mode=", 9)) c.pcr_mode = atoi(argv[i] + 9);
		else if (!strncmp(argv[i], "fpu_bank=", 9)) c.fpu_bank = atoi(argv[i] + 9);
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
