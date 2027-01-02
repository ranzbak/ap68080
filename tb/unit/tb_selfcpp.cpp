// SPDX-License-Identifier: GPL-2.0-or-later
// The C++ form of a unit bench (tb/run_unit.sh): one Verilated top, plusargs, generics, a PASS or FAIL line.
// top: selfcpp
#include "Vselfcpp.h"
#include <cstdio>
#include <cstdlib>
int main(int argc, char** argv) {
	VerilatedContext ctx;
	ctx.commandArgs(argc, argv);
	const char* a = ctx.commandArgsPlusMatch("expect=");   // "+expect=<q after 10 clocks>"
	unsigned expect = *a ? atoi(a + 8) : 10;
	Vselfcpp top{&ctx};
	for (int i = 0; i < 20; i++) { top.clk = i & 1; top.eval(); }
	bool ok = top.q == expect;
	printf("%s selfcpp q=%u expected %u\n", ok ? "PASS" : "FAIL", top.q, expect);
	return !ok;
}
