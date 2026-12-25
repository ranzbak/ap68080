//--------------------------------------------------------------------------//
// From the AP68040's bench                                                 //
//                                                                          //
// tb_cputest.sv - WinUAE cputest corpus replay on the core's memory port    //
//                                                                          //
// tools/cputest/replay_gen.py expands one corpus slice into APR2 records   //
// (input state, oracle state, memory setup and checks, exception frames). //
// Each round runs on the core through its port only: a monitor program    //
// (asm/cputest_mon.s, at $4211_0000) loads the round's registers from a   //
// mailbox and enters the tested instruction through a format $0 RTE, the  //
// way the native cputest runner does.  Every vector leads to a capture    //
// stub that saves the registers with absolute addressing (the corpus      //
// stack holds the frame under test) and reports through a bus write; the  //
// bench then tells it to resume through RTE (a trace stacked on a primary //
// exception) or to stop, and compares registers, SR, exception frame and  //
// memory writes with the oracle -- the same checks as the previous core's //
// tb_dat_replay.v.                                                        //
//                                                                          //
// Memory: the corpus' low memory ($0-$7FFF) and test memory (TBASE, from  //
// the job header), the synthetic vector table at CAPV (VBR), the monitor  //
// and its mailbox.  Other addresses read zero and ignore writes.          //
//                                                                          //
// NOEXC=1 (run_cputest.py --noexc), until the core takes exceptions (T017):  //
// a round enters through MOVE to SR and JMP and ends where the core stops, //
// at the round's final ILLEGAL.  Registers and flags come from the commit  //
// port, and a reset of the core comes before the next round.  Checked:     //
// registers, CCR, the end's PC, memory; not SR's high byte, frames, traces //
// (T1 and T0 are entered as 0).  Rounds with another exception, an         //
// interrupt or the FPU are counted, not run.                               //
//                                                                          //
// Plusargs: +job= +lmem= +tmem= +mon= (the monitor binary), +limit=N,      //
// +trace_round=N, +report=N (mismatch lines printed, default 40),         //
// +watch=<hex address> (report the bench's writes to that byte), and those//
// of mem_port_model.sv.  The core's options: DEFS, as for tb_ap68080.sv.  //
//--------------------------------------------------------------------------//

