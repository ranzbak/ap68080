// Exhaustive decoder check: every operation word through the generated
// parallel decoder, against tools/ucode.py's model of the hardware rule
// (most specific pattern, then that entry's EA legality), which
// tools/check_isa.py checks against WinUAE; and the table predecoder
// (ap68040_predec, block RAM) against the pattern-decoder one.
// And ap68080_decode, with X080=1 and 0: for every word, what comes out of its table and its attribute ROM's register must
// be what the pattern decoder says without a register.
// And lane 1 of ap68080_decode: for every operation word that the predecoder lets into it, with six sets of words behind it, its
// record must be lane 0's; how many words that may go in a group of two the predecoder keeps out is printed.
// Built and run by tb/build_decode.sh.
module tb_decode;
	import ap68040_pkg::*, ap68040_upkg::*;
	`include "gen/ap68040_dec_pla.svh"
	typedef struct packed {logic legal; logic [1:0] sz; logic [2:0] b; logic [3:0] i0, i1;} q_t;
	typedef struct packed {q_t pd; pla_t a;} r_t;
	logic        clk = 1'b0;
	logic [15:0] wn = '0, q1 = '0, q2 = '0;          // the word that comes next, is in D1, is in R
	ap68080_pkg::dslot_t d1 [1];
	pd_t         pd0, pd1;
	r_t          got0, got1;
	always #5 clk = !clk;
	always_ff @(posedge clk) begin q1 <= wn; q2 <= q1; end
	always_comb begin d1[0] = '0; d1[0].opw = q1; d1[0].len = 3'd1; d1[0].more = 1'b1; end    // (more: R is as far as it goes)
	function automatic r_t rf(input pd_t p);
		rf = '{pd: '{legal: p.legal, sz: p.sz, b: p.b, i0: p.i0, i1: p.i1}, a: ent_attr(p.ent, p.legal)};
	endfunction
	ap68040_predec_pla #(.AMMX(1'b0)) p0 (.op(q2), .pd(pd0));
	ap68040_predec_pla #(.AMMX(1'b1)) p1 (.op(q2), .pd(pd1));
	for (genvar x = 0; x < 2; x++) begin : g
		ap68080_decode #(.PIPES(1), .X080(1'(x))) dd (.clk, .rst(1'b0), .flush(1'b0), .d1_v(1'b1), .d1, .stall(1'b0), .d1_nop(wn[15:3]), .smode(1'b1),
			.dec_v(), .dec_kind(), .dec_last(), .dec_target(), .ras_top('0), .r_v(), .r(), .ro(), .tg());
	end
	assign got0 = {g[0].dd.g_lane[0].dd.r_pd, g[0].dd.g_lane[0].dd.an};
	assign got1 = {g[1].dd.g_lane[0].dd.r_pd, g[1].dd.g_lane[0].dd.an};
	// lane 1
	import ap68080_pkg::drec_t, ap68080_pkg::dord_t, ap68080_pkg::pd_dec, ap68080_pkg::pdw_t, ap68080_pkg::pred_t;
	`include "gen/ap68080_pair.svh"
	int          n1, n1out;
	logic        l_v, l_d1 = 1'b0;
	logic [15:0] l_op = '0, l_nop = '0;
	logic [63:0] l_x = '0;
	logic [31:1] l_pc = '0;
	pred_t       l_pred = '0;
	ap68080_pkg::pdl_t  l_pdl [2];
	ap68080_pkg::pd_t   l_pd;
	ap68080_pkg::pdw_t  l_len = '0;
	ap68080_pkg::dslot_t ld [2];
	logic  [1:0][1:0]       lrv;
	drec_t [1:0][1:0]       lr;
	dord_t [1:0][1:0]       lro;
	logic  [1:0][1:0][31:0] ltg;
	always_comb for (int i = 0; i < 2; i++) begin
		ld[i] = '0; ld[i].opw = l_op; ld[i].ext = l_x; ld[i].pc = l_pc; ld[i].pred = l_pred; ld[i].len = l_len.len != 0 ? l_len.len : 3'd1;
	end
	ap68080_predec #(.PIPES(2)) lp (.clk, .en(1'b1), .iw({2{l_op}}), .q(l_pdl));
	ap68080_pdlen  #(.PIPES(2)) ll (.d(l_pdl[0]), .w(l_x[47:0]), .wv(3'b111), .pre(1'b0), .pd(l_pd));
	for (genvar x = 0; x < 2; x++) begin : gl
		ap68080_decode #(.PIPES(2)) dd (.clk, .rst(1'b0), .flush(1'b0), .d1_v(x == 0 ? {1'b0, l_d1} : {l_d1 && l_v, 1'b0}), .d1(ld), .stall(1'b0), .d1_nop(l_nop[15:3]), .smode(1'b0),
			.dec_v(), .dec_kind(), .dec_last(), .dec_target(), .ras_top('0), .r_v(lrv[x]), .r(lr[x]), .ro(lro[x]), .tg(ltg[x]));
	end
	logic [11:0] expect_t [0:65535];
	function automatic logic [3:0] ea_idx(input logic [2:0] m, input logic [2:0] r);
		if (m != 3'd7) ea_idx = {1'b0, m};
		else if (r <= 3'd4) ea_idx = 4'd7 + {1'b0, r};
		else ea_idx = 4'd15;
	endfunction
	initial begin
		int bad;
		bad = 0;
		$readmemh("build/dec_expect.hex", expect_t);
		for (int op = 0; op < 65536; op++) begin
			logic [NENT-1:0] s;
			pla_t p;
			logic [3:0] i0, i1;
			logic legal;
			logic [11:0] got;
			s  = dec_sel(16'(op));
			p  = ent_attr(sel_index(s), |s);
			i0 = ea_idx(op[5:3], op[2:0]);
			i1 = ea_idx(op[8:6], op[11:9]);
			legal = p.match && (!p.ea0v || (i0 != 4'd15 && p.ea0m[i0])) &&
			        (!p.ea1v || (i1 != 4'd15 && p.ea1m[i1]));
			if ($countones(s) > 1) begin
				bad++;
				if (bad < 10) $display("op %04x: %0d entries selected", op, $countones(s));
			end
			got = (|s) ? {1'b0, legal, 1'b0, 9'(sel_index(s) + 9'd1)} : 12'd0;
			if (got != expect_t[op]) begin
				bad++;
				if (bad < 20) $display("op %04x: got %03x expected %03x", op, got, expect_t[op]);
			end
		end
		// the table predecoder against the pattern-decoder one, every word
		for (int op = 0; op < 65536; op++) begin
			t_op = 16'(op);
			t_w  = pdw_t'(pd_rom[t_op[15:3]]);
			#1;
			if (t_pd !== t_pd_ref && !(x080_only(t_op) && !t_pd.legal)) begin      // (what the AP68040 does not have is not in it)
				bad++;
				if (bad < 20) $display("op %04x: table predecode %h, the pattern decoder's %h", op, t_pd, t_pd_ref);
			end
		end
		// this core's decoder, one word a clock
		for (int op = 0; op < 65538; op++) begin
			@(negedge clk);
			if (op >= 2) for (int x = 0; x < 2; x++) begin
				r_t e, g;
				e = x == 0 ? rf(pd0) : rf(pd1);
				g = x == 0 ? got0 : got1;
				if (e.pd.legal ? e !== g : g.pd.legal !== 1'b0) begin
					bad++;
					if (bad < 20) $display("op %04x X080=%0d: this core %h, the pattern decoder %h", q2, x, g, e);
				end
			end
			wn = 16'(op);
		end
		// lane 1: the same instruction to lane 0 of one decoder and lane 1 of another, one in 8 clocks
		n1 = 0; n1out = 0;
		for (int op = 0; op < 65536; op++) for (int k = 0; k < 6; k++) begin
			drec_t r0; dord_t o0; logic [31:0] g0;
			@(negedge clk);
			l_op = 16'(op);
			l_x  = {$urandom, $urandom};
			l_x[8] = 1'b0; l_x[24] = 1'b0;                  // brief extension words, with one set in 6 full ones
			if (k == 5) l_x = {$urandom, $urandom};
			if (k == 0 && op[0]) l_x[7:0] = '0;
			l_pc = 31'($urandom);
			l_pred = '{taken: 1'b0, target: 31'($urandom), known: 1'($urandom), way: 2'($urandom)};
			repeat (2) @(negedge clk);
			l_len = pd_dec(l_pd);
			l_v = l_len.len1 != 2'd0;
			if (l_v && l_len.len != 3'(l_len.len1)) begin bad++; $display("op %04x: lengths %0d and %0d", op, l_len.len, l_len.len1); end
			l_nop = l_op;
			@(negedge clk);
			l_d1 = 1'b1;
			@(negedge clk);
			l_d1 = 1'b0;
			@(negedge clk);
			r0 = lr[0][0]; o0 = lro[0][0];
			if (l_v && !lrv[0][0]) begin bad++; $display("op %04x: no record from lane 0", op); end
			if (k == 0 && lrv[0][0] && !l_v && pair_tab(r0.rt).ok && r0.exc == 0 && r0.ilen <= 3 && !r0.mi && !r0.po && r0.ren == 0) begin
				n1out++;
				if ($test$plusargs("v")) $display("op %04x not in lane 1", op);
			end
			@(negedge clk);
			g0 = ltg[0][0];
			if (l_v) begin
				n1++;
				r0.ext2 = '0; r0.rt2 = '0;              // (no routine of these looks at them)
				if (!lrv[1][1] || lr[1][1] !== r0 || lro[1][1].odd !== o0.odd || r0.exc != 0) begin
					bad++;
					if (bad < 20) $display("op %04x %h: lane 1 %h, lane 0 %h", op, l_x, lr[1][1], r0);
				end
				@(negedge clk);
				if (ltg[1][1] !== g0) begin bad++; if (bad < 20) $display("op %04x: target %h, lane 0 %h", op, ltg[1][1], g0); end
			end
			repeat (3) @(negedge clk);
		end
		$display("lane 1: %0d instructions the same as in lane 0; %0d operation words that may go in a pair are not for it", n1, n1out);
		if (n1 < 200000) begin bad++; $display("op: too few in lane 1"); end
		if (bad == 0) $display("DECODE PASS: 65536 operation words");
		else $display("DECODE FAIL: %0d mismatches", bad);
		$finish;
	end
	// the predecoders under test
	logic [15:0] t_op;
	pdw_t        t_w;
	pd_t         t_pd, t_pd_ref;
	logic [31:0] pd_rom [0:8191];
	initial begin
`include "gen/ap68040_pd_rom.svh"
	end
	ap68040_predec     pdt (.op(t_op), .w(t_w), .pd(t_pd));
	ap68040_predec_pla pdp (.op(t_op), .pd(t_pd_ref));
endmodule
