// Exhaustive decoder check: every operation word through the generated
// parallel decoder, against tools/ucode.py's model of the hardware rule
// (most specific pattern, then that entry's EA legality), which
// tools/check_isa.py checks against WinUAE; and the table predecoder
// (ap68040_predec, block RAM) against the pattern-decoder one.
// And ap68080_decode, with X080=1 and 0: for every word, what comes out of its table and its attribute ROM's register must
// be what the pattern decoder says without a register.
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
