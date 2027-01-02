// SPDX-License-Identifier: GPL-2.0-or-later
// Lock step: hands every commit of the core in tb_ap68080.sv to the reference model (tb/lockstep.cpp).
// Built in by LOCK=1 tb/build_sim.sh; doc/INTERFACES.md section 3 is the commit port.
`timescale 1ns/1ps
`ifndef X080
`define X080 1
`endif
`ifndef FINT_HW
`define FINT_HW 1
`endif
`ifndef FTRANS_HW
`define FTRANS_HW 1
`endif
`ifndef FPU_BANK
`define FPU_BANK 0
`endif
`ifndef PCR_MODE
`define PCR_MODE 1
`endif
`ifdef NETLIST                                  // syn/sim/ap68080_pair.sv: the RTL beside the netlist
`define DUT tb_ap68080.dut.rtl
`else
`define DUT tb_ap68080.dut
`endif
`define FPU_U `DUT.backend.g_units.units.g_fpu.fpif.fpu
`define WB_U `DUT.backend.wb
`define AMMX_U `DUT.backend.g_units.units.g_am.ammx
`ifndef AMMX128
`define AMMX128 0
`endif
`ifndef LSW
`define LSW 4
`endif
module lock_tap;
	import "DPI-C" function void lock_init(input string image, input string corrupt, input int corrupt_at, input int sr_mask,
		input bit x080, input bit fint_hw, input bit ftrans_hw, input int fpu_bank, input int pcr_mode, input bit amiga, input bit ammx128, input bit lsw16);
	import "DPI-C" function void lock_reset();
	import "DPI-C" function void lock_bus(input int a, input int d, input bit rd, input bit err);
	import "DPI-C" function void lock_frame(input int fa, input int ssw, input int wb1s, input int d0, input int d1, input int d2, input int d3);
	import "DPI-C" function void lock_end();
	import "DPI-C" function void lock_mem(input int a, input int d);
	import "DPI-C" function bit lock_commit(input int pc, input int opw, input int sr, input bit last_v, input bit last,
		input bit reg_we, input int rnum, input longint val, input longint val_hi, input bit upd_we, input int upd_reg, input int upd_val,
		input bit store, input int st_addr, input int st_size, input longint st_data, input longint st_hi, input int st_be,
		input bit exc, input int vec);
	import "DPI-C" function bit lock_fp(input int r, input int se, input longint m);
	import "DPI-C" function bit lock_wide(input int r, input int we, input longint v);
	import "DPI-C" function bit lock_v(input int n, input longint hi, input longint lo);      // V registers, if they are not in the commit port (rnum 32 to 63)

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
		lock_init(prog, corrupt, corrupt_at, 32'(SR_MASK), 1'(`X080), 1'(`FINT_HW), 1'(`FTRANS_HW), `X080 && `FINT_HW ? `FPU_BANK : 0, `PCR_MODE, $test$plusargs("amiga") != 0, 1'(`AMMX128), `LSW == 16);
	end
	// The commit port may be behind the core (rtl/ap68080_cmtq.sv): a bus event waits until what committed before it is reported
	typedef struct packed { int unsigned n; int a, d; bit rd, err; } bev_t;
	bev_t bq [$];
	// Access errors: a load's is one of the model too, at the operand's address, with LSW=16 at that of its long word which failed (a write protected region the model finds itself);
	// a store's and a fetch's come when the core says so, with its frame
	typedef struct packed { int unsigned n; int fa, ssw, wb1s; logic [3:0][31:0] d; } fr_t;
	fr_t fq [$];
	fr_t fr;
	bit  fe;
	// LSW=16: an access has up to four long words, and the error is that of the first whose bytes the bus could not read: worked out from the bus, not from
	// what the core says
	logic [31:2] eb [$];
	function automatic int err_at(input logic [31:0] ea);
		err_at = ea;
		if (`LSW == 16 && !`DUT.backend.dcache.mw.l16)
			for (int k = 3; k >= 0; k--) foreach (eb[i])
				if (eb[i] == ea[31:2] + 30'(k) || (ea[1:0] != 2'd0 && eb[i] == ea[31:2] + 30'(k + 1))) err_at = ea + 4 * k;
	endfunction
	always_ff @(posedge tb_ap68080.clk) begin
		up <= tb_ap68080.rst_n;
		if (`DUT.backend.dcache.replay && !`DUT.backend.dcache.mw.hold) eb.delete();
		if (tb_ap68080.ev && tb_ap68080.ev_err && tb_ap68080.ev_rd && !tb_ap68080.ev_code) eb.push_back(tb_ap68080.ev_addr[31:2]);
		if (tb_ap68080.rst_n && !up) lock_reset();
		if (tb_ap68080.rst_n) begin
			if (tb_ap68080.ev && !tb_ap68080.ev_err && tb_ap68080.ev_rd && !tb_ap68080.ev_code)
				bq.push_back('{n: `DUT.backend.cmtq.np, a: tb_ap68080.ev_addr, d: tb_ap68080.ev_data, rd: 1'b1, err: 1'b0});
			if (`WB_U.kill && `WB_U.att) begin
				fe = `WB_U.c_fe;
				if (`WB_U.c_flt && !`WB_U.we_ldx && !`WB_U.wb_ssw[10]) bq.push_back('{n: `DUT.backend.cmtq.np, a: err_at(`DUT.backend.dcache.mw.ea), d: 0, rd: 1'b1, err: 1'b1});
			end
			// (neither read nor error: an address register that is put back)
			if (`WB_U.t_we && `WB_U.t_reg < 5'd18) bq.push_back('{n: `DUT.backend.cmtq.np, a: 32'(`WB_U.t_reg), d: `WB_U.t_val, rd: 1'b0, err: 1'b0});
			if (`WB_U.sx == 3'd3 && `WB_U.f_fmt == 4'd7 && (fe || `WB_U.f_st)) begin       // S_FRAME
				if (`WB_U.n == 4'd6) begin fr.fa = `WB_U.f_adr; fr.ssw = 32'(`WB_U.x_ssw); fr.wb1s = `WB_U.f_st && !`WB_U.we_push ? 32'(8'h80 | `WB_U.x_ssw[6:0]) : 0; end
				if (`WB_U.n >= 4'd7) fr.d[2'(4'd10 - `WB_U.n)] = `WB_U.we_data;
				if (`WB_U.n == 4'd10) begin fr.n = `DUT.backend.cmtq.np; fq.push_back(fr); fe = 1'b0; end
			end
			while (fq.size() != 0 && int'(fq[0].n - `DUT.backend.cmtq.ne) <= 0) begin
				lock_frame(fq[0].fa, fq[0].ssw, fq[0].wb1s, fq[0].d[0], fq[0].d[1], fq[0].d[2], fq[0].d[3]);
				void'(fq.pop_front());
			end
			while (bq.size() != 0 && int'(bq[0].n - `DUT.backend.cmtq.ne) <= 0) begin
				lock_bus(bq[0].a, bq[0].d, bq[0].rd, bq[0].err);
				void'(bq.pop_front());
			end
			for (int i = 0; i < 2; i++)
				if (`DUT.cmt[i].valid && ok) begin
					ok = lock_commit(`DUT.cmt[i].pc, 32'(`DUT.cmt[i].opw), 32'(`DUT.cmt[i].sr),
						1'b1, `DUT.cmt[i].last,
						`DUT.cmt[i].reg_we, 32'(`DUT.cmt[i].rnum), `DUT.cmt[i].val[63:0], `DUT.cmt[i].val[127:64],
						`DUT.cmt[i].upd_we, 32'(`DUT.cmt[i].upd_reg), `DUT.cmt[i].upd_val,
						`DUT.cmt[i].store, `DUT.cmt[i].st_addr, 32'(`DUT.cmt[i].st_size),
						`DUT.cmt[i].st_data[63:0], `DUT.cmt[i].st_data[127:64], 32'(`DUT.cmt[i].st_be),
						`DUT.cmt[i].exc, 32'(`DUT.cmt[i].vec));
					if (!ok) $finish;
				end
		end
	end
	// FP registers: not in the commit port, for the FPU writes them later than their instruction commits.  In order
	generate if (1) begin : g_fp
		always_ff @(posedge tb_ap68080.clk)
			if (tb_ap68080.rst_n && `FPU_U.pend_we && !`FPU_U.pend_u && ok) begin
				ok = lock_fp(32'(`FPU_U.pend_wa), 32'(`FPU_U.pend_wd[68:53]), {`FPU_U.pend_wd[52:0], 11'd0});
				if (!ok) $finish;
			end
		// the wide file: written late as well
		always_ff @(posedge tb_ap68080.clk)
			if (tb_ap68080.rst_n && `AMMX_U.wq_we != 2'd0 && ok) begin
				if (tb_ap68080.ctrace) $display("%8d W e%0d.%b=%x", tb_ap68080.cycles, `AMMX_U.wq_d, `AMMX_U.wq_we, `AMMX_U.wq_r);
				ok = lock_wide(32'(`AMMX_U.wq_d), 32'(`AMMX_U.wq_we), `AMMX_U.wq_r);
				if (!ok) $finish;
			end
		// ... and V0-V31
		if (`AMMX128) begin : g_v
			always_ff @(posedge tb_ap68080.clk)
				if (tb_ap68080.rst_n && `AMMX_U.vq_we && ok) begin
					if (tb_ap68080.ctrace) $display("%8d W v%0d=%x", tb_ap68080.cycles, `AMMX_U.wq_d, `AMMX_U.vq_r);
					ok = lock_v(32'(`AMMX_U.wq_d), `AMMX_U.vq_r[127:64], `AMMX_U.vq_r[63:0]);
					if (!ok) $finish;
				end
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
		for (int i = 0; i < 2; i++) if (`DUT.cmt[i].valid) begin
			sr = `DUT.cmt[i].sr;
			if (`DUT.cmt[i].exc && (`DUT.cmt[i].vec == 20 || (`DUT.cmt[i].vec > 24 && `DUT.cmt[i].vec < 32))) begin
				if (wt) begin
					n++; sum += tb_ap68080.cycles - t0; wt = 1'b0; ex = 1'b1;
					if (tb_ap68080.cycles - t0 > mx) mx = tb_ap68080.cycles - t0;
					if (ti > mxi) mxi = ti;
				end
				if (ex && `DUT.cmt[i].last) begin
					sume += tb_ap68080.cycles - t0; ex = 1'b0;
					if (tb_ap68080.cycles - t0 > mxe) mxe = tb_ap68080.cycles - t0;
				end
			end
			else if (`DUT.cmt[i].last) ti++;
		end
		if (wt && tb_ap68080.ipl_lvl <= sr[10:8]) wt = 1'b0;        // masked or withdrawn
	end
	final begin
		if (n > 0) $display("interrupts: %0d; clocks to the first uop %0d mean, %0d most, to the last %0d, %0d; at most %0d instructions in between",
			n, sum / n, mx, sume / n, mxe, mxi);
		if ($test$plusargs("memcmp") != 0 && tb_ap68080.result == 1)        // (tools/rand/gen.py)
			for (int i = 0; i < 1 << 18; i++) lock_mem(4 * i, tb_ap68080.mem.mem[i]);
		lock_end();
	end
endmodule
bind tb_ap68080 lock_tap tap ();
