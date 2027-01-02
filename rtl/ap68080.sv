// SPDX-License-Identifier: GPL-2.0-or-later
// AP68080: the core (doc/INTERFACES.md section 1, doc/ARCHITECTURE.md).
//
//   fetch  F1-F4, D1     decode  D2     issue  D3 (microcode, micro-operations)     backend  RR to WB, units, bus unit
//
// Not here yet: 64-bit accesses (T030).  At an
// instruction it cannot do yet the core stops with debug_halted.
`default_nettype none
module ap68080
	import ap68080_pkg::uop_t, ap68080_pkg::dslot_t, ap68080_pkg::drec_t, ap68080_pkg::dord_t, ap68080_pkg::bres_t, ap68080_pkg::brk_t;
#(
	parameter int PIPES    = ap68080_pkg::PIPES,
	parameter bit FUSE     = ap68080_pkg::FUSE,
	parameter bit PAIR_ST  = ap68080_pkg::PAIR_ST,
	parameter bit PAIR_MA  = ap68080_pkg::PAIR_MA,
	parameter bit PAIR_LU  = ap68080_pkg::PAIR_LU,
	parameter bit PAIR_UN  = ap68080_pkg::PAIR_UN,
	parameter bit PAIR_V   = ap68080_pkg::PAIR_V,
	parameter bit X080     = ap68080_pkg::X080,
	parameter bit FINT_HW  = ap68080_pkg::FINT_HW,
	parameter int FPU_BANK = ap68080_pkg::FPU_BANK,
	parameter bit FTRANS_HW = ap68080_pkg::FTRANS_HW,
	parameter int PCR_MODE = ap68080_pkg::PCR_MODE,
	parameter int DC_KB    = ap68080_pkg::DC_KB,
	parameter int IC_KB    = ap68080_pkg::IC_KB,
	parameter int FPU_DIV  = ap68080_pkg::FPU_DIV,
	parameter bit FPU      = ap68080_pkg::FPU,
	parameter int BTC_N    = ap68080_pkg::BTC_N,
	parameter int BTC_WAYS = ap68080_pkg::BTC_WAYS,
	parameter int BHT_N    = ap68080_pkg::BHT_N,
	parameter int RAS_N    = ap68080_pkg::RAS_N,
	parameter int SB_N     = ap68080_pkg::SB_N,
	parameter bit EXT_WRITER = ap68080_pkg::EXT_WRITER,
	parameter bit EXT_SCREEN = ap68080_pkg::EXT_SCREEN,
	parameter bit EXT_MAP  = ap68080_pkg::EXT_MAP,
	parameter bit EXT_SOUND = ap68080_pkg::EXT_SOUND,
	parameter bit LONG_LINE = ap68080_pkg::LONG_LINE,
	parameter bit STORE_B2B = ap68080_pkg::STORE_B2B,
	parameter bit LINE_WB = ap68080_pkg::LINE_WB,
	parameter int EXT_IDLE = ap68080_pkg::EXT_IDLE,
	parameter int LSW      = ap68080_pkg::LSW,
	parameter bit BLOCK_ST = ap68080_pkg::BLOCK_ST,
	parameter bit AMMX128  = ap68080_pkg::AMMX128,
	parameter bit TWO_LN   = ap68080_pkg::TWO_LN,
	parameter bit XC7      = ap68080_pkg::XC7
)(
	input  wire logic         clk, rst_n,
	// before a reset: rst_req holds until rst_ack says that no dirty line is left in the data cache, then until rst_n falls
	input  wire logic         rst_req,
	output logic              rst_ack,
	// memory port
	output logic              mem_req, mem_write, mem_instr, mem_line, mem_cach,
	output logic  [3:0]       mem_blk,                     // LONG_LINE: these blocks of 16 bytes of the line; 0: a request as without it
	output logic  [1:0]       mem_size,
	output logic [31:0]       mem_addr, mem_wdata,
	output logic  [2:0]       mem_fc,
	input  wire logic         mem_ack, mem_burst, mem_berr,
	// LINE_WB (else mem_lreq is 0): the dirty blocks of the line at mem_addr go out: a level, never with mem_req, until the last block has room.  mem_lroom: a pulse for each 16 bytes that may come (at least four clocks apart),
	// mem_lno: a pulse in place of the first: this memory does not do that.  mem_wv: a long word is on mem_addr and mem_wdata; four for each mem_lroom, one a clock
	output logic              mem_lreq, mem_wv,
	input  wire logic         mem_lroom, mem_lno,
	input  wire logic [31:0]  mem_rdata,
	// regions
	input  wire logic         z2ram_ena, z3ram_ena0, z3ram_ena2, z3ram_rtg, ichip_ena,
	input  wire logic         chip8m,                      // chip RAM goes up to $7FFFFF, not $1FFFFF
	input  wire logic  [4:0]  z3ram_base0,
	input  wire logic [15:0]  z3ram_blk,
	input  wire logic  [7:0]  z3ram_base2,
	input  wire logic  [1:0]  slow_cfg,
	// chipset writes
	input  wire logic         snoop_stb,
	input  wire logic [31:0]  snoop_addr,
	// EXT_WRITER: the unit has written into the 64 bytes at ext_addr (modulo 4 MB, so an address in the memory chip does if boards lie there in steps of 4 MB) and memory has them: one clock, every second one at most, the last not after ext_busy falls; it has work
	input  wire logic         ext_stb, ext_busy,
	input  wire logic [21:6]  ext_addr,
	// EXT_SCREEN: the screen unit has a mode on, its own or a driver's, so a store to $DFF1EC names a picture; ext_busy is high too while its registers name one that this cache may hold
	input  wire logic         ext_scr,
	// EXT_MAP: ext_card, with ext_stb: the write went to the board of z3ram_base0 (z3ram_rtg), else to another one.
	// The screen's picture, from its registers as written: its length in blocks of 64 KB, rounded up; scr_all: it does not count, with ext_busy high or low (not worked out
	// yet, too long, or named by somebody else than the CPU).  It rises within 16 clocks of the end of the CPU's store of a mode or modulo, and not for one of the address.
	// With it scr_n[0] says whether ext_busy is high for a picture, or only for the unit that writes: that alone is no reason to write everything through
	input  wire logic         ext_card,
	input  wire logic  [6:0]  scr_n,
	input  wire logic         scr_all,
	// EXT_SOUND: snd_req, a level until snd_ok, with it the 64 bytes that will be read; snd_ok: memory has them, as far as the CPU has stored them.  It stays until snd_req falls
	input  wire logic         snd_req,
	input  wire logic [31:6]  snd_ln,
	output logic              snd_ok,
	input  wire logic  [2:0]  ipl_n,
	input  wire logic         ipl_v20,          // ipl_n's level 4 goes to vector 20, not to autovector 28; changes with ipl_n
	output logic [31:0]       cacr_out, vbr_out,
	output logic              nresetout, cache_maint,
	output logic              debug_halted,
	output logic [31:0]       debug_pc,
	output logic [383:0]      debug_fe
);
	localparam int BANKS = X080 && FINT_HW ? FPU_BANK : 0;     // ap68080_x080.sv works out the destination of every FPU instruction
`ifndef SYNTHESIS
	initial if (PIPES > 2 || FPU_DIV != 1 || XC7 || ((EXT_SCREEN || EXT_MAP) && !EXT_WRITER) || !(LSW inside {4, 16})) $error("ap68080: not implemented yet");
