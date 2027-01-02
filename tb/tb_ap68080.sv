// SPDX-License-Identifier: GPL-2.0-or-later
//--------------------------------------------------------------------------//
// tb_ap68080.sv - runs an assembled self-checking program on the core      //
//                                                                          //
// From the AP68040's tb_ap68040.sv.  The memory is mem_port_model.sv on    //
// the core's port (doc/INTERFACES.md section 1) in place of the 68040 bus  //
// slave; what needed the pin bus (alternate master, CDIS/MDIS, TCI, PST)   //
// or looked into the AP68040 (profiling, event counters, interrupt         //
// invariants) is gone.  The bench reads nothing but the core's ports.      //
//                                                                          //
// Program image: +prog=<hex> (one 16-bit word per line, from bin2hex.py),  //
// loaded at address 0.  All memory is "fast RAM" (z3ram_base0 = 0) and,    //
// for code, chip RAM (ichip_ena): caches follow CACR and the TTRs.         //
// The programs report through memory-mapped registers:                     //
//   $F100 word  failing test number                                        //
//   $F102 word  $600D = all passed, anything else = failed                 //
//   $F104 long  printed                                                    //
//   $F108 word  cycle stamp (prints cycles since the previous stamp)       //
//   $F110 word  interrupt level for IPL (0 releases)                       //
//               Here and below bit 3 beside a level in bits 2:0, bit 7     //
//               beside one in bits 6:4: ipl_v20                           //
//   $F120       writes must carry FC=1 (MOVES/DFC check)                   //
//   $F130 word  DMA-style poke: memory $3500 = data, $3502 = 0             //
//   $F142       arm a one-shot bus error on the next access to $F140       //
//               (armed at reset: the first access to $F140 is rejected)    //
//   $F144 word  1: IPL 2 at the first supervisor data write after this one //
//               (TRAP #0 starts stacking); 2: IPL 2 when TRAP #0's vector  //
//               has been read, the handler's first fetch held 5 clocks     //
//   $F146 word  from the next reset on: IPL 7 through the reset and this   //
//               many clocks after it, 255: until $F110 is written, 0: none //
//   $F148 word  raise IPL 2 after the written number of clocks             //
//   $F14A word  IPL = bits 2:0 after bits 15:8 clocks, for 2 * bits 7:4   //
//   $F14C word  IPL = bits 2:0, withdrawn after bits 15:8 clocks           //
//   $F150 word  IPL = bits 2:0, falls to bits 6:4 after bits 15:8 clocks   //
//   $F154 word  arm a one-shot bus error on an instruction fetch at the    //
//               written address (0 disarms)                                //
//   $F156 word  every instruction fetch of the long word at the written    //
//               address ends in a bus error (0 turns it off; kept through  //
//               the timed reset, dropped by the reset of a halted core)    //
//   $F158 word  the number of times the bench answers a halted core        //
//               (double bus fault) with a reset, once a line in progress  //
//               is done and 64 clocks went by without a request: the run   //
//               ends at the next halt; $F15A (read) counts the resets      //
//   $F15E word  arm a one-shot bus error on the next data read of the long //
//               word at the written address (low 16 bits)                  //
//   $F160 word  (read) bench capability word, +cap=<n> (default 7)         //
//   $F168 word  reset the core this many clocks later, counted in $F15A    //
//   $F16E word  IPL skew: bits 2:0 the IPL bits that change one clock      //
//               after the others (from now on), bits 6:4 a level raised    //
//               after bits 15:8 clocks; +iplskew=<mask> sets the lagging   //
//               bits for a whole run                                       //
//   $F170 word  (read) 1: random interrupts (+irq=rand).  $F172 word 8:    //
//               start raising random levels, 0: raise no more, 1 to 7: this //
//               level is answered (it must be waiting).  $F174 long (read)  //
//               how many were raised.  The pins show the highest waiting.   //
//               +v20: also a level 4 of vector 20, below the other level 4; //
//               its answer is 9                                            //
//   $F178 long  a read counter: each read returns the reads so far         //
//   $F17C       arm a one-shot bus error on the next write to +wtea=<hex>  //
//               (default $8000)                                            //
//   $F180 word  region map: 0 all is fast RAM (at reset); 1 (+amiga: at   //
//               reset) an Amiga: chip RAM at 0, fast RAM at $01000000 (a   //
//               mirror), a device at $00DFF000; bit 1: chip RAM goes up to //
//               $007FFFFF (chip8m); bit 2: mirrors up to $008FFFFF         //
//   $F184 long  instruction fetches at $00DFFxxx, in beats                 //
//   $F188 long  data accesses at $00DFF400-$00DFF5FF, a write clears it;   //
//               the first 64 are at $F300: bit 31 read, 27-24 byte lanes,  //
//               15-0 address                                               //
//   $F294 long  copied to $F2A8 when written                               //
//   $F298 long  a write copies $F2DC into $F29C                            //
//   $F2AC long  (read) the clock                                           //
//   $F2B0 long  (read) counts its own bus reads into $F2B4                 //
//   $F2B8 long  (read) the clock in which $F148 or $F16E raised the level  //
//   $F2CC long  counts the beats of code read in the watch window          //
//   $F2D0 long  watch window start, $F2D4 its end (exclusive): data reads  //
//               in it are counted into $F2D8, writes into $F2DC (beats)    //
//   $F2E0 long  every access to the long word at the written address ends in a //
//               bus error (0 turns it off)                                 //
//   $F2E8 long  (read) options: bit 1 reset empties the instruction cache, //
//               bit 2 two pipes, bit 3 AMMX, bit 4 FINT, bits 6:5 PCR_MODE //
//               bit 7 FSIN, FCOS, FSINCOS and FTAN; bits 11:8 PAIR_UN, LU, //
//               MA, ST; bit 12 EXT_WRITER; bits 14:13 FPU_BANK;            //
//               bit 15 EXT_SCREEN; bit 16 EXT_MAP; bit 17 AMMX128;         //
//               bit 18 LSW = 16; bits 23:19 EXT_IDLE                       //
//   $F2F4 long  poke data;  $F2F0 long  poke: memory at the written        //
//               address = the data, behind the core's back (DMA)           //
//   $F2F8 long  counts the pairs that commit (instructions in slot 1)      //
//   $F2FC word  bit 1: a poke drives snoop_stb a clock after it lands,     //
//               bit 0: ext_stb (a poke of the unit, EXT_WRITER);           //
//               bit 2 a poke writes four lines $10 apart, bit 3 64 lines;  //
//               bit 4 ext_scr, bit 5 ext_busy, as levels (EXT_SCREEN);     //
//               bit 6 scr_all (EXT_MAP; scr_n is 2, and $1xxxxxxx is fast  //
//               RAM: the same memory as $0xxxxxxx);                        //
//               bits 15:8 the clocks a poke waits before it lands          //
//                                                                          //
// The run also fails on a broken port handshake (mem_port_model.sv), a     //
// request of a halted core, and a request while RESET holds nresetout low. //
//                                                                          //
// Plusargs: those of mem_port_model.sv, +timeout=<cycles>, +trace,         //
// +slowlo=<n> (memory below $1000 waits n clocks more), +iplskew, +cap,    //
// +wtea, +irq=rand, +amiga, +cb (all fast RAM but $F000-$FFFF of every    //
// 64 KB is in copyback mode, whatever DTT0/1 say).                         //
//--------------------------------------------------------------------------//

