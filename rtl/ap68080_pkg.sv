// SPDX-License-Identifier: GPL-2.0-only
// Defaults of the core's parameters (doc/INTERFACES.md section 1).
`default_nettype none
package ap68080_pkg;
	parameter int PIPES    = 1;      // issue slots per clock
	parameter bit FUSE     = 1'b0;   // fuse instruction pairs
	parameter bit X080     = 1'b1;   // 68080 instructions
	parameter bit FINT_HW  = 1'b1;   // FINT and FINTRZ in hardware
	parameter int DC_KB    = 64;     // data cache
	parameter int IC_KB    = 32;     // instruction cache
	parameter int FPU_DIV  = 1;      // the FPU runs on every FPU_DIV-th clock
	parameter bit FPU      = 1'b1;   // 0 only for trial fits
	parameter int BTC_N    = 1024;   // branch target cache entries
	parameter int BTC_WAYS = 4;
	parameter int BHT_N    = 4096;   // gshare counters
	parameter int RAS_N    = 16;     // return stack entries
	parameter int SB_N     = 4;      // store buffer entries
	parameter bit XC7      = 1'b0;   // Artix-7 primitives
endpackage
`default_nettype wire