`endif
	if (AMMX128 && !(LSW == 16 && X080)) begin : g_ammx128 $error("ap68080: AMMX128=1 needs LSW=16 and X080=1"); end         // (while it is elaborated, so for synthesis too)
	if (PAIR_V && !(LSW == 16 && PIPES == 2)) begin : g_pair_v $error("ap68080: PAIR_V=1 needs LSW=16 and PIPES=2"); end

	// reset: one register per part of the core, so that no net crosses the whole of it.  Not to be merged into one
	logic rst_q;
	(* keep = "true", preserve *) logic rst_f, rst_d, rst;     // fetch; decode and issue; the rest
	always_ff @(posedge clk) begin
		rst_q <= !rst_n;
		rst_f <= rst_q; rst_d <= rst_q; rst <= rst_q;
	end

	//----------------------------------------------------------------------
	// what may be cached
	//----------------------------------------------------------------------
	typedef struct packed { logic data, code, mem; } cach_t;      // mem: reading it has no side effect
	function automatic cach_t region(input logic [31:16] a);
		logic lo, fast, isc, slow, rom;
		lo   = a[31:24] == 8'd0;
		fast = (z3ram_ena0 && a[31:27] == z3ram_base0) || z3ram_blk[a[31:28]] || (z3ram_ena2 && a[31:24] == z3ram_base2) ||
		       (z2ram_ena && lo && (a[23] ^ |a[22:21]));
		isc  = lo && !a[23] && (a[22:21] == 2'd0 || chip8m);
		slow = lo && ((a[23:20] == 4'hC && (a[19] ? slow_cfg[1] : slow_cfg != 2'd0)) || (a[23:19] == 5'b11010 && slow_cfg == 2'b11));
		rom  = lo && (a[23:20] == 4'hF || a[23:19] == 5'b11100);
		region.data = fast;
		region.code = fast || (isc && ichip_ena) || slow || rom;
		region.mem  = fast || isc || slow || rom;
	endfunction
	// DTT0/1, ITT0/1: the one that matches decides, the first if both do (UM 3.1.3)
	function automatic logic match(input logic [31:0] t, input logic [31:24] a, input logic su);
		match = t[15] && (t[14] || t[13] == su) && ((a ^ t[31:24]) & ~t[23:16]) == '0;
	endfunction
	logic [3:0][31:0] tt;                          // ITT0, ITT1, DTT0, DTT1
	logic [31:0] dc_addr;
	logic [31:4] fill_addr;
	logic [31:16] miss_addr;
	logic        dc_cach, dc_cb, dc_wp, dc_blk, dc_su, dc_mnt, dc_wt, dm0, dm1, im0, im1, fill_cach, fill_dc, miss_dev, iss_empty, be_empty, empty;
	logic [31:0] cacr;
	/* verilator lint_off UNUSEDSIGNAL */         // (each looks at its own fields)
	cach_t       dr, cr, mr;
	/* verilator lint_on UNUSEDSIGNAL */
	always_comb begin
		dr = region(dc_addr[31:16]);
		cr = region(fill_addr[31:16]);
		mr = region(miss_addr);
		dm0 = match(tt[2], dc_addr[31:24], dc_su); dm1 = match(tt[3], dc_addr[31:24], dc_su);
		im0 = match(tt[0], fill_addr[31:24], smode); im1 = match(tt[1], fill_addr[31:24], smode);
	end
	always_ff @(posedge clk) begin
		dc_cach  <= (dr.data && !(dm0 ? tt[2][6] : dm1 && tt[3][6])) || dc_mnt;
		dc_cb    <= (dm0 ? tt[2][5] : dm1 && tt[3][5]) && !(z3ram_rtg && z3ram_ena0 && dc_addr[31:27] == z3ram_base0);
		if (dc_wt) dc_cb <= 1'b0;                          // (EXT_WRITER: the flip-flop's reset, no LUT in front of it)
		dc_wp    <= dm0 ? tt[2][2] : dm1 && tt[3][2];
		dc_blk   <= dr.data && !(dm0 ? tt[2][6:5] == 2'b10 : dm1 && tt[3][6:5] == 2'b10);      // (serialized: long words, as the program has them)
		fill_cach <= cr.code && cacr[15] && !(im0 ? tt[0][6] : im1 && tt[1][6]);      // (fill_req comes a clock later at the earliest)
		fill_dc  <= cr.data;
		miss_dev <= !mr.mem;
		empty    <= iss_empty && be_empty;
	end

	//----------------------------------------------------------------------
	// instruction cache invalidation: stores into code (one line may wait; another one, and the whole cache is emptied), chipset
	// writes (ap68080_snoop.sv), CINV and CPUSH
	//----------------------------------------------------------------------
	logic        sn_v, sn_all, own_sn, iv_v, iv_all, iv_rdy, iv_done, in_rdy, in_done;
	logic [31:6] sn_addr, iv_addr, tag_ln;
	logic [11:6] sn_ln;
	logic  [3:0] tag_we;
	logic        tag_wv, fl_on, fl_kill, sn_gone, refetch;
	logic        xi_v, xh_v, xh_all, own_xh;
	logic [31:6] xi_ln, xh_ln;
	ap68080_snoop #(.IC_KB(IC_KB)) snoop (.clk, .rst, .stb(snoop_stb), .addr(snoop_addr[31:6]), .tag_we, .tag_wv, .tag_ln,
		.fl_on, .fl_kill, .fl_ln(fill_addr[31:6]), .sn_ln, .sn_gone, .redir, .refetch, .v(sn_v), .all(sn_all), .ln(sn_addr), .own(own_sn), .rdy(in_rdy && !xh_v), .done(in_done));
	assign iv_rdy  = in_rdy && !sn_v && !xh_v;
	assign iv_done = in_done && !own_sn && !own_xh;
	always_ff @(posedge clk) begin
		if (in_done) own_xh <= 1'b0;
		if (in_rdy) begin
			own_xh <= xh_v; xh_v <= 1'b0; xh_all <= 1'b0;
		end
		if (xi_v) begin
			xh_v <= 1'b1; xh_ln <= xi_ln;
			if (xh_v && !in_rdy && xh_ln != xi_ln) xh_all <= 1'b1;
		end
		if (rst) begin xh_v <= 1'b0; xh_all <= 1'b0; own_xh <= 1'b0; end
	end

	//----------------------------------------------------------------------
	// the pipeline
	//----------------------------------------------------------------------
	logic        stall, dec_v, redir, jump, hold, x_v, u_rdy, u_room, smode, master, ix_v;
	logic  [5:0] ix;
	logic [PIPES-1:0] d1_v, r_v, u_v;
	dslot_t      d1 [PIPES];
	brk_t        dec_kind;
	logic [15:3] d1_nop;
	logic [31:1] dec_last, dec_target, ras_top;
	logic [31:0] target, x_pc;
	logic [PIPES-1:0][31:0] tg;
	logic  [9:0] x_rt;
	bres_t       res;
	drec_t [PIPES-1:0] r;
	dord_t [PIPES-1:0] ro;
	uop_t  [PIPES-1:0] u;
	logic        fill_req, fill_v, fill_last, fill_keep, fill_bad, fe_v, inv_hit, st_hit, st_new;
	logic [31:1] fe_pc, fe_fa;
	logic [31:6] st_ln;
	logic [31:0] fill_data;
	ap68080_fetch #(.PIPES(PIPES), .IC_KB(IC_KB), .BTC_N(BTC_N), .BTC_WAYS(BTC_WAYS), .BHT_N(BHT_N), .RAS_N(RAS_N), .X080(X080), .FPU_BANK(BANKS), .AMMX128(AMMX128)) fetch (
		.clk, .rst_n(!rst_f), .d1_v, .d1, .stall, .d1_nop, .ex_v(jump), .exc(hold), .ex_pc(target[31:1]), .res,
		.dec_v, .dec_kind, .dec_last, .dec_target, .ras_top, .miss_addr, .miss_dev, .empty, .fill_req, .fill_addr, .fill_v, .fill_data, .fill_last, .fill_keep, .fill_bad, .fe_v, .fe_pc, .fe_fa,
		.inv_v(xh_v || sn_v || iv_v), .inv_all(xh_v ? xh_all : sn_v ? sn_all : iv_all), .inv_addr(xh_v ? xh_ln : sn_v ? sn_addr : iv_addr),
		.inv_rdy(in_rdy), .inv_done(in_done), .inv_hit, .st_ln, .st_hit, .st_new, .tag_we, .tag_wv, .tag_ln, .fl_on, .fl_kill, .sn_ln, .sn_gone);
	ap68080_decode #(.PIPES(PIPES), .X080(X080), .FPU_BANK(BANKS), .AMMX128(AMMX128)) decode (.clk, .rst(rst_d), .flush(redir || hold), .d1_v, .d1, .stall, .d1_nop, .smode,
		.dec_v, .dec_kind, .dec_last, .dec_target, .ras_top, .r_v, .r, .ro, .tg);
	ap68080_issue #(.PIPES(PIPES), .FUSE(FUSE), .PAIR_ST(PAIR_ST), .PAIR_MA(PAIR_MA), .PAIR_LU(PAIR_LU), .PAIR_UN(PAIR_UN), .PAIR_V(PAIR_V), .X080(X080), .FINT_HW(FINT_HW), .FTRANS_HW(FTRANS_HW), .FPU_BANK(BANKS), .LSW(LSW), .AMMX128(AMMX128)) issue (.clk, .rst(rst_d), .flush(redir), .r_v, .r, .ro, .tg, .hold, .x_v, .x_rt, .x_pc, .stall, .smode, .master, .ix_v, .ix, .room(u_room), .empty(iss_empty), .u_v, .u);
`ifndef SYNTHESIS
	ap68080_pkg::commit_t [1:0] cmt;               // for the benches
	logic trace;                                   // +cmt: every uop that commits
	initial trace = $test$plusargs("cmt") != 0;
	always_ff @(posedge clk) if (trace) for (int p = 0; p < PIPES; p++) if (cmt[p].valid)
		$display("%8t CMT %08x %04x%s%s%s %02x%s", $time, cmt[p].pc, cmt[p].opw,
		         cmt[p].reg_we ? $sformatf(" r%0d=%08x", cmt[p].rnum, cmt[p].val[31:0]) : "",
		         cmt[p].upd_we ? $sformatf(" r%0d=%08x", cmt[p].upd_reg, cmt[p].upd_val) : "",
		         cmt[p].store ? $sformatf(" [%08x]=%08x.%0d", cmt[p].st_addr, cmt[p].st_data[31:0], cmt[p].st_size) : "", cmt[p].sr[4:0], p == 1 ? " +" : "");
	// +wrong_cost=<n>: the clocks a wrong prediction costs at best, from its commit to the next one, less the one it would be
	int cost_want, cost, cost_min = 1000;
	logic cost_on;
	initial if (!$value$plusargs("wrong_cost=%d", cost_want)) cost_want = 0;
	always_ff @(posedge clk) begin
		cost <= redir ? 0 : cost + 1;
		if (redir || backend.commit) cost_on <= redir;       // (the port may be behind)
		if (cost_on && backend.commit && !redir && cost < cost_min) cost_min <= cost;
	end
	final if (cost_want != 0 && cost_min != cost_want) $display("FAIL: a wrong prediction costs %0d clocks, expected %0d", cost_min, cost_want);
	always_ff @(posedge clk) if (!rst && |u_v && !u_rdy) begin $display("FAIL: the window has no room for a uop"); $finish; end