`timescale 1ns/1ps

module tb_cputest;

localparam logic [31:0] TMEM_MAX = 32'h0020_0000;
localparam logic [31:0] CAPV  = 32'h4210_0000;   // VBR: the vector table
localparam logic [31:0] MONB  = 32'h4211_0000;   // monitor image base
localparam int          MONN  = 32'h0003_0000;   // monitor, mailbox, stack
localparam logic [31:0] CAPT  = 32'h4211_1000;   // capture routine
localparam logic [31:0] IDLE  = 32'h4211_1800;   // monitor reset entry
localparam logic [31:0] MBOX  = 32'h4212_0000;
localparam logic [31:0] MSTK  = 32'h4213_0000;
localparam logic [31:0] RND2  = 32'h524E_4432;

localparam logic [31:0] F_FPU         = 32'h0000_0001;
localparam logic [31:0] F_IGNORE_EXC  = 32'h0000_0002;
localparam logic [31:0] F_CHECK_FPIAR = 32'h0000_0020;

//--------------------------------------------------------------------------
// clock, reset, core, memory port
//--------------------------------------------------------------------------
`ifndef PIPES
`define PIPES 1
`endif
`ifndef FUSE
`define FUSE 0
`endif
`ifndef X080
`define X080 1
`endif
`ifndef FINT_HW
`define FINT_HW 1
`endif
`ifndef FPU_DIV
`define FPU_DIV 1
`endif
`ifndef NOEXC
`define NOEXC 0
`endif

logic clk = 1'b0;
always #5 clk = ~clk;
logic rst_n;

logic        mem_req, mem_write, mem_line, mem_ack, mem_burst, mem_berr;
logic  [1:0] mem_size;
logic [31:0] mem_addr, mem_wdata, mem_rdata;
logic  [2:0] mem_fc;
logic  [2:0] ipl;
logic [31:0] dbg_pc;
logic        halted;
logic        snoop_stb;
logic [31:0] snoop_addr;

// (the monitor at $42110000 lies in the fast RAM block $4xxxxxxx)
ap68080 #(.PIPES(`PIPES), .FUSE(`FUSE), .X080(`X080), .FINT_HW(`FINT_HW), .FPU_DIV(`FPU_DIV)) dut (
	.clk(clk), .rst_n(rst_n),
	.mem_req(mem_req), .mem_write(mem_write), .mem_instr(), .mem_size(mem_size), .mem_line(mem_line),
	.mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_fc(mem_fc), .mem_cach(),
	.mem_ack(mem_ack), .mem_burst(mem_burst), .mem_rdata(mem_rdata), .mem_berr(mem_berr),
	.z2ram_ena(1'b0), .z3ram_base0(5'd0), .z3ram_ena0(1'b1), .z3ram_blk(16'h0010), .z3ram_base2(8'd0),
	.z3ram_ena2(1'b0), .ichip_ena(1'b1), .slow_cfg(2'd0), .z3ram_rtg(1'b0),
	.snoop_stb(snoop_stb), .snoop_addr(snoop_addr),
	.ipl_n(~ipl),
	.cacr_out(), .vbr_out(), .nresetout(), .cache_maint(),
	.debug_halted(halted), .debug_pc(dbg_pc), .debug_fe()
);

logic        xfer_v, ev, ev_rd, ev_err;
logic [31:0] xfer_addr, ev_addr, ev_data, ext_rdata;
logic  [3:0] ev_be;
logic  [2:0] ev_fc;
mem_port_model #(.EXT(1)) mem (
	.clk(clk), .nreset(rst_n),
	.mem_req(mem_req), .mem_write(mem_write), .mem_line(mem_line), .mem_size(mem_size),
	.mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_fc(mem_fc),
	.mem_ack(mem_ack), .mem_burst(mem_burst), .mem_berr(mem_berr), .mem_rdata(mem_rdata),
	.snoop_stb(snoop_stb), .snoop_addr(snoop_addr),
	.hold(1'b0), .tea_req(1'b0), .ext_rdata(ext_rdata),
	.xfer_v(xfer_v), .xfer_rd(), .xfer_addr(xfer_addr), .xfer_fc(),
	.ev(ev), .ev_rd(ev_rd), .ev_err(ev_err), .ev_addr(ev_addr), .ev_data(ev_data), .ev_be(ev_be), .ev_fc(ev_fc)
);

//--------------------------------------------------------------------------
// memory
//--------------------------------------------------------------------------
logic [31:0] TBASE, TSIZE, odd_vector;
logic  [7:0] lmem [0:32767];
logic  [7:0] tmem [0:TMEM_MAX-1];
logic  [7:0] mon  [0:MONN-1];
logic        boot;            // reset: SSP/PC come from the monitor

