// SPDX-License-Identifier: GPL-2.0-only
// The units beside the ALU: shifts and BCD, multiply and divide, FPU, AMMX, control registers.
//
//   T        the uop's first clock in EX: its operands go into u_*.  `go` says that no kill can come any more: from the
//            next clock on the uop is the oldest one and commits
//   T+1 ...  the unit works; state is written here directly
//   fin      last clock: u_res, u_fl, ... are valid from the next clock on, in which the uop is in EX again and
//            passes through the ALU as a MOVE of u_res (ap68080_exec.sv)
//
// With uop.n = n clocks fin comes in T+n-1.  N_WAIT: RR waits for fin_wait.  n = 0: no result, the uop does not wait.
`default_nettype none
module ap68080_units
	import ap68040_pkg::*, ap68080_pkg::*;
#(
	parameter bit FPU_ON = ap68080_pkg::FPU
)(
	input  wire logic        clk, rst,
	// EX, first clock
	input  wire logic        go,                    // ... of any uop, and it will commit
	input  wire ee_t         x,
	input  wire logic        rd,                    // it loads
	input  wire logic [31:0] a, b, ld, ea,
	// from T+1 on
	input  wire logic [31:0] pc,
	input  wire logic [4:0]  ccr,
	input  wire logic        st_busy,               // stores wait in the store buffer
	output logic             fin, fin_wait,
	output logic [31:0]      u_res,
	output logic [4:0]       u_fl, u_fm,            // flags, and which of them do not come from the ALU's MOVE
	output logic             dk, tk,                // with fin: no register write; the branch is taken
	// control registers
	output logic             smode, master,
	output logic [31:0]      cacr, vbr,
	output logic             halt,                  // an exception the core cannot take yet (T017)
	// instruction cache invalidation: held until taken, then until done
	output logic             inv_v, inv_all,
	output logic [31:6]      inv_addr,
	input  wire logic        inv_rdy, inv_done
);
	ux_t         u;
	logic        u1;                                // T+1
	logic        u_rd, w;
	logic  [2:0] c;
	logic [31:0] ua, ub, uld, uea;
	logic  [7:0] shk;
	always_ff @(posedge clk) begin
		u1 <= go && !rst;
		if (go) begin
			u.un <= x.un; u.op <= x.op; u.sz <= x.sz; u.cond <= x.cond; u.imm <= x.imm; u.imm_b <= x.imm_b; u.w <= x.alt;
			u_rd <= rd;
			ua <= a; ub <= b; uld <= ld; uea <= ea;
			shk <= {x.op == OP_ROXR, x.op == OP_ROXL, x.op == OP_ROR, x.op == OP_ROL,
			        x.op == OP_LSR, x.op == OP_ASR, x.op == OP_LSL, x.op == OP_ASL};
		end
		u.ea_we <= go && x.op == OP_MOV && x.cond == 4'hA && rd;
		if (go) begin
			w <= x.n == N_WAIT;
			case (x.un)
				U_SH:    c <= x.op == OP_ROXL || x.op == OP_ROXR ? 3'd2 : 3'd1;
				U_MD:    c <= x.op == OP_MUL ? 3'd5 : 3'd0;
				U_AM:    c <= 3'd3;
				U_CT:    c <= x.op == OP_SPR || x.op == OP_SRLOG || x.op == OP_MDRES ? 3'd1 : 3'd0;
				default: c <= 3'd0;
			endcase
		end
		else if (c != 3'd0) c <= c - 3'd1;
		if (rst) begin c <= 3'd0; u.ea_we <= 1'b0; end
	end

	//----------------------------------------------------------------------
	// shifts, rotates, BCD, PACK
	//----------------------------------------------------------------------
	logic [31:0] sl_res;
	logic  [4:0] sl_fl;
	logic  [5:0] nx, nx_q;
	logic  [6:0] nxl, nxl_q;
	logic        sim_c;
	always_ff @(posedge clk) begin nx_q <= nx; nxl_q <= nxl; end
	ap68040_alu_slow alu_s (.op(u.op), .shk, .sz(u.sz), .a(ua), .b(ub), .cnt(ua[5:0]), .nx_q, .nx, .nxl_q, .nxl,
		.flags_in(ccr), .res(sl_res), .flags_out(sl_fl), .sim_c);

	//----------------------------------------------------------------------
	// multiply, divide
	//----------------------------------------------------------------------
	wire logic   md_v = u.un == U_MD;
	wire logic   div  = u.op == OP_DIV;
	wire logic   sg   = u.cond[0];
	wire logic   wd   = u.sz == SZ_W;
	wire logic   div0 = u1 && md_v && div && (wd ? ua[15:0] == 16'd0 : ua == 32'd0);
	logic        md_busy, md_done, md_ovf, ovf;
	logic [31:0] md_hi, md_lo, hiin, md_res;
	logic  [4:0] md_fl, md_fm;
	always_ff @(posedge clk) if (u1 && u.op == OP_MDHI) hiin <= ua;
	ap68040_muldiv #(.DSTEPS(2), .MPIPE(1)) md (.clk, .nreset(!rst), .kill(1'b0), .start(u1 && md_v && !div0), .is_div(div), .sign_op(sg),
		.op_a(wd ? {{16{sg && ua[15]}}, ua[15:0]} : ua),
		.op_lo(wd && !div ? {{16{sg && ub[15]}}, ub[15:0]} : ub),
		.op_hi(!div ? 32'd0 : u.cond[1] ? hiin : {32{sg && ub[31]}}),
		.busy(md_busy), .done(md_done), .res_hi(md_hi), .res_lo(md_lo), .ovf(md_ovf));
	always_comb begin
		ovf    = md_ovf || (wd && (sg ? md_lo[31:15] != {17{md_lo[15]}} : md_lo[31:16] != 16'd0));
		md_res = div && wd ? {md_hi[15:0], md_lo[15:0]} : md_lo;
		md_fl  = 5'd0; md_fm = 5'd0;
		if (div) begin
			if (ovf) begin md_fm = 5'b01111; md_fl = {1'b0, ccr[3:2], 2'b10}; end
		end
		else if (!wd && u.cond[1]) begin
			md_fm = 5'b01100;
			md_fl = {1'b0, md_hi[31], {md_hi, md_lo} == 64'd0, 2'b00};
		end
		else if (!wd) begin
			md_fm = 5'b00010;
			md_fl = {3'd0, md_hi != {32{sg && md_lo[31]}}, 1'b0};
		end
	end

	//----------------------------------------------------------------------
	// FPU.  Its results are registered once more: they come late in the clock
	//----------------------------------------------------------------------
	logic        fp_v, fp_fin, fp_dk, fp_tk, fp_x;
	logic [31:0] latch, fp_res;
	always_ff @(posedge clk) if (u1 && u.op == OP_LATCH) latch <= ua;
	generate if (FPU_ON) begin : g_fpu
		logic        hold, dkill, taken, xnext, xcommit, st_kill;
		logic [31:0] res, xaddr;
		logic  [7:0] xvec, mv_slots;
		logic  [3:0] xfmt;
		logic  [2:0] cr_slots;
		logic  [4:0] sv_words, rs_words;
		ap68040_fpif fpif (.clk, .nreset(!rst), .ex_v(fp_v), .sub(u.cond), .fuse(u.sz == SZ_W), .ea_we(u.ea_we), .eal(u.sz == SZ_B),
			.imm(u.imm), .immb(u.imm_b), .av(ua), .bv(ub), .aw(u.w[31:16]), .bw(u.w[15:0]),
			.dw_a(x.alt[31:16]), .dw_b(x.alt[15:0]), .dw_ld(go), .latch(u_rd ? uld : latch), .ea(uea), .pc,
			.safe(1'b1), .adv(!hold), .kill(1'b0), .hold, .res, .dkill, .taken, .xvec, .xfmt, .xnext, .xaddr, .xcommit, .st_kill,
			.mv_slots, .cr_slots, .sv_words, .rs_words);
		always_ff @(posedge clk) begin
			fp_v   <= !rst && (go ? x.un == U_FP : fp_v && hold);
			fp_fin <= !rst && fp_v && !hold;
			fp_res <= res; fp_dk <= dkill; fp_tk <= taken;
			fp_x   <= !rst && fp_v && !hold && xvec != 8'd0;
		end
	end
	else begin : g_nofpu
		assign {fp_v, fp_dk, fp_tk, fp_x, fp_res} = '0;
		always_ff @(posedge clk) fp_fin <= u1 && u.un == U_FP;
	end endgenerate

	//----------------------------------------------------------------------
	// AMMX: T+1 operands, T+2 operation, T+3 its registers are written
	//----------------------------------------------------------------------
	wire logic   am_v = u.un == U_AM;
	logic [31:0] am_r, am_res;
	ap68040_ammx #(.OPR(1)) ammx (.clk, .nreset(!rst), .ex_v(am_v), .sub(u.cond), .opw(u.w[15:0]), .ext(u.w[31:16]),
		.av(ua), .bv(ub), .adv_ex(am_v && c == 3'd2), .res(am_r), .wb_v(am_v && c == 3'd1), .wb_commit(am_v && c == 3'd1));
	always_ff @(posedge clk) am_res <= am_r;

	//----------------------------------------------------------------------
	// control registers; NOP; cache maintenance
	//----------------------------------------------------------------------
	wire logic   ct_v = u.un == U_CT;
	logic [15:8] sr;
	logic [15:0] sr_n;
	logic [31:0] spr;
	typedef enum logic [1:0] {M_IDLE, M_ST, M_REQ, M_INV} mst_t;
	mst_t        ms;
	logic        m_fin;
	assign smode    = sr[13];
	assign master   = sr[12];
	assign inv_v    = ms == M_REQ;
	assign inv_all  = u.imm_b[4];                   // all, or a page
	assign inv_addr = ua[31:6];
	assign m_fin    = (ms == M_ST && !st_busy && !(u.cond == 4'd3 && u.imm_b[7])) || (ms == M_INV && inv_done);
	always_comb begin
		case (u.cond[1:0])
			2'd0:    sr_n = {sr, 3'd0, ccr} & ua[15:0];
			2'd1:    sr_n = {sr, 3'd0, ccr} | ua[15:0];
			2'd2:    sr_n = {sr, 3'd0, ccr} ^ ua[15:0];
			default: sr_n = ua[15:0];
		endcase
		sr_n = sr_n & 16'hFF1F;
		case (u.imm)
			8'h02:   spr = cacr;
			8'h11:   spr = vbr;
			8'h20:   spr = {16'd0, sr, 3'd0, ccr};
			8'h21:   spr = {27'd0, ccr};
			default: spr = 32'd0;
		endcase
		if (u.sz != SZ_L) spr[31:16] = ub[31:16];
		if (u.sz == SZ_B) spr[15:8]  = ub[15:8];
		if (u.op == OP_MDRES) spr = u.cond[0] ? md_lo : md_hi;
	end
	always_ff @(posedge clk) begin
		case (ms)
			M_IDLE:  if (u1 && ct_v && u.op == OP_MISC) ms <= M_ST;
			M_ST:    if (!st_busy) ms <= u.cond == 4'd3 && u.imm_b[7] ? M_REQ : M_IDLE;
			M_REQ:   if (inv_rdy) ms <= M_INV;
			default: if (inv_done) ms <= M_IDLE;
		endcase
		if (u1 && ct_v && u.op == OP_SPW) case (u.imm_b)
			8'h02:   cacr <= ua & 32'h8000_8000;
			8'h11:   vbr  <= ua;
			default: ;
		endcase
		if (u1 && ct_v && u.op == OP_SRLOG) sr <= sr_n[15:8];
		if (rst) begin sr <= 8'h27; cacr <= '0; vbr <= '0; ms <= M_IDLE; end
	end

	//----------------------------------------------------------------------
	// the result
	//----------------------------------------------------------------------
	wire logic md_r = u.op == OP_MDRES;             // the second result of a multiply or divide
	assign fin      = c == 3'd1 || (md_done && div) || div0 || fp_fin || m_fin;
	assign fin_wait = fin && w;
	assign dk       = fp_fin ? fp_dk : md_r ? md_ovf : div && ovf;
	assign tk       = fp_fin && fp_tk;
	always_ff @(posedge clk) begin
		halt <= !rst && (div0 || fp_x);
		case (u.un)
			U_SH: begin
				u_res <= sl_res; u_fl <= sl_fl;
				u_fm  <= shk != 8'd0 ? 5'b10011 : 5'b11111;
			end
			U_MD:    begin u_res <= md_res; u_fl <= md_fl; u_fm <= md_fm; end
			U_FP:    begin u_res <= fp_res; u_fl <= '0;    u_fm <= '0; end
			U_AM:    begin u_res <= am_res; u_fl <= '0;    u_fm <= '0; end
			default: begin u_res <= spr;    u_fl <= sr_n[4:0]; u_fm <= {5{u.op == OP_SRLOG}}; end
		endcase
	end
`ifndef SYNTHESIS
	always_ff @(posedge clk) if (!rst) begin
		if (md_done && !div && c != 3'd1) begin $display("FAIL: units: a product %0d clocks late", c); $finish; end
		if (u1 && (md_busy || (fp_v && u.un != U_FP))) begin $display("FAIL: units: a uop while another is under way"); $finish; end
	end
`endif
endmodule
`default_nettype wire