`timescale 1ns/1ps

// the core's options: DEFS="+define+X080=0 ..." for the build script
`ifndef PIPES
`define PIPES 2
`endif
`ifndef FUSE
`define FUSE 1
`endif
`ifndef PAIR_ST
`define PAIR_ST 1
`endif
`ifndef PAIR_MA
`define PAIR_MA 1
`endif
`ifndef PAIR_LU
`define PAIR_LU 1
`endif
`ifndef PAIR_V
`define PAIR_V 0
`endif
`ifndef PAIR_UN
`define PAIR_UN 1
`endif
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
`ifndef FPU_DIV
`define FPU_DIV 1
`endif
`ifndef EXT_WRITER
`define EXT_WRITER 0
`endif
`ifndef EXT_SCREEN
`define EXT_SCREEN 0
`endif
`ifndef EXT_MAP
`define EXT_MAP 0
`endif
`ifndef HI1                                      // the memory at $1xxxxxxx, repeated; in lock step 0, the reference has none there
`define HI1 `EXT_MAP
`endif
`ifndef CARD                                     // 1: $10000000-$17FFFFFF is the board of the graphics card (z3ram_rtg): always written through
`define CARD 0
`endif
`ifndef LINE_WB
`define LINE_WB 0
`endif
`ifndef STORE_B2B
`define STORE_B2B 0
`endif
`ifndef LONG_LINE
`define LONG_LINE 0
`endif

`ifndef EXT_SOUND
`define EXT_SOUND 0
`endif
`ifndef EXT_IDLE
`define EXT_IDLE 12
`endif
`ifndef LSW
`define LSW 4
`endif
`ifndef AMMX128
`define AMMX128 0
`endif

