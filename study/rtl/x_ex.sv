// E5: the execute loop of NP pipes.  Operand registers -> forwarding mux (own register-file value, the NP results of
// the last clock, the NP results of the clock before) -> ALU (add/sub/logic, byte/word/long merge; pipe 0 also shifts)
// -> result and flag registers, which feed the forwarding muxes again.  A Bcc in pipe p is resolved in the same clock
// on the flags of pipe p-1 (CCSAME=1) or on the registered flags only (CCSAME=0).
module x_ex #(parameter int NP = 3, parameter bit CCSAME = 1, parameter bit SHIFT = 1) (
	input  logic clk,
	input  logic [31:0] rf_a [NP], rf_b [NP],             // from the register file / immediates
	input  logic [2*NP:0] sel_a [NP], sel_b [NP],          // one-hot: 0 own value, 1..NP last results, NP+1..2NP older
	input  logic [3:0] op [NP], cond [NP],
	input  logic [1:0] sz [NP],
	input  logic [NP-1:0] ccwe, isbr, pred,
	output logic [31:0] res_q [NP],
	output logic [4:0] ccr_q,
	output logic mispred_q
);
	logic [31:0] a_r [NP], b_r [NP], r1 [NP], r2 [NP];
	logic [2*NP:0] sa_r [NP], sb_r [NP];
	logic [3:0] op_r [NP], cond_r [NP]; logic [1:0] sz_r [NP]; logic [NP-1:0] ccwe_r, isbr_r, pred_r;
	logic [31:0] a [NP], b [NP], res [NP]; logic [4:0] fl [NP], ccb [NP+1]; logic [NP-1:0] mp;
	function automatic logic cc(input logic [3:0] c, input logic [4:0] f);   // X N Z V C
		logic t;
		case (c[3:1])
			3'd0: t = 1'b1;          3'd1: t = !f[0] && !f[2]; 3'd2: t = !f[0];        3'd3: t = !f[2];
			3'd4: t = !f[1];         3'd5: t = !f[3];          3'd6: t = f[3] == f[1]; default: t = !f[2] && f[3] == f[1];
		endcase
		return t ^ c[0];
	endfunction
	always_comb begin
		ccb[0] = ccr_q;
		for (int p = 0; p < NP; p++) begin
			logic [32:0] s; logic [31:0] x, l, m; logic n, z, v, c;
			a[p] = sa_r[p][0] ? a_r[p] : '0; b[p] = sb_r[p][0] ? b_r[p] : '0;
			for (int k = 0; k < NP; k++) begin
				a[p] |= (sa_r[p][1+k] ? r1[k] : '0) | (sa_r[p][1+NP+k] ? r2[k] : '0);
				b[p] |= (sb_r[p][1+k] ? r1[k] : '0) | (sb_r[p][1+NP+k] ? r2[k] : '0);
			end
			x = op_r[p][0] ? ~a[p] : a[p];
			s = {1'b0, b[p]} + {1'b0, x} + 33'(op_r[p][0]);
			case (op_r[p][2:1])
				2'd0: l = s[31:0]; 2'd1: l = a[p] & b[p]; 2'd2: l = a[p] | b[p]; default: l = a[p] ^ b[p];
			endcase
			if (SHIFT && p == 0 && op_r[p][3]) l = op_r[p][0] ? b[p] >> a[p][4:0] : b[p] << a[p][4:0];
			m = sz_r[p] == 2'd0 ? {b[p][31:8], l[7:0]} : sz_r[p] == 2'd1 ? {b[p][31:16], l[15:0]} : l;
			res[p] = m;
			n = sz_r[p] == 2'd0 ? l[7] : sz_r[p] == 2'd1 ? l[15] : l[31];
			z = sz_r[p] == 2'd0 ? l[7:0] == '0 : sz_r[p] == 2'd1 ? l[15:0] == '0 : l == '0;
			c = sz_r[p] == 2'd0 ? (s[8] ^ b[p][8] ^ x[8]) : sz_r[p] == 2'd1 ? (s[16] ^ b[p][16] ^ x[16]) : s[32];
			v = (sz_r[p] == 2'd0 ? (b[p][7] == x[7]) && (l[7] != b[p][7]) : sz_r[p] == 2'd1 ? (b[p][15] == x[15]) && (l[15] != b[p][15])
			     : (b[p][31] == x[31]) && (l[31] != b[p][31])) && op_r[p][2:1] == 2'd0;
			fl[p] = {c, n, z, v, c ^ op_r[p][0]};
			mp[p] = isbr_r[p] && (cc(cond_r[p], CCSAME ? ccb[p] : ccr_q) != pred_r[p]);
			ccb[p+1] = ccwe_r[p] ? fl[p] : ccb[p];
		end
	end
	always_ff @(posedge clk) begin
		for (int p = 0; p < NP; p++) begin
			a_r[p] <= rf_a[p]; b_r[p] <= rf_b[p]; sa_r[p] <= sel_a[p]; sb_r[p] <= sel_b[p];
			op_r[p] <= op[p]; cond_r[p] <= cond[p]; sz_r[p] <= sz[p];
			r1[p] <= res[p]; r2[p] <= r1[p]; res_q[p] <= r2[p];
		end
		ccwe_r <= ccwe; isbr_r <= isbr; pred_r <= pred;
		ccr_q <= ccb[NP]; mispred_q <= |mp;
	end
endmodule