function automatic logic [7:0] rd8(input logic [31:0] a);
	logic [31:0] v;
	logic  [7:0] vec;
	if (boot && a < 32'd8) begin
		v = (a < 32'd4) ? MSTK : IDLE;
		return v[31 - 8 * a[1:0] -: 8];
	end
	if (a[31:15] == 17'd0) return lmem[a[14:0]];
	if (a >= TBASE && a < TBASE + TSIZE) return tmem[a - TBASE];
	if (a >= CAPV && a < CAPV + 32'h400) begin
		vec = 8'((a - CAPV) >> 2);
		v = (odd_vector != 32'd0 && vec >= 8'd4) ? odd_vector
		                                        : MONB + {20'd0, vec, 4'd0};
		return v[31 - 8 * a[1:0] -: 8];
	end
	if (a >= MONB && a < MONB + MONN) return mon[a - MONB];
	return 8'h00;
endfunction

int          jr;                // the record (round) being run
logic [31:0] watch_addr;        // +watch=: report every write to this byte
task automatic wr8(input logic [31:0] a, input logic [7:0] v);
	if (a == watch_addr)
		$display("%0t WATCH j%0d %08x <= %02x (was %02x)", $time, jr, a, v, rd8(a));
	if (a[31:15] == 17'd0) lmem[a[14:0]] = v;
	else if (a >= TBASE && a < TBASE + TSIZE) tmem[a - TBASE] = v;
	else if (a >= MONB && a < MONB + MONN) mon[a - MONB] = v;
endtask

function automatic logic [31:0] rdv(input logic [31:0] a, input logic [7:0] sz);
	if (sz == 8'd0) return {24'd0, rd8(a)};
	if (sz == 8'd1) return {16'd0, rd8(a), rd8(a + 1)};
	return {rd8(a), rd8(a + 1), rd8(a + 2), rd8(a + 3)};
endfunction

task automatic wrv(input logic [31:0] a, input logic [7:0] sz, input logic [31:0] v);
	int nb;
	nb = (sz == 8'd0) ? 1 : (sz == 8'd1) ? 2 : 4;
	for (int i = 0; i < nb; i++) wr8(a + i, 8'(v >> (8 * (nb - 1 - i))));
endtask

assign ext_rdata = {rd8({xfer_addr[31:2], 2'b00}), rd8({xfer_addr[31:2], 2'b01}),
                    rd8({xfer_addr[31:2], 2'b10}), rd8({xfer_addr[31:2], 2'b11})};

// CPU writes, and counts of the events the round follows
int          evt_cnt;         // the capture stub reported (EVT written)
int          frm_cnt;         // the entry RTE read its frame's format word
int          iack_cnt;        // an interrupt's vector was read (the data cache is off)
int          rdy_cnt;         // the monitor reached its idle loop (mask 7)
int          rdy0;            // rdy_cnt already used by a round
logic [31:0] frm_addr;        // the entry RTE frame of this round
initial begin evt_cnt = 0; frm_cnt = 0; iack_cnt = 0; rdy_cnt = 0; end
always @(posedge clk) begin
	if (ev && !ev_err && !ev_rd) begin
		for (int i = 0; i < 4; i++)
			if (ev_be[3 - i]) wr8({ev_addr[31:2], 2'(i)}, ev_data[31 - 8 * i -: 8]);
		if ({ev_addr[31:2], 2'b00} == MBOX + 32'h100 && ev_be[3]) evt_cnt = evt_cnt + 1;
		if ({ev_addr[31:2], 2'b00} == MBOX + 32'h204 && ev_be[3]) rdy_cnt = rdy_cnt + 1;
	end
	// the read that covers the frame's last byte: the format word
	if (ev && !ev_err && ev_rd &&
	    {ev_addr[31:2], 2'b00} == ((frm_addr + 32'd7) & ~32'd3) &&
	    ev_be[2'd3 - 2'(frm_addr + 32'd7)])
		frm_cnt = frm_cnt + 1;
	if (ev && ev_rd && ev_fc == 3'd5 && ev_addr >= CAPV + 32'h64 && ev_addr < CAPV + 32'h80) iack_cnt = iack_cnt + 1;
end

// +trace_round: that round's memory accesses
always @(posedge clk) begin
	if (jr == trace_round && ev)
		$display("%0t BUS %s %08x data=%08x be=%b fc=%0d err=%b", $time, ev_rd ? "RD" : "WR",
		         ev_addr, ev_data, ev_be, ev_fc, ev_err);
end

//--------------------------------------------------------------------------
// APR2 input
//--------------------------------------------------------------------------
int jf, jn;
int errors, ran, mism, skipped, noexc, report_lim, trace_round;
logic [31:0] flags, test_idx, round_idx;

function automatic logic [7:0] jread8();
	int r;
	r = $fgetc(jf);
	if (r < 0) begin $display("FAIL: unexpected end of the job file"); $finish; end
	return r[7:0];
endfunction
function automatic logic [15:0] jread16();
	logic [7:0] h;
	h = jread8();
	return {h, jread8()};
endfunction
function automatic logic [31:0] jread32();
	logic [15:0] h;
	h = jread16();
	return {h, jread16()};
endfunction

logic [31:0] i_regs [16];
logic [31:0] i_sr, i_pc, i_ssp, i_msp, i_fpcr, i_fpsr, i_fpiar;
logic [31:0] i_fe [8];
logic [63:0] i_fm [8];
logic  [7:0] i_level;
logic [31:0] e_regs [16];
logic [31:0] e_sr, e_srmask, e_fpcr, e_fpsr, e_fpiar, e_pc;
logic [31:0] e_fe [8];
logic [63:0] e_fm [8];
logic  [7:0] e_exc, e_trace, e_group2;
logic [15:0] e_trace_sr, e_trace_srmask;
logic [31:0] e_trace_pc;
logic  [7:0] frame_b [256];
logic  [7:0] frame_m [256];
int          frame_len;
logic [31:0] em_a [256];
logic  [7:0] em_sz [256];
logic [31:0] em_v [256], em_old [256];
int          em_cnt;
logic [31:0] pp_a [512];
logic [15:0] pp_n [512];
int          pp_off [512];
logic  [7:0] pp_b [16384];
int          post_cnt, clean_cnt, pp_bytes;

task automatic read_apply_patches();
	int cnt, len;
	logic [31:0] a;
	cnt = jread16();
	for (int i = 0; i < cnt; i++) begin
		a = jread32(); len = jread16();
		for (int j = 0; j < len; j++) wr8(a + j, jread8());
	end
endtask

// post (deferred) and cleanup patches share one store: post first
task automatic read_deferred(output int cnt);
	cnt = jread16();
	for (int i = 0; i < cnt; i++) begin
		int k;
		k = post_cnt + clean_cnt + i;
		if (k >= 512) begin $display("FAIL: patch table overflow"); $finish; end
		pp_a[k] = jread32(); pp_n[k] = jread16(); pp_off[k] = pp_bytes;
		for (int j = 0; j < pp_n[k]; j++) begin
			if (pp_bytes >= 16384) begin $display("FAIL: patch store overflow"); $finish; end
			pp_b[pp_bytes] = jread8(); pp_bytes++;
		end
	end
endtask

task automatic apply_deferred();
	for (int k = 0; k < post_cnt + clean_cnt; k++)
		for (int j = 0; j < pp_n[k]; j++) wr8(pp_a[k] + j, pp_b[pp_off[k] + j]);
endtask

task automatic mismatch(input string what, input logic [31:0] exp, input logic [31:0] got);
	mism++;
	if (mism <= report_lim)
		$display("MISMATCH j%0d t%0d r%0d %s: expected %08x got %08x (op=%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x%02x sr=%04x)",
		         jr, test_idx, round_idx, what, exp, got,
		         rd8(i_pc), rd8(i_pc + 1), rd8(i_pc + 2), rd8(i_pc + 3),
		         rd8(i_pc + 4), rd8(i_pc + 5), rd8(i_pc + 6), rd8(i_pc + 7),
		         rd8(i_pc + 8), rd8(i_pc + 9), rd8(i_pc + 10), rd8(i_pc + 11),
		         rd8(i_pc + 12), rd8(i_pc + 13), rd8(i_pc + 14), rd8(i_pc + 15),
		         i_sr[15:0]);
endtask

//--------------------------------------------------------------------------
// one round
//--------------------------------------------------------------------------
logic [31:0] sh [32];           // NOEXC: the registers and flags as committed
logic  [4:0] sh_ccr;
logic        booted = 1'b0;
generate if (`NOEXC) begin : g_noexc
	always @(posedge clk) if (dut.cmt[0].valid) begin
		if (dut.cmt[0].upd_we) sh[dut.cmt[0].upd_reg[4:0]] = dut.cmt[0].upd_val;
		if (dut.cmt[0].reg_we) sh[dut.cmt[0].rnum[4:0]] = dut.cmt[0].val[31:0];
		sh_ccr = dut.cmt[0].sr[4:0];
	end
end endgenerate

logic [31:0] cap_regs [16];
logic [31:0] cap_sp, cap_msp;
logic [15:0] cap_fe [8];
logic [63:0] cap_fm [8];
logic [31:0] cap_fpcr, cap_fpsr, cap_fpiar;
logic  [7:0] cap_vec;
logic  [7:0] frm_save [8];

task automatic boot_core();
	rst_n = 1'b0;
	boot   = 1'b1;
	repeat (16) @(posedge clk);
	rst_n = 1'b1;
	// after the first reset clear only the instruction cache's tags: the branch predictor keeps what the rounds before
	// taught it, as in a run without resets, and the reset takes 450 clocks less
	if (booted) begin
		repeat (4) @(negedge clk);            // (the core delays its reset)
		dut.fetch.sweep_all = 1'b0;
		dut.fetch.sw = '1 << dut.fetch.IW;
	end
	booted = `NOEXC != 0;
	// the first instruction fetch from the monitor ends the reset overlay
	while (!(xfer_v && xfer_addr >= MONB && xfer_addr < MONB + 32'h2000)) @(posedge clk);
	boot = 1'b0;
	rdy0 = rdy_cnt;
endtask

task automatic read_capture();
	for (int i = 0; i < 15; i++) cap_regs[i] = rdv(MBOX + 32'h104 + 4 * i, 8'd2);
	cap_regs[15] = rdv(MBOX + 32'h140, 8'd2);
	cap_sp  = rdv(MBOX + 32'h144, 8'd2);
	cap_msp = rdv(MBOX + 32'h148, 8'd2);
	cap_vec = rdv(MBOX + 32'h102, 8'd1);
	// FMOVEM.X layout: sign/exponent, a zero word, the 64-bit mantissa
	for (int i = 0; i < 8; i++) begin
		cap_fe[i] = 16'(rdv(MBOX + 32'h170 + 12 * i, 8'd1));
		cap_fm[i] = {rdv(MBOX + 32'h174 + 12 * i, 8'd2), rdv(MBOX + 32'h178 + 12 * i, 8'd2)};
	end
	cap_fpcr  = rdv(MBOX + 32'h1D0, 8'd2);
	cap_fpsr  = rdv(MBOX + 32'h1D4, 8'd2);
	cap_fpiar = rdv(MBOX + 32'h1D8, 8'd2);
endtask

task automatic command(input logic [15:0] c);
	wrv(MBOX + 32'h200, 8'd1, {16'd0, c});
endtask

task automatic check_final();
	logic [15:0] sr;
	logic [31:0] fsp, want_pc;
	if (!(flags & F_IGNORE_EXC) && cap_vec !== e_exc) mismatch("exception", e_exc, cap_vec);
	for (int i = 0; i < 16; i++)
		if (cap_regs[i] !== e_regs[i])
			mismatch($sformatf("%s%0d", i < 8 ? "D" : "A", i % 8), e_regs[i], cap_regs[i]);
	// the SR the exception saw: the stacked SR, the format $0 frame's on
	// the master stack under a throwaway frame
	fsp = (rdv(cap_sp + 6, 8'd1) >> 12 == 1) ? cap_msp : cap_sp;
	sr  = `NOEXC ? {e_sr[15:5], sh_ccr} : rdv(fsp, 8'd1);
	if (((sr ^ e_sr[15:0]) & e_srmask[15:0]) != 16'd0) mismatch("SR", e_sr, {16'd0, sr});
	if (`NOEXC) begin
		want_pc = frame_len != 0 ? {frame_b[2], frame_b[3], frame_b[4], frame_b[5]} : e_pc;
		if (dbg_pc !== want_pc) mismatch("end PC", want_pc, dbg_pc);
	end
	else if (frame_len != 0) begin
		for (int i = 0; i < frame_len; i++)
			if (((rd8(cap_sp + i) ^ frame_b[i]) & frame_m[i]) != 8'd0) begin
				if (mism < report_lim)
					$display("  frame byte %0d at %08x mask=%02x", i, cap_sp + i, frame_m[i]);
				mismatch("exception frame", frame_b[i], rd8(cap_sp + i));
			end
	end
	else if (!(flags & F_IGNORE_EXC) && e_exc == 8'd4) begin
		if (rdv(cap_sp + 2, 8'd2) !== e_pc) mismatch("end PC", e_pc, rdv(cap_sp + 2, 8'd2));
	end
	if (flags & F_FPU) begin
		for (int i = 0; i < 8; i++) begin
			if (cap_fe[i] !== e_fe[i][15:0])
				mismatch($sformatf("FP%0d sign/exp", i), e_fe[i], {16'd0, cap_fe[i]});
			if (cap_fm[i][63:32] !== e_fm[i][63:32])
				mismatch($sformatf("FP%0d mantissa hi", i), e_fm[i][63:32], cap_fm[i][63:32]);
			if (cap_fm[i][31:0] !== e_fm[i][31:0])
				mismatch($sformatf("FP%0d mantissa lo", i), e_fm[i][31:0], cap_fm[i][31:0]);
		end
		if (cap_fpcr !== e_fpcr) mismatch("FPCR", e_fpcr, cap_fpcr);
		if (cap_fpsr !== e_fpsr) mismatch("FPSR", e_fpsr, cap_fpsr);
		// the native runner checks FPIAR when the result stream names it,
		// or when execution changed it from the input value
		if ((flags & F_CHECK_FPIAR) || cap_fpiar !== i_fpiar)
			if (cap_fpiar !== e_fpiar) mismatch("FPIAR", e_fpiar, cap_fpiar);
	end
	for (int i = 0; i < em_cnt; i++) begin
		if (rdv(em_a[i], em_sz[i]) !== em_v[i])
			mismatch("memory write", em_v[i], rdv(em_a[i], em_sz[i]));
		wrv(em_a[i], em_sz[i], em_old[i]);
	end
endtask

localparam int EXEC_TIMEOUT = 20000;

task automatic run_round();
	int t, evt0, frm0, iack0;
	logic saw_trace, done, trace_bits;
	logic [31:0] tpc;
	if (`NOEXC && (e_exc != 8'd4 || frame_len > 8 || i_level != 8'd0 || (flags & F_FPU))) begin
		noexc++;
		return;
	end
	// supervisor rounds: the corpus' stack image at the ISP the entry RTE
	// leaves (as the native runner copies it)
	if (i_sr[13])
		for (int i = 0; i < 32; i++) wr8(i_ssp + i, rd8(i_regs[15] + i));
	// the entry RTE frame below that ISP; restored once RTE has read it
	frm_addr = i_ssp - 32'd8;
	for (int i = 0; i < 8; i++) frm_save[i] = rd8(frm_addr + i);
	if (!`NOEXC) begin
		wrv(frm_addr, 8'd1, i_sr);
		wrv(frm_addr + 2, 8'd2, i_pc);
		wrv(frm_addr + 6, 8'd1, 32'd0);
	end
	for (int i = 0; i < 15; i++) wrv(MBOX + 32'h004 + 4 * i, 8'd2, i_regs[i]);
	wrv(MBOX + 32'h040, 8'd2, i_regs[15]);
	wrv(MBOX + 32'h044, 8'd2, frm_addr);
	wrv(MBOX + 32'h048, 8'd2, i_msp);
	wrv(MBOX + 32'h04C, 8'd2, CAPV);
	// (a round that does not use the FPU: its FP state not loaded or saved)
	wrv(MBOX + 32'h050, 8'd1, (flags & F_FPU) ? 32'd0 : 32'd1);
	for (int i = 0; i < 8; i++) begin
		wrv(MBOX + 32'h060 + 12 * i, 8'd2, {i_fe[i][15:0], 16'd0});
		wrv(MBOX + 32'h064 + 12 * i, 8'd2, i_fm[i][63:32]);
		wrv(MBOX + 32'h068 + 12 * i, 8'd2, i_fm[i][31:0]);
	end
	wrv(MBOX + 32'h0C0, 8'd2, i_fpcr);
	wrv(MBOX + 32'h0C4, 8'd2, i_fpsr);
	wrv(MBOX + 32'h0C8, 8'd2, i_fpiar);
	if (jr == trace_round) begin
		$display("ROUND j%0d t%0d r%0d flags=%08x sr=%04x pc=%08x ssp=%08x msp=%08x",
		         jr, test_idx, round_idx, flags, i_sr[15:0], i_pc, i_ssp, i_msp);
		for (int i = 0; i < 16; i++)
			$display("  %s%0d=%08x", i < 8 ? "D" : "A", i % 8, i_regs[i]);
		for (int i = 0; i < 8; i++)
			$display("  FP%0d=%04x_%016x", i, i_fe[i][15:0], i_fm[i]);
		$display("  FPCR=%08x FPSR=%08x FPIAR=%08x", i_fpcr, i_fpsr, i_fpiar);
	end
	// the native runner raises the interrupt before its entry RTE, with
	// the interrupt mask at 7: wait for the monitor to be idle there (the
	// previous round's capture loop runs at that round's mask)
	t = 0;
	while (rdy_cnt == rdy0 && t < EXEC_TIMEOUT) begin @(posedge clk); t++; end
	if (rdy_cnt == rdy0) begin
		$display("FAIL j%0d t%0d r%0d: the monitor did not come back to its idle loop",
		         jr, test_idx, round_idx);
		errors++;
		boot_core();
		return;
	end
	rdy0 = rdy_cnt;
	ipl = i_level[2:0];
	evt0  = evt_cnt;
	frm0  = frm_cnt;
	iack0 = iack_cnt;
	wrv(MBOX + 32'h1E0, 8'd1, `NOEXC);
	wrv(MBOX + 32'h1E2, 8'd1, i_sr & 32'h3FFF);
	wrv(MBOX + 32'h1E4, 8'd2, i_pc);
	wrv(MBOX + 32'h1E8, 8'd2, i_ssp);
	wrv(MBOX, 8'd1, 32'd1);

	trace_bits = (i_sr[15:14] != 2'd0) || (e_sr[15:14] != 2'd0);
	saw_trace = 1'b0;
	done = 1'b0;
	t = 0;
	while (!done && t < EXEC_TIMEOUT) begin
		@(posedge clk);
		t++;
		if (`NOEXC && halted) begin              // its last stores leave the store buffer
			for (int q = 0; q < 32; q++) begin @(posedge clk); if (mem_req) q = 0; end
			for (int i = 0; i < 16; i++) cap_regs[i] = sh[i];
			cap_vec = 8'd4;
			done = 1'b1;
		end
		if (frm_cnt != frm0) begin
			for (int i = 0; i < 8; i++) wr8(frm_addr + i, frm_save[i]);
			frm0 = frm_cnt;
			frm_addr = 32'hFFFF_FFF0;
		end
		// the request is released once the core has acknowledged it
		if (iack_cnt != iack0) ipl = 3'd0;
		if (evt_cnt != evt0) begin
			evt0 = evt_cnt;
			read_capture();
			if (jr == trace_round)
				$display("EVENT vec=%0d sp=%08x sr=%04x pc=%08x", cap_vec, cap_sp,
				         rdv(cap_sp, 8'd1), rdv(cap_sp + 2, 8'd2));
			if (cap_vec == 8'd9) begin
				tpc = rdv(cap_sp + 2, 8'd2);
				if (saw_trace && e_exc != 8'd9) begin
					// the trace bits survive the trace's RTE: the filler
					// instruction traces again on the way to the terminal
					// ILLEGAL.  Only the first trace is the oracle's (as in
					// the previous core's bench, whose vector 9 was RTE).
					command(16'd1);
				end
				else if (e_trace != 8'd0 || e_exc == 8'd9) begin
					if (e_trace == 8'd2) begin
						if (((rdv(cap_sp, 8'd1) ^ e_trace_sr) & e_trace_srmask) != 0)
							mismatch("trace SR", e_trace_sr, rdv(cap_sp, 8'd1));
						if (tpc !== e_trace_pc) mismatch("trace PC", e_trace_pc, tpc);
					end
					saw_trace = 1'b1;
					if (e_exc == 8'd9) done = 1'b1;
					else command(16'd1);
				end
				else if (trace_bits && e_exc != 8'd0 &&
				         tpc == MONB + {20'd0, e_exc, 4'd0}) begin
					// a trace at the recorded exception's handler entry,
					// beyond what the corpus records: run on to that handler
					command(16'd1);
				end
				else begin
					mismatch("unexpected trace", 32'd0, rdv(cap_sp, 8'd1));
					done = 1'b1;
				end
			end
			else done = 1'b1;
			t = 0;
		end
	end
	if (!done) begin
		$display("FAIL j%0d t%0d r%0d: execution timeout, pc=%08x", jr, test_idx, round_idx, dbg_pc);
		errors++;
		if (frm_addr != 32'hFFFF_FFF0)
			for (int i = 0; i < 8; i++) wr8(frm_addr + i, frm_save[i]);
		boot_core();
		ipl = 3'd0;
		return;
	end
	if (e_trace != 8'd0 && !saw_trace && !`NOEXC) mismatch("missing trace", 9, 0);
	check_final();
	ran++;
	ipl = 3'd0;
	if (`NOEXC) boot_core();
	else command(16'd2);
endtask

//--------------------------------------------------------------------------
// main
//--------------------------------------------------------------------------
string job_file, lmem_file, tmem_file, mon_file;
int limit;

initial begin
	logic [31:0] magic, ver, tb, ts, ov;
	int fd, got;
	rst_n = 1'b0; boot = 1'b1; ipl = 3'd0;
	frm_addr = 32'hFFFF_FFF0;
	errors = 0; ran = 0; mism = 0; skipped = 0; noexc = 0;
	if (!$value$plusargs("report=%d", report_lim)) report_lim = 40;
	if (!$value$plusargs("trace_round=%d", trace_round)) trace_round = -1;
	if (!$value$plusargs("limit=%d", limit)) limit = 32'h7FFF_FFFF;
	if (!$value$plusargs("watch=%h", watch_addr)) watch_addr = 32'hFFFF_FFFF;
	if (!$value$plusargs("job=%s", job_file) || !$value$plusargs("lmem=%s", lmem_file) ||
	    !$value$plusargs("tmem=%s", tmem_file) || !$value$plusargs("mon=%s", mon_file)) begin
		$display("FAIL: require +job= +lmem= +tmem= +mon=");
		$finish;
	end
	for (int i = 0; i < 32768; i++) lmem[i] = 8'd0;
	for (int i = 0; i < MONN; i++) mon[i] = 8'd0;
	fd = $fopen(lmem_file, "rb"); got = $fread(lmem, fd); $fclose(fd);
	fd = $fopen(mon_file, "rb");  got = $fread(mon, fd);  $fclose(fd);
	jf = $fopen(job_file, "rb");
	if (jf == 0) begin $display("FAIL: cannot open the job"); $finish; end
	magic = jread32(); ver = jread32(); jn = jread32();
	tb = jread32(); ts = jread32(); ov = jread32();
	if (magic != "APR2" || ver != 32'd3 || ts > TMEM_MAX) begin
		$display("FAIL: unsupported APR2 job");
		$finish;
	end
	TBASE = tb; TSIZE = ts; odd_vector = ov;
	fd = $fopen(tmem_file, "rb"); got = $fread(tmem, fd); $fclose(fd);
	if (jn > limit) jn = limit;
	$display("tb_cputest: %0d APR2 records, test memory %08x/%0dK", jn, TBASE, TSIZE / 1024);

	boot_core();
	for (jr = 0; jr < jn; jr++) begin
		if (jread32() != RND2) begin $display("FAIL: record desync at %0d", jr); $finish; end
		test_idx = jread32(); round_idx = jread32(); flags = jread32();
		for (int k = 0; k < 16; k++) i_regs[k] = jread32();
		i_sr = jread32(); i_pc = jread32(); i_ssp = jread32(); i_msp = jread32();
		for (int k = 0; k < 8; k++) begin i_fe[k] = jread32(); i_fm[k] = {jread32(), jread32()}; end
		i_fpcr = jread32(); i_fpsr = jread32(); i_fpiar = jread32();
		i_level = jread8();
		read_apply_patches();
		begin
			int n;
			n = jread16();
			for (int k = 0; k < n; k++) begin
				logic [31:0] ta, tv;
				logic  [7:0] kind;
				ta = jread32(); kind = jread8();
				tv = rdv(ta, 8'd2);
				if (kind == 8'd1) wrv(ta, 8'd2, {tv[15:0], tv[31:16]});
				else if (kind == 8'd2) wrv(ta, 8'd1, (tv[31:16] == 16'h2048) ? 32'h4AFC : 32'h2048);
			end
		end
		for (int k = 0; k < 16; k++) e_regs[k] = jread32();
		e_sr = jread32(); e_srmask = jread32();
		for (int k = 0; k < 8; k++) begin e_fe[k] = jread32(); e_fm[k] = {jread32(), jread32()}; end
		e_fpcr = jread32(); e_fpsr = jread32(); e_fpiar = jread32();
		e_exc = jread8(); e_pc = jread32();
		e_trace = jread8(); e_group2 = jread8();
		e_trace_sr = jread16(); e_trace_srmask = jread16(); e_trace_pc = jread32();
		frame_len = jread16();
		for (int k = 0; k < frame_len; k++) frame_b[k] = jread8();
		for (int k = 0; k < frame_len; k++) frame_m[k] = jread8();
		em_cnt = jread16();
		for (int k = 0; k < em_cnt; k++) begin
			em_a[k] = jread32(); em_sz[k] = jread8(); em_v[k] = jread32(); em_old[k] = jread32();
		end
		post_cnt = 0; clean_cnt = 0; pp_bytes = 0;
		read_deferred(post_cnt);
		read_deferred(clean_cnt);
		// ignored rounds carry no oracle
		if (flags & F_IGNORE_EXC) skipped++;
		else run_round();
		apply_deferred();
	end
	$display("cputest replay: %0d rounds, %0d skipped (no oracle), %0d mismatches, %0d harness errors",
	         ran, skipped, mism, errors);
	if (`NOEXC) $display("noexc: %0d rounds not run", noexc);
	if (mem.bad != 0) begin $display("FAIL: %0d violations of the port's handshake", mem.bad); errors++; end
	if (mism == 0 && errors == 0) $display("ALL TESTS PASSED");
	else $display("TEST FAILED with %0d errors", mism + errors);
	$finish;
end

endmodule
