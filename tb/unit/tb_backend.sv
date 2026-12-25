// SPDX-License-Identifier: GPL-2.0-only
// The back end against tb/unit/backend_model.py: +seeds=<n> programs from +first=<n> (0: the directed one).
// Checked: every commit (register, value, address update, flags, store address and data, PC), every redirect, the clocks
// the directed program asks for, memory at the end, how often each noncachable byte was read (once too often is a
// device read twice or on a wrong path), instruction lines filled beside it all.  Cache modes: seed 0 write-through; else each
// access has a mode of its own: copyback in 3 of 4, and with every fourth seed the cachable region is noncachable in 1 of 16.
`default_nettype none
module tb_backend
	import ap68080_pkg::*;
#(
	parameter int PIPES = 1,
	parameter int DC_KB = 64
);
	localparam int NG = 65536;
	localparam int AW = 20;
	logic clk = 1'b0, rst = 1'b1;
	always #5 clk = !clk;

	//---------------------------------------------------------------- the program
	typedef struct packed { logic we; logic [4:0] r; logic [31:0] v; logic uwe; logic [4:0] ur; logic [31:0] uv; logic [4:0] ccr;
		logic st; logic [31:0] sa; logic [1:0] ss; logic [31:0] sd; } exp_t;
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
		logic [31:0] v [54];
		name = $sformatf("%s.%0d.txt", path, seed);
		r = $system($sformatf("python3 tb/unit/backend_model.py %0d %0d %s", seed, PIPES, name));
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
					for (int i = 0; i < 54; i++) void'($fscanf(f, "%h", v[i]));
					u.u.first = 1'b1; u.u.last = 1'b1;
					{u.u.pc, u.u.ilen, u.u.op, u.u.sz, u.u.cond, u.u.ccr_we} = {v[0], v[1][3:0], v[2][6:0], v[3][1:0], v[4][3:0], v[5][4:0]};
					{u.u.a_src, u.u.a_reg, u.u.a_sxw, u.u.b_src, u.u.b_reg} = {v[6][1:0], v[7][4:0], v[8][0], v[9][1:0], v[10][4:0]};
					{u.u.imm, u.u.imm_b, u.u.ag, u.u.base_v, u.u.base} = {v[11], v[12][16:0], v[13][0], v[14][0], v[15][4:0]};
					{u.u.idx_v, u.u.idx, u.u.idx_l, u.u.scale, u.u.disp} = {v[16][0], v[17][4:0], v[18][0], v[19][1:0], v[20]};
					{u.u.pinc, u.u.upd_v, u.u.upd_reg, u.u.upd_amt} = {v[21][0], v[22][0], v[23][4:0], v[24][7:0]};
					{u.u.mem, u.u.msz, u.u.d_v, u.u.d_reg, u.u.br} = {v[25][1:0], v[26][1:0], v[27][0], v[28][4:0], v[29][2:0]};
					{u.u.target, u.u.pred, u.u.b_upd, u.u.a_upd, u.opw} = {v[30], v[31][0], v[32][0], v[33][0], v[34][15:0]};
					{u.un, u.n, u.late, u.frd, u.wa, u.wb, u.wd, u.wst} = {v[35][2:0], v[36][2:0], v[37][0], v[38][1:0], v[39][5:0], v[40][5:0], v[41][5:0], v[42][0]};
					u.slot = p[0];
					gu[ng][p] = u;
					ge[ng][p] = {v[43][0], v[44][4:0], v[45], v[46][0], v[47][4:0], v[48], v[49][4:0], v[50][0], v[51], v[52][1:0], v[53]};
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
	logic in_rdy, redir, cach, dc_de, dc_cb, dc_mnt;
	int cur;
	logic [31:0] target, dc_addr;
	logic w_we; logic [4:0] w_wa; logic [63:0] w_wd; logic [2:0][4:0] w_ra; logic [2:0][63:0] w_rd;
	logic fill_req, fill_cach, fill_v, fill_last, fill_keep;
	logic [31:4] fill_addr;
	logic [31:0] fill_data;
	logic mem_req, mem_write, mem_instr, mem_line, mem_cach, mem_ack, mem_burst, mem_berr;
	logic [1:0] mem_size;
	logic [31:0] mem_addr, mem_wdata, mem_rdata;
	logic [2:0] mem_fc;
	commit_t [1:0] cmt;
	ap68080_backend #(.PIPES(PIPES), .DC_KB(DC_KB)) dut (.dc_cach(cach), .in_room(), .empty(), .res(), .smode(), .master(), .cacr(), .vbr(), .tt(), .dc_su(), .dc_wp(1'b0),
		.inv_v(), .inv_all(), .inv_addr(), .inv_rdy(1'b1), .inv_done(1'b1), .fill_dc(1'b1), .st_ln(), .st_hit(1'b0), .st_new(1'b0), .xi_v(), .xi_ln(), .xi_busy(1'b0), .refetch(1'b0), .rst_req(1'b0), .rst_ack(), .halted(), .dbg_pc(),
		.jump(), .hold(), .x_v(), .x_rt(), .x_pc(), .ix_v(), .ix(), .ipl_n(3'b111), .nresetout(), .fill_bad(), .fe_v(1'b0), .fe_pc('0), .fe_fa('0), .*);
	always_ff @(posedge clk) begin
		cach  <= dc_mnt || (!dc_addr[AW-1] && !(cur % 4 == 3 && $urandom % 16 == 0));
		dc_cb <= cur != 0 && $urandom % 4 != 0;
		if (rst || cur == 0) dc_de <= 1'b1;
		else if ($urandom % 256 == 0) dc_de <= !dc_de;      // it may change at any time here: a miss fills a line or does not
	end

	logic snoop_stb, xfer_v, xfer_rd, ev, ev_rd, ev_err;
	logic [31:0] snoop_addr, xfer_addr, ev_addr, ev_data;
	logic [2:0] xfer_fc, ev_fc;
	logic [3:0] ev_be;
	mem_port_model #(.AW(AW)) mp (.nreset(!rst), .hold(1'b0), .tea_req(1'b0), .ext_rdata(32'd0), .*);

	//---------------------------------------------------------------- driver: what the front end would offer
	int gi, gap;                       // group offered; chance of an idle clock in 16
	logic idle, wait_red;              // the last right group mispredicts: only its wrong path is offered now
	int   errors = 0;
	int   now = 0, last_c, ci, redirs, fills, ucount, slowc, clocks;
	bit   verbose, more;
	logic running = 1'b0;
	string path;
	logic [31:0] rq [$];               // redirects: the port may be behind them (rtl/ap68080_cmtq.sv)
	always_comb begin
		in_v = '0; in_uop = '0;
		more = running && gi < ng && !idle && (!wait_red || hd[gi].wrong);
		for (int p = 0; p < PIPES; p++) begin
			in_v[p]   = more && p < int'(hd[gi].n);
			in_uop[p] = gu[gi][p];
		end
	end
	task automatic fail(input string s);
		errors <= errors + 1;
		if (errors < 10) $display("FAIL backend: seed %0d group %0d clock %0d: %s", cur, ci, now, s);
	endtask
	always_ff @(posedge clk) if (!rst && running) begin
		idle <= int'($urandom % 16) < gap;
		if (in_v[0] && in_rdy) begin
			gi <= gi + 1;
			if (hd[gi].red) wait_red <= 1'b1;
		end
		if (redir) begin
			int j;
			j = gi;
			while (j < ng && hd[j].wrong) j++;
			gi <= j;
			wait_red <= 1'b0;
			redirs <= redirs + 1;
			if (!wait_red) fail("redirect without a wrong prediction");
		end
	end

	//---------------------------------------------------------------- commits
	always_ff @(posedge clk) begin
		now <= now + 1;
		if (!rst && running) begin
			if (ci < ng) clocks <= clocks + 1;
			if (dut.kill && !redir) slowc <= slowc + 1;
			if (redir) rq.push_back(target);
			if (cmt[0].valid) begin
				int k, nv;
				k = ci;
				while (k < ng && hd[k].wrong) k++;
				ci <= k + 1;
				last_c <= now;
				nv = int'(cmt[1].valid) + 1;
				if (k >= ng) fail("a commit after the end");
				else begin
					if (nv != int'(hd[k].nc)) fail($sformatf("%0d slots committed, not %0d", nv, hd[k].nc));
					if (hd[k].red && rq.size() == 0) fail("no redirect");
					else if (hd[k].red) begin
						if (rq[0] != hd[k].tgt) fail($sformatf("redirect to %08x, not %08x", rq[0], hd[k].tgt));
						void'(rq.pop_front());
					end
					if (hd[k].dt != 0 && now - last_c != int'(hd[k].dt))
						fail($sformatf("commits %0d clocks behind the last, not %0d", now - last_c, hd[k].dt));
					for (int p = 0; p < nv; p++) begin
						exp_t e, g;
						e = ge[k][p];
						g = {cmt[p].reg_we, cmt[p].rnum[4:0], cmt[p].val[31:0], cmt[p].upd_we, cmt[p].upd_reg[4:0], cmt[p].upd_val,
						     cmt[p].sr[4:0], cmt[p].store, cmt[p].st_addr, cmt[p].st_size, cmt[p].st_data[31:0]};
						if (!e.we)  begin g.r = e.r; g.v = e.v; end
						if (!e.uwe) begin g.ur = e.ur; g.uv = e.uv; end
						if (!e.st)  begin g.sa = e.sa; g.ss = e.ss; g.sd = e.sd; end
						else if (e.ss != 2'd2) g.sd = g.sd & (e.ss == 2'd0 ? 32'hFF : 32'hFFFF);
						if (g !== e) fail($sformatf("slot %0d pc %08x op %0d: got reg %b %0d %08x upd %b %0d %08x ccr %05b store %b %08x %0d %08x, expected %b %0d %08x  %b %0d %08x  %05b  %b %08x %0d %08x",
							p, cmt[p].pc, gu[k][p].u.op, g.we, g.r, g.v, g.uwe, g.ur, g.uv, g.ccr, g.st, g.sa, g.ss, g.sd,
							e.we, e.r, e.v, e.uwe, e.ur, e.uv, e.ccr, e.st, e.sa, e.ss, e.sd));
						if (cmt[p].pc != gu[k][p].u.pc || cmt[p].opw != gu[k][p].opw) fail("pc or operation word of the commit");
						ucount <= ucount + 1;
					end
				end
				if (verbose) $display("%0d: group %0d pc %08x op %0d", now, k, cmt[0].pc, gu[k][0].u.op);
			end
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
	always_ff @(posedge clk) begin
		if (rst || !running) begin fill_req <= 1'b0; fi <= 0; end
		else if (!fill_req) begin
			if ($urandom % 64 == 0) begin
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
		if (!$value$plusargs("tmp=%s", path)) path = $sformatf("build/unit/backend_p%0d_%0d", PIPES, first);
		verbose = $test$plusargs("verbose") != 0;
		for (cur = first; cur < first + seeds && errors == 0; cur++) begin
			@(posedge clk); #1;
			rst = 1'b1; running = 1'b0;
			load_program(cur);
			mp.wait_rand = cur[0]; mp.noburst = cur % 4 == 2; mp.wait_n = cur % 8 == 4 ? 6 : 0; mp.slowack = cur % 3 == 1 ? 9 : 0;
			gap = cur % 5 == 3 ? 5 : 0;
			gi = 0; ci = 0; redirs = 0; wait_red = 1'b0; rq.delete(); idle = 1'b0; last_c = now;
			repeat (20) @(posedge clk);
			#1 rst = 1'b0; running = 1'b1;
			while (ci < ng && errors == 0) begin
				@(posedge clk); #1;
				while (ci < ng && hd[ci].wrong) ci++;
			end
			repeat (600) @(posedge clk);         // the store buffer runs empty
			#1 force dut.dc_op = '{all: 1'b1, page: 1'b1, push: 1'b1, vic: 1'b0, keep: 1'b0};      // CPUSHA
			force dut.dc_do = 1'b1;
			@(posedge clk); #1 force dut.dc_do = 1'b0;
			while (!dut.dc_rdy || dut.dw_busy) begin @(posedge clk); #1; end
			release dut.dc_do; release dut.dc_op;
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
		$display("%0d uops in %0d clocks, %0d replays, %0d instruction fills", ucount, clocks, slowc, fills);
		if (errors == 0) $display("PASS backend PIPES=%0d DC_KB=%0d seeds %0d to %0d", PIPES, DC_KB, first, first + seeds - 1);
		else             $display("FAIL backend PIPES=%0d: %0d errors", PIPES, errors);
		$finish;
	end
endmodule
`default_nettype wire