// MEM_AW: 2**MEM_AW bytes of memory.  24 for whole programs with their data: the registers are then in the first 64 KB only (and at $0100Fxxx)
`ifndef MEM_AW
`define MEM_AW 20
`endif

module tb_ap68080;

logic clk = 1'b0;
always #5 clk = ~clk;
logic rst_n = 1'b0;
logic rst_req = 1'b0, rst_ack;

logic        mem_req, mem_write, mem_line, mem_ack, mem_burst, mem_berr;
logic  [3:0] mem_blk;
logic        mem_lreq, mem_lroom, mem_lno, mem_wv, lq_busy;
logic  [1:0] mem_size;
logic [31:0] mem_addr, mem_wdata, mem_rdata;
logic  [2:0] mem_fc;
logic        snoop_stb, mem_snoop_stb;
logic [31:0] snoop_addr, mem_snoop_addr;
logic [31:0] debug_pc, vbr;
logic        halted, nresetout;

// (the bits in ipl_lagm a clock late: ipl_old is the level a clock ago)
logic  [2:0] ipl_lvl;
logic        ipl_20;
logic  [3:0] ipl_lagm, ipl_old;
logic        amiga, chip8m;            // $F180
wire   [3:0] ipl_sk = ({ipl_20, ipl_lvl} & ~ipl_lagm) | (ipl_old & ipl_lagm);

`ifdef NETLIST                                  // syn/netlist_regress.sh: the netlist and the RTL side by side
`define CORE ap68080_pair
`define CMT dut.rtl.cmt
`else
`define CORE ap68080
`define CMT dut.cmt
`endif
`CORE #(.PIPES(`PIPES), .FUSE(`FUSE), .PAIR_ST(`PAIR_ST), .PAIR_MA(`PAIR_MA), .PAIR_LU(`PAIR_LU), .PAIR_UN(`PAIR_UN), .PAIR_V(`PAIR_V), .X080(`X080), .FINT_HW(`FINT_HW), .FTRANS_HW(`FTRANS_HW), .FPU_BANK(`FPU_BANK), .PCR_MODE(`PCR_MODE), .FPU_DIV(`FPU_DIV), .EXT_WRITER(`EXT_WRITER), .EXT_SCREEN(`EXT_SCREEN), .EXT_MAP(`EXT_MAP), .EXT_SOUND(`EXT_SOUND), .LONG_LINE(`LONG_LINE), .STORE_B2B(`STORE_B2B), .LINE_WB(`LINE_WB), .EXT_IDLE(`EXT_IDLE), .LSW(`LSW), .AMMX128(`AMMX128)) dut (
	.clk(clk), .rst_n(rst_n), .rst_req(rst_req), .rst_ack(rst_ack),
	.mem_req(mem_req), .mem_write(mem_write), .mem_instr(), .mem_size(mem_size), .mem_line(mem_line), .mem_blk(mem_blk),
	.mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_fc(mem_fc), .mem_cach(),
	.mem_ack(mem_ack), .mem_burst(mem_burst), .mem_rdata(mem_rdata), .mem_berr(mem_berr), .mem_lreq, .mem_lroom, .mem_lno, .mem_wv,
	.z2ram_ena(1'b0), .z3ram_base0(`CARD ? 5'd2 : 5'd0), .z3ram_ena0(!amiga), .z3ram_blk(`CARD ? 16'(2'(!amiga)) : `HI1 ? 16'h0002 : 16'd0), .z3ram_base2(8'd1),
	.z3ram_ena2(amiga), .ichip_ena(1'b1), .chip8m(chip8m), .slow_cfg(2'd0), .z3ram_rtg(1'(`CARD)),
	.snoop_stb(snoop_stb), .snoop_addr(snoop_addr), .ext_stb(pk_ext), .ext_addr(pk_sa[21:6]), .ext_busy(pk_wait != 0 || pk_cnt != 0 || pk_ext || pk_hold), .ext_scr(pk_scr), .ext_card(1'b0), .scr_n(pk_all ? {6'd1, pk_hold} : 7'd2), .scr_all(pk_all), .snd_req(snq), .snd_ln(snl), .snd_ok(sno),
	.ipl_n(~ipl_sk[2:0]), .ipl_v20(ipl_sk[3]),
	.cacr_out(), .vbr_out(vbr), .nresetout(nresetout), .cache_maint(),
	.debug_halted(halted), .debug_pc(debug_pc), .debug_fe()
);

// +sndq=<n>: a sound unit asks for a line that the CPU has stored into lately, 20 to 20 + n clocks behind the last answer (EXT_SOUND).  At the answer memory must hold what was stored when it asked, or something newer.
// Memory repeats every megabyte: a byte is compared if its last store came through the same one.  Printed at the end: how often a store of 8 or 16 bytes came into the line that is asked for,
// 0 to 31 clocks in front of the question, and as many behind it.
logic        snq = 1'b0, sno;
logic [31:6] snl = '0, rec [8];
`ifndef NETLIST
int          sndq = 0, sgap = 1000, ep = 1, n_sq = 0, n_sb = 0, slong = 0, st_ = 0;
logic  [7:0] shd [1 << 20], sqw [64];
int          she [1 << 20];
logic [11:0] shu [1 << 20];
int          tw [logic [31:6]], ha [32], hb [32];
function automatic logic smem(input logic [31:0] a); smem = a[31:20] != 12'h00D && a[19:12] != 8'h0F; endfunction
logic [63:0] sqv = '0;
initial begin if (!$value$plusargs("sndq=%d", sndq)) sndq = 0; for (int i = 0; i < 8; i++) rec[i] = '0; for (int i = 0; i < (1 << 20); i++) she[i] = 0; for (int i = 0; i < 32; i++) begin ha[i] = 0; hb[i] = 0; end end
function automatic logic [19:0] six(input logic [31:0] a); six = a[19:0]; endfunction
logic        ws_ = 1'b0; logic [31:0] wsa = '0; int wsn = 0;       // LSW=16: a store of 8 or 16 bytes has gone into the store buffer: its data come a clock later, and until then these bytes are not compared
always_ff @(posedge clk) if (sndq != 0) begin
	ws_ <= rst_n && dut.backend.dcache.st_push && dut.backend.dcache.mw.w != 2'd0; wsa <= dut.backend.dcache.mw.ea; wsn <= dut.backend.dcache.mw.w[1] ? 16 : 8;
	if (ws_ && smem(wsa)) begin
		logic [31:6] l1; l1 = 26'((wsa + wsn - 1) >> 6);
		for (int i = 0; i < wsn; i++) if (dut.backend.dcache.st_be[15 - i]) begin logic [19:0] x; x = six(wsa + i); shd[x] <= dut.backend.dcache.st_w[8 * (15 - i) +: 8]; she[x] <= ep; shu[x] <= wsa[31:20]; end
		rec[$urandom_range(7)] <= l1; tw[wsa[31:6]] = cycles; tw[l1] = cycles;
		if (snq && !sno && st_ < 32 && (snl == wsa[31:6] || snl == l1)) hb[st_] <= hb[st_] + 1;
	end
	if (dut.backend.dcache.st_push && dut.backend.dcache.mw.w != 2'd0) for (int i = 0; i < (dut.backend.dcache.mw.w[1] ? 16 : 8); i++) begin logic [19:0] x; x = six(dut.backend.dcache.mw.ea + i); she[x] <= 0; end
	st_ <= snq && !sno ? st_ + 1 : 0; if (st_ > slong) slong <= st_;
	if (dut.backend.dcache.push && smem({dut.backend.dcache.push_e.a.ln, 6'd0})) begin
		rec[$urandom_range(7)] <= dut.backend.dcache.push_e.a.ln;
		for (int l = 0; l < 8; l++) if (dut.backend.dcache.push_e.a.be[l]) begin
			logic [19:0] x; x = six({dut.backend.dcache.push_e.a.ln, l < 4 ? dut.backend.dcache.push_e.a.ie : dut.backend.dcache.push_e.a.io, 3'(l)});
			shd[x] <= dut.backend.dcache.push_d[8 * (3 - l % 4) +: 8]; she[x] <= ep; shu[x] <= dut.backend.dcache.push_e.a.ln[31:20];
		end
	end
	if (!rst_n || (dut.backend.dcache.cm && !dut.backend.dcache.cm_op.push) || (ev && ev_err) || pk_cnt != 0 || pk_wait != 0) ep <= ep + 1;
	if (!rst_n) begin snq <= 1'b0; sgap <= 1500; end
	else if (sgap != 0) sgap <= sgap - 1;
	else if (!snq && !sno) begin
		logic [31:6] n; n = rec[$urandom_range(7)];
		snq <= 1'b1; snl <= n; n_sq <= n_sq + 1;
		for (int i = 0; i < 64; i++) begin sqw[i] <= shd[six({n, 6'(i)})]; sqv[i] <= she[six({n, 6'(i)})] == ep && shu[six({n, 6'(i)})] == n[31:20]; end
		if (tw.exists(n) && cycles - tw[n] < 32) ha[cycles - tw[n]] <= ha[cycles - tw[n]] + 1;
	end
	else if (snq && sno && !lq_busy) begin
		snq <= 1'b0; sgap <= 20 + $urandom_range(sndq); if (sqv != '0) n_sb <= n_sb + 1;
		for (int i = 0; i < 64; i++) begin
			logic [31:0] ad; logic [7:0] v; ad = {snl, 6'(i)}; v = mem.mem[ad[19:2]][8 * (3 - ad[1:0]) +: 8];
			if (sqv[i] && she[six(ad)] == ep && shu[six(ad)] == ad[31:20]) begin
				if (v != sqw[i] && v != shd[six(ad)]) begin $display("FAIL: the sound reads %02x at %08x, stored was %02x, now %02x, cycle %0d pc %08x", v, ad, sqw[i], shd[six(ad)], cycles, debug_pc); $finish; end
			end
		end
	end
end
final if (sndq != 0) begin
	$display("SNDQ %0d questions, %0d lines compared, the longest answer %0d clocks", n_sq, n_sb, slong);
	$write("SNDQ wide stores in front"); for (int i = 0; i < 32; i++) $write(" %0d", ha[i]); $write("; behind"); for (int i = 0; i < 32; i++) $write(" %0d", hb[i]); $write("\n");
end
`endif

// +cb: dc_cb belongs to the address of the clock before
logic        cb_all;
logic [31:0] cb_a;
initial cb_all = $test$plusargs("cb") != 0;
`ifndef NETLIST
always_ff @(posedge clk) cb_a <= dut.dc_addr;
always @(negedge clk) if (cb_all) force dut.dc_cb = cb_a[15:12] != 4'hF && !dut.dc_wt;
`else
initial if ($test$plusargs("cb") != 0) $fatal(1, "FAIL: no +cb on the netlist");
`endif

logic        tea_req, hold;
logic        xfer_v, xfer_rd;
logic [31:0] xfer_addr;
logic  [2:0] xfer_fc;
logic        ev, ev_rd, ev_err;
logic [31:0] ev_addr, ev_data;
logic  [3:0] ev_be;
logic  [2:0] ev_fc;
mem_port_model #(.AW(`MEM_AW), .MIRROR01(1), .DEVICE(1)) mem (
	.clk(clk), .nreset(rst_n),
	.mem_req(mem_req), .mem_write(mem_write), .mem_line(mem_line), .mem_blk(mem_blk), .mem_size(mem_size),
	.mem_addr(`HI1 && mem_addr[31:28] == 4'd1 ? 32'(mem_addr[`MEM_AW-1:0]) : mem_addr), .mem_wdata(mem_wdata), .mem_fc(mem_fc),
	.mem_ack(mem_ack), .mem_burst(mem_burst), .mem_berr(mem_berr), .mem_rdata(mem_rdata), .mem_lreq, .mem_lroom, .mem_lno, .mem_wv, .lq_busy, .ltea_req,
	.snoop_stb(mem_snoop_stb), .snoop_addr(mem_snoop_addr),
	.hold(hold), .tea_req(tea_req), .ext_rdata(32'd0),
	.xfer_v(xfer_v), .xfer_rd(xfer_rd), .xfer_addr(xfer_addr), .xfer_fc(xfer_fc),
	.ev(ev), .ev_rd(ev_rd), .ev_err(ev_err), .ev_addr(ev_addr), .ev_data(ev_data), .ev_be(ev_be), .ev_fc(ev_fc)
);

