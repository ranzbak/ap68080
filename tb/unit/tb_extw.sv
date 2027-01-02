// SPDX-License-Identifier: GPL-2.0-or-later
// The data cache beside a unit that reads and writes memory behind it (EXT_WRITER, doc/MEMORY.md section 4): random programs against a model.
// PIPES=<1, 2>  SCREEN=<0, 1>  MAP=<0, 1>  SOUND=<0, 1>  +seeds=<n> (20) +first=<n> (1) +nofence, +close (planted faults of the wrapper: a job is taken while a posted store has not reached memory; two of the unit's writes in clocks one behind the other)
//
// The unit is a drawing unit in small: $DFF250 source, $DFF254 target, $DFF25E length and go; target byte += source byte + 1, 16 bytes at a time, a line every second
// clock at best, bytes beside its own left alone.  Up to 100 jobs wait.  $DFF264 bit 0: a job waits or runs.  The memory behind the port posts one store.
// The program follows the rules of doc/MEMORY.md: until it has seen the unit idle it does not write what a job reads or writes, and does not rely on what it reads of a target.
// It does read there (into D6, which nothing looks at), and stores right beside it.  An interrupt handler stores into one of these lines too.  Lines A4 and A5 are the
// graphics card's (z3ram_rtg: cached, write-through), the others copyback in three seeds of four.
// SCREEN=1 (EXT_SCREEN, S04): and a screen unit.  $DFF1F4 mode, $DFF1EC address, $DFF1DC bit 0 a driver's screen is on.  It holds ext_busy while they name a picture at $01xxxxxx, and then a
// "Copper" changes the address now and then (MAP: never to the card, for the program would not know it).  The program names pictures, clears the registers, writes junk, in words and long words; while a picture that it has named is on it looks at memory behind the
// cache ($00xxxxxx, the same memory, noncachable), where every store must be.  In one seed of five nobody names anything, in every second of these with a screen on that shows the card: no push.  In that one and in another one the drawing unit has no jobs: a push can only be a name's.  White box: no dirty bit while the cache says that memory is right.
// MAP=1 (EXT_MAP, T086): the unit uses lines A0, A1 (which lies across two blocks of 64 KB) and A4 (the card).  Only the CPU uses A2 (4 MB above A1), A3 (the same as A4 modulo 4 MB) and A5.  A job's names lie
// up to a texture's size ($DFF260) in front of what it reads ($DFF270, bytes) and up to 8000 bytes in front of what it writes ($DFF274); the target is $DFF254 or $DFF258 ($DFF262 bit 0).  Registers that have
// their value already are mostly not written again.  A picture has so many blocks as its mode and modulo ($DFF1E6) say, and only those are looked at behind the cache.  White box: no dirty line
// in a marked block, none is dropped; and stores into other blocks do stay in the cache while the unit is busy.
// SOUND=1 (EXT_SOUND): a third unit reads 64 bytes of the lines A2, A3 and A5 now and then, when it has got its answer; the bytes must be what the CPU had stored when it asked.
//   Some reads of the unit's status take 200 to 3000 clocks then.  An answer may take SNDMAX clocks at most; not counted are the clocks in which a store into that very line waits, in which the line is dirty while the CPU
//   waits for a read that takes no line (it cannot leave before that ends), and in which the unit, its queue full, holds a store on the bus.
//   Of the critic of T089, all with SOUND=1: +gap=<n>: the next question 0 to n clocks behind an answer (n = 0 to 3 kept a push for the units from ending once; n = 0 needs +lim=60000000); +cinv: CINVP too; +rstq=1: rst_req at any clock, and the CPU's
//   stores into the lines of the sound must be in memory at rst_ack; +big (MAP=1): two dirty lines in every set, then CPUSHA, a push for the unit that takes one of the two, CPUSHP; +lim=<n> clocks for a program
// Checked: registers and memory at the end; first of all a line of the card read, changed by the unit and read again; a job waits for the posted store only, however busy the CPU is; that all of this has happened.
`default_nettype none
module tb_extw #(parameter int PIPES = 2, parameter bit SCREEN = 0, parameter bit MAP = 0, parameter bit SOUND = 0, LONG = 0, B2B = 0, LWB = 0, parameter int LSW = 4);
	localparam int AW = 20, HOT = 32'h10000, HC = HOT + 60, HC2 = 32'hF0C0, CB = MAP ? 32'h11000000 : 32'h01000000, SRC = MAP ? 0 : 2;
	function automatic logic [AW-1:0] ph(input logic [31:0] ad);        // where the address lies in m, b, own
		ph = ad[AW-1:0];
		if (MAP && ad[31:20] != 0) case (ad[31:16])
			16'h1100: ph[AW-1:16] = 4'd0;  16'h1101: ph[AW-1:16] = 4'd1;  16'h1105: ph[AW-1:16] = 4'd3;  16'h1106: ph[AW-1:16] = 4'd4;
			16'h1145: ph[AW-1:16] = 4'd5;  16'h1146: ph[AW-1:16] = 4'd6;  16'h1109: ph[AW-1:16] = 4'd7;  16'h4009: ph[AW-1:16] = 4'd9;
			16'h110E: ph[AW-1:16] = 4'd10; default:  ph[AW-1:16] = 4'd15;
		endcase
	endfunction
	logic clk = 1'b0, rst_n = 1'b0;
	always #5 clk = !clk;
	logic [3:0] mem_blk; logic mem_lreq, mem_lroom, mem_lno, mem_wv, lq_busy;
	logic mem_req, mem_write, mem_line, mem_ack, mem_burst, mem_berr, halted, xfer_v, xfer_rd, ev, ev_rd, ev_err, hold;
	logic [1:0] mem_size; logic [2:0] mem_fc, xfer_fc, ev_fc; logic [3:0] ev_be;
	logic [31:0] mem_addr, mem_wdata, mem_rdata, xfer_addr, ev_addr, ev_data;
	logic rq = 1'b0, ra_, cinv, big; int gap, lim, rstq, n_rq = 0, n_rqa = 0, n_cinv = 0; logic ext_stb = 1'b0, ext_busy; logic [31:0] ext_addr = '0; logic irq = 1'b0;
	logic snd_req = 1'b0, snd_ok; logic [31:6] snd_ln = '0; logic [6:0] sn = '0; logic sall = 1'b0;
	ap68080 #(.PIPES(PIPES), .EXT_WRITER(1'b1), .EXT_SCREEN(SCREEN), .EXT_MAP(MAP), .EXT_SOUND(SOUND), .LONG_LINE(LONG), .STORE_B2B(B2B), .LINE_WB(LWB), .EXT_IDLE(10), .LSW(LSW)) dut (.clk, .rst_n, .rst_req(rq), .rst_ack(ra_), .mem_req, .mem_write, .mem_instr(), .mem_size, .mem_line, .mem_blk, .mem_addr, .mem_wdata, .mem_fc, .mem_cach(),
		.mem_ack, .mem_burst, .mem_rdata, .mem_berr, .mem_lreq, .mem_lroom, .mem_lno, .mem_wv, .z2ram_ena(1'b0), .z3ram_base0(5'b01000), .z3ram_ena0(1'b1), .z3ram_blk(16'd0), .z3ram_base2(CB[31:24]),
		.z3ram_ena2(1'b1), .ichip_ena(1'b1), .chip8m(1'b0), .slow_cfg(2'd0), .z3ram_rtg(1'b1), .snoop_stb(1'b0), .snoop_addr(32'd0), .ext_stb, .ext_addr(ext_addr[21:6]), .ext_busy, .ext_scr(son), .ext_card(ext_addr[31:24] == 8'h40), .scr_n({sn[6:1], sall ? held : sn[0]}), .scr_all(MAP && sall), .snd_req, .snd_ln, .snd_ok, .ipl_n(irq ? 3'b011 : 3'b111), .ipl_v20(1'b0),
		.cacr_out(), .vbr_out(), .nresetout(), .cache_maint(), .debug_halted(halted), .debug_pc(), .debug_fe());
	logic [31:0] rdata;
	mem_port_model #(.AW(AW), .EXT(1)) mp (.clk, .nreset(rst_n), .mem_req, .mem_write, .mem_line, .mem_blk, .mem_size, .mem_addr, .mem_wdata, .mem_fc, .mem_ack, .mem_burst, .mem_berr, .mem_lreq, .mem_lroom, .mem_lno, .mem_wv, .lq_busy, .mem_rdata,
		.snoop_stb(), .snoop_addr(), .hold, .tea_req(1'b0), .ext_rdata(rdata), .xfer_v, .xfer_rd, .xfer_addr, .xfer_fc, .ev, .ev_rd, .ev_err, .ev_addr, .ev_data, .ev_be, .ev_fc);

	//---------------------------------------------------------------- memory: bytes; one posted store
	typedef struct { logic [31:0] s, d; int n; } job_t;
	logic [7:0]  m [1 << AW];
	logic        pv = 1'b0; logic [AW-1:0] pa; logic [31:0] pd; logic [3:0] pb; int pn;
	job_t q [$]; job_t j;
	logic [31:0] rs = '0, rt = '0, rz = '0, ru = '0, rv = '0; logic rm = 1'b0;      // the unit's: source, target, the other target, offsets, which target
	localparam logic [31:0] GONE = 32'h110E8000;                  // +unsafe: 32 changed lines that the unit drops, for it writes where no name is; 110EC000: the last lines that the cache fetches
	int          n_gone = 0;
	logic        run = 1'b0, nofence, close, drops, unsafe;
	int jo, jgap, jq, qn = 0, fw = 0, fw_max = 0;
	wire  dev  = xfer_addr[31:12] == 20'h00DFF;
	wire  go_w = dev && !xfer_rd && xfer_addr[11:2] == 10'(12'h25C >> 2);
	assign hold     = xfer_v && ((pv && (!dev || (go_w && !nofence))) || (dev && !xfer_rd && qn >= jq) || (dev && xfer_rd && slow != 0));
	// the screen
	logic [15:0] smode = '0; logic [31:0] sadr = '0; logic sdrv = 1'b0, son = 1'b0, held = 1'b0;
	logic [15:0] smod = '0; logic cop = 1'b0; int sbusy = 0, slate = 0;       // MAP: modulo; a Copper has named since the CPU wrote the upper half of the address; the length is being worked out, that begins
	function automatic int blocks(input logic [15:0] mode, input logic [15:0] mod);
		blocks = int'(mode[9:8]) + int'(mod[1:0]) + 1;
	endfunction
	function automatic logic listed(input logic [15:0] v);
		listed = v[15:8] >= 1 && v[15:8] <= 21 && v[7:0] inside {[1:6], [8:11], 14};
	endfunction
	function automatic logic sized0(input logic [15:0] v);         // over a driver's screen a mode too
		sized0 = v[15:8] == 0 && listed({8'd1, v[7:0]});
	endfunction
	int n_name = 0, n_nent = 0, n_fil = 0, n_look = 0, n_cop = 0, n_quiet = 0, ent0;
	logic nxr = 1'b0;                                 // the push that begins is a name's
	wire logic wbn = SCREEN && dut.backend.dcache.replay && dut.backend.dcache.xtw && dut.backend.dcache.mw.a.ln[9:8] == 2'b01;
	always_ff @(posedge clk) begin
		if (!rst_n) begin smode <= '0; sadr <= '0; sdrv <= 1'b0; end
		else if (ev && !ev_rd && ev_addr[31:12] == 20'h00DFF && ev_addr[11:8] == 4'd1) begin
			for (int i = 0; i < 4; i++) if (ev_be[i] && ev_addr[7:2] == 6'(8'hEC >> 2)) sadr[8*i +: 8] <= ev_data[8*i +: 8];
			for (int i = 0; i < 2; i++) if (ev_be[2+i] && ev_addr[7:2] == 6'(8'hF4 >> 2)) smode[8*i +: 8] <= ev_data[16+8*i +: 8];
			if (ev_addr[7:2] == 6'(8'hEC >> 2) && ev_be[3:2] == '1) cop <= 1'b0;
			if (ev_addr[7:2] == 6'(8'hDC >> 2)) begin sdrv <= ev_data[16]; slate <= 1; end
			if (ev_addr[7:2] == 6'(8'hE4 >> 2) && ev_be[1:0] != 0 && ev_data[15:0] != smod) begin smod <= ev_data[15:0]; slate <= $urandom_range(10, 1); end
			if (ev_addr[7:2] == 6'(8'hF4 >> 2) && ((ev_be[3] && ev_data[31:24] != smode[15:8]) || (ev_be[2] && ev_data[23:16] != smode[7:0]))) slate <= $urandom_range(10, 1);
		end
		else if (held && $urandom_range(200) == 0) begin int x; x = $urandom_range(4); if (x == 4) x = 5; sadr <= MAP ? (a[x] & 32'h1FFF0000) | $urandom_range(65535) : {8'h01, 24'($urandom)}; n_cop <= n_cop + 1; cop <= 1'b1; end
		if (MAP) begin
			if (slate != 0) slate <= slate - 1;
			if (slate == 1) begin sbusy <= $urandom_range(3) == 0 ? $urandom_range(400) : $urandom_range(20, 1); sn <= 7'($urandom); end
			else if (sbusy != 0) begin sbusy <= sbusy - 1; if (sbusy == 1) sn <= 7'(blocks(smode, smod)); end
			sall <= !(listed(smode) || sdrv) || slate == 1 || sbusy > 1 || cop || smod[15];
		end
		son  <= listed(smode) || sdrv;
		held <= (listed(smode) || sdrv) && (MAP ? sadr[31:28] == 4'd1 : sadr[31:24] == 8'h01);
		if (wbn) begin n_name <= n_name + 1; if (dut.backend.dcache.filling) n_fil <= n_fil + 1; end
		nxr <= (wbn && dut.backend.dcache.g_ext.names) || (nxr && !dut.backend.dcache.k_fl);
		if (nxr && dut.backend.dcache.xrun && dut.backend.dcache.k_fl) n_nent <= n_nent + 1;
	end
	generate for (genvar w = 0; w < 4; w++) for (genvar h = 0; h < 4; h++) begin : g_db
		always_ff @(posedge clk) if (SCREEN && rst_n && dut.backend.dcache.xok && dut.backend.dcache.wt && now % 64 == 4 * w + h)
			for (int i = 0; i < 256; i++) if (dut.backend.dcache.g_way[w].g_dirty[h].d.mem[i]) begin errors++; $display("FAIL extw seed %0d clock %0d: set %0d way %0d is dirty", seed, now, i, w); end
	end endgenerate
	// MAP: a marked block has no dirty line, unless its push is still to come
	generate if (MAP) begin : g_wb
		for (genvar w = 0; w < 4; w++) for (genvar h = 0; h < 4; h++) begin : g_db
			always_ff @(posedge clk) if (rst_n && !dut.backend.dcache.g_ext.g_map.pend && !dut.backend.dcache.xrun && !dut.backend.dcache.g_ext.g_map.sweep && !dut.backend.dcache.g_ext.g_map.wk && !dut.backend.dcache.g_ext.g_map.ck && now % 64 == 4 * w + h)
				for (int i = 0; i < 256; i++) if (dut.backend.dcache.g_way[w].g_dirty[h].d.mem[i]) begin
					logic [31:0] ad;
					ad = {dut.backend.dcache.g_way[w].tag.mem[i][17:0], 8'(i), 6'd0};
					if (dut.backend.dcache.g_ext.g_map.map.mem[ad[29:16]] || dut.backend.dcache.g_ext.g_map.tm.mem[ad[21:16]]) begin errors++; $display("FAIL extw seed %0d clock %0d: %08x is dirty in a marked block", seed, now, ad); end
				end
		end
		always_ff @(posedge clk) begin
			if (dut.backend.dcache.g_ext.g_map.act && dut.backend.dcache.pop && dut.backend.dcache.sb[dut.backend.dcache.sr].a.ln[31:24] == 8'h11) if (dut.backend.dcache.sb[dut.backend.dcache.sr].loc) n_loc <= n_loc + 1; else n_wt <= n_wt + 1;
			if (dut.backend.dcache.g_ext.g_map.hw && dut.backend.dcache.xrun && dut.backend.dcache.k_fl) n_all <= n_all + 1;
			if (dut.backend.dcache.g_ext.g_map.async) n_asy <= n_asy + 1;
		end
	end endgenerate
	// the sound
	logic [31:0] sad; logic [7:0] was [64], wasa [64]; logic okq = 1'b0; int sgap = 0, n_snd = 0, n_sdir = 0;
	int slow = 0, nfl = 0, behind = 0, late = 0, swt = 0, swmax = 0, n_sbus = 0, n_sps = 0, n_scut = 0; logic drd = 1'b0, sdirty, swown, did = 1'b0; int n_ovt = 0; ap68080_pkg::dcop_t cm_was; logic [31:12] cm_pg;
	localparam int SNDMAX = 1000;            // (the memory of some seeds is slower than the board's; twice as much where it is slow and every long word is a cycle of its own, where 750 is the limit: sim/kick/natty.sh wait of MinimigAGA_TC64)
	always_comb begin
		sdirty = 1'b0; swown = 1'b0;
		for (int i = 0; i < $size(dut.backend.dcache.sbv); i++) if (dut.backend.dcache.sbv[i] && dut.backend.dcache.sb[i].a.ln == snd_ln) swown = 1'b1;
		for (int w = 0; w < 4; w++) if (sdt[w] == {1'b1, snd_ln[31:14]} && sdd[w]) sdirty = 1'b1;
	end
	logic [3:0][18:0] sdt; logic [3:0] sdd;
	generate for (genvar w = 0; w < 4; w++) begin
		assign sdt[w] = dut.backend.dcache.g_way[w].tag.mem[snd_ln[13:6]];
		wire [3:0] sd1;
		for (genvar h = 0; h < 4; h++) assign sd1[h] = dut.backend.dcache.g_way[w].g_dirty[h].d.mem[snd_ln[13:6]];
		assign sdd[w] = sd1 != '0;
	end endgenerate
	always_ff @(posedge clk) if (SOUND) begin
		drd <= rst_n && xfer_v && xfer_rd && dev;
		if (!rst_n) slow <= 0;
		else if (slow != 0) slow <= slow - 1;
		else if (drd && !(xfer_v && xfer_rd && dev) && $urandom_range(7) == 0) slow <= $urandom_range(3000, 200);       // (the next one)
		nfl <= !snd_req || snd_ok ? 0 : nfl + 32'(dut.backend.dcache.f_go);
		if (nfl == 2) begin errors++; $display("FAIL extw seed %0d clock %0d: two fills go in front of the sound", seed, now); end
		behind <= snd_req && !snd_ok && (dut.backend.dcache.is == 1 || dut.backend.dcache.is == 4) && !dut.backend.dcache.snd ? behind + 1 : 0;      // I_CHK, I_OK
		late <= snd_req && !snd_ok && dut.backend.dcache.ks == 0 && (dut.backend.dcache.st == 1 || dut.backend.dcache.st == 5 || (dut.backend.dcache.st == 2 && dut.backend.dcache.wf)) ? late + 1 : 0;      // W_FULL, W_BUS, W_VIC
		if (late == 6) begin errors++; $display("FAIL extw seed %0d clock %0d: the sound waits behind stores", seed, now); end
		if (behind == 4) begin errors++; $display("FAIL extw seed %0d clock %0d: the sound waits behind a fetch", seed, now); end
		if (!snd_req) swt <= 0;
		else if (!snd_ok && !swown && !(dut.backend.dcache.st == 5 && sdirty) && !(hold && dev && !xfer_rd)) begin
			swt <= swt + 1;
			if (swt > swmax) swmax <= swt;
			if (swt == (mp.noburst && mp.slowack > 1 ? 2 : 1) * SNDMAX) begin errors++; $display("FAIL extw seed %0d clock %0d: no answer for the sound after %0d clocks", seed, now, swt); end
		end
		if (dut.backend.dcache.ins && dut.backend.dcache.k_end) if (dut.backend.dcache.klong) n_sps <= n_sps + 1; else n_sbus <= n_sbus + 1;
		if (dut.backend.dcache.ks == 7) n_scut <= n_scut + 1;
		if (dut.backend.dcache.ks == 6 && dut.backend.dcache.scnt != 0) n_ovt <= n_ovt + 1;
		// a CPUSH that ends for an interrupt has written 16 bytes or looked at eight sets
		if (dut.backend.dcache.cm) begin did <= 1'b0; if (dut.backend.dcache.ks != 0 || dut.backend.dcache.k_bus) begin errors++; $display("FAIL extw seed %0d clock %0d: a CPUSH beside a look", seed, now); end end
		else if (!dut.backend.dcache.ins && ((dut.backend.dcache.ks == 4 && (dut.backend.dcache.dw_rdy || dut.backend.dcache.l_v) && dut.backend.dcache.kl == 3) || (dut.backend.dcache.ks == 5 && dut.backend.dcache.kmark))) did <= 1'b1;
		if (rst_n && dut.backend.dcache.kcm && dut.backend.dcache.ks == 5 && dut.backend.dcache.kcut && !did && !dut.backend.dcache.cm_cut) begin errors++; $display("FAIL extw seed %0d clock %0d: a CPUSH ends with nothing done", seed, now); end
		// a CPUSH is still what it was when it goes on
		if (dut.backend.dcache.cm) begin cm_was <= dut.backend.dcache.cm_op; cm_pg <= dut.backend.dcache.cm_addr[31:12]; end
		if (rst_n && dut.backend.dcache.kcm && dut.backend.dcache.ks != 0 && !dut.backend.dcache.ins && (dut.backend.dcache.kop != cm_was || (dut.backend.dcache.ks == 1 && cm_was.page && !cm_was.all && dut.backend.dcache.kln[31:12] != cm_pg)))
			begin errors++; $display("FAIL extw seed %0d clock %0d: a CPUSH goes on as another", seed, now); end
	end
	always_ff @(posedge clk) if (SOUND) begin
		okq <= snd_ok;
		if (snd_ok && !okq) for (int i = 0; i < 64; i++) wasa[i] = sh[ph({sad[31:6], 6'(i)})];      // (with LINE_WB the look at memory comes some clocks behind the answer: the CPU may have stored two more by then)
		if (!rst_n) begin snd_req <= 1'b0; sgap <= 1000; end
		else if (sgap != 0) sgap <= sgap - 1;
		else if (!snd_req && !snd_ok) begin
			int x; x = $urandom_range(2);
			case (x) 0: sad = a[2]; 1: sad = a[3]; default: sad = a[5]; endcase
			if ($urandom_range(1) == 1) sad += 64; if (big) sad = 32'h11450000 + ($urandom_range(1) << 16) + 64 * $urandom_range(511);
			snd_req <= 1'b1; snd_ln <= sad[31:6];
			for (int i = 0; i < 64; i++) was[i] <= sh[ph({sad[31:6], 6'(i)})];        // what has left the store buffer; sh: below
		end
		else if (snd_req && snd_ok && !lq_busy) begin
			snd_req <= 1'b0; sgap <= gap >= 0 ? $urandom_range(gap) : $urandom_range(3) == 0 ? $urandom_range(3000) : $urandom_range(100); n_snd <= n_snd + 1; if (rq) n_rqa <= n_rqa + 1; if (dut.backend.dcache.ks != 0 && !dut.backend.dcache.kop.push) n_cinv <= n_cinv + 1;
			for (int i = 0; i < 64; i++) begin
				logic [AW-1:0] p; logic [7:0] v;
				p = ph({sad[31:6], 6'(i)}); v = m[p];
				if (pv && p[AW-1:2] == pa[AW-1:2] && pb[3 - p[1:0]]) v = pd[8 * (3 - p[1:0]) +: 8];
				if (v != was[i] && v != wasa[i] && v != sh[p]) begin errors++; $display("FAIL extw seed %0d clock %0d: the sound reads %02x at %08x, stored was %02x, now %02x", seed, now, v, {sad[31:6], 6'(i)}, was[i], sh[p]); end
				if (v != was[i]) n_sdir <= n_sdir + 1;
			end
		end
	end
	// sh: every store of the CPU into those lines, as it enters the store buffer
	logic [7:0] sh [1 << AW];
	always_ff @(posedge clk) if (SOUND && rst_n && dut.backend.dcache.push) begin
		// LSW=16: the bytes from o, or 0 in the second line, to t (`be`, ie and io of a second half are those of the first one); no wider store than 4 bytes is in these programs
		if (LSW == 16 && dut.backend.dcache.push_e.wide) begin errors++; $display("FAIL extw: a wide store, which sh does not know"); end
		for (int l = 0; l < (LSW == 16 ? 64 : 8); l++)
			if (LSW == 16 ? l <= dut.backend.dcache.push_e.a.t && (dut.backend.dcache.push_e.a.sec || l >= dut.backend.dcache.push_e.a.o) : dut.backend.dcache.push_e.a.be[l[2:0]]) begin
				logic [31:0] ad; logic [AW-1:0] p;
				ad = {dut.backend.dcache.push_e.a.ln, LSW == 16 ? l[5:3] : l < 4 ? dut.backend.dcache.push_e.a.ie : dut.backend.dcache.push_e.a.io, 3'(l)};
				p = ph(ad);
				if (ad[31:24] == 8'h11 || (!MAP && ad[31:24] inside {8'h01, 8'h40})) sh[p] <= dut.backend.dcache.push_d[8 * (3 - l % 4) +: 8];
			end
	end
	assign ext_busy = qn != 0 || held;
	wire [AW-1:0] ra = ph({xfer_addr[31:2], 2'b00});
	assign rdata    = dev ? {15'd0, qn != 0, 16'd0} : {m[ra], m[ra + 1], m[ra + 2], m[ra + 3]};
	int n_loc = 0, n_wt = 0, n_all = 0, n_asy = 0, n_only = 0;
	int now, n_job = 0, n_ln = 0, n_irq = 0, n_ent = 0, n_drop = 0, n_kill = 0, n_blk = 0, n_cut = 0, n_poll = 0, n_edge = 0, n_aim = 0, n_hit = 0, n_hita = 0, aim = 0, fcnt = 0, flen = 0, errors = 0, seed, seeds, first, irqs;
	always_ff @(posedge clk) begin
		now <= now + 1;
		ext_stb <= 1'b0;
		if (pv) begin
			pn <= pn - 1;
			if (pn == 0) begin
				pv <= 1'b0;
				for (int i = 0; i < 4; i++) if (pb[3-i]) m[pa + AW'(i)] <= pd[8*(3-i) +: 8];
			end
		end
		if (ev && !ev_rd) begin
			if (ev_addr[31:12] != 20'h00DFF) begin
				pv <= 1'b1; pa <= ph({ev_addr[31:2], 2'b00}); pd <= ev_data; pb <= ev_be; pn <= $urandom_range(3) == 0 ? $urandom_range(30) : 0;
				if (ev_addr == 32'h5F20) n_gone <= 32;
				if (ev_addr == 32'h5F10) begin irq <= 1'b0; irqs <= irqs + 1; end
			end
			else begin
			for (int i = 0; i < 4; i++) if (ev_be[i]) case (ev_addr[11:2])
				10'(12'h250 >> 2): rs[8*i +: 8] <= ev_data[8*i +: 8];
				10'(12'h254 >> 2): rt[8*i +: 8] <= ev_data[8*i +: 8];
				10'(12'h258 >> 2): rz[8*i +: 8] <= ev_data[8*i +: 8];
				default: ;
			endcase
			case (ev_addr[11:0])
				12'h250, 12'h252, 12'h254, 12'h256, 12'h258, 12'h25A: begin end      // (halves: below)
				12'h260: rm <= ev_data[0];
				12'h270: ru <= ev_data;
				12'h274: rv <= ev_data;
				12'h1E6: if (!MAP) errors++;
				12'h25E: begin q.push_back('{rs + ru, (rm ? rz : rt) + rv, int'(ev_data[15:0])}); n_job <= n_job + 1; end
				12'h1DC, 12'h1E8, 12'h1EA, 12'h1EC, 12'h1EE, 12'h1F0, 12'h1F2, 12'h1F4, 12'h1F6: if (!SCREEN) errors++;
				default: begin errors++; $display("FAIL extw: a write to %08x", ev_addr); end
			endcase
			end
		end
		if (!irq && rst_n && now > 1500 && $urandom_range(seed[3] ? 400 : 4000) == 0) irq <= 1'b1;
		fcnt <= dut.backend.dcache.filling ? fcnt + 1 : 0;
		if (!dut.backend.dcache.filling && fcnt != 0) flen <= fcnt;
		if (dut.backend.dcache.g_ext.x1 && !dut.backend.dcache.filling && dut.backend.dcache.fl_ln[21:6] == dut.backend.dcache.g_ext.ln1 && fcnt != 0) n_edge <= n_edge + 1;
		// the unit
		if (dut.backend.dcache.dp_go && dut.backend.dcache.ks == 1 && dut.backend.dcache.kn == 2 && dut.backend.dcache.kop.page && !dut.backend.dcache.kop.all && dut.backend.dcache.dp_set == dut.backend.dcache.kln[13:6]) n_hit <= n_hit + 1;
		if (dut.backend.dcache.dp_go && (dut.backend.dcache.ks == 1 || dut.backend.dcache.ks == 2) && dut.backend.dcache.kop.all && dut.backend.dcache.dp_set == dut.backend.dcache.kln[13:6] && dut.backend.dcache.dirty != '0) n_hita <= n_hita + 1;
		if (jgap != 0) jgap <= jgap - 1;
		else if (n_gone != 0 && !run) begin ext_stb <= 1'b1; ext_addr <= GONE + 32'(64 * (n_gone - 1)); n_gone <= n_gone - 1; jgap <= 3; end
		else if (q.size() != 0) begin
			int o;
			j = q[0];
			o = run ? jo : 0;
			// a job of 7 bytes waits for a fill and aims at one of its clocks, more often at the last ones: the drop has the fewest guards there
			if (!run && j.n == 7 && aim < 300) begin
				aim <= aim + 1;
				if (dut.backend.dcache.filling) begin aim <= 300; jgap <= $urandom_range(2) == 0 || flen < 6 ? $urandom_range(flen) : flen - 6 + $urandom_range(7); end
			end
			// +drops: a job of 6 bytes waits for a CPUSHP or CPUSHA that is a set or two in front of its line, and drops that line while the push looks at it
			else if (drops && !run && j.n == 6 && aim < 3000) begin
				aim <= aim + 1;
				if (dut.backend.dcache.kcm && dut.backend.dcache.ks != 0 && !dut.backend.dcache.ins && dut.backend.dcache.kop.page && dut.backend.dcache.kln[13:6] + (dut.backend.dcache.kop.all ? 8'd2 : 8'd1) == 8'(j.d >> 6) &&
				    (dut.backend.dcache.kop.all || dut.backend.dcache.kln[31:12] == 20'(j.d >> 12))) begin aim <= 3000; n_aim <= n_aim + 1; jgap <= $urandom_range(dut.backend.dcache.kop.all ? 4 : 9); end
			end
			else if (!run && j.n == 5 && aim < 2) begin aim <= aim + 1; jgap <= 1500; end    // (longer than 2**EXT_IDLE clocks: only ext_busy says that the unit is in use)
			else if (!run && j.n != 7 && j.n != 5 && !(drops && j.n == 6) && $urandom_range(3) == 0) jgap <= $urandom_range(300);
			else begin
				run <= 1'b1;
				ext_stb <= 1'b1; ext_addr <= (j.d + 32'(o)) & ~32'hF; n_ln <= n_ln + 1;
				do begin
					begin logic [AW-1:0] pd_, ps_; pd_ = ph(j.d + 32'(o)); ps_ = ph(j.s + 32'(o)); m[pd_] <= m[pd_] + m[ps_] + 8'd1; if (SOUND && !MAP) sh[pd_] <= m[pd_] + m[ps_] + 8'd1; end
					o++;
				end while (o < j.n && ((j.d + 32'(o)) & 32'hF) != 0);
				jo <= o;
				jgap <= close ? 0 : $urandom_range(2) != 0 ? 1 : 1 + $urandom_range(59);
				if (o >= j.n) begin void'(q.pop_front()); run <= 1'b0; aim <= 0; end
			end
		end
		qn <= q.size();
		// a job's own write waits for the one posted store, not for the CPU to have none
		fw <= xfer_v && go_w && hold && qn < jq ? fw + 1 : 0;
		if (fw > fw_max) fw_max <= fw;
		if (fw > 40) begin errors++; $display("FAIL extw seed %0d: a job has waited %0d clocks for a store", seed, fw); end
		if (xfer_v && dev && xfer_rd) n_poll <= n_poll + 1;
		if (dut.backend.dcache.xrun && dut.backend.dcache.k_fl) n_ent <= n_ent + 1;
		if (dut.backend.dcache.dp_go) n_drop <= n_drop + 1;
		if (dut.backend.dcache.fl_kill && dut.backend.dcache.filling && dut.backend.dcache.dr_done) n_kill <= n_kill + 1;
		if (dut.backend.dcache.dp != '0 && !dut.backend.dcache.dp_go) n_blk <= n_blk + 1;
		if (dut.backend.ex_ag && dut.backend.ex_flt) n_cut <= n_cut + 1;
	end

	//---------------------------------------------------------------- the program and its model
	typedef struct { int k, sz, n, m, a, off, d, doff, len; } step_t;     // 0 load, 1 store, 2 add, 3 moveq, 4 add Dm,Dn, 5 MOVEM out, 6 in, 7 others, 8 job, 9 poll, 10 delay, 11 a store to the screen's registers (sz, off: address, len: value), 12 a look at memory behind the cache
	step_t p [$];
	logic [7:0]  b [1 << AW];
	logic [1:0]  own [1 << AW];                       // until the next poll: 1 a job reads it, 2 a job writes it, 3 the handler's
	logic [31:0] d [8], a [8];
	int pc;
	logic [5:0] reg_v; logic [31:0] reg_q [6];           // MAP: the unit's registers as the program has left them
	task automatic w16(input logic [15:0] v); {b[pc], b[pc+1]} = v; pc += 2; endtask
	task automatic w32(input logic [31:0] v); w16(v[31:16]); w16(v[15:0]); endtask
	function automatic logic [31:0] rd(input logic [31:0] ad, input int n);
		rd = '0;
		for (int i = 0; i < n; i++) rd = {rd[23:0], b[ph(ad + 32'(i))]};
	endfunction
	task automatic wr(input logic [31:0] ad, input int n, input logic [31:0] v);
		for (int i = 0; i < n; i++) b[ph(ad + 32'(i))] = 8'(v >> (8 * (n - 1 - i)));
	endtask
	function automatic int most(input logic [31:0] ad, input int n);       // the strictest owner of these bytes
		most = 0;
		for (int i = 0; i < n; i++) if (int'(own[ph(ad + 32'(i))]) > most) most = int'(own[ph(ad + 32'(i))]);
	endfunction
	// the screen as the program has written it; coh: it has named the picture that is on
	logic [15:0] pmode, pmod; logic [31:0] padr; logic pdrv, coh;
	function automatic logic seen(input logic [31:0] ad);          // MAP: in the picture
		seen = !MAP || (ad[31:16] >= padr[31:16] && int'(ad[31:16]) <= int'(padr[31:16]) + blocks(pmode, pmod) - 1 + (ad[15:0] < padr[15:0] ? 1 : 0));
	endfunction
	task automatic name(input step_t s);
		logic was, posi;
		logic [31:0] v;
		v = 32'(s.len);
		was  = listed(pmode) || pdrv;
		posi = 1'b0;
		for (int i = 0; i < (s.sz == 2 ? 4 : 2); i++) begin
			logic [7:0] y;
			y = 8'(v >> (8 * ((s.sz == 2 ? 3 : 1) - i)));
			case (s.off + i)
				'h1EC, 'h1ED, 'h1EE, 'h1EF: begin padr[8 * ('h1EF - s.off - i) +: 8] = y; if (y != 0 && was && !(s.off == 'h1EC && 5'(v >> (s.sz == 2 ? 27 : 11)) == 5'b01000)) posi = 1'b1; end
				'h1F4: pmode[15:8] = y;
				'h1F5: begin pmode[7:0] = y; if (listed(pmode) || (was && sized0(pmode))) posi = 1'b1; end
				'h1DD: pdrv = y[0];
				'h1E6: pmod[15:8] = y;
				'h1E7: begin pmod[7:0] = y; if (was) posi = 1'b1; end
				default: ;
			endcase
		end
		coh = (listed(pmode) || pdrv) && (MAP ? padr[31:28] == 4'd1 : padr[31:24] == 8'h01) && (coh || posi);
	endtask
	task automatic model(input step_t s);
		logic [31:0] ad, v;
		int n;
		n  = s.sz == 0 ? 1 : s.sz == 1 ? 2 : 4;
		ad = a[s.a] + 32'(s.off);
		case (s.k)
			0: begin v = rd(ad, n); d[s.n] = n == 1 ? {d[s.n][31:8], v[7:0]} : n == 2 ? {d[s.n][31:16], v[15:0]} : v; end
			1: wr(ad, n, d[s.n]);
			2: d[s.n] += rd(ad, 4);
			3: d[s.n] = {{24{s.off[7]}}, 8'(s.off)};
			4: d[s.n] += d[s.m];
			5: for (int i = 0; i < 4; i++) wr(ad + 32'(4 * i), 4, d[s.n + i]);
			6: for (int i = 0; i < 4; i++) d[s.n + i] = rd(ad + 32'(4 * i), 4);
			12: begin v = rd(ad, n); d[s.n] = n == 1 ? {d[s.n][31:8], v[7:0]} : n == 2 ? {d[s.n][31:16], v[15:0]} : v; end
			8: for (int i = 0; i < s.len; i++) b[ph(a[s.d] + 32'(s.doff + i))] += b[ph(ad + 32'(i))] + 8'd1;
			default: ;
		endcase
	endtask
	task automatic encode(input step_t s);
		logic [2:0] n, mm, r; logic [1:0] z;
		n = 3'(s.n); mm = 3'(s.m); r = 3'(s.a); z = s.sz == 0 ? 2'b01 : s.sz == 1 ? 2'b11 : 2'b10;
		case (s.k)
			0: begin w16({2'b00, z, n, 3'b000, 3'b101, r}); w16(16'(s.off)); end
			1: begin w16({2'b00, z, r, 3'b101, 3'b000, n}); w16(16'(s.off)); end
			2: begin w16({4'hD, n, 3'b010, 3'b101, r}); w16(16'(s.off)); end
			3: w16({4'h7, n, 1'b0, 8'(s.off)});
			4: w16({4'hD, n, 6'b010000, mm});
			5: begin w16({13'b0100_1000_1110_1, r}); w16(16'hF << s.n); w16(16'(s.off)); end
			6: begin w16({13'b0100_1100_1110_1, r}); w16(16'hF << s.n); w16(16'(s.off)); end
			8: if (!MAP) begin
				w16(16'h23FC); w32(a[s.a] + 32'(s.off));  w32(32'h00DFF250);
				w16(16'h23FC); w32(a[s.d] + 32'(s.doff)); w32(32'h00DFF254);
				w16(16'h33FC); w16(16'(s.len));           w32(32'h00DFF25E);
			end
			else begin                       // the names are written in any order, or not at all if they are right (n_only: nothing but the start)
				logic [31:0] src, dst; int w, sel;
				src = a[s.a] + 32'(s.off); dst = a[s.d] + 32'(s.doff);
				w = $urandom_range(20); w = w == 20 ? 4 : w > 8 ? 3 : w % 3;        // a texture of 256, 512 or 1024, anything up to 8, or no size at all
				sel = $urandom_range(3) == 0 ? 1 : 0;
				if (reg_v == '1 && $urandom_range(1) == 0 && src - reg_q[4] == reg_q[0] && dst - reg_q[5] == reg_q[reg_q[3][0] ? 2 : 1]) n_only++;
				else begin
					logic [31:0] nw [6]; int o;
					nw[3] = {16'(w == 0 ? 8 : w == 1 ? 9 : w == 2 ? 10 : w == 4 ? 12 : $urandom_range(8, 5)), 16'(sel)};
					nw[4] = $urandom_range(3) == 0 ? 0 : $urandom_range(w == 1 ? 174000 : w == 2 ? 698000 : w == 0 ? 43000 : w == 4 ? 5000000 : 500);
					if (nw[4] != 0 && w inside {1, 2} && $urandom_range(1) == 0) nw[4] = w == 1 ? 174600 : 698900;     // the last bytes
					nw[5] = $urandom_range(1) == 0 ? 0 : $urandom_range(8000);
					nw[0] = src - nw[4]; nw[1] = dst - nw[5]; nw[2] = nw[1];
					if (sel == 0) nw[2] = $urandom_range(3) != 0 ? 0 : 32'h11000000; else nw[1] = 32'h40000000;
					o = $urandom_range(5);
					for (int i = 0; i < 6; i++) begin
						if (!reg_v[o] || reg_q[o] != nw[o] || $urandom_range(9) == 0) begin
							logic [31:0] ad;
							ad = 32'h00DFF000 | (o < 3 ? 'h250 + 4 * o : o == 3 ? 'h260 : 'h270 + 4 * (o - 4));
							if (o < 3 && $urandom_range(9) == 0) begin w16(16'h33FC); w16(nw[o][31:16]); w32(ad); w16(16'h33FC); w16(nw[o][15:0]); w32(ad + 2); end
							else begin w16(16'h23FC); w32(nw[o]); w32(ad); end
						end
						reg_q[o] = nw[o]; reg_v[o] = 1'b1;
						o = (o + 5) % 6 == 5 ? 5 : (o + 5) % 6;
					end
				end
				w16(16'h33FC); w16(16'(s.len)); w32(32'h00DFF25E);
			end
			9: begin w16(16'h3C39); w32(32'h00DFF264); w16(16'h66F8); end              // MOVE.W $DFF264,D6; BNE.S
			11: begin
				if (s.sz == 2) begin w16(16'h23FC); w32(32'(s.len)); end
				else if (s.off == 'h1EE && s.m == 1) begin w16(16'h2C3C); w32({16'h4000, 16'(s.len)}); w16(16'h33C6); end     // MOVE.W D6, whose upper half looks like the card
				else begin w16(16'h33FC); w16(16'(s.len)); end
				w32(32'h00DFF000 + 32'(s.off));
				if (s.off == 'h1DC) begin w16(16'h3C39); w32(32'h00DFF264); end     // (a driver's switch is seen when it has arrived)
			end
			12: begin w16({2'b00, z, n, 9'b000_111_001}); w32({12'd0, ph(a[s.a] + 32'(s.off))}); end
			10: begin w16({8'h7C, 1'b0, 7'(s.off)}); w16(16'h4E71); w16(16'h51CE); w16(16'hFFFC); end    // MOVEQ, NOP, DBRA D6
			default: case (s.m)
				0: w16(16'h4E71);
				1: w16({13'b1111_0100_0110_1, r});                  // CPUSHL DC,(An)
				2: w16(s.off < 20 ? 16'hF478 : 16'h4E71);           // CPUSHA DC
				3: if (cinv && s.off < 60) begin w16(16'hF473); w16(16'hF453); end else w16(s.off < 20 ? 16'hF498 : 16'h4E71);           // CINVA IC
				default: w16({13'b1111_0100_0111_0, r});            // CPUSHP DC,(An)
			endcase
		endcase
	endtask
	task automatic idle();
		foreach (own[i]) if (own[i] != 2'd3) own[i] = 2'd0;
	endtask
	// +big: 32 KB in each of two blocks changed, so two dirty lines in every set, then CPUSHA, a job that reads one of the blocks only (a push for the unit), CPUSHP; three rounds
	task automatic bigfill(input logic [31:0] base, input int st);
		w16(16'h207C); w32(base); w16(16'h3C3C); w16(16'(32768 / st - 1));      // MOVEA.L #,A0; MOVE.W #,D6
		w16(16'h2080); w16(16'hD081); w16(16'h41E8); w16(16'(st)); w16(16'h51CE); w16(16'hFFF6);      // MOVE.L D0,(A0); ADD.L D1,D0; LEA st(A0),A0; DBRA
	endtask
	task automatic bigmod(input logic [31:0] base, input int st);
		for (int i = 0; i < 32768 / st; i++) begin wr(base + 32'(i * st), 4, d[0]); d[0] += d[1]; end
	endtask
	task automatic bigprog();
		int top, o, st; o = 4 * $urandom_range(3); st = 16 << $urandom_range(2);
		top = pc;
		for (int k = 0; k < 4; k++) begin
			bigfill(32'h11450000 + o, st); bigfill(32'h11460000 + o, st);
			case (k)
				0: w16(16'hF478);
				1: begin
					w16(16'h23FC); w32(32'h11450000 | (seed[0] << 16)); w32(32'h00DFF250);
					w16(16'h23FC); w32(32'h11018000); w32(32'h00DFF254); w16(16'h23FC); w32(0); w32(32'h00DFF258); w16(16'h23FC); w32(32'h00080000); w32(32'h00DFF260);
					w16(16'h23FC); w32(0); w32(32'h00DFF270); w16(16'h23FC); w32(0); w32(32'h00DFF274);
					w16(16'h33FC); w16(16'd64); w32(32'h00DFF25E);
					w16(16'h3C39); w32(32'h00DFF264); w16(16'h66F8);
				end
				2: begin w16(16'h207C); w32(32'h11460000); for (int j = 0; j < 8; j++) begin w16(16'hF470); w16(16'h41E8); w16(16'h1000); end end
				default: w16(16'hF478);
			endcase
		end
		w16(16'h51CF); w16(16'(top - pc)); w16(16'h46FC); w16(16'h2700);
		w16(16'h48F9); w16(16'h003F); w32(32'h5000); w16(16'hF478); w16(16'h23FC); w32(32'h600DF00D); w32(32'h5E00); w16(16'hF478); w16(16'h60FE);
		foreach (m[i]) m[i] = b[i];
		foreach (sh[i]) sh[i] = b[i];
		repeat (3) for (int k = 0; k < 4; k++) begin
			bigmod(32'h11450000 + o, st); bigmod(32'h11460000 + o, st);
			if (k == 1) for (int i = 0; i < 64; i++) b[ph(32'h11018000 + i)] += b[ph((32'h11450000 | (seed[0] << 16)) + i)] + 8'd1;
		end
	endtask
	task automatic build();
		int top, near;
		logic quiet, qcard, nojob;               // nojob: a push can only be a name's; qcard: with a screen on, that shows the card's memory
		step_t s, lj; logic lj_v = 1'b0;
		quiet = SCREEN && seed % 5 == 0; qcard = quiet && seed % 10 == 0;
		nojob = SCREEN && seed % 5 < 2;
		void'($urandom(seed));
		p.delete();
		foreach (b[i]) b[i] = 8'($urandom);
		foreach (own[i]) own[i] = 2'd0;
		for (pc = 0; pc < 32'h400; ) w32(pc == 0 ? CB + 32'hE800 : pc == 4 ? 32'h400 : pc == 'h70 ? 32'h300 : 32'h380);
		pc = 32'h300;                                                       // level 4: ADDQ.L #1 to two counters, CPUSHA DC in some seeds, the request goes, RTE
		w16(16'h52B9); w32(CB + HC); w16(16'h52B9); w32(CB + HC2);
		w16(seed % 3 == 0 ? 16'hF478 : 16'h4E71);
		w16(16'h33FC); w16(16'd0); w32(32'h5F10); w16(16'h4E73);
		pc = 32'h380; w16(16'h60FE);
		pc = 32'h400;
		w16(16'h203C); w32((seed[1:0] != 2'd3 ? 32'h0000C020 : 32'h0000C000) | CB); w32(32'h4E7B0006);     // DTT0: copyback or write-through
		w16(16'h203C); w32(32'h80008000); w32(32'h4E7B0002);                                        // CACR
		wr(32'(HC), 4, 0); wr(32'(HC2), 4, 0);
		for (int i = 0; i < 4; i++) own[HC + i] = 2'd3;
		for (int i = 0; i < 6; i++) begin
			if (MAP) begin
				logic [31:0] o;
				o = seed[2] ? 32'((seed / 8 + i / 2 * 5) % 4 * 64) : 0;             // (A1 and A2 the same, and A3 and A4)
				a[i] = i == 0 ? 32'h11010000 : i == 1 ? 32'h1105FFC0 + o : i == 2 ? 32'h1145FFC0 + a[1] - 32'h1105FFC0 : i == 3 ? 32'h11090000 + o : i == 4 ? 32'h40090000 + a[3] - 32'h11090000 : 32'h110E0000 + o;
			end
			else a[i] = (i >= 4 ? 32'h40000000 : 32'h01000000) + 32'(HOT + i * 'h4000 + (i != 0 && seed[2] ? $urandom_range(3) * 64 : 0));
			w16(16'h207C | 16'(i << 9)); w32(a[i]);
		end
		for (int i = 0; i < 6; i++) begin d[i] = $urandom; w16(16'h203C | 16'(i << 9)); w32(d[i]); end
		if (MAP && nojob) for (int i = 0; i < 3; i++) begin w16(16'h23FC); w32(0); w32(32'h00DFF250 + 4 * i); end      // (the unit's names outlive a reset, and are marked again with a picture's)
		w16(16'h7E02); w16(16'h46FC); w16(16'h2000);                         // D7: rounds; SR
		top = pc;
		if (big) begin bigprog(); return; end
		near = $urandom_range(5);
		if (SCREEN) for (int i = 0; i < (MAP ? 4 : 3); i++) begin            // every round begins with nothing on
			s = '{k: 11, sz: i == 0 ? 2 : 1, n: 0, m: 0, a: 0, off: i == 0 ? 'h1EC : i == 1 ? 'h1F4 : i == 2 ? 'h1DC : 'h1E6, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
		end
		reg_v = '0; pmod = '0;
		pmode = '0; padr = '0; pdrv = 1'b0; coh = 1'b0;
		// +unsafe (MAP=1): a push behind such a drop writes nothing at all, and nothing at the address of the last fill, which is the tag that the drop leaves (mutant 77)
		if (unsafe) begin
			for (int i = 0; i < 32; i++) begin w16(16'h23FC); w32($urandom); w32(GONE + 32'(i * 64)); end
			for (int i = 32; i < 40; i++) begin w16(16'h2C39); w32(GONE + 32'h4000 + 32'(i * 64)); end         // MOVE.L (..).L,D6
			w16(16'h33FC); w16(16'd1); w32(32'h5F20);
			s = '{k: 10, sz: 0, n: 0, m: 0, a: 1, off: 127, d: 0, doff: 0, len: 0}; repeat (3) encode(s);
			w16(16'hF478);
		end
		// first of all, in every seed: a line of the card and a copyback line are read, the unit changes them, they are read again
		if (!nojob) for (int i = 0; i < 2; i++) begin
			s = '{k: 0, sz: 2, n: i, m: 0, a: i == 0 ? 4 : 1, off: 64, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s.k = 8; s.d = s.a; s.doff = 60; s.a = SRC; s.len = 12; p.push_back(s); encode(s);
			s.k = 9; p.push_back(s); encode(s);
			s.k = 0; s.a = s.d; p.push_back(s); encode(s);
		end
		// then the unit writes into a line that is being filled, or into one that is there while another is filled, in each clock of the fill sooner or later:
		// CPUSHL, a job, 0 to 15 NOPs, a load into D6, poll, load
		if (!nojob) for (int i = 0; i < 16; i++) begin
			int t, f;
			t = i[0] ? 4 : 1; f = i[1] ? 0 : t;
			s = '{k: 7, sz: 2, n: 0, m: 1, a: f, off: 0, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s = '{k: 0, sz: 2, n: 5, m: 0, a: t, off: 8, d: 0, doff: 0, len: 0}; if (f != t) begin p.push_back(s); encode(s); end
			s = '{k: 8, sz: 2, n: 0, m: 0, a: SRC, off: 64, d: t, doff: 8, len: 7}; p.push_back(s); encode(s);
			s.k = 7; repeat ($urandom_range(15)) begin p.push_back(s); encode(s); end
			s = '{k: 0, sz: 2, n: 6, m: 0, a: f, off: 8, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s.k = 9; p.push_back(s); encode(s);
			s.k = 0; s.n = i % 6; s.a = t; p.push_back(s); encode(s);
		end
		// +drops: a line is read, another one of its set is dirty, a job writes into the first, and its page or the whole cache is pushed meanwhile
		if (drops && !nojob) for (int i = 0; i < 24; i++) begin
			int o, o2;
			o = MAP ? 8 : 72;                                // (behind the first set of a page)
			o2 = MAP ? int'((a[1] + 32'(o) - a[5]) & 32'h3FFF) : o;     // (the same set, in a block that the unit does not write: it stays dirty)
			s = '{k: 0, sz: 2, n: 5, m: 0, a: 1, off: o, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s = '{k: 8, sz: 2, n: 0, m: 0, a: 0, off: 64, d: 1, doff: o, len: 6}; p.push_back(s); encode(s);
			s = '{k: 1, sz: 2, n: i % 6, m: 0, a: MAP ? 5 : 2, off: o2 + 16 * (i % 3), d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s = '{k: 7, sz: 2, n: 0, m: i[0] ? 2 : 4, a: 1, off: 0, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s.k = 9; p.push_back(s); encode(s);
			s = '{k: 0, sz: 2, n: i % 6, m: 0, a: 1, off: o, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
		end
		// a job that begins after 2**EXT_IDLE clocks; bytes are stored beside its own just before
		if (!nojob) begin
		s = '{k: 8, sz: 2, n: 0, m: 0, a: SRC, off: 64, d: 1, doff: 8, len: 5}; p.push_back(s); encode(s);
		s = '{k: 10, sz: 0, n: 0, m: 0, a: 1, off: 127, d: 0, doff: 0, len: 0}; repeat (2) begin p.push_back(s); encode(s); end
		s.k = 1; s.off = 14; p.push_back(s); encode(s); s.n = 1; s.off = 20; p.push_back(s); encode(s);
		s.k = 9; p.push_back(s); encode(s);
		s.k = 0; s.sz = 2; s.off = 8; p.push_back(s); encode(s);
		end
		// the address while nothing is on (no name), a driver's screen opens, then the low word alone: a name
		if (SCREEN && !quiet) begin
			s = '{k: 10, sz: 0, n: 0, m: 0, a: 1, off: 127, d: 0, doff: 0, len: 0}; repeat (2) begin p.push_back(s); encode(s); end
			s = '{k: 1, sz: 2, n: 3, m: 0, a: 1, off: 72, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s = '{k: 11, sz: 2, n: 0, m: 0, a: 0, off: 'h1EC, d: 0, doff: 0, len: MAP ? {a[1][31:16], 16'd0} : 32'h01000000}; p.push_back(s); encode(s); name(s);
			s.sz = 1; s.off = 'h1DC; s.len = 1; p.push_back(s); encode(s); name(s);
			s.off = 'h1EE; s.m = 1; s.len = 'h100;
			if (MAP) begin s.off = 'h1EC; s.m = 0; s.sz = 2; s.len = {a[1][31:16], 16'h0100}; end            // (the Copper may have moved the upper half; t_map has the low word alone)
			else if (seed[0]) begin s.sz = 2; s.len = 32'h01004000; end              // $1EE and $1F0: the second word lies where a top byte would
			p.push_back(s); encode(s); name(s);
			s = '{k: 12, sz: 2, n: 4, m: 0, a: 1, off: 72, d: 0, doff: 0, len: 0}; p.push_back(s); encode(s);
			s.k = 1; s.off = 76; p.push_back(s); encode(s);
			for (int i = 72; i < 80; i++) own[AW'(a[1] + 32'(i))] = 2'd3;           // nobody else writes there: what was seen is compared at the end
		end
		repeat (300) begin
			int x, n, lim;
			x = $urandom_range(99);
			s.k = x < 38 ? 0 : x < 58 ? 1 : x < 64 ? 2 : x < 69 ? 3 : x < 74 ? 4 : x < 77 ? 5 : x < 80 ? 6 : x < 85 ? 7 : x < 94 ? 8 : x < 98 ? 9 : 10;
			s.sz = $urandom_range(2); s.n = $urandom_range(s.k == 5 || s.k == 6 ? 2 : 5); s.m = $urandom_range(s.k == 7 ? 4 : 5);
			if ($urandom_range(4) == 0) near = $urandom_range(5);           // (a few accesses to one line, then to another)
			s.a = near; s.off = $urandom_range(s.k == 3 ? 255 : 111);
			if (s.k < 3 && $urandom_range(1) == 0) s.off &= ~3;
			if (nojob && (s.k == 8 || s.k == 9)) begin if (quiet || $urandom_range(3) != 0) continue; s.k = 10; s.a = 1; s.off = 127; end
			if (SCREEN) begin
				if ($urandom_range(7) == 0 && !(MAP && coh && $urandom_range(2) != 0)) begin
					int v;
					s.k = 11; s.sz = 1; v = $urandom_range(quiet ? 4 : 11);
					case (v)
						0: begin s.off = 'h1F4; s.len = 0; end
						1: begin s.off = 'h1F4; do s.len = $urandom_range(3) == 0 ? 16'hFFFF : $urandom_range(16'h1FFF); while (listed(16'(s.len)) || (qcard && !MAP && sized0(16'(s.len)))); end
						2: begin s.off = 'h1EC; s.sz = 2; s.len = qcard ? 32'h40000000 | $urandom_range(28'h7FFFFFF) : 0; end
						3: begin s.off = 'h1F2; s.sz = 2; s.len = $urandom_range(65535) << 16; end                  // $1F4: 0
						4: begin s.off = 'h1EC + 2 * $urandom_range(1); s.sz = $urandom_range(2, 1); s.len = quiet ? 32'h01000000 >> (s.sz == 1 ? 16 : 0) : 0; if (s.off == 'h1EE) s.sz = 1; if (qcard) begin s.off = 'h1DC; s.sz = 1; s.len = 1; end end   // (quiet: nothing is on)
						5, 6: begin s.off = 'h1F4; s.len = $urandom_range(21) << 8 | $urandom_range(6, 1); end
						7: begin s.off = 'h1F2 + 2 * $urandom_range(1); s.sz = 2; s.len = 32'h0B0E_0B0E; end
						8, 9: begin s.off = 'h1EC; s.sz = 2; s.len = ($urandom_range(3) != 0 ? 32'h01000000 : 32'h40000000) | $urandom_range(24'hFFFFFF); end
						10: begin s.off = 'h1EC + 2 * $urandom_range(1); s.len = 'h100; end
						11: begin s.off = 'h1DC; s.len = $urandom_range(1); end
					endcase
					if (MAP) case (v)
						2: if (qcard) s.len = 32'h40000000 | $urandom_range(26'h3FFFFFF);      // (not past the end of the card)
						4: if (quiet && !qcard) s.len = 32'h11000000 >> (s.sz == 1 ? 16 : 0);
						8, 9: if ($urandom_range(3) != 0) s.len = (a[near] & 32'hFFFF0000) - ($urandom_range(2) << 16) + $urandom_range(65535);
						6: if (listed(pmode)) s.len = 32'(pmode);                  // the same mode with every picture
						10: begin s.off = 'h1E6; s.len = $urandom_range(5) == 0 ? 'hFF00 : $urandom_range(2); end
						default: ;
					endcase
					if (MAP && qcard && $urandom_range(2) == 0) begin s.off = 'h1F4; s.sz = 1; s.len = $urandom_range(21) << 8 | $urandom_range(6, 1); end      // no push for a picture in the card
					p.push_back(s); encode(s); name(s);
					continue;
				end
				if (coh && $urandom_range(MAP ? 1 : 3) == 0) begin
					s.k = 12; s.a = $urandom_range(3); s.n = $urandom_range(5); s.off = $urandom_range(111) & ~3;
					if (MAP) begin s.a = $urandom_range(5); for (int i = 0; i < 6 && !seen(a[s.a] + 32'(s.off)); i++) s.a = (s.a + 1) % 6; end
					if (most(a[s.a] + 32'(s.off), 4) >= 2 || !seen(a[s.a] + 32'(s.off)) || !seen(a[s.a] + 32'(s.off + 3))) continue;
					n_look++;
					p.push_back(s); encode(s);
					continue;
				end
			end
			n = s.k == 5 || s.k == 6 ? 16 : s.k == 2 || s.sz == 2 ? 4 : s.sz + 1;
			lim = most(a[s.a] + 32'(s.off), n);
			case (s.k)
				0: if (lim >= 2) s.n = 6;                                    // a target: into D6
				2: if (lim >= 2) s.n = 6;
				1, 5: if (lim != 0) continue;
				6: if (lim >= 2) continue;
				8: begin
					s.d = $urandom_range(5);
					if (MAP) begin int x; x = $urandom_range(2); case (x) 0: begin s.a = 0; s.d = 1; end 1: begin s.a = 1; s.d = 4; end default: begin s.a = $urandom_range(1) * 4; s.d = 4 - s.a; end endcase if ($urandom_range(3) == 0) begin s.m = s.a; s.a = s.d; s.d = s.m; end end
					s.len = $urandom_range(3) == 0 ? $urandom_range(120, 1) : $urandom_range(20, 1);
					s.doff = $urandom_range(128 - s.len); s.off = $urandom_range(128 - s.len);
					if (MAP && lj_v && $urandom_range(1) == 0) begin int l; l = s.len; s = lj; if (l < s.len) s.len = l; end      // the same registers once more
					lj = s;
					if (s.d == s.a || most(a[s.a] + 32'(s.off), s.len) == 3 || most(a[s.d] + 32'(s.doff), s.len) == 3) continue;
					lj_v = 1'b1;
					for (int i = 0; i < s.len; i++) begin
						if (own[ph(a[s.a] + 32'(s.off + i))] == 2'd0) own[ph(a[s.a] + 32'(s.off + i))] = 2'd1;
						own[ph(a[s.d] + 32'(s.doff + i))] = 2'd2;
					end
				end
				9: idle();
				10: s.off = $urandom_range(127);
				default: ;
			endcase
			p.push_back(s);
			encode(s);
		end
		s.k = 9; idle(); p.push_back(s); encode(s);
		w16(16'h51CF); w16(16'(top - pc));                                 // DBRA D7
		w16(16'h46FC); w16(16'h2700);
		w16(16'h48F9); w16(16'h003F); w32(32'h5000);                       // MOVEM.L D0-D5,$5000.L
		w16(16'hF478);
		w16(16'h23FC); w32(32'h600DF00D); w32(32'h5E00); w16(16'hF478); w16(16'h60FE);
		if (pc > 32'h4F00) begin $display("FAIL extw: the program is too long"); $finish; end
		foreach (m[i]) m[i] = b[i];
		if (SOUND) foreach (sh[i]) sh[i] = b[i];
		repeat (3) foreach (p[i]) model(p[i]);
	endtask
	task automatic fail(input string s);
		errors++; if (errors < 10) $display("FAIL extw seed %0d clock %0d: %s", seed, now, s);
	endtask
	int stopat, t0;
	initial begin
		if (!$value$plusargs("seeds=%d", seeds)) seeds = 20;
		if (!$value$plusargs("first=%d", first)) first = 1; if (!$value$plusargs("gap=%d", gap)) gap = -1; if (!$value$plusargs("lim=%d", lim)) lim = 10000000; if (!$value$plusargs("rstq=%d", rstq)) rstq = 0; cinv = $test$plusargs("cinv") != 0; big = $test$plusargs("big") != 0;
		nofence = $test$plusargs("nofence") != 0; close = $test$plusargs("close") != 0; drops = $test$plusargs("drops") != 0; unsafe = $test$plusargs("unsafe") != 0;
		for (seed = first; seed < first + seeds && errors == 0; seed++) begin
			rst_n = 1'b0;
			repeat (4) @(posedge clk);
			#1 build();
			q.delete(); run = 1'b0; jgap = 0; aim = 0; pv = 1'b0; irq = 1'b0; irqs = 0;
			jq = seed % 3 == 0 ? 100 : seed % 3 == 1 ? 2 : 8;
			mp.wait_rand = seed[1]; mp.wait_n = seed % 3; mp.slowack = seed % 5 == 1 ? 12 : seed % 5 == 2 ? 28 : 0; mp.wrack = seed % 5 == 2 ? 7 : -1; mp.noburst = seed % 7 == 3;
			ent0 = n_ent;
			#1 rst_n = 1'b1; now = 0; stopat = 2000 + $urandom_range(60000);
			// (seed 507 needs 5,000,000 clocks: slow memory, a CPUSHA in the handler that takes longer than 2**EXT_IDLE, an interrupt every 2,450 clocks)
			while ({m['h5E00], m['h5E01], m['h5E02], m['h5E03]} != 32'h600DF00D && now < lim && !halted && errors == 0 && !(rstq != 0 && now > stopat)) @(posedge clk);
			if (rstq != 0 && errors == 0) begin rq = 1'b1; t0 = now; while ((!ra_ || lq_busy) && errors == 0) begin @(posedge clk); if (now - t0 > 3000000) fail("no rst_ack"); end #1; rst_n = 1'b0; rq = 1'b0; n_rq++; repeat (100) @(posedge clk); #1;
				for (int i = 'h50000; i < 'hB0000; i++) if ((i < 'h80000 || i >= 'hA0000) && m[i] != sh[i]) fail($sformatf("reset: memory at %05x is %02x, stored was %02x", i, m[i], sh[i])); continue; end
			repeat (300) @(posedge clk);
			#1;
			if (now >= lim || halted) fail(halted ? "halted" : "the program does not end");
			for (int i = 0; i < 6; i++) if ({m['h5000 + 4*i], m['h5001 + 4*i], m['h5002 + 4*i], m['h5003 + 4*i]} != d[i])
				fail($sformatf("D%0d is %08x, not %08x", i, {m['h5000 + 4*i], m['h5001 + 4*i], m['h5002 + 4*i], m['h5003 + 4*i]}, d[i]));
			wr(32'(HC), 4, 32'(irqs)); wr(32'(HC2), 4, 32'(irqs));
			for (int i = 'hF0C0; i < (1 << AW); i++) if (m[i] != b[i] && !(unsafe && i >= int'(ph(GONE)) && i < int'(ph(GONE)) + 32 * 64)) fail($sformatf("memory at %05x is %02x, not %02x", i, m[i], b[i]));
			n_irq += irqs;
			if (SCREEN && seed % 5 == 0) begin n_quiet++; if (n_ent != ent0) fail($sformatf("%0d pushes, and nothing was named", n_ent - ent0)); end
		end
		errors += mp.bad;
		$display("%0d jobs, %0d lines; %0d pushes at the unit's first use, %0d ended by an interrupt (%0d interrupts); %0d lines dropped, %0d fills not kept, %0d drops waited, %0d in the clock behind a fill; %0d polls; a job waited %0d clocks at most for the posted store",
			n_job, n_ln, n_ent, n_cut, n_irq, n_drop, n_kill, n_blk, n_edge, n_poll, fw_max);
		$display("crit: %0d resets asked, %0d answers in them, %0d answers in a CINV; %0d ways parted, %0d in a push", n_rq, n_rqa, n_cinv, n_scut, n_sps);
		if (!big && rstq == 0 && gap < 0 && seeds >= (SCREEN ? 40 : 20) && (n_ent < 100 || n_cut < 10 || n_irq < 200 || n_drop < 1000 || n_kill < 5 || n_blk < 1 || n_edge < 1 || fw_max == 0)) fail("too little has happened");
		if (SCREEN) $display("screen: %0d stores looked at, %0d of them during a fill, %0d pushes; %0d looks at memory (3 rounds), %0d changes by the Copper, %0d seeds without a name", n_name, n_fil, n_nent, n_look, n_cop, n_quiet);
		if (SCREEN && seeds >= 20 && (n_nent < 20 || n_fil < 10 || n_look < 100 || n_cop < 100)) fail("too little has happened with the screen");
		if (drops) $display("drops: %0d jobs aimed at a push, %0d dropped a line while the push of its page looked at the set, %0d beside a dirty line of a CPUSHA", n_aim, n_hit, n_hita);
		if (drops && !SCREEN && seeds >= 20 && n_hit < 5) fail("too few drops in a push");
		if (MAP) $display("map: %0d stores stayed in the cache while the unit was in use, %0d into fast RAM went through; %0d jobs of the program (3 rounds) wrote the start only; %0d pushes for everything; %0d for a Copper", n_loc, n_wt, n_only, n_all, n_asy);
		if (!big && rstq == 0 && gap < 0 && MAP && seeds >= 40 && (n_loc < 1000 || n_only < seeds || (SCREEN && n_asy < 10))) fail("too little has happened with the map");
		if (SOUND) $display("sound: %0d blocks read, %0d bytes newer than the question; answers: %0d clocks at most, %0d in a push (%0d between two ways of a set), %0d while the CPU was held, %0d in front of stores", n_snd, n_sdir, swmax, n_sps, n_scut, n_sbus, n_ovt);
		if (!big && rstq == 0 && gap < 0 && SOUND && seeds >= 100 && (n_sps < 100 || n_scut < 10 || n_sbus < 100 || n_ovt < 20)) fail("too little has happened with the sound");
		if (errors == 0) $display("PASS extw seeds %0d to %0d", first, first + seeds - 1); else $display("FAIL extw: %0d errors", errors);
		$finish;
	end
endmodule
`default_nettype wire
