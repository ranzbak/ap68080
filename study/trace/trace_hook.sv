// AP68080 study: one line per committed uop (study/trace/README).  +utrace=<file> [+utskip=<uops>] [+utmax=<uops>]
integer ut_f = 0, ut_skip, ut_max, ut_n = 0;
string  ut_name;
logic [31:0] ut_ea; logic ut_cof, ut_mp;
initial begin
	if ($value$plusargs("utrace=%s", ut_name)) ut_f = $fopen(ut_name, "w");
	if (!$value$plusargs("utskip=%d", ut_skip)) ut_skip = 0;
	if (!$value$plusargs("utmax=%d", ut_max)) ut_max = 2000000;
end
function automatic logic [15:0] ut_w(input logic [31:0] a);
	logic [31:0] l; l = mem.mem[a[22:2]]; return a[1] ? l[15:0] : l[31:16];
endfunction
always_ff @(posedge clk) begin
	if (dut.be.adv_ex) begin ut_ea <= dut.be.ex_ea; ut_mp <= dut.be.ex_mispred; end
	if (ut_f != 0 && dut.be.wb_commit) begin
		ut_n <= ut_n + 1;
		if (ut_n >= ut_skip && ut_n < ut_skip + ut_max)
			$fwrite(ut_f, "%0d %x %x %x %x %x %x %x %x %x %x %x %x %x %x %x %x %x %x %x\n", cycles, dut.be.wb_u.pc, dut.be.wb_u.ilen,
			  {dut.be.wb_u.first, dut.be.wb_u.last, dut.be.wb_dwe, dut.be.wb_u.upd_v, dut.be.wb_u.upd2_v, dut.be.wb_cof, ut_mp, dut.be.wb_u.ag},
			  dut.be.wb_u.op, dut.be.wb_u.sz, {dut.be.wb_u.a_src, 1'b0, dut.be.wb_u.a_reg}, {dut.be.wb_u.b_src, 1'b0, dut.be.wb_u.b_reg},
			  {dut.be.wb_u.base_v, dut.be.wb_u.idx_v, 1'b0, dut.be.wb_u.base}, dut.be.wb_u.idx, {dut.be.wb_u.mem, dut.be.wb_u.msz},
			  dut.be.wb_u.d_reg, dut.be.wb_u.upd_reg, dut.be.wb_u.upd2_reg, dut.be.wb_u.br, ut_ea, dut.be.wb_u.ccr_we, dut.be.wb_u.cond,
			  ut_w(dut.be.wb_u.pc), ut_w(dut.be.wb_u.pc + 32'd2));
	end
end
