// SPDX-License-Identifier: GPL-2.0-or-later
// Stores that had a bus error.  Their instruction has committed long ago, so the exception comes at the next instruction boundary
// and the handler completes the write (MC68040UM 8.4.6: WB1 of the frame, a push: PD0 to PD3).  Until that boundary more stores
// may fail: a stack keeps them, each gets its own frame, the newest first; so the handler sees the oldest first.
//
// An entry is a long word.  A push is four of them: they are kept as they go by, and counted once the last one is out.
// shortcut: 32 entries.  An instruction has at most 26 stores (FMOVEM.X, misaligned) and 5 may wait in front of it, but a CPUSH can
// push more than 8 blocks that fail: then the core halts.  If memory that fails is ever cached in copyback mode, CPUSH must stop there.
`default_nettype none
module ap68080_werr
	import ap68080_pkg::winfo_t, ap68040_pkg::SZ_B, ap68040_pkg::SZ_W;
(
	input  wire logic         clk, rst,
	// bus unit: takes a store; has finished one
	input  wire logic         dw_take,
	input  wire logic         dw_su,
	input  wire logic [2:1]   dw_be,          // lanes
	input  wire winfo_t       dw_i,
	input  wire logic         w_end, w_bad,
	input  wire logic [31:0]  w_addr, w_data,
	// commit
	output logic              v,              // there is one
	output logic              st,             // a pulse: another one, and no push
	output logic              over,
	input  wire logic         pop,            // drop the newest long word
	output logic              push,
	output logic [31:0]       fa, data,
	output logic  [9:0]       ssw             // LK, RW, 0, SIZE, TT, TM
);
	localparam int AW = 5;
	typedef struct packed { logic [31:0] a, d; logic su, lk; logic [1:0] size; } ent_t;
	winfo_t      i;
	logic        s, pbad;
	logic  [1:0] off;                        // i.sec: its first byte lies in front of the line, here in the last long word
	logic [AW:0] n;                          // entries
	logic  [1:0] k;                          // a push: this long word of it
	ent_t        e, q;
	wire logic   line = i.size == 2'd3;
	always_comb begin
		k = line ? w_addr[3:2] : 2'd0;
		e = '{a: i.sec ? {w_addr[31:6] - 26'd1, 4'hF, off} : w_addr, d: w_data, su: s, lk: i.lk, size: i.size};
	end
	ap68080_lutram #(.AW(AW), .DW($bits(ent_t))) m (.clk, .we(w_end), .wa(n[AW-1:0] + AW'(k)), .wd(e), .ra(n[AW-1:0] - 1'b1), .q);
	assign v    = n != '0;
	assign push = q.size == 2'd3;
	assign fa   = {q.a[31:4], q.a[3:0] & {4{!push}}};
	assign data = q.d;
	assign ssw  = {q.lk, 1'b0, 1'b0, push || q.size == SZ_W, push || q.size == SZ_B, 2'b00, {q.su, 2'b01} & {3{!push}}};
	always_ff @(posedge clk) begin
		if (dw_take) begin
			i <= dw_i; s <= dw_su;
			off <= dw_i.size == SZ_W || dw_be[2] ? 2'd3 : dw_be[1] ? 2'd2 : 2'd1;
		end
		st <= w_end && w_bad && !line;
		if (w_end) pbad <= line && k != 2'd3 && (w_bad || (pbad && k != 2'd0));
		if (w_end && (line ? k == 2'd3 && (w_bad || pbad) : w_bad)) begin
			n <= n + (line ? (AW+1)'(4) : (AW+1)'(1));
			if (n > (AW+1)'((1 << AW) - 5)) over <= 1'b1;
		end
		else if (pop) n <= n - 1'b1;
		if (rst) begin n <= '0; over <= 1'b0; st <= 1'b0; pbad <= 1'b0; end
	end
endmodule
`default_nettype wire
