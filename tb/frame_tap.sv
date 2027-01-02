// SPDX-License-Identifier: GPL-2.0-or-later
// The FPU's state frame (FSAVE, FRESTORE) keeps its operands and WBTEMP in the operation's shadow and result registers.
// This check has registers of its own for them, filled at the trap and by FRESTORE, and compares for as long as the frame can be read.
// Bound into ap68080_fpu by every build of tb/build_sim.sh, and the property of tb/frame_proof.sh.
module frame_tap(input wire clk, nreset, ce, cap, pcap_q, rs0, idle, cap_unimp, unimp, busy, rest, rbusy, a5, fint, trans, we,
	input wire [7:0] vec, input wire [15:0] cmd, input wire [2:0] stag, input wire [95:0] src, dst, w, et, fpt, wbt,
	input wire [3:0] wf, input wire [31:0] wd);
logic [95:0] g_et, g_fpt, g_wbt;
logic  [8:0] ok;                   // the word holds what the last trap or FRESTORE put there, and no command was taken since
wire st = cmd[15:13] == 3'd3, sn = vec == 8'd54 || vec == 8'd52 || vec == 8'd50;
wire good = (!ok[0] || g_wbt[95:80] == wbt[95:80]) && (!ok[1] || g_wbt[63:32] == wbt[63:32]) && (!ok[2] || g_wbt[31:0] == wbt[31:0]) &&
            (!ok[3] || g_fpt[95:64] == fpt[95:64]) && (!ok[4] || g_fpt[63:32] == fpt[63:32]) && (!ok[5] || g_fpt[31:0] == fpt[31:0]) &&
            (!ok[6] || g_et[95:64]  == et[95:64])  && (!ok[7] || g_et[63:32]  == et[63:32])  && (!ok[8] || g_et[31:0]  == et[31:0]);
// the frame that FSAVE may read, or a resumed FRESTORE takes, is whole
wire whole = ok[8:3] == 6'h3F, live = !(unimp && !pcap_q) || (whole && (!busy || ok[2:0] == 3'd7));
always_ff @(posedge clk)
	if (!nreset) ok <= 9'd0;
	else if (ce) begin
		if (pcap_q) begin
			g_et  <= src | {33'd0, st && vec == 8'd54, 62'd0};
			if (st || sn || !a5) begin
				g_fpt <= (st || (sn && (cmd[5:4] == 2'b10 || cmd[6:0] == 7'h38))) ? dst : (!sn && !fint && !trans) ? w : 96'd0;
				ok <= 9'h1F8;
			end
			else begin g_fpt <= (cmd[5:4] == 2'b10) ? dst : 96'd0; g_wbt <= w; ok <= 9'h1FF; end
		end
		else if (cap) begin
			g_et  <= (!cap_unimp && stag == 3'd5) ? {src[95:81], 1'b0, src[79:0]} : src;
			g_fpt <= dst; g_wbt <= 96'd0; ok <= cap_unimp ? 9'h1F8 : 9'h1FF;
		end
		else if (!idle) ok <= 9'd0;
		if (we) case (wf)
			4'd0:  begin g_wbt[95:64] <= wd; ok[0] <= 1'b1; end
			4'd1:  begin g_wbt[63:32] <= wd; ok[1] <= 1'b1; end
			4'd2:  begin g_wbt[31:0]  <= wd; ok[2] <= 1'b1; end
			4'd9:  begin g_fpt[95:64] <= wd; ok[3] <= 1'b1; end
			4'd10: begin g_fpt[63:32] <= wd; ok[4] <= 1'b1; end
			4'd11: begin g_fpt[31:0]  <= wd; ok[5] <= 1'b1; end
			4'd12: begin g_et[95:64]  <= wd; ok[6] <= 1'b1; end
			4'd13: begin g_et[63:32]  <= wd; ok[7] <= 1'b1; end
			4'd14: begin g_et[31:0]   <= wd; ok[8] <= 1'b1; end
			default: ;
		endcase
	end
`ifdef FRAME_PROOF
	always @(posedge clk) if (nreset) begin
		assume (!rest || (idle && !pcap_q && whole && (!rbusy || ok[2:0] == 3'd7)));      // (FRESTORE has written every word of its frame)
		assert (good && live && (!rs0 || whole) && (!unimp || idle || pcap_q));
	end
`else
// what the proof assumes too: a trap's frame and FRESTORE's words come while the state machine rests, and FRESTORE writes them all
always_ff @(posedge clk) if (nreset && ce) begin
	if (!good || !live || (rs0 && !whole) || ((pcap_q || we || rest || unimp) && !idle) || (rest && pcap_q)) begin
		$display("FAIL: frame_tap: ok %b good %b unimp %b busy %b pcap %b rs0 %b we %b idle %b", ok, good, unimp, busy, pcap_q, rs0, we, idle);
		$finish;
	end
end
`endif
endmodule
`ifndef FRAME_PROOF
bind ap68080_fpu frame_tap frame_tap(.clk, .nreset, .ce, .cap(fst == S_CAP), .pcap_q, .rs0(fst == S_RS0), .idle(fst == S_IDLE), .cap_unimp,
	.unimp(fstate_unimp), .busy(fstate_busy), .rest(frestore_unimp), .rbusy(frestore_busy), .a5(arith5(sh_cmd[6:0])), .fint(is_fint(sh_cmd[6:0])), .trans(is_trans(sh_cmd[6:0])),
	.we(frestore_we), .vec(pcap_v), .cmd(sh_cmd), .stag(sh_stag), .src(sh_src), .dst(sh_dst), .w(w_img), .et(fstate_et), .fpt(fstate_fpt), .wbt(fstate_wbt),
	.wf(frestore_wf), .wd(frestore_wd));
`endif