wire        xfer_code = xfer_fc == 3'd2 || xfer_fc == 3'd6;
wire        ev_code   = ev_fc == 3'd2 || ev_fc == 3'd6;
wire        wr        = ev && !ev_rd && !ev_err;              // a write reached the memory:
wire [15:0] wa        = `MEM_AW > 20 && ev_addr[23:16] != 0 ? 16'h0 : ev_addr[15:0];                        // to this address (a byte: its own),
wire [15:0] ww        = ev_addr[1] ? ev_data[15:0] : ev_data[31:16];  // this word

int          result /*verilator public_flat_rw*/;             // 0 running, 1 pass, 2 fail (public: doc/TRAPS.md S3)
int          errors, cycles, stamp_prev;

//--------------------------------------------------------------------------
// bus errors and wait clocks
//--------------------------------------------------------------------------
logic        berr_arm, fberr_arm, dtea_arm;
logic [15:0] fberr_a, dtea_a;
logic        wtea_arm = 1'b0;
logic [31:0] wtea_a;
logic        fbk_on = 1'b0;             // $F156 (kept through resets)
logic [15:0] fbk_a = '0;
logic [31:0] bel_a = '0;                 // $F2E0
logic        was_halted = 1'b0;
logic  [2:0] fetch_stall;               // hold the next instruction fetch this many clocks
initial if (!$value$plusargs("wtea=%h", wtea_a)) wtea_a = 32'h8000;

// a line write has no bus error, so the memory refuses the line that would get one
wire ltea_req = (bel_a != 0 && mem_addr[31:6] == bel_a[31:6]) || (wtea_arm && mem_addr[31:6] == wtea_a[31:6]);

always_comb begin
	tea_req = 1'b0;
	if (xfer_v) begin
		if (wtea_arm && !xfer_rd && xfer_addr == wtea_a)                          tea_req = 1'b1;
		if (berr_arm && !xfer_code && xfer_addr[15:0] == 16'hF140 && (`MEM_AW <= 20 || xfer_addr[23:16] == 0))                tea_req = 1'b1;
		if (fberr_arm && xfer_code && xfer_addr[15:2] == fberr_a[15:2])           tea_req = 1'b1;
		if (fbk_on && xfer_code && xfer_addr[31:2] == {16'd0, fbk_a[15:2]})       tea_req = 1'b1;
		if (bel_a != 0 && xfer_addr[31:2] == bel_a[31:2])                         tea_req = 1'b1;
		if (dtea_arm && xfer_rd && !xfer_code && xfer_addr[15:2] == dtea_a[15:2]) tea_req = 1'b1;
	end
end

always_ff @(posedge clk) begin
	if (rst_n) was_halted <= halted;
	if (!rst_n && was_halted) fbk_on <= 1'b0;
	else if (wr && wa[15:1] == 15'(16'hF156 >> 1)) begin fbk_on <= ww != 16'd0; fbk_a <= ww; end
	if (wr && wa == 16'hF17C) wtea_arm <= 1'b1;
	if (!rst_n) bel_a <= '0;
	else if (wr && wa == 16'hF2E0 && ev_be == 4'b1111) bel_a <= ev_data;
	if (ev && !ev_rd && ev_err && ev_addr == wtea_a) wtea_arm <= 1'b0;
end

int          slowlo;
initial if (!$value$plusargs("slowlo=%d", slowlo)) slowlo = 0;
int          lo_cnt = 0;                // clocks left of this beat's wait
logic        lo_run = 1'b0;             // it has begun
wire         lo_sel = slowlo != 0 && xfer_v && xfer_addr < 32'h1000;
always_ff @(posedge clk)
	if (!lo_sel || ev) lo_run <= 1'b0;
	else begin
		lo_run <= 1'b1;
		lo_cnt <= !lo_run ? slowlo : lo_cnt == 0 ? 0 : lo_cnt - 1;
	end
wire         fetch_hold = fetch_stall != 0 && xfer_v && xfer_code;
assign       hold = fetch_hold || (lo_sel && (!lo_run || lo_cnt != 0));

//--------------------------------------------------------------------------
// DMA behind the core's back ($F2F0-$F2FC)
//--------------------------------------------------------------------------
logic        pk_snoop, pk_four, pk_many, pk_stb;
logic        pk_x;                              // for the unit behind the data cache, and
logic        pk_ext;
logic        pk_all;                            // ... names one that the CPU has not, or whose length is not known (EXT_MAP)
logic        pk_hold, pk_scr;                   // ... and for the screen's registers, which name a picture; which have a mode
logic [31:0] pk_data, pk_addr, pk_sa;
logic  [6:0] pk_cnt;
logic  [7:0] pk_dly, pk_wait;
assign snoop_stb  = pk_stb || mem_snoop_stb;   // (a random snoop that meets a poke's is dropped)
assign snoop_addr = pk_stb ? pk_sa : mem_snoop_addr;
always_ff @(posedge clk) begin
	pk_stb <= 1'b0; pk_ext <= 1'b0;
	if (!rst_n) begin
		pk_snoop <= 1'b0; pk_x <= 1'b0; pk_four <= 1'b0; pk_many <= 1'b0;
		pk_cnt <= '0; pk_dly <= '0; pk_wait <= '0; pk_hold <= 1'b0; pk_scr <= 1'b0; pk_all <= 1'b0;
	end
	else begin
		if (wr && wa == 16'hF2FC) {pk_dly, pk_all, pk_hold, pk_scr, pk_many, pk_four, pk_snoop, pk_x} <= {ww[15:8], ww[6:0]};
		if (wr && wa == 16'hF2F4) pk_data <= ev_data;
		if (pk_wait != 0) pk_wait <= pk_wait - 1'd1;
		else if (pk_cnt != 0 && !pk_ext) begin
			mem.mem[pk_addr[19:2]] <= pk_data;
			pk_stb  <= pk_snoop; pk_ext <= pk_x;
			pk_sa   <= pk_addr;
			pk_addr <= pk_addr + 32'h10;
			pk_cnt  <= pk_cnt - 1'd1;
		end
		if (wr && wa == 16'hF2F0) begin
			pk_addr <= ev_data;
			pk_cnt  <= pk_many ? 7'd64 : pk_four ? 7'd4 : 7'd1;
			pk_wait <= pk_dly;
		end
	end
end

//--------------------------------------------------------------------------
// the registers
//--------------------------------------------------------------------------
logic [15:0] halt_arm = '0;             // $F158 (kept through resets)
logic [15:0] trst_cnt;                  // $F168 countdown
logic [15:0] ipl_delay;
logic  [7:0] ipl_rst = '0;              // $F146 (kept through resets)
logic  [7:0] ipl_pulse, ipl_step, ipl_skw;
logic  [3:0] ipl_next, ipl_skw_lvl;
logic  [1:0] irq_exc;                   // $F144
int          iplskew;
logic        irq_rand, irq_run, irq_20; // +irq=rand, +v20
logic  [8:0] irq_pend;                  // levels that wait; 8: the level 4 of vector 20
logic  [3:0] irq_l;
int          irq_gap, irq_7;            // clocks to the next one; the last answer to level 7
string       irq_s;
initial irq_20 = $test$plusargs("v20") != 0;
initial irq_rand = $value$plusargs("irq=%s", irq_s) && irq_s == "rand";
// Its own random numbers (xorshift32): sharing $urandom with mem_port_model.sv's snoops, the order of the draws is the simulator's choice and
// a seed differs from build to build; Verilator's $random(variable) seeds the shared one
int unsigned irq_rs;
initial begin
	if (!$value$plusargs("seed=%d", irq_rs)) irq_rs = 1;
	irq_rs = irq_rs * 32'd2654435761 | 32'd1;
end
function automatic int unsigned irq_r();
	irq_rs ^= irq_rs << 13; irq_rs ^= irq_rs >> 17; irq_rs ^= irq_rs << 5;
	return irq_rs;
endfunction

generate if (`PIPES == 2) begin : g_pairs
	always_ff @(posedge clk) if (`CMT[1].valid) mem.mem[16'hF2F8 >> 2] <= mem.mem[16'hF2F8 >> 2] + 1;
end endgenerate
always_ff @(posedge clk) begin
	cycles <= cycles + 1;
	mem.mem[16'hF2AC >> 2] <= cycles;
	ipl_old <= {ipl_20, ipl_lvl};
	if (!rst_n) begin
		ipl_lvl <= ipl_rst != 0 ? 3'd7 : 3'd0; ipl_20 <= 1'b0; ipl_lagm <= iplskew[3:0]; ipl_delay <= '0;
		ipl_pulse <= ipl_rst == 8'd255 ? 8'd0 : ipl_rst; ipl_step <= '0; ipl_skw <= '0; irq_exc <= '0;
		berr_arm <= 1'b1; fberr_arm <= 1'b0; dtea_arm <= 1'b0;
		fetch_stall <= '0; trst_cnt <= '0;
		irq_run <= 1'b0; irq_pend <= '0; irq_gap <= 0; irq_7 <= 0;
		amiga <= $test$plusargs("amiga") != 0; chip8m <= 1'b0;
	end
	else begin
		if (!nresetout && mem_req) begin
			errors <= errors + 1;
			$display("FAIL: a request while nresetout is low (cycle %0d, a=%h)", cycles, mem_addr);
		end
		if (fetch_hold)     fetch_stall <= fetch_stall - 1'd1;
		if (trst_cnt != 0)  trst_cnt <= trst_cnt - 1'd1;
		if (irq_rand) begin
			{ipl_20, ipl_lvl} <= '0;
			for (int l = 0; l < 8; l++) begin
				if (l == 4 && irq_pend[8]) {ipl_20, ipl_lvl} <= 4'b1_100;
				if (irq_pend[l]) {ipl_20, ipl_lvl} <= 4'(l);
			end
			irq_l = {1'b0, 3'(irq_r())};
			if (irq_20 && irq_l == 0) irq_l = 4'd8;
			if (irq_gap != 0) begin if (irq_pend == '0 || cycles % 8 == 0) irq_gap <= irq_gap - 1; end      // (or slow memory gets nowhere)
			else if (irq_run && irq_l != 0 && !irq_pend[irq_l] && (irq_l != 4'd7 || cycles > irq_7 + 16)) begin
				irq_pend[irq_l] <= 1'b1;
				mem.mem[16'hF174 >> 2] <= mem.mem[16'hF174 >> 2] + 1;
				case (irq_r() % 4)
					0: irq_gap <= irq_r() % 8;
					1: irq_gap <= irq_r() % 64;
					2: irq_gap <= irq_r() % 300;
					default: irq_gap <= irq_r() % 1500;
				endcase
			end
		end
		if (ipl_delay != 0) begin ipl_delay <= ipl_delay - 1'd1; if (ipl_delay == 1) ipl_lvl <= 3'd2; end
		if (ipl_delay == 1 || ipl_skw == 1) mem.mem[16'hF2B8 >> 2] <= cycles;
		if (ipl_pulse != 0) begin ipl_pulse <= ipl_pulse - 1'd1; if (ipl_pulse == 1) {ipl_20, ipl_lvl} <= 4'd0; end
		if (ipl_step != 0)  begin ipl_step  <= ipl_step - 1'd1;  if (ipl_step == 1)  {ipl_20, ipl_lvl} <= ipl_next; end
		if (ipl_skw != 0)   begin ipl_skw   <= ipl_skw - 1'd1;   if (ipl_skw == 1)   {ipl_20, ipl_lvl} <= ipl_skw_lvl; end
		if (irq_exc == 2'd1 && wr && ev_fc == 3'd5) begin ipl_lvl <= 3'd2; irq_exc <= '0; end
		if (irq_exc == 2'd2 && ev && ev_rd && ev_fc == 3'd5 && ev_addr == vbr + 32'h80) begin
			ipl_lvl <= 3'd2; irq_exc <= '0; fetch_stall <= 3'd5;
		end
		if (ev && ev_err) begin         // one-shot injections clear themselves
			if (wa == 16'hF140)                                berr_arm  <= 1'b0;
			if (ev_code)                                       fberr_arm <= 1'b0;
			if (ev_rd && !ev_code && wa[15:2] == dtea_a[15:2]) dtea_arm  <= 1'b0;
		end
		if (ev && !ev_err && ev_addr[31:12] == 20'h00DFF) begin
			if (ev_code) mem.mem[16'hF184 >> 2] <= mem.mem[16'hF184 >> 2] + 1;
			else if (ev_addr[11:9] == 3'd2) begin
				if (mem.mem[16'hF188 >> 2] < 64)
					mem.mem[(16'hF300 >> 2) + mem.mem[16'hF188 >> 2][5:0]] <= {ev_rd, 3'd0, ev_be, 8'd0, wa};
				mem.mem[16'hF188 >> 2] <= mem.mem[16'hF188 >> 2] + 1;
			end
		end
		if (ev && !ev_err && !ev_code) begin
			if (ev_rd && wa[15:2] == 14'(16'hF178 >> 2)) mem.mem[16'hF178 >> 2] <= mem.mem[16'hF178 >> 2] + 1;
			if (ev_rd && wa == 16'hF2B0)                 mem.mem[16'hF2B4 >> 2] <= mem.mem[16'hF2B4 >> 2] + 1;
			if ((ev_fc == 3'd0 || ev_fc == 3'd1 || ev_fc == 3'd5) &&
			    ev_addr >= mem.mem[16'hF2D0 >> 2] && ev_addr < mem.mem[16'hF2D4 >> 2]) begin
				if (ev_rd) mem.mem[16'hF2D8 >> 2] <= mem.mem[16'hF2D8 >> 2] + 1;
				else       mem.mem[16'hF2DC >> 2] <= mem.mem[16'hF2DC >> 2] + 1;
			end
		end
		if (ev && !ev_err && ev_code && ev_addr >= mem.mem[16'hF2D0 >> 2] && ev_addr < mem.mem[16'hF2D4 >> 2])
			mem.mem[16'hF2CC >> 2] <= mem.mem[16'hF2CC >> 2] + 1;
		if (wr) begin
			if (wa == 16'hF294 && ev_be == 4'b1111) mem.mem[16'hF2A8 >> 2] <= ev_data;
			if (wa == 16'hF298)                     mem.mem[16'hF29C >> 2] <= mem.mem[16'hF2DC >> 2];
			case (wa & 16'hFFFE)
				16'hF102: begin
					result <= ww == 16'h600D ? 1 : 2;
					if (ww != 16'h600D)
						$display("FAIL: program reports failure, test %0d (pc=%h)", mem.mem[16'hF100 >> 2][31:16], debug_pc);
				end
				16'hF104: $display("  log %08x", ev_data);
				16'hF108: begin
					$display("STAMP tag=%04x cycles=%0d", ww, cycles - stamp_prev);
					stamp_prev <= cycles;
				end
				16'hF110: {ipl_20, ipl_lvl} <= ww[3:0];
				16'hF130: mem.mem[16'h3500 >> 2] <= {ww, 16'h0000};
				16'hF142: berr_arm <= 1'b1;
				16'hF144: irq_exc <= ww[1:0];
				16'hF148: ipl_delay <= ww;
				16'hF14C: begin {ipl_20, ipl_lvl} <= ww[3:0]; ipl_pulse <= ww[15:8]; end
				16'hF150: begin {ipl_20, ipl_lvl} <= ww[3:0]; ipl_next <= ww[7:4]; ipl_step <= ww[15:8]; end
				16'hF154: begin fberr_arm <= ww != 16'd0; fberr_a <= ww; end
				16'hF158: halt_arm <= ww;
				16'hF15E: begin dtea_arm <= 1'b1; dtea_a <= ww; end
				16'hF168: trst_cnt <= ww;
				16'hF172: if (ww[3:0] == 4'd8) irq_run <= irq_rand;
					else if (ww[3:0] == 4'd9) begin
						irq_pend[8] <= 1'b0;
						if (!irq_pend[8]) begin errors <= errors + 1; $display("FAIL: the interrupt of vector 20 taken twice (cycle %0d)", cycles); end
					end
					else if (ww[2:0] == 3'd0) irq_run <= 1'b0;
					else begin
						irq_pend[ww[2:0]] <= 1'b0;
						if (ww[2:0] == 3'd7) irq_7 <= cycles;
						if (!irq_pend[ww[2:0]]) begin errors <= errors + 1; $display("FAIL: interrupt %0d taken twice (cycle %0d)", ww[2:0], cycles); end
					end
				16'hF180: {mem.mirror8, chip8m, amiga} <= ww[2:0];
				16'hF188: mem.mem[16'hF188 >> 2] <= '0;
				16'hF146: ipl_rst <= ww[7:0];
				16'hF14A: begin ipl_skw_lvl <= ww[3:0]; ipl_skw <= ww[15:8]; ipl_pulse <= ww[15:8] + 8'({ww[7:4], 1'b0}); end
				16'hF16E: begin ipl_lagm <= ww[3:0]; ipl_skw_lvl <= ww[7:4]; ipl_skw <= ww[15:8]; end
				default: ;
			endcase
			if (wa[15:2] == 14'(16'hF120 >> 2) && ev_fc != 3'd1) begin
				errors <= errors + 1;
				$display("FAIL: write to F120 with FC=%0d, expected 1", ev_fc);
			end
		end
	end
end

logic ctrace;                              // +commits: every micro-operation that commits
initial ctrace = $test$plusargs("commits") != 0;
always_ff @(posedge clk) if (ctrace) for (int p = 0; p < `PIPES; p++) if (`CMT[p].valid)
	$display("%8d C%0d %08x %04x %s%s%s", cycles, p, `CMT[p].pc, `CMT[p].opw, `CMT[p].reg_we ? $sformatf(" r%0d=%x", `CMT[p].rnum, `CMT[p].val[31:0]) : "",
	         `CMT[p].upd_we ? $sformatf(" u%0d=%x", `CMT[p].upd_reg, `CMT[p].upd_val) : "", `CMT[p].store ? $sformatf(" st %x %0d:%x", `CMT[p].st_addr, 1 << `CMT[p].st_size, `CMT[p].st_data) : "");
logic trace;
always_ff @(posedge clk)
	if (trace && ev)
		$display("%8d BUS %s a=%08x d=%08x be=%b fc=%0d%s", cycles, ev_rd ? "RD" : "WR", ev_addr, ev_data, ev_be, ev_fc,
		         ev_err ? " BERR" : "");

//--------------------------------------------------------------------------
// run
//--------------------------------------------------------------------------
logic [15:0] img [0:(1 << (`MEM_AW - 1)) - 1];
string       prog;
int          timeout, cap, resets, quiet;

// counted in $F15A
task automatic reset_core();
	rst_req = 1'b1;
	for (int i = 0; i < 20000 && (!rst_ack || lq_busy); i++) @(posedge clk);
	if (!rst_ack) begin errors++; $display("FAIL: no rst_ack (cycle %0d)", cycles); end
	rst_n = 1'b0; rst_req = 1'b0;
	repeat (16) @(posedge clk);
	resets++;
	mem.mem[16'hF158 >> 2][15:0] = 16'(resets);
	rst_n = 1'b1;
endtask

initial begin
	if (!$value$plusargs("prog=%s", prog)) begin
		$display("FAIL: usage: +prog=<image.hex>");
		$finish;
	end
	if (!$value$plusargs("timeout=%d", timeout)) timeout = 2000000;
	if (!$value$plusargs("iplskew=%d", iplskew)) iplskew = 0;
	if (!$value$plusargs("cap=%d", cap)) cap = 7;
	trace = $test$plusargs("trace") != 0;
	result = 0; errors = 0; cycles = 0; stamp_prev = 0; resets = 0;
	for (int i = 0; i < (1 << (`MEM_AW - 1)); i++) img[i] = 16'h0000;
	$readmemh(prog, img);
	for (int i = 0; i < (1 << (`MEM_AW - 2)); i++) mem.mem[i] = {img[2 * i], img[2 * i + 1]};
	mem.mem[16'hF160 >> 2] = {cap[15:0], 16'h0000};
	mem.mem[16'hF170 >> 2] = {15'd0, irq_rand, 16'd0};
	mem.mem[16'hF174 >> 2] = '0;
	mem.mem[16'hF2E8 >> 2] = {8'd0, 5'(`EXT_IDLE), `LSW == 16, 1'(`AMMX128), 1'(`EXT_MAP), 1'(`EXT_SCREEN), 2'(`X080 && `FINT_HW ? `FPU_BANK : 0), 1'(`EXT_WRITER), 1'(`PAIR_UN), 1'(`PAIR_LU), 1'(`PAIR_MA), 1'(`PAIR_ST), 1'(`FTRANS_HW), 2'(`PCR_MODE), 1'(`FINT_HW), 1'(`X080), `PIPES == 2, 1'b1, 1'b0};
	repeat (16) @(posedge clk);
	rst_n = 1'b1;
	while (result == 0 && cycles < timeout) begin
		if (trst_cnt == 16'd1) reset_core();
		if (halted) begin
			quiet = 0;                       // its last stores leave, fetch fills its queue: a program may end in STOP
			for (int i = 0; i < 2000 && quiet < 64; i++) begin
				@(posedge clk);
				quiet = mem_req ? 0 : quiet + 1;
			end
			if (quiet < 64 || !halted) begin
				errors++;
				$display("FAIL: a halted core %s (cycle %0d)", halted ? "asks for memory" : "goes on", cycles);
			end
			if (resets >= int'(halt_arm)) break;
			reset_core();
		end
		@(posedge clk);
	end
`ifdef NETLIST
	if (dut.bad != 0) $display("FAIL %s: the netlist differs from the RTL in %0d clocks; the program itself: %s", prog, dut.bad,
	                           result == 1 ? "passed" : result == 0 ? "no result" : "failed");
	else if (result == 1 && errors == 0 && mem.bad == 0) $display("PASS %s compared=%0d cycles=%0d/netlist", prog, dut.clocks, cycles);
	else
`endif
	if (result == 1 && errors == 0 && mem.bad == 0) $display("PASS %s cycles=%0d", prog, cycles);
	else if (result == 0)
		$display("FAIL %s: %s at pc=%h, last test %0d", prog, halted ? "halted" : "timeout", debug_pc,
		         mem.mem[16'hF100 >> 2][31:16]);
	else $display("FAIL %s", prog);
	$finish;
end

`ifdef COUNT                                     // PAIR_V, BLOCK_ST: what has happened (with CARD: blocks of the board only)
int n_pv = 0, n_ps = 0, n_st = 0, n_rf = 0, n_b = 0, n_job [5] = '{default: 0};
always_ff @(posedge clk) if (rst_n) begin
	if (dut.backend.agen.rr_go && dut.backend.agen.rr.v[0] && dut.backend.agen.rr.a.wst) n_st <= n_st + 1;
	if (dut.backend.agen.rr_go && dut.backend.agen.rr.v[1] && (dut.backend.agen.rr.x[0].un == ap68080_pkg::U_AM || dut.backend.agen.rr.a.wst)) begin
		n_pv <= n_pv + 1; if (dut.backend.agen.rr.a.wst) n_ps <= n_ps + 1;
	end
	if (dut.backend.dcache.jon && mem_lno && (!`CARD || mem_addr[31:28] == 4'd1)) n_rf <= n_rf + 1;
	if (dut.backend.dcache.jon && mem_lroom && (!`CARD || mem_addr[31:28] == 4'd1)) n_b <= n_b + 1;
	else if (!dut.backend.dcache.jon && n_b != 0) begin n_job[n_b > 4 ? 0 : n_b] <= n_job[n_b > 4 ? 0 : n_b] + 1; n_b <= 0; end
end
final $display("COUNT LSW %0d AMMX128 %0d PAIR_V %0d BLOCK_ST %0d card %0d: AMMX beside integer %0d, stores so %0d of %0d; blocks of stores in jobs of 1, 2, 3, 4: %0d %0d %0d %0d (wrong: %0d), refused %0d",
	dut.LSW, dut.AMMX128, dut.PAIR_V, dut.BLOCK_ST, `CARD, n_pv, n_ps, n_st, n_job[1], n_job[2], n_job[3], n_job[4], n_job[0], n_rf);
`endif

endmodule