`endif
	ap68080_backend #(.PAIR_V(PAIR_V), .PIPES(PIPES), .FUSE_ON(FUSE), .DC_KB(DC_KB), .SB_N(SB_N), .EXT_WRITER(EXT_WRITER), .EXT_SCREEN(EXT_SCREEN), .EXT_MAP(EXT_MAP), .EXT_SOUND(EXT_SOUND), .LONG_LINE(LONG_LINE), .STORE_B2B(STORE_B2B), .LINE_WB(LINE_WB), .EXT_IDLE(EXT_IDLE), .LSW(LSW), .BLOCK_ST(BLOCK_ST), .AMMX128(AMMX128), .TWO_LN(TWO_LN), .FPU_ON(FPU), .X080_ON(X080), .FINT_ON(FINT_HW), .FTRANS_ON(FTRANS_HW), .FPU_BANK(BANKS), .PCR_M(PCR_MODE)) backend (.clk, .rst,
		.in_v(u_v), .in_uop(u), .in_rdy(u_rdy), .in_room(u_room), .empty(be_empty), .redir, .jump, .hold, .x_v, .x_rt, .x_pc, .target, .res, .dc_addr, .dc_su, .dc_mnt, .dc_cach, .dc_cb, .dc_wp, .dc_blk, .dc_wt, .ext_stb, .ext_busy, .ext_ln(ext_addr), .ext_scr, .ext_card, .scr_n, .scr_all, .snd_req, .snd_ln, .snd_ok, .ext_wtb({z3ram_rtg && z3ram_ena0, z3ram_base0}), .dc_de(cacr[31]),
		.w_we(1'b0), .w_wa('0), .w_wd('0), .w_ra('0), .w_rd(),
		.rst_req, .rst_ack, .st_ln, .st_hit, .st_new, .xi_v, .xi_ln, .xi_busy(xh_v || own_xh), .refetch,
		.fill_req, .fill_cach, .fill_dc, .fill_addr, .fill_v, .fill_last, .fill_keep, .fill_bad, .fill_data, .fe_v, .fe_pc, .fe_fa,
		.smode, .master, .ix_v, .ix, .cacr, .vbr(vbr_out), .tt, .inv_v(iv_v), .inv_all(iv_all), .inv_addr(iv_addr), .inv_rdy(iv_rdy), .inv_done(iv_done),
		.halted(debug_halted), .dbg_pc(debug_pc), .ipl_n, .ipl_v20, .nresetout,
		.mem_req, .mem_write, .mem_instr, .mem_line, .mem_cach, .mem_blk, .mem_size, .mem_addr, .mem_wdata, .mem_fc,
		.mem_ack, .mem_burst, .mem_berr, .mem_lreq, .mem_wv, .mem_lroom, .mem_lno, .mem_rdata
`ifndef SYNTHESIS
		, .cmt
`endif
		);
	assign cacr_out    = cacr;
	assign cache_maint = iv_v;
	assign debug_fe    = '0;
endmodule
`default_nettype wire
