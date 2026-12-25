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
module lock_tap;
	import "DPI-C" function void lock_init(input string image, input string corrupt, input int corrupt_at, input int sr_mask,
		input bit x080, input bit fint_hw);
	import "DPI-C" function void lock_reset();
	import "DPI-C" function void lock_bus(input int a, input int d, input bit rd, input bit err);
	import "DPI-C" function void lock_end();
	import "DPI-C" function bit lock_commit(input int pc, input int opw, input int sr, input bit last_v, input bit last,
		input bit reg_we, input int rnum, input longint val, input bit upd_we, input int upd_reg, input int upd_val,
		input bit store, input int st_addr, input int st_size, input longint st_data,
		input bit fp_we, input int fp_reg, input int fp_se, input longint fp_m, input bit exc, input int vec);

	// The bits of `sr` the core reports.  shortcut: the skeleton (T012) has the CCR only; 16'hFFFF from T017 on.
	localparam logic [15:0] SR_MASK = 16'h001F;

	string prog, corrupt;
	int    corrupt_at;
	bit    ok = 1'b1;
	logic  up = 1'b0;
	initial begin
		if (!$value$plusargs("prog=%s", prog)) prog = "";
		if (!$value$plusargs("corrupt=%s", corrupt)) corrupt = "";
		if (!$value$plusargs("corrupt_at=%d", corrupt_at)) corrupt_at = 100;
		lock_init(prog, corrupt, corrupt_at, 32'(SR_MASK), 1'(`X080), 1'(`FINT_HW));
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
					// fp_*: 0 until the port has them (doc/INTERFACES.md section 3)
					ok = lock_commit(tb_ap68080.dut.cmt[i].pc, 32'(tb_ap68080.dut.cmt[i].opw), 32'(tb_ap68080.dut.cmt[i].sr),
						1'b1, tb_ap68080.dut.cmt[i].last,
						tb_ap68080.dut.cmt[i].reg_we, 32'(tb_ap68080.dut.cmt[i].rnum), tb_ap68080.dut.cmt[i].val,
						tb_ap68080.dut.cmt[i].upd_we, 32'(tb_ap68080.dut.cmt[i].upd_reg), tb_ap68080.dut.cmt[i].upd_val,
						tb_ap68080.dut.cmt[i].store, tb_ap68080.dut.cmt[i].st_addr, 32'(tb_ap68080.dut.cmt[i].st_size),
						tb_ap68080.dut.cmt[i].st_data,
						1'b0, 0, 0, 64'd0,
						tb_ap68080.dut.cmt[i].exc, 32'(tb_ap68080.dut.cmt[i].vec));
					if (!ok) $finish;
				end
		end
	end
	final lock_end();
endmodule
bind tb_ap68080 lock_tap tap ();
