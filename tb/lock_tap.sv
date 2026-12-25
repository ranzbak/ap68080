// SPDX-License-Identifier: GPL-2.0-only
// Lock step: hands every commit of the core in tb_ap68080.sv to the reference model (tb/lockstep.cpp).
// Built in by LOCK=1 tb/build_sim.sh; doc/INTERFACES.md section 3 is the commit port.
`timescale 1ns/1ps
`ifndef X080
`define X080 1
`endif
`ifndef FINT_HW
`define FINT_HW 1
`endif
`define FPU_U tb_ap68080.dut.backend.g_units.units.g_fpu.fpif.fpu
`define AMMX_U tb_ap68080.dut.backend.g_units.units.ammx
module lock_tap;
	import "DPI-C" function void lock_init(input string image, input string corrupt, input int corrupt_at, input int sr_mask,
		input bit x080, input bit fint_hw, input bit amiga);
	import "DPI-C" function void lock_reset();
	import "DPI-C" function void lock_bus(input int a, input int d, input bit rd, input bit err);
	import "DPI-C" function void lock_end();
	import "DPI-C" function bit lock_commit(input int pc, input int opw, input int sr, input bit last_v, input bit last,
		input bit reg_we, input int rnum, input longint val, input bit upd_we, input int upd_reg, input int upd_val,
		input bit store, input int st_addr, input int st_size, input longint st_data,
		input bit exc, input int vec);
	import "DPI-C" function bit lock_fp(input int r, input int se, input longint m);
	import "DPI-C" function bit lock_wide(input int r, input int we, input longint v);

	// The bits of `sr` the core reports
	localparam logic [15:0] SR_MASK = 16'hFFFF;

	string prog, corrupt;
	int    corrupt_at;
	bit    ok = 1'b1;
	logic  up = 1'b0;
	initial begin
		if (!$value$plusargs("prog=%s", prog)) prog = "";
		if (!$value$plusargs("corrupt=%s", corrupt)) corrupt = "";
		if (!$value$plusargs("corrupt_at=%d", corrupt_at)) corrupt_at = 100;
		lock_init(prog, corrupt, corrupt_at, 32'(SR_MASK), 1'(`X080), 1'(`FINT_HW), $test$plusargs("amiga") != 0);
	end
	// The commit port may be behind the core (rtl/ap68080_cmtq.sv): a bus event waits until what committed before it is reported
	typedef struct packed { int unsigned n; int a, d; bit rd, err; } bev_t;
	bev_t bq [$];
	always_ff @(posedge tb_ap68080.clk) begin
		up <= tb_ap68080.rst_n;
		if (tb_ap68080.rst_n && !up) lock_reset();
		if (tb_ap68080.rst_n) begin
			if (tb_ap68080.ev && (tb_ap68080.ev_err || (tb_ap68080.ev_rd && !tb_ap68080.ev_code)))
				bq.push_back('{n: tb_ap68080.dut.backend.cmtq.np, a: tb_ap68080.ev_addr, d: tb_ap68080.ev_data, rd: tb_ap68080.ev_rd, err: tb_ap68080.ev_err});
			while (bq.size() != 0 && int'(bq[0].n - tb_ap68080.dut.backend.cmtq.ne) <= 0) begin
				lock_bus(bq[0].a, bq[0].d, bq[0].rd, bq[0].err);
				void'(bq.pop_front());
			end
			for (int i = 0; i < 2; i++)
				if (tb_ap68080.dut.cmt[i].valid && ok) begin
					ok = lock_commit(tb_ap68080.dut.cmt[i].pc, 32'(tb_ap68080.dut.cmt[i].opw), 32'(tb_ap68080.dut.cmt[i].sr),
						1'b1, tb_ap68080.dut.cmt[i].last,
						tb_ap68080.dut.cmt[i].reg_we, 32'(tb_ap68080.dut.cmt[i].rnum), tb_ap68080.dut.cmt[i].val,
						tb_ap68080.dut.cmt[i].upd_we, 32'(tb_ap68080.dut.cmt[i].upd_reg), tb_ap68080.dut.cmt[i].upd_val,
						tb_ap68080.dut.cmt[i].store, tb_ap68080.dut.cmt[i].st_addr, 32'(tb_ap68080.dut.cmt[i].st_size),
						tb_ap68080.dut.cmt[i].st_data,
						tb_ap68080.dut.cmt[i].exc, 32'(tb_ap68080.dut.cmt[i].vec));
					if (!ok) $finish;
				end
		end
	end
	// FP registers: not in the commit port, for the FPU writes them later than their instruction commits.  In order
	generate if (`PIPES == 1) begin : g_fp
		always_ff @(posedge tb_ap68080.clk)
			if (tb_ap68080.rst_n && `FPU_U.pend_we && ok) begin
				ok = lock_fp(32'(`FPU_U.pend_wa), 32'(`FPU_U.pend_wd[68:53]), {`FPU_U.pend_wd[52:0], 11'd0});
				if (!ok) $finish;
			end
		// the wide file: written late as well
		always_ff @(posedge tb_ap68080.clk)
			if (tb_ap68080.rst_n && `AMMX_U.wq_we != 2'd0 && ok) begin
				ok = lock_wide(32'(`AMMX_U.wq_d), 32'(`AMMX_U.wq_we), `AMMX_U.wq_r);
				if (!ok) $finish;
			end
	end endgenerate
	// Interrupt latency: from the clock the pins show a level above the mask (of the last commit) to the first commit of the
	// exception, and to the end of its routine; and how many instructions ended in between.
	int  t0, ti, n, sum, mx, mxi, sume, mxe;
	bit  wt, ex;
	wire logic [2:0] mask = sr[10:8];
	logic [15:0]     sr = 16'h2700;
	always_ff @(posedge tb_ap68080.clk) if (tb_ap68080.rst_n) begin
		if (!wt && !ex && tb_ap68080.ipl_lvl > mask) begin wt = 1'b1; t0 = tb_ap68080.cycles; ti = 0; end
		for (int i = 0; i < 2; i++) if (tb_ap68080.dut.cmt[i].valid) begin
			sr = tb_ap68080.dut.cmt[i].sr;
			if (tb_ap68080.dut.cmt[i].exc && tb_ap68080.dut.cmt[i].vec > 24 && tb_ap68080.dut.cmt[i].vec < 32) begin
				if (wt) begin
					n++; sum += tb_ap68080.cycles - t0; wt = 1'b0; ex = 1'b1;
					if (tb_ap68080.cycles - t0 > mx) mx = tb_ap68080.cycles - t0;
					if (ti > mxi) mxi = ti;
				end
				if (ex && tb_ap68080.dut.cmt[i].last) begin
					sume += tb_ap68080.cycles - t0; ex = 1'b0;
					if (tb_ap68080.cycles - t0 > mxe) mxe = tb_ap68080.cycles - t0;
				end
			end
			else if (tb_ap68080.dut.cmt[i].last) ti++;
		end
		if (wt && tb_ap68080.ipl_lvl <= sr[10:8]) wt = 1'b0;        // masked or withdrawn
	end
	final begin
		if (n > 0) $display("interrupts: %0d; clocks to the first uop %0d mean, %0d most, to the last %0d, %0d; at most %0d instructions in between",
			n, sum / n, mx, sume / n, mxe, mxi);
		lock_end();
	end
endmodule
bind tb_ap68080 lock_tap tap ();
