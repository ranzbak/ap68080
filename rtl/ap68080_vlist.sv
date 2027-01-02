// SPDX-License-Identifier: GPL-2.0-or-later
// The register lists of the 128-bit AMMX, one transfer a clock: VLOADM, VSTOREM (V registers, 16 bytes), DATALDM, DATASTM (D0 to D31, 4 bytes),
// ADDRLDM, ADDRSTM (A0 to A7, B0 to B7).  Count + 1 registers from StartReg on, the first at the lowest address, with -(An) too.
//
// As for MOVEM (ap68080_issue.sv), a fault in any transfer starts the instruction again from its beginning, so what gives the address is not loaded
// before the last transfer is done: a base goes to T2, an index to T3, and A7, which an exception's frame needs, to T1.  One uop each moves them behind the
// transfers, where nothing can fail any more.  With (An)+ and -(An) the base moves with the last transfer, and what was loaded for it is dropped.
// A register of the wide file (D8 to D31, B0 to B7) goes to memory in two uops (rs): a store of 4 bytes has its data from EX.
`default_nettype none
module ap68080_vlist
	import ap68040_pkg::*;
(
	input  wire logic                 clk,
	input  wire logic                 load,       // the next record comes: f is it
	input  wire ap68080_pkg::drec_t   f, h,       // h: the record
	input  wire logic                 step,       // this clock's uop of the list goes
	output ap68080_pkg::vlist_t       q
);
	wire logic pd = h.ea0.m == EM_APD, step_an = pd || h.ea0.m == EM_AIP;
	wire logic la = h.ext1[7], lv = h.ext1[0], ld = h.ext1[1];
	wire logic idx = (h.ea0.m == EM_AX || h.ea0.m == EM_PCX) && !h.ea0.is;
	wire logic bas = h.ea0.m == EM_AI || h.ea0.m == EM_AIP || h.ea0.m == EM_APD || h.ea0.m == EM_AD16 || (h.ea0.m == EM_AX && !h.ea0.bs);
	logic       t;                                // transfers; else the moves behind them
	logic [4:0] n, left;
	logic [7:0] off;                              // in units of 4 bytes
	logic [2:0] pend, at, hold;                   // {A7, index, base}
	logic [6:0] all;                              // Count + 1, down with -(An)
	logic       rd;                               // the register to store has been read
	function automatic logic [4:0] count(input ap68080_pkg::drec_t d);
		count = {d.opw[6] && !d.ext1[7], d.ext1[11:8]};
	endfunction
	always_comb begin
		at[0]  = la && bas && n[3:0] == {h.ba, h.ea0.r};
		at[1]  = idx && !at[0] && n[2:0] == h.ea0.xr && (la ? h.ea0.xa && !n[3] : !lv && !h.ea0.xa && n[4:3] == 2'd0);
		at[2]  = la && !at[0] && !at[1] && n[3:0] == 4'd7;
		hold   = ld ? at & {2'b11, !step_an} : 3'd0;
		q      = '0;
		q.t    = t;
		q.lt   = t && left == 5'd0;
		q.n    = t ? n : pend[0] ? {1'b0, h.ba, h.ea0.r} : pend[1] ? {2'd0, h.ea0.xr} : 5'd7;
		q.low  = !lv && (la ? !q.n[3] : q.n[4:3] == 2'd0);
		q.rs   = t && !ld && !lv && !q.low && !rd;
		q.last = t ? !q.rs && left == 5'd0 && hold == 3'd0 && pend == 3'd0 : (pend & (pend - 3'd1)) == 3'd0;
		q.tmp  = t ? hold != 3'd0 : 1'b1;
		q.k    = (t ? hold[0] : pend[0]) ? 2'd2 : (t ? hold[1] : pend[1]) ? 2'd3 : 2'd1;
		q.drop = t && ld && at[0] && step_an;
		q.off  = {off, 2'b00};
		all    = pd ? ~{2'b00, count(h)} : {2'b00, count(h)} + 7'd1;
		q.amt  = lv ? {all, 4'd0} : {{2{all[6]}}, all, 2'd0};
	end
	always_ff @(posedge clk) begin
		if (load) begin
			t    <= 1'b1; pend <= '0; rd <= 1'b0;
			n    <= {f.opw[7] && !f.ext1[7], f.ext1[15:12]};
			left <= count(f);
			off  <= f.ea0.m != EM_APD ? 8'd0 : f.ext1[0] ? {1'b1, ~count(f), 2'b00} : {3'b111, ~count(f)};
		end
		else if (step && q.rs) rd <= 1'b1;
		else if (step) begin
			rd   <= 1'b0;
			n    <= n + 5'd1; left <= left - 5'd1; off <= off + (lv ? 8'd4 : 8'd1);
			if (left == 5'd0) t <= 1'b0;
			pend <= t ? pend | hold : pend & (pend - 3'd1);
		end
	end
endmodule
`default_nettype wire
