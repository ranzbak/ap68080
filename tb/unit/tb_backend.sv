// SPDX-License-Identifier: GPL-2.0-or-later
// The back end against tb/unit/backend_model.py: +seeds=<n> programs from +first=<n> (0: the directed one).
// Checked: every commit (register, value, address update, flags, store address and data, PC), every redirect, the clocks
// the directed program asks for, memory at the end, how often each noncachable byte was read (once too often is a
// device read twice or on a wrong path), instruction lines filled beside it all.  Cache modes: seed 0 write-through; else each
// access has a mode of its own: copyback in 3 of 4, and with every fourth seed the cachable region is noncachable in 1 of 16.
// +events=<m>, or -1 for seed % 32: 1 stores into code, 2 forbidden accesses, 4 interrupts (level 7), 8 trace of every instruction, 16 jumps to odd addresses.  The bench is
// the front end then: a routine is one jump to the PC that the core gave, and the program goes on there, also between the uops of a
// group.  Checked: that PC, the flags, the address in the frame, and that nothing commits twice or never.
// +flat, PIPES=1: the programs of PIPES=2, each group as two.  Every branch must reach the fetch unit once, with its direction.
`default_nettype none
module tb_backend
	import ap68080_pkg::*;
#(
	parameter int PIPES = 1,
	parameter int DC_KB = 64
);
	localparam int NG = 1 << 17;
	localparam int AW = 20;
	logic clk = 1'b0, rst = 1'b1;
	always #5 clk = !clk;

	//---------------------------------------------------------------- the program
	typedef struct packed { logic we; logic [4:0] r; logic [31:0] v; logic uwe; logic [4:0] ur; logic [31:0] uv; logic [4:0] ccr;
		logic st; logic [31:0] sa; logic [1:0] ss; logic [31:0] sd; logic taken; logic [31:0] ea; } exp_t;
	typedef struct packed { logic wrong; logic [1:0] n, nc; logic red; logic [31:0] tgt; logic [7:0] dt; } ghd_t;
	ghd_t hd [NG];
	uop_t [1:0] gu [NG];
	exp_t [1:0] ge [NG];
	int ng, nright;
	logic [31:0] emem [1 << (AW - 2)];
	int nc_exp [1 << (AW - 1)], nc_got [1 << (AW - 1)];      // reads per byte of the noncachable region

	function automatic logic [31:0] init_long(input int i);
		logic [31:0] a;
		a = 32'(i) << 2;
		return (a * 32'h9E3779B1) ^ (a >> 3);
	endfunction

	task automatic load_program(input int seed);
		int f, r;
		string name, s;
		logic [31:0] v [58];
		name = $sformatf("%s.%0d.txt", path, seed);
		r = $system($sformatf("python3 tb/unit/backend_model.py %0d %0d %s%s%s", seed, flat ? 2 : PIPES, name, flat ? " flat" : "", events[4] ? " odd" : ""));
		if (r != 0) begin $display("FAIL backend: the model failed on seed %0d", seed); $finish; end
		f = $fopen(name, "r");
		ng = 0; nright = 0;
		for (int i = 0; i < (1 << (AW - 1)); i++) begin nc_exp[i] = 0; nc_got[i] = 0; end
		for (int i = 0; i < (1 << (AW - 2)); i++) begin emem[i] = init_long(i); mp.mem[i] = init_long(i); end
		while ($fscanf(f, "%s", s) == 1) begin
			if (s == "M") begin void'($fscanf(f, "%h %h", v[0], v[1])); emem[v[0][AW-1:2]] = v[1]; end
			else if (s == "N") begin void'($fscanf(f, "%h %h", v[0], v[1])); nc_exp[v[0][AW-2:0]] = int'(v[1]); end
			else begin
				for (int i = 0; i < 6; i++) void'($fscanf(f, "%h", v[i]));
				hd[ng] = '{wrong: v[0][0], n: v[1][1:0], nc: v[2][1:0], red: v[3][0], tgt: v[4], dt: v[5][7:0]};
				if (!v[0][0]) nright++;
				gu[ng] = '0; ge[ng] = '0;
				for (int p = 0; p < int'(hd[ng].n); p++) begin
					uop_t u;
					u = '0;
					for (int i = 0; i < 58; i++) void'($fscanf(f, "%h", v[i]));
					u.u.first = 1'b1; u.u.last = 1'b1;
					{u.u.pc, u.u.ilen, u.u.op, u.u.sz, u.u.cond, u.u.ccr_we} = {v[0], v[1][3:0], v[2][6:0], v[3][1:0], v[4][3:0], v[5][4:0]};
					{u.u.a_src, u.u.a_reg, u.u.a_sxw, u.u.b_src, u.u.b_reg} = {v[6][1:0], v[7][4:0], v[8][0], v[9][1:0], v[10][4:0]};
					{u.u.imm, u.u.imm_b, u.u.ag, u.u.base_v, u.u.base} = {v[11], v[12][16:0], v[13][0], v[14][0], v[15][4:0]};
					{u.u.idx_v, u.u.idx, u.u.idx_l, u.u.scale, u.u.disp} = {v[16][0], v[17][4:0], v[18][0], v[19][1:0], v[20]};
					{u.u.pinc, u.u.upd_v, u.u.upd_reg, u.u.upd_amt} = {v[21][0], v[22][0], v[23][4:0], v[24][7:0]};
					{u.u.mem, u.u.msz, u.u.d_v, u.u.d_reg, u.u.br} = {v[25][1:0], v[26][1:0], v[27][0], v[28][4:0], v[29][2:0]};
					{u.u.target, u.u.pred, u.u.b_upd, u.u.a_upd, u.opw} = {v[30], v[31][0], v[32][0], v[33][0], v[34][15:0]};
					{u.un, u.n, u.late, u.frd, u.wa, u.wb, u.wd, u.wst} = {v[35][2:0], v[36][2:0], v[37][0], v[38][1:0], v[39][5], 1'b0, v[39][4:0], v[40][5], 1'b0, v[40][4:0], v[41][5], 1'b0, v[41][4:0], v[42][0]};
					u.slot = p[0]; u.swp = v[43][0]; u.aq = v[57][0];
					u.bs = '{v: u.u.br != 3'd0, kind: BR_COND, pred: u.u.pred, known: 1'b0, way: '0, wrong: 1'b0, last: u.u.pc[31:1] + 31'(u.u.ilen) - 31'd1, target: u.u.target[31:1], jc: JC_PC};
					gu[ng][p] = u;
					ge[ng][p] = {v[44][0], v[45][4:0], v[46], v[47][0], v[48][4:0], v[49], v[50][4:0], v[51][0], v[52], v[53][1:0], v[54], v[55][0], v[56]};
				end
				ng++;
				if (ng == NG) begin $display("FAIL backend: program too long"); $finish; end
			end
		end
		$fclose(f);
	endtask

	//---------------------------------------------------------------- the design
	logic [PIPES-1:0] in_v;
	uop_t [PIPES-1:0] in_uop;
	logic in_rdy, redir, cach, dc_de, dc_cb, dc_mnt, dc_wp, st_hit, xi_v, xi_busy, jump, hold, x_v;
	logic [9:0]  x_rt;
	logic [31:0] x_pc;
	logic [2:0]  ipl_n;
	bres_t       res;
	int          events, evm, epoch;
	bit          flat;
	int cur;
	logic [31:0] target, dc_addr;
	logic w_we; logic [4:0] w_wa; logic [63:0] w_wd; logic [2:0][4:0] w_ra; logic [2:0][63:0] w_rd;
	logic fill_req, fill_cach, fill_v, fill_last, fill_keep;
	logic [31:4] fill_addr;
	logic [31:0] fill_data;
	logic [3:0] mem_blk;
	logic mem_req, mem_write, mem_instr, mem_line, mem_cach, mem_ack, mem_burst, mem_berr, mem_lreq, mem_wv, mem_lroom, mem_lno, lq_busy;
	logic [1:0] mem_size;
	logic [31:0] mem_addr, mem_wdata, mem_rdata;
	logic [2:0] mem_fc;
	commit_t [1:0] cmt;
	ap68080_backend #(.PIPES(PIPES), .DC_KB(DC_KB)) dut (.dc_cach(cach), .dc_blk(1'b1), .in_room(), .empty(), .smode(), .master(), .cacr(), .vbr(), .tt(), .dc_su(),
		.inv_v(), .inv_all(), .inv_addr(), .inv_rdy(1'b1), .inv_done(1'b1), .fill_dc(1'b1), .st_ln(), .st_new(1'b0), .xi_ln(), .refetch(1'b0), .rst_req(1'b0), .rst_ack(), .ext_stb(1'b0), .ext_ln('0), .ext_busy(1'b0), .ext_scr(1'b0), .ext_wtb('0), .ext_card(1'b0), .scr_n(7'd0), .scr_all(1'b0), .snd_req(1'b0), .snd_ln(26'd0), .snd_ok(), .ipl_v20(1'b0), .dc_wt(), .halted(), .dbg_pc(),
		.ix_v(), .ix(), .nresetout(), .fill_bad(), .fe_v(1'b0), .fe_pc('0), .fe_fa('0), .*);
	always_ff @(posedge clk) begin
		cach  <= dc_mnt || (!dc_addr[AW-1] && !(cur % 4 == 3 && $urandom % 16 == 0));
		dc_cb <= cur != 0 && $urandom % 4 != 0;
		if (rst || cur == 0) dc_de <= 1'b1;
		else if ($urandom % 256 == 0) dc_de <= !dc_de;      // it may change at any time here: a miss fills a line or does not
		// events.  An address stays forbidden until the program goes on behind the exception, as with a real DTT
		dc_wp   <= !boot && events[1] && !dc_addr[AW-1] && !dc_mnt && ((dc_addr >> 3) * 32'h9E3779B1 + 32'(epoch) * 32'h61C88647) >> 29 == 0;
		st_hit  <= !boot && events[0] && $urandom % 8 == 0;
		xi_busy <= !rst && (xi_v || (xi_busy && $urandom % 8 != 0));
		if (rst || dut.wb.take_irq) ipl_n <= 3'b111;
		else if (!boot && events[2] && $urandom % 128 == 0) ipl_n <= 3'b000;
	end

	logic snoop_stb, xfer_v, xfer_rd, ev, ev_rd, ev_err;
	logic [31:0] snoop_addr, xfer_addr, ev_addr, ev_data;
	logic [2:0] xfer_fc, ev_fc;
	logic [3:0] ev_be;
	mem_port_model #(.AW(AW)) mp (.nreset(!rst), .hold(1'b0), .tea_req(1'b0), .ltea_req(1'b0), .ext_rdata(32'd0), .*);

	//---------------------------------------------------------------- driver: what the front end would offer
	int gi, gap;                       // group offered; chance of an idle clock in 16
	logic gh, ch;                      // ... only its second uop, for the first has committed; the next commit is that
	logic rtv, rtr, rtj;               // a routine is to be offered: one jump, to T9, or to rtpc: x_pc (rtr = 0: nothing was to do), or behind an odd jump
	logic [31:0] rtpc;
	logic boot;                        // with events: the first routine, the reset's; until it ends the core takes every uop for a part of it
	logic idle, wait_red;              // the last right group mispredicts: only its wrong path is offered now
	int   errors = 0, cuts = 0;
	int   now = 0, last_c, ci, redirs, fills, ucount, slowc, clocks;
	bit   verbose, more;
	logic running = 1'b0;
	string path;
	logic [31:0] rq [$];               // redirects: the port may be behind them (rtl/ap68080_cmtq.sv)
	function automatic uop_t left(input logic [4:0] r);     // what is left in a slot without a uop: all that it could wait for or change
		left = '0; left.u.a_src = ap68040_pkg::OS_REG; left.u.a_reg = r; left.u.b_src = ap68040_pkg::OS_REG; left.u.b_reg = r; left.u.d_v = 1'b1; left.u.d_reg = r; left.u.ccr_we = 5'h1F;
		left.u.ag = 1'b1; left.u.upd_v = 1'b1; left.u.upd_reg = r; left.u.base_v = 1'b1; left.u.base = r; left.u.mem = 2'd2; left.u.br = ap68040_pkg::BR_IMM; left.frd = 2'b11; left.aq = 1'b1; left.slot = 1'b1;
	endfunction
	always_comb begin
		in_v = '0; in_uop = '0;
		more = running && gi < ng && !idle && (!wait_red || hd[gi].wrong);
		if (hold || boot) more = 1'b0;
		for (int p = 0; p < PIPES; p++) begin
			in_v[p]   = more && p < int'(hd[gi].n) - int'(gh);
			in_uop[p] = gu[gi][gh ? 1 : p];
			if (gh) in_uop[p].aq = 1'b0;     // (alone it is an ADD)
			if (p > 0 && !in_v[p] && gi > 0) in_uop[p] = left(gu[gi - 1][0].u.d_reg);
		end
		if (rtv) begin
			in_v[0] = 1'b1;
			in_uop[0] = '0; in_uop[0].u.last = 1'b1; in_uop[0].u.br = 3'd4; in_uop[0].u.a_reg = 5'd27; in_uop[0].u.a_src = {1'b0, rtj}; in_uop[0].u.imm = rtpc;
		end
	end
	task automatic fail(input string s);
		errors <= errors + 1;
		if (errors < 10) $display("FAIL backend: seed %0d group %0d clock %0d: %s", cur, ci, now, s);
	endtask
	always_ff @(posedge clk) if (!rst && running) begin
		idle <= int'($urandom % 16) < gap;
		if (in_v[0] && in_rdy && rtv) rtv <= 1'b0;
		else if (in_v[0] && in_rdy) begin
			gi <= gi + 1; gh <= 1'b0;
			if (hd[gi].red) wait_red <= 1'b1;
		end
		if (x_v) begin rtv <= 1'b1; rtr <= x_rt != ap68040_upkg::UA_EXC_RESUME; rtj <= x_rt == ap68040_upkg::UA_EXC_RESUME || dut.wb.f_vec == 8'd3; rtpc <= x_rt == ap68040_upkg::UA_EXC_RESUME ? x_pc : npc(); end
		if (redir && (hold || boot || !jump)) begin                  // to the state machine; or from a routine back to the program
			gi <= ci; gh <= ch; wait_red <= 1'b0; att <= !jump; boot <= 1'b0;
			if (events == 0) fail("an exception");
			if (jump) begin
				epoch <= epoch + 1;
				if (target != npc()) fail($sformatf("the program goes on at %08x, not %08x", target, npc()));
			end
		end
		else if (redir) begin
			int j;
			j = gi;
			while (j < ng && hd[j].wrong) j++;
			gi <= j; gh <= 1'b0;
			wait_red <= 1'b0;
			redirs <= redirs + 1;
			if (!wait_red) fail("redirect without a wrong prediction");
		end
	end

	//---------------------------------------------------------------- commits
	logic att;                         // the state machine has taken over
	int   nback;                       // `epoch` of the last commit
	logic need;                        // a group has been cut: the state machine must take over before the next commit
	function automatic int skip(input int k);
		skip = k;
		while (skip < ng && hd[skip].wrong) skip++;
	endfunction
	function automatic logic [31:0] npc();     // of the uop that commits next
		int k;
		k = skip(ci);
		npc = k < ng ? gu[k][ch].u.pc : pc_end;
	endfunction
	logic [31:0] tr [16], last_pc, pc_end;
	logic [4:0]  last_ccr;
	int nev [5];
	always_ff @(posedge clk) begin
		if (dut.wb.t_we) tr[4'(dut.wb.t_reg - 5'd18)] <= dut.wb.t_val;
		if (!rst && running && x_v && x_rt == ap68040_upkg::UA_EXC_RESUME) nev[0] <= nev[0] + 1;
		if (!rst && running && redir && hold && rtr) begin           // the end of an exception's routine: what its frame had
			int k;
			k = skip(ci);
			if (tr[9] != (tr[12][11:0] == 12'h00C ? last_pc : npc())) fail($sformatf("PC %08x in the frame, not %08x", tr[9], npc()));
			if (tr[10][4:0] != last_ccr) fail($sformatf("CCR %b in the frame, not %b", tr[10][4:0], last_ccr));
			case (tr[12][11:0])
				12'h008: begin nev[1] <= nev[1] + 1; if (k < ng && tr[11] != ge[k][ch].ea) fail($sformatf("access error at %08x, not %08x", tr[11], ge[k][ch].ea)); end
				12'h00C: begin nev[4] <= nev[4] + 1; if (tr[11] != npc()) fail($sformatf("address error at %08x, not %08x", tr[11], npc())); end
				12'h07C: nev[2] <= nev[2] + 1;
				12'h024: begin nev[3] <= nev[3] + 1; if (tr[11] != last_pc) fail($sformatf("trace of %08x, not %08x", tr[11], last_pc)); end
				default: fail($sformatf("vector offset %03x", tr[12][11:0]));
			endcase
		end
	end

	//---------------------------------------------------------------- resolved branches, in program order
	int ri, rp;
	always_ff @(posedge clk) if (!rst && running && res.v) begin
		int k, p;
		k = ri; p = rp;
		while (k < ng && (hd[k].wrong || p >= int'(hd[k].nc) || gu[k][p].u.br == 3'd0)) begin
			if (hd[k].wrong || p != 0) begin k = k + 1; p = 0; end
			else p = 1;
		end
		if (k >= ng) fail("a branch after the end");
		else if (res.last != gu[k][p].u.pc[31:1] + 31'(gu[k][p].u.ilen) - 31'd1 || res.taken != ge[k][p].taken) fail($sformatf("branch at %08x taken %b, not %08x %b", {res.last, 1'b0}, res.taken, gu[k][p].u.pc, ge[k][p].taken));
		ri <= p == 1 ? k + 1 : k; rp <= p == 1 ? 0 : 1;
	end

	always_ff @(posedge clk) begin
		now <= now + 1;
		if (!rst && running) begin
			if (ci < ng) clocks <= clocks + 1;
			if (dut.kill && !redir) slowc <= slowc + 1;
			if (redir && jump && !hold && !boot) rq.push_back(target);
			if (cmt[0].valid && !cmt[0].exc && !boot) begin
				int k, nv;
				bit cutc;
				k = ci;
				k = skip(k);
				last_c <= now;
				nv = int'(cmt[1].valid) + 1;
				if (k >= ng) fail("a commit after the end");
				else begin
					cutc = events != 0 && nv == 1 && hd[k].nc - 2'(ch) == 2'd2;
					ci <= cutc ? k : k + 1; ch <= cutc;
					need <= cutc; nback <= epoch;
					if (cutc) cuts <= cuts + 1;
					if (events[3] && nv == 2) fail("a pair under trace");
					if (need && nback == epoch) fail("a commit behind a group that was cut");
					if (!cutc && nv != int'(hd[k].nc) - int'(ch)) fail($sformatf("%0d slots committed, not %0d", nv, hd[k].nc - 2'(ch)));
					last_pc <= cmt[nv-1].pc; last_ccr <= ge[k][int'(ch) + nv - 1].ccr;
					pc_end <= hd[k].red ? {hd[k].tgt[31:1], 1'b0} : ge[k][int'(ch) + nv - 1].taken ? gu[k][int'(ch) + nv - 1].u.target : gu[k][int'(ch) + nv - 1].u.pc + {27'd0, gu[k][int'(ch) + nv - 1].u.ilen, 1'b0};
					if (cutc) ;
					else if (hd[k].red && hd[k].tgt[0] && !att && !(redir && !jump)) fail("a jump to an odd address is no exception");
					else if (hd[k].red && rq.size() == 0 && !att && !(redir && !jump)) fail("no redirect");
					else if (hd[k].red && rq.size() != 0) begin
						if (rq[0] != hd[k].tgt) fail($sformatf("redirect to %08x, not %08x", rq[0], hd[k].tgt));
						void'(rq.pop_front());
					end
					if (hd[k].dt != 0 && now - last_c != int'(hd[k].dt))
						fail($sformatf("commits %0d clocks behind the last, not %0d", now - last_c, hd[k].dt));
					for (int p = 0; p < nv; p++) begin
						exp_t e, g;
						int q;
						q = p + int'(ch);
						e = ge[k][q];
						g = {cmt[p].reg_we, cmt[p].rnum[4:0], cmt[p].val[31:0], cmt[p].upd_we, cmt[p].upd_reg[4:0], cmt[p].upd_val,
						     cmt[p].sr[4:0], cmt[p].store, cmt[p].st_addr, cmt[p].st_size[1:0], cmt[p].st_data[31:0], e.taken, e.ea};
						if (!e.we)  begin g.r = e.r; g.v = e.v; end
						if (!e.uwe) begin g.ur = e.ur; g.uv = e.uv; end
						if (!e.st)  begin g.sa = e.sa; g.ss = e.ss; g.sd = e.sd; end
						else if (e.ss != 2'd2) g.sd = g.sd & (e.ss == 2'd0 ? 32'hFF : 32'hFFFF);
						if (g !== e) fail($sformatf("slot %0d pc %08x op %0d: got reg %b %0d %08x upd %b %0d %08x ccr %05b store %b %08x %0d %08x, expected %b %0d %08x  %b %0d %08x  %05b  %b %08x %0d %08x",
							p, cmt[p].pc, gu[k][q].u.op, g.we, g.r, g.v, g.uwe, g.ur, g.uv, g.ccr, g.st, g.sa, g.ss, g.sd,
							e.we, e.r, e.v, e.uwe, e.ur, e.uv, e.ccr, e.st, e.sa, e.ss, e.sd));
						if (cmt[p].pc != gu[k][q].u.pc || cmt[p].opw != gu[k][q].opw) fail("pc or operation word of the commit");
						ucount <= ucount + 1;
					end
				end
				if (verbose) $display("%0d: group %0d pc %08x op %0d", now, k, cmt[0].pc, gu[k][0].u.op);
			end
			if (dut.st_push && dut.st_code && !dut.wb_slot && dut.wb.v[PIPES-1] && PIPES > 1) fail("slot 1 commits behind a store into code");
			if (now - last_c > 3000 && ci < ng) begin
				fail("no commit for 3000 clocks"); $display("FAIL backend: stuck"); $finish;
			end
			if (ev && ev_err) fail($sformatf("access outside the memory at %08x", ev_addr));
			if (ev && ev_rd && !mem_instr && ev_addr[AW-1]) 
				for (int b = 0; b < 4; b++) if (ev_be[3-b]) nc_got[{ev_addr[AW-2:2], 2'(b)}] = nc_got[{ev_addr[AW-2:2], 2'(b)}] + 1;
			if (mem_req && !mem_instr && mem_cach && mem_addr[AW-1]) fail("mem_cach");
			if (mem_req && mem_line && mem_addr[AW-1] && !mem_instr) fail("a line read from the noncachable region");
		end
	end

	//---------------------------------------------------------------- instruction lines, from memory nobody writes
	int fi;
	logic over;                        // no more of them: at the end CPUSHA comes when nothing is under way
	always_ff @(posedge clk) begin
		if (rst || !running) begin fill_req <= 1'b0; fi <= 0; end
		else if (!fill_req) begin
			if ($urandom % 64 == 0 && !over) begin
				fill_req <= 1'b1; fi <= 0; fill_cach <= 1'($urandom); fill_addr <= {16'h000F, 12'($urandom)};
			end
		end
		else if (fill_v) begin
			logic [31:0] a;
			a = {fill_addr[31:6], fill_addr[5:4] + 2'(fi / 4), 2'(fi), 2'b00};
			if (fill_data != init_long(int'(a >> 2))) fail("instruction fill data");
			if (fill_last != (fi == (fill_cach ? 15 : 3)) || (fill_last && fill_keep != fill_cach)) fail("instruction fill end");
			fi <= fi + 1;
			if (fill_last) begin fill_req <= 1'b0; fills <= fills + 1; end
		end
	end

	//---------------------------------------------------------------- the wide file: a table beside it
	logic [63:0] wm [32];
	logic [31:0] wv;
	always_ff @(posedge clk) begin
		if (rst) begin wv <= '0; w_we <= 1'b0; end
		else begin
			if (w_we) begin wm[w_wa] <= w_wd; wv[w_wa] <= 1'b1; end
			for (int r = 0; r < 3; r++)
				if (w_we && w_wa == w_ra[r] ? w_rd[r] != w_wd : wv[w_ra[r]] && w_rd[r] != wm[w_ra[r]]) fail("wide file");
			w_we <= 1'($urandom); w_wa <= 5'($urandom); w_wd <= {$urandom, $urandom}; w_ra <= 15'($urandom);
		end
	end

	int first, seeds;
	initial begin
		if (!$value$plusargs("seeds=%d", seeds)) seeds = 20;
		if (!$value$plusargs("first=%d", first)) first = 0;
		if (!$value$plusargs("events=%d", evm)) evm = 0;
		flat = $test$plusargs("flat") != 0;
		if (!$value$plusargs("tmp=%s", path)) path = $sformatf("build/unit/backend_p%0d%0d%0d_%0d", PIPES, flat, evm + 1, first);
		verbose = $test$plusargs("verbose") != 0;
		for (cur = first; cur < first + seeds && errors == 0; cur++) begin
			@(posedge clk); #1;
			rst = 1'b1; running = 1'b0; over = 1'b0;
			events = evm < 0 ? cur % 32 : evm;
			if (events[3]) force dut.g_units.units.sr = 8'hA7;
			else release dut.g_units.units.sr;
			load_program(cur);
			mp.wait_rand = cur[0]; mp.noburst = cur % 4 == 2; mp.wait_n = cur % 8 == 4 ? 6 : 0; mp.slowack = cur % 3 == 1 ? 9 : 0;
			gap = cur % 5 == 3 ? 5 : 0;
			gi = 0; ci = 0; redirs = 0; wait_red = 1'b0; rq.delete(); idle = 1'b0; last_c = now;
			gh = 1'b0; ch = 1'b0; boot = events != 0; rtv = boot; rtr = 1'b0; rtj = 1'b1; rtpc = gu[0][0].u.pc; att = 1'b0; need = 1'b0; ri = 0; rp = 0; epoch = 0; last_ccr = '0;
			repeat (20) @(posedge clk);
			#1 rst = 1'b0; running = 1'b1;
			while (ci < ng && errors == 0) begin
				@(posedge clk); #1;
				while (ci < ng && hd[ci].wrong) ci++;
			end
			over = 1'b1;
			repeat (600) @(posedge clk);         // the store buffer runs empty
			#1 force dut.dc_op = '{all: 1'b1, page: 1'b1, push: 1'b1, vic: 1'b0, keep: 1'b0};      // CPUSHA
			force dut.dc_do = 1'b1; force dut.dc_int = 1'b0;      // (an interrupt that waits would end it early)
			@(posedge clk); #1 force dut.dc_do = 1'b0;
			while (!dut.dc_rdy || dut.dw_busy) begin @(posedge clk); #1; end
			release dut.dc_do; release dut.dc_op; release dut.dc_int;
			for (int i = 0; i < (1 << (AW - 2)); i++) if (mp.mem[i] != emem[i] && errors < 10) begin
				$display("FAIL backend: seed %0d memory at %05x is %08x, not %08x", cur, i * 4, mp.mem[i], emem[i]);
				errors = errors + 1;
			end
			for (int i = 0; i < (1 << (AW - 1)); i++) if (nc_got[i] != nc_exp[i] && errors < 10) begin
				$display("FAIL backend: seed %0d noncachable byte %05x read %0d times, not %0d", cur, i + (1 << (AW - 1)), nc_got[i], nc_exp[i]);
				errors = errors + 1;
			end
			errors = errors + mp.bad;
			if (errors == 0) void'($system($sformatf("rm -f %s.%0d.txt", path, cur)));
		end
		$display("%0d uops in %0d clocks, %0d replays, %0d instruction fills%s", ucount, clocks, slowc, fills,
			evm == 0 ? "" : $sformatf("; events: %0d fetched again, %0d access errors, %0d interrupts, %0d traces, %0d odd jumps; %0d groups cut", nev[0], nev[1], nev[2], nev[3], nev[4], cuts));
		if (errors == 0) $display("PASS backend PIPES=%0d DC_KB=%0d seeds %0d to %0d", PIPES, DC_KB, first, first + seeds - 1);
		else             $display("FAIL backend PIPES=%0d: %0d errors", PIPES, errors);
		$finish;
	end
endmodule
`default_nettype wire
