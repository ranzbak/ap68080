// E8: the instruction window of W decoders.  The window holds WN words, each with the length (in words) of an
// instruction that would start there (predecoded when the line entered the instruction cache).  Each clock:
// slot 0 starts at word 0, slot 1 at len0, slot 2 at len0+len1; `take` says how many go on; the window shifts by
// the words taken and is refilled with up to 8 new words.  That shift is the loop.  Slots 1 and 2 take
// instructions of at most 4 words, a group at most GW words (the 68080's rule: 8 words).
module x_ifq #(parameter int W = 3, parameter int WN = 16, parameter int GW = 8) (
	input  logic clk, rst,
	input  logic in_v, input logic [15:0] in_w [8], input logic [3:0] in_len [8], output logic in_rdy,
	input  logic [1:0] take,                          // how many of the offered slots the next stage accepts
	output logic [W-1:0] o_v, output logic [15:0] o_w [W][5], output logic [3:0] o_len [W]
);
	logic [15:0] win [WN]; logic [3:0] wl [WN]; logic [5:0] cnt;
	logic [15:0] iw_r [8]; logic [3:0] il_r [8]; logic iv_r; logic [1:0] take_r;
	logic [5:0] st [W+1]; logic [W-1:0] v; logic [5:0] used, left;
	always_comb begin
		st[0] = 6'd0;
		for (int s = 0; s < W; s++) begin
			logic [3:0] ln;
			ln = wl[st[s][3:0] & 4'(WN - 1)];
			v[s] = (st[s] + 6'(ln) <= cnt) && (st[s] + 6'(ln) <= 6'(GW)) && (s == 0 || (ln <= 4'd4 && v[s-1]));
			st[s+1] = st[s] + 6'(ln);
		end
		used = 6'd0;
		for (int s = 0; s < W; s++) if (v[s] && take_r > 2'(s)) used = st[s+1];
		left = cnt - used;
		in_rdy = left <= 6'(WN - 8);
	end
	always_ff @(posedge clk) begin
		iv_r <= in_v; take_r <= take;
		for (int i = 0; i < 8; i++) begin iw_r[i] <= in_w[i]; il_r[i] <= in_len[i]; end
		for (int i = 0; i < WN; i++) begin
			if (6'(i) < left) begin win[i] <= win[(i + int'(used)) & (WN - 1)]; wl[i] <= wl[(i + int'(used)) & (WN - 1)]; end
			else if (iv_r && in_rdy && 6'(i) - left < 6'd8) begin win[i] <= iw_r[3'(6'(i) - left)]; wl[i] <= il_r[3'(6'(i) - left)]; end
		end
		cnt <= rst ? 6'd0 : left + ((iv_r && in_rdy) ? 6'd8 : 6'd0);
		for (int s = 0; s < W; s++) begin
			o_v[s] <= v[s]; o_len[s] <= wl[st[s][3:0] & 4'(WN - 1)];
			for (int k = 0; k < 5; k++) o_w[s][k] <= win[(int'(st[s]) + k) & (WN - 1)];
		end
	end
endmodule
