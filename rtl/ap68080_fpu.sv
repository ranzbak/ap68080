// SPDX-License-Identifier: GPL-2.0-or-later
// AP68080 FPU arithmetic: 53 mantissa bits, 15 exponent bits, full clock (doc/ARCHITECTURE.md section 9, task T026).
// Ports, operand classes, NaN rules, status and state frames are those of rtl/fpu/ap040_fpu.v (the reference; its
// comments explain the 68040 behaviour).  The datapath is new: ONE pipeline does every add, multiply, normalise,
// align and round.  Ordinary operands ("nice": zero, or an exponent within +-60 of the bias, with no exception
// enabled), infinities and quiet NaNs go through it one a clock; for everything else the state machine classifies the operands, sends them
// through the same stages (marked x) and checks the range of the result.
//   D   register file or memory operand into p1_*   (memory: conversion, extended rounded to 53 bits)
//   P1  forwarding, compare, operand order, exponent difference; the multiplier's input registers
//   P2  far: alignment shift with sticky   near: subtract (exponents at most one apart)     multiply: partial products
//   P3  far: add or subtract               near: count leading zeros                       multiply: three partial sums
//   P4  far: one place left or right       near: shift left                                multiply: last sum
//   P5  round
//   P6  write; forwarded into D (one instruction later into P1)
// An operation may depend on the one issued 5 clocks earlier.
// An infinity or a NaN is known by its two upper exponent bits, which no ordinary operand has both, and by mantissa bit 51: P1 chooses
// the operand that is the result and sends it on as a move.  Exponent bit 15 marks an invalid operation (OPERR): no exception is enabled, so
// only its status and the default NaN are wanted, which P6 makes.
// FINT and FINTRZ are moves (near) whose last place is that of 1.  The mantissa stays where it is: P2 counts the bits below that
// place (fn), P3 makes a mask of them and decides the rounding, P5 adds one behind the last place and clears the mask.  A value
// below 1 gets the exponent of 0.5 and becomes 0, or 1 by the carry.
// FSIN, FCOS, FSINCOS and FTAN (FTRANS_HW) are programs of moves, adds and multiplies in this pipeline (marked u; ap68080_ftrans.sv), started by the
// state machine, which then adds or divides the two halves of the result with the user's rounding as it does an operation of its own.
// Format of a register: {sign, exponent[14:0], mantissa[52:0]}, mantissa[52] = the integer bit.
`default_nettype none
module ap68080_fpu
#(
	parameter PIPE = 1,           // 0: every operation through the state machine (tests)
	parameter bit FINT_HW = 1'b0, // FINT and FINTRZ (else unimplemented, as in the 68040)
	parameter bit FTRANS_HW = 1'b0, // FSIN, FCOS, FSINCOS and FTAN (else unimplemented); a packed operand stays unimplemented
	parameter bit X080 = 1'b0,    // FMOVERZ and FMOVEURZ (else FMOVE)
	parameter bit BANK = 1'b0     // 32 registers: FP8 to FP31 for instructions behind a BANK prefix (`bk`)
)(
	input  wire         clk,
	input  wire         nreset,
	input  wire         ce,

	input  wire         req,         // pulse with the fields valid (held until taken by pdone or the state machine)
	input  wire   [2:0] op_class,
	input  wire   [6:0] opmode,
	input  wire   [2:0] src_fmt,
	input  wire   [4:0] src_r,
	input  wire   [4:0] dst_r,       // the second operand
	input  wire   [4:0] res_r,       // ... and what is written: the same without a third operand
	input  wire         bk,          // no operand from memory and no result may need the FPSP, whose frames have three bits for a register
	input  wire  [95:0] din,         // memory operand, left aligned
	input  wire         din_nice,    // it is an ordinary operand for the pipeline
	output logic        done,
	output wire         accepted,    // past operand classification: only completion or an enabled exception follows
	output wire         wb_ok,       // completes this clock without an enabled exception
	output logic        unimp,       // vector 11
	output logic        unsupp,      // vector 55
	output logic        exc_req,
	output logic  [7:0] exc_vec,
	output logic [95:0] dout,        // store result, left aligned; an integer: in the low bits of the first long word
	output wire   [3:0] fpcc,        // {N,Z,I,NAN}
	input  wire         cp_v,        // the registers of st_ra one and two clocks ago are FPm and FPn of a compare,
	input  wire         cp_t,        // ... an FTST
	output logic  [2:0] cc_e,        // {N,Z,NAN}: its answer, in the next clock and until the next compare
	output logic        cc_eok,      // ... if both are ordinary
	output wire   [2:0] cc_p,        // {N,Z,NAN} of the compare in P2, or of the last one there
	output wire         p1_busy,

	input  wire   [1:0] cr_sel,      // 0 FPIAR, 1 FPSR, 2 FPCR
	input  wire         cr_we,
	input  wire  [31:0] cr_wdata,    // also with a request of class 100, a write of FPCR (src_fmt 4) or FPSR (2) between two operations
	output wire  [31:0] cr_rdata,
	input  wire         bsun_req,
	output wire         bsun_enable,
	input  wire         ia_we,
	input  wire  [31:0] ia_wdata,

	input  wire   [2:0] fm_sel,      // FMOVEM: write fm_sel; the read is register src_r
	input  wire         fm_we,
	/* verilator lint_off UNUSEDSIGNAL */
	input  wire  [95:0] fm_wdata,    // (bits 79:64 of the image are zero)
	/* verilator lint_on UNUSEDSIGNAL */
	output wire  [95:0] fm_rdata,

	input  wire         use_set,     // an instruction that is no operation used the FPU
	output logic        fpu_used,
	input  wire         st_end,      // a store's instruction ends: with no exception enabled the status of an integer, and of a store beside the pipeline, waits for that (the store may fail)
	output wire         pdone,       // the request went into the pipeline (this clock); `done` follows only for the store of an integer
	input  wire   [4:0] src_n, dst_n,        // with n_ld: src_r, dst_r as they will be next clock
	output wire         aok_n, bok_n,        // an instruction issued then may read them
	input  wire         sel_x,       // these flags for src_r and dst_r come from aok_x, bok_x
	input  wire         aok_x,
	input  wire         bok_x,
	input  wire   [6:0] opmode_n,    // with sel_x: the command as it will be next clock
	input  wire   [2:0] op_class_n,
	input  wire   [2:0] src_fmt_n,
	input  wire         n_ld,        // ... they change with this edge
	output wire         taken,       // the request is no longer needed after this clock (pdone, or the state machine has it)
	output wire         nmw,         // the request is in its first pass, or about to be (integer operand): the pipeline takes it within 5 clocks
	output wire   [7:0] wr_n,        // registers written by what is in P1 to P4 next clock, by the low three bits of their numbers
	input  wire   [4:0] st_rn,       // a store of this register, once it is in the register file,
	output logic        st_ok,       // ... raises nothing but INEX2, and rounds as a move does (the next clock)
	input  wire   [9:0] st_ra,       // a register to store: format, register, long word; or FPCR, FPSR: 4 or 2, any, 3
	output logic [31:0] st_rd,
	output logic [31:0] st_r2,       // a double's second long word
	output logic  [7:0] fr_ns,       // register r may hold a denormal or unnormal: an operation that reads it may trap (FP8 to FP31 never do)
	output logic        en0,         // no exception is enabled
	output wire         pbusy,
	output wire         soon,        // it will be done in at most 5 clocks, if the result is in range
	output logic        fstate_unimp,
	output logic [15:0] fstate_cmd1,
	output logic [15:0] fstate_cmd3,
	output logic  [2:0] fstate_stag,
	output logic  [2:0] fstate_dtag,
	output logic  [2:0] fstate_flags, // {E1,E3,T}
	output wire  [95:0] fstate_fpt,
	output wire  [95:0] fstate_et,
	input  wire         fsave_ack,
	input  wire         frestore_idle,
	input  wire         frestore_unimp,
	input  wire         pend_capture,
	output wire   [7:0] cur_vec,
	output wire         frestore_e1_pend,
	input  wire   [7:0] frestore_cusavepc,
	input  wire         frestore_et15,
	input  wire         frestore_fpt15,
	output wire         frestore_resume,
	output logic  [2:0] fstate_grs,
	output logic        fstate_wbte15,
	output logic        fstate_busy,
	output wire  [95:0] fstate_wbt,
	output logic [31:0] fstate_fpiar_c,
	input  wire         frestore_busy,
	input  wire         frestore_we,
	input  wire   [3:0] frestore_wf,
	input  wire  [31:0] frestore_wd,
	input  wire         fp_reset
);

localparam logic [68:0] DEFNAN = {1'b0, 15'h7FFF, {53{1'b1}}};   // the register image of the 68040's default NaN

//------------------------------------------------------------------------------------------------ functions

function automatic logic op_in_hw(input logic [6:0] op);
	case (op)
		7'h00, 7'h40, 7'h44, 7'h18, 7'h58, 7'h5C, 7'h1A, 7'h5A, 7'h5E, 7'h38, 7'h3A,
		7'h22, 7'h62, 7'h66, 7'h28, 7'h68, 7'h6C, 7'h23, 7'h27, 7'h63, 7'h67,
		7'h20, 7'h24, 7'h60, 7'h64, 7'h04, 7'h41, 7'h45: op_in_hw = 1'b1;
		7'h01, 7'h03: op_in_hw = FINT_HW;
		default: op_in_hw = 1'b0;
	endcase
endfunction

function automatic logic is_fint(input logic [6:0] op);
	is_fint = FINT_HW && (op == 7'h01 || op == 7'h03);
endfunction

function automatic logic is_trans(input logic [6:0] op);
	is_trans = FTRANS_HW && (op == 7'h0E || op == 7'h0F || op == 7'h1D || op[6:3] == 4'b0110);
endfunction

localparam logic [2:0] K_MV = 3'd0, K_ADD = 3'd1, K_MUL = 3'd2, K_CMP = 3'd3, K_TST = 3'd4, K_DIV = 3'd5, K_SQ = 3'd6;
function automatic logic [2:0] kind_of(input logic [6:0] op);
	case (op)
		7'h22, 7'h62, 7'h66, 7'h28, 7'h68, 7'h6C: kind_of = K_ADD;
		7'h23, 7'h27, 7'h63, 7'h67:               kind_of = K_MUL;
		7'h38:                                    kind_of = K_CMP;
		7'h3A:                                    kind_of = K_TST;
		7'h20, 7'h24, 7'h60, 7'h64:               kind_of = K_DIV;
		7'h04, 7'h41, 7'h45:                      kind_of = K_SQ;
		default:                                  kind_of = K_MV;
	endcase
endfunction

// {operation (K_MV..K_CMP; FTST is a move), no register write, flip the source sign, clear it}
function automatic logic [4:0] ctl_of(input logic [6:0] op);
	logic [2:0] k;
	k = kind_of(op);
	ctl_of = {(k == K_TST) ? 2'd0 : k[1:0], k == K_CMP || k == K_TST,
	          op == 7'h28 || op == 7'h68 || op == 7'h6C || op == 7'h1A || op == 7'h5A || op == 7'h5E,
	          op == 7'h18 || op == 7'h58 || op == 7'h5C};
endfunction

// (opclass 001: the status of a store, a move that writes no register and no condition codes; 011: a store, the pipeline has those of integers)
// {arithmetic with an integer, which the pipeline takes in two passes; the pipeline takes it when its operands are ordinary, source from memory, no destination operand}
function automatic logic [3:0] q_static(input logic [6:0] op, input logic [2:0] cls, input logic [2:0] fmt);
	logic [2:0] k;
	logic       m, i, h, one;
	k   = kind_of(op);
	one = (k == K_MV) || (k == K_TST);
	i   = (fmt == 3'd0) || (fmt == 3'd4) || (fmt == 3'd6);
	m   = (cls == 3'b010) && (fmt == 3'd1 || fmt == 3'd5 || fmt == 3'd2 || (i && k == K_MV));
	h   = op_in_hw(op) && op != 7'h27 && k != K_DIV && k != K_SQ;
	q_static = {h && cls == 3'b010 && i && k != K_MV, h && (cls[2:1] == 2'b00 || m), m || (cls == 3'b010 && i), one};
	if (cls == 3'b011) q_static = {1'b0, i, 2'b01};       // the store of an integer
endfunction

// rounding precision: 0 extended, 1 single, 2 double (the FPCR's 3 rounds as double); FSGLMUL and FSGLDIV single, FINT extended
function automatic logic [1:0] prec_of(input logic [6:0] op, input logic [1:0] pc);
	if (op == 7'h24 || op == 7'h27) prec_of = 2'd1;
	else if (is_fint(op))           prec_of = 2'd0;
	else if (op[6])                 prec_of = op[2] ? 2'd2 : 2'd1;
	else                            prec_of = (pc == 2'd3) ? 2'd2 : pc;
endfunction

function automatic logic round_up(input logic [1:0] rm, input logic sign, input logic lsb, input logic g, input logic rs);
	case (rm)
		2'b00:   round_up = g && (rs || lsb);
		2'b01:   round_up = 1'b0;
		2'b10:   round_up = sign && (g || rs);
		default: round_up = !sign && (g || rs);
	endcase
endfunction

function automatic logic [7:0] fp_exception_vector(input logic [7:0] ex);
	casez (ex)
		8'b1???????: fp_exception_vector = 8'd48;   // BSUN
		8'b01??????: fp_exception_vector = 8'd54;   // SNAN
		8'b001?????: fp_exception_vector = 8'd52;   // OPERR
		8'b0001????: fp_exception_vector = 8'd53;   // OVFL
		8'b00001???: fp_exception_vector = 8'd51;   // UNFL
		8'b000001??: fp_exception_vector = 8'd50;   // DZ
		default:     fp_exception_vector = 8'd49;   // INEX
	endcase
endfunction

// v >> n, every bit shifted out ORed into bit 0
function automatic logic [55:0] shr_sticky(input logic [55:0] v, input logic [5:0] n);
	logic [55:0] a, b, c;
	logic        sa, sb, sc;
	case (n[5:4])
		2'd0:    begin a = v;                   sa = 1'b0;      end
		2'd1:    begin a = {16'd0, v[55:16]};   sa = |v[15:0];  end
		2'd2:    begin a = {32'd0, v[55:32]};   sa = |v[31:0];  end
		default: begin a = {48'd0, v[55:48]};   sa = |v[47:0];  end
	endcase
	case (n[3:2])
		2'd0:    begin b = a;                   sb = 1'b0;      end
		2'd1:    begin b = {4'd0, a[55:4]};     sb = |a[3:0];   end
		2'd2:    begin b = {8'd0, a[55:8]};     sb = |a[7:0];   end
		default: begin b = {12'd0, a[55:12]};   sb = |a[11:0];  end
	endcase
	case (n[1:0])
		2'd0:    begin c = b;                   sc = 1'b0;      end
		2'd1:    begin c = {1'd0, b[55:1]};     sc = b[0];      end
		2'd2:    begin c = {2'd0, b[55:2]};     sc = |b[1:0];   end
		default: begin c = {3'd0, b[55:3]};     sc = |b[2:0];   end
	endcase
	shr_sticky = {c[55:1], c[0] | sa | sb | sc};
endfunction

// leading zeros of a 64-bit value; bit 6: it is zero
function automatic logic [6:0] clz64(input logic [63:0] v);
	logic [15:0] nz;           // nibble not zero
	logic [31:0] lo;           // its count
	logic  [3:0] nz2;
	logic [15:0] l2;
	for (int i = 0; i < 16; i++) begin
		nz[i] = |v[4*i +: 4];
		lo[2*i +: 2] = v[4*i+3] ? 2'd0 : v[4*i+2] ? 2'd1 : v[4*i+1] ? 2'd2 : 2'd3;
	end
	for (int i = 0; i < 4; i++) begin
		nz2[i] = |nz[4*i +: 4];
		l2[4*i +: 4] = nz[4*i+3] ? {2'd0, lo[8*i+6 +: 2]} : nz[4*i+2] ? {2'd1, lo[8*i+4 +: 2]} :
		               nz[4*i+1] ? {2'd2, lo[8*i+2 +: 2]} : {2'd3, lo[8*i +: 2]};
	end
	clz64 = nz2[3] ? {3'd0, l2[15:12]} : nz2[2] ? {3'd1, l2[11:8]} :
	        nz2[1] ? {3'd2, l2[7:4]}   : {!nz2[0], 2'd3, l2[3:0]};
endfunction

function automatic logic [2:0] frame_tag(input logic n, input logic i, input logic z, input logic u, input logic sd);
	frame_tag = z ? 3'd1 : u ? (sd ? 3'd5 : 3'd4) : n ? 3'd3 : i ? 3'd2 : 3'd0;
endfunction
function automatic logic [15:0] frame_cmd1(input logic [15:0] cmd);   // the 040 stores FSQRT as 5, not 4
	frame_cmd1 = (cmd[15:13] != 3'b011 && cmd[6:0] == 7'h04) ? (cmd | 16'h0001) : cmd;
endfunction
function automatic logic [15:0] frame_cmd3(input logic [15:0] c);
	frame_cmd3 = (c & 16'h03C3) | ((c & 16'h0038) >> 1) | ((c & 16'h0004) << 3);
endfunction
function automatic logic arith5(input logic [6:0] op);
	arith5 = (op[5:4] == 2'b10) || op == 7'h04 || op == 7'h05 || op == 7'h41 || op == 7'h45;
endfunction
function automatic logic [6:0] restore_shift(input logic esign, input logic [14:0] e);
	restore_shift = !(esign && e[14]) ? 7'd0 : (e < 15'h7fc1) ? 7'd64 : (7'd0 - e[6:0]);
endfunction
// a register's (53-bit) value as the 96-bit memory image
function automatic logic [95:0] ximg(input logic s, input logic [14:0] e, input logic [52:0] m);
	ximg = {s, e, 16'd0, m, 11'd0};
endfunction

//------------------------------------------------------------------------------------------------ state

logic [31:0] fpcr, fpsr, fpiar;
localparam int RW = BANK ? 5 : 3, RN = 1 << RW;         // the user's registers
logic  [RN-1:0] fr_valid, fr_nice;
logic  [1:0] rm_q;                 // FPCR's rounding mode; to nearest while a program runs
wire   [1:0] rnd_mode = FTRANS_HW ? rm_q : fpcr[5:4];

localparam logic [4:0] S_IDLE = 5'd0, S_CLS = 5'd1, S_TAG = 5'd2, S_DEC = 5'd3, S_X = 5'd4, S_LD = 5'd5, S_WB = 5'd6,
                       S_DIV = 5'd7, S_INJ = 5'd8, S_UNF = 5'd9, S_USH = 5'd10, S_CAP = 5'd11,
                       S_SD = 5'd13, S_STDONE = 5'd16, S_RS0 = 5'd17, S_RSH = 5'd18,
                       S_RSB = 5'd19, S_RSA = 5'd20, S_RSL = 5'd21, S_T0 = 5'd22, S_TU = 5'd23;
logic  [4:0] fst;
logic        idle_r, wb_r, acc_r;  // fst == S_IDLE, fst == S_WB, accepted: kept with the state

// the operation of the state machine
logic  [2:0] r_cls, r_fmt;
logic [RW-1:0] r_dst;
logic        r_bk;
logic  [6:0] r_op;
logic [95:0] r_din;
logic  [2:0] r_k;
logic        r_hw, r_dy, r_a5, r_int, r_nrm, r_res, r_un2;
logic        r_tr, r_c, r_prog;    // FSIN, FCOS, FSINCOS, FTAN; the result now is a cosine; the program has run
wire         r_tsc = r_op[5];      // of these: FSINCOS (the cosine first, then the sine)
wire         r_tan = !r_op[5] && r_op[1] && r_op[0];
wire         r_more = r_tr && r_c && r_tsc;
logic        r_st, r_mem, r_pk, r_cr, r_x, r_sd;     // store; memory source, a packed one, FMOVECR; format X, S or D
logic  [2:0] r_xk;                 // what S_X does with the result
localparam logic [2:0] X_OP = 3'd0, X_NRM = 3'd1, X_INT = 3'd2, X_SD = 3'd3, X_RSA = 3'd4, X_RSB = 3'd5;
logic        a_n, a_i, a_z, a_u, a_sn, a_p2, b_n, b_i, b_z, b_u, b_sn;   // operand classes
wire         r_dn = BANK && r_bk && a_u && !r_nrm;       // S_DEC: a denormal operand is normalised first, whole, and classified again
logic [15:0] sh_cmd;               // the operation's shadow, for the state frames
logic [95:0] sh_src, sh_dst;
logic  [2:0] sh_stag, sh_dtag;
logic        cap_unimp, cap_t, cap_e1, cap_pk;
logic        fstate_e1, pcap_q;
logic  [7:0] pcap_v;

// the result before it is rounded (the frames' WBTEMP; the operand of a denormalising or integer shift)
logic        w_s, w_up;
logic [17:0] w_e;
logic [52:0] w_m;
logic  [2:0] w_g;
// (the round bit is shown in the sticky one: a quotient below 1 has only one true bit after its 53)
wire  [95:0] w_img = {w_s, w_e[14:0], 16'd0, w_m, w_g[2], 1'b0, |w_g[1:0], 7'd0, w_up};

// A state frame's operands and WBTEMP have no registers of their own: they stay in the shadow and the result above
// until FSAVE has read them, and FRESTORE writes them there. Every command that changes these also ends the frame
// (fstate_unimp) when it is taken in, and both frames FRESTORE knows write all the words they have.
logic  [7:0] w_x;                  // WBTEMP's bits 9 and 7 to 1: zero unless FRESTORE wrote them
assign fstate_et  = sh_src;
assign fstate_fpt = sh_dst;
assign fstate_wbt = {w_img[95:10], w_x[7], w_img[8], w_x[6:0], w_img[0]};

// what S_INJ loads into P2
logic        x_s, x_near, x_st, x_sgl;
logic  [1:0] x_pr;
logic        x_sg;                 // FSGLMUL, FSGLDIV: single significand, extended exponent
logic [17:0] x_e;
logic  [5:0] x_sh;
logic [17:0] x_d;                  // a shift count before it is limited
logic  [1:0] x_q;                  // what goes into its larger operand:
localparam logic [1:0] Q_0 = 2'd0, Q_DV = 2'd1, Q_RSA = 2'd2, Q_RSB = 2'd3;     // nothing, the quotient or root, an operand of a frame
logic        dv_run;               // fst == S_DIV
wire         dv_sq = !r_op[5] && !r_op[3];      // (of FDIV, FSQRT and FTAN)
wire         dv_last, dv_neg, dv_nz;
wire  [55:1] dv_q;

// the state machine's result
logic        a_s, at_n, at_i, at_z;
logic [14:0] a_e;
logic [52:0] a_m;
logic  [2:0] a_sel;
localparam logic [2:0] A_P6 = 3'd0, A_A = 3'd1, A_B = 3'd2, A_MAX = 3'd3, A_ZERO = 3'd4, A_INF0 = 3'd5, A_DNAN = 3'd6, A_ONE = 3'd7;

//------------------------------------------------------------------------------------------------ pipeline registers

logic        p1_v, p2_v, p3_v, p4_v, p5_v, p6_v;        // an instruction of the pipeline
logic        p1_x, p2_x, p3_x, p4_x, p5_x, p6_x;        // an operation of the state machine
logic        p1_u, p2_u, p3_u, p4_u, p5_u, p6_u;        // one of a program
localparam int DW = FTRANS_HW || BANK ? 5 : 3;          // registers: FP0 to FP7, or FP31; those of a program (u) have the numbers from 8 on
localparam int RA = DW + 32'(FTRANS_HW && BANK);        // ... and with BANK the upper half of the register file
logic [DW-1:0] p1_d, p2_d, p3_d, p4_d, p5_d, p6_d;
logic        p1_nw, p2_nw, p3_nw, p4_nw, p5_nw, p6_nw;  // no register write (FCMP, FTST)
logic        p1_so, p2_so, p3_so, p4_so, p5_so, p6_so;  // the status of a store: no condition codes either, but INEX2
logic        p1_io, p2_io, p3_io, p4_io, p5_io, p6_io;  // an integer to store: P2 shifts it, P3 rounds, P4 looks at its range and writes dout
logic  [2:0] p1_if, p2_if, p3_if, p4_if;                // ... unsigned, a word or a byte, a byte
logic        p2_in, p3_in, p4_in;                       // ... it is a NaN (and far too large): its upper bits are the result
logic        p2_big, p3_hi, p4_hi, p5_iov, p6_iov;      // ... it is far too large; has bits above the 32; does not fit
logic [32:0] p4_i;
logic  [3:0] i_st;                                      // a store's status that waits for its END: there is one, SNAN, OPERR, INEX2
logic  [1:0] st_n;                                      // ENDs that were here before their status (class 001: the store does not wait for it)
wire         st_w = p6_v && p6_so && st_n == 2'd0 && !st_end;       // P6 has a status that must wait
logic        p1_sgl, p2_sgl, p3_sgl, p4_sgl, p5_sgl;
logic  [1:0] p1_k;
logic        p1_fi, p2_fi, p3_fi, p1_rz, p2_rz, p3_rz;  // FINT or FINTRZ of a number with a fraction; FINTRZ
logic        p3_lo, p4_ix, p5_ix;                       // it is below 1; its fraction is not zero
logic  [5:0] p3_fn;                                     // the bits below the last place: also 29 for single
logic [52:0] p4_mask, p5_mask;
logic  [1:0] p2_rm, p3_rm, p4_rm, p5_rm;                // the rounding mode of an operation's own place: FPCR may be written behind it
logic        p1_uf;                                     // a last operation of a program: it has the user's mode, of FTAN's two the first one before the program is over
logic        p1_neg, p1_abs, p1_ni, p1_af, p1_bf;
logic        p1_as, p1_bs;
logic [16:0] p1_ae, p1_be;
logic [52:0] p1_am, p1_bm;
logic        p2_near, p2_mul, p2_es, p2_st, p2_bo, p2_sx, p3_near, p3_mul, p3_es, p3_st, p3_sx, p4_near, p4_mul, p4_es, p4_st, p4_sx;
logic        p2_s, p3_s, p4_s, p5_s, p6_s, p2_z, p3_z, p4_z, p5_z, p6_z;
logic [17:0] p2_e, p3_e, p4_e, p5_e;
logic [16:0] p6_e;
logic [52:0] p2_bm, p2_sm, p3_bm, p5_m, p6_m;
logic  [1:0] p2_bg;
logic  [2:0] p2_sg;
logic  [5:0] p2_sh, p4_lz;
logic [55:0] p3_sv;
logic [54:0] p3_nm, p4_nm;
logic [56:0] p4_fs;
logic        p4_none, p4_fok, p4_hok;
logic  [9:0] p4_el;
logic        p5_g, p5_r, p6_inx, p6_up, p6_c, p6_gt, p6_eq, p6_lt, p6_nice;
logic  [9:0] p5_st;

// what P6 will write for FCMP and FTST is known in P2
logic  [2:0] cc_q;
wire         cp_2 = p2_v && p2_nw && !p2_so && !p2_io;
assign       cc_p = cp_2 ? {p2_s, p2_z, &p2_e[14:13] && p2_bm[51]} : cc_q;
assign       p1_busy = p1_v;
always_ff @(posedge clk) if (ce) cc_q <= cc_p;

assign pbusy = p1_v | p2_v | p3_v | p4_v | p5_v | p6_v;

//------------------------------------------------------------------------------------------------ register file

// the program: the word in D
logic        tr_on;                // fst == S_TU: D has the program's operands
logic        u_v, u_fin, u_neg, u_sgl, u_fi, u_af, u_bf, u_cv;
logic  [1:0] u_k;
logic [DW-1:0] u_a, u_b, u_d, u_cd;
logic [68:0] u_c;
// x below 2^-63 (once it is normalised), or none of its bits among the 53: the result is x, or 1
wire         tiny     = !p1_am[52] || p1_ae[16] || (!p1_ae[14] && !(&p1_ae[13:6]));
wire         tr_start = FTRANS_HW && fst == S_T0 && !tiny;
wire         tr_fin   = tr_on && u_fin && u_d[0] == r_tan;
generate
	if (FTRANS_HW) begin : g_ftrans
		ap68080_ftrans ftrans (.clk(clk), .nreset(nreset), .ce(ce), .start(tr_start), .both(r_tsc || r_tan),
			.big(p1_ae[14] && |p1_ae[9:4]), .row(p1_ae[9:4] & {6{p1_ae[14]}}), .quarter(r_c && !r_tsc), .tail(fst == S_DEC && r_prog && r_k != K_DIV), .run(tr_on),
			.n(p6_m[8:0]), .fin(u_fin), .v(u_v), .neg(u_neg), .sgl(u_sgl), .fi(u_fi), .af(u_af), .bf(u_bf), .cv(u_cv), .k(u_k),
			.a(u_a), .b(u_b), .d(u_d), .cd(u_cd), .c(u_c));
	end
	else begin : g_no_ftrans
		assign {u_fin, u_v, u_neg, u_sgl, u_fi, u_af, u_bf, u_cv, u_k, u_a, u_b, u_d, u_cd, u_c} = '0;
	end
endgenerate

logic        pend_we, cls_v;
logic [RA-1:0] pend_wa;
logic [68:0] pend_wd;
logic [68:0] bank_a, bank_b;
wire         p6_w = p6_v && !p6_nw;
wire  [68:0] p6_val = {p6_s, p6_e[14:0], p6_m};
wire         en_any = |(fpsr[15:8] & fpcr[15:8]);
// (with INEX2 or UNFL enabled 68040.library writes the register, too)
wire         en_tr  = FTRANS_HW && r_tr && !(fpsr[14] && fpcr[14]) && !(fpsr[13] && fpcr[13]);
wire         wb_we  = wb_r && (!en_any || en_tr) && r_k != K_CMP && r_k != K_TST;
wire         rf_we  = p6_w || wb_we || fm_we;
wire [RW-1:0] rf_wa = p6_w ? p6_d[RW-1:0] : wb_r ? r_dst : RW'(fm_sel);

// FMOVERZ and FMOVEURZ, stores that cut whatever the FPCR says
function automatic logic is_rz(input logic [6:0] op);
	is_rz = X080 && (op | 7'h02) == 7'h03;
endfunction

// FMOVEM into a register: to nearest; a NaN is cut, its lost bits kept as a one in the last place (so it stays a NaN)
wire         fr_sp = &fm_wdata[94:80];
wire         fr_up = !fr_sp && fm_wdata[10] && (|fm_wdata[9:0] || fm_wdata[11]);
wire  [53:0] fr_mi = {1'b0, fm_wdata[63:11]} + {53'd0, fr_up};
wire  [68:0] fm_val = {fm_wdata[95], fr_mi[53] ? fm_wdata[94:80] + 15'd1 : fm_wdata[94:80],
                       fr_mi[52] | fr_mi[53], fr_mi[51:1], fr_mi[0] | (fr_sp && |fm_wdata[10:0])};

localparam logic [RA-1:0] U_REG = RA > DW ? RA'(32) : '0;
wire [RA-1:0] rd_a = tr_on ? U_REG | RA'(u_a) : RA'(src_r[RW-1:0]);
wire [RA-1:0] rd_b = tr_on ? U_REG | RA'(u_b) : RA'(dst_r[RW-1:0]);
wire         a_val = tr_on || fr_valid[src_r[RW-1:0]];
wire         b_val = tr_on || fr_valid[dst_r[RW-1:0]];
wire         p6_t = p6_w || p6_u;
ap68080_fpu_rf #(.AW(RA)) rf (.clk(clk), .we(ce && pend_we), .wa(pend_wa), .wd(pend_wd),
                   .ra(rd_a), .rda(bank_a), .rb(rd_b), .rdb(bank_b));

always_ff @(posedge clk)
	if (!nreset) begin pend_we <= 1'b0; cls_v <= 1'b0; end
	else if (ce) begin
		pend_we <= rf_we || p6_u || u_cv;
		cls_v   <= rf_we && !p6_w;     // its class is decided next clock, from the write register
	end
always_ff @(posedge clk) if (ce) begin
	pend_wa <= p6_u ? U_REG | RA'(p6_d) : u_cv ? U_REG | RA'(u_cd) : RA'(rf_wa);
	pend_wd <= p6_t ? p6_val : wb_r ? {a_s, a_e, a_m} : tr_on ? u_c : fm_val;
end

// the read ports, with what P6 and the write register hold; the state machine takes P6 back into P1 with rld_a, rld_b
wire         rld_a, rld_b;
wire         a6 = rld_a || (p6_t && p6_d == rd_a[DW-1:0]);
wire         b6 = rld_b || (p6_t && p6_d == rd_b[DW-1:0]);
wire         ap = pend_we && pend_wa == rd_a;
wire         bp = pend_we && pend_wa == rd_b;
wire  [68:0] rf_a = a6 ? p6_val : ap ? pend_wd : a_val ? bank_a : DEFNAN;
wire  [68:0] rf_b = b6 ? p6_val : bp ? pend_wd : b_val ? bank_b : DEFNAN;
assign fm_rdata = ximg(rf_a[68], rf_a[67:53], rf_a[52:0]);

// a register that is stored beside the pipeline: read once it is in the register file (`wr_n`).  Its exponent is in single's range (st_ok), all ones, or it is extended
logic  [68:0] st_q;
wire [RW-1:0] st_r  = st_ra[2 +: RW];
wire   [68:0] st_v  = fr_valid[st_r] ? st_q : DEFNAN;
wire          pend_u = BANK ? pend_wa[RA-1] && RA > DW : 5'(pend_wa) >= 5'd8;       // the register of a program
wire          st_up = !(&st_v[67:66]) && round_up(rnd_mode, st_v[68], st_v[29], st_v[28], |st_v[27:0]);
ap68080_lutram #(.AW(RW), .DW(69)) rf_st (.clk(clk), .we(ce && pend_we && !pend_u), .wa(pend_wa[RW-1:0]), .wd(pend_wd), .ra(st_r), .q(st_q));
assign st_r2 = st_v[31:0];
always_comb
	casez ({st_ra[9:7], st_ra[1:0]})
		{3'd0, 2'd0}, {3'd4, 2'd0}, {3'd6, 2'd0}: st_rd = dout[95:64];     // an integer, which went through the pipeline
		{3'b1??, 2'd3}: st_rd = fpcr;                         // (no store has a fourth long word)
		{3'b0??, 2'd3}: st_rd = fpsr;
		{3'd1, 2'd0}: st_rd = {st_v[68], {st_v[67], st_v[59:53], st_v[51:29]} + {30'd0, st_up}};
		{3'd5, 2'd0}: st_rd = {st_v[68], st_v[67], st_v[62:53], st_v[51:32]};
		{3'd5, 2'd1}: st_rd = st_v[31:0];
		{3'd2, 2'd0}: st_rd = {st_v[68:53], 16'd0};
		{3'd2, 2'd1}: st_rd = st_v[52:21];
		default:      st_rd = {st_v[20:0], 11'd0};
	endcase
logic [RN-1:0] okv;                // register r may be read by an instruction issued now (used without sel_x, and in the checks)
// FCMP and FTST for the FBcc right behind them.  Ordinary exponents are within +-60 of the bias or all ones, a zero is 0: these bits give the order
typedef struct packed { logic ok, s, i; logic [6:0] e; logic [51:0] m; } cmp_t;
cmp_t        c_a, c_b;             // the source, the destination
logic        c_az;                 // the source is zero
wire         c_na = c_a.i && c_a.m[51];
wire         c_nb = c_b.i && c_b.m[51] && !cp_t;
wire         c_gt = {c_a.i, c_a.e, c_a.m} > {c_b.i, c_b.e, c_b.m};
wire         c_eq = {c_a.i, c_a.e, c_a.m} == {c_b.i, c_b.e, c_b.m};
always_ff @(posedge clk) if (ce) begin
	c_a <= '{ok: fr_nice[st_r], s: st_v[68], i: st_v[66] && st_v[67], e: {st_v[67], st_v[58:53]}, m: st_v[51:0]};
	c_az <= !st_v[52] && !st_v[66];
	c_b <= c_a;
	if (cp_v) begin
		cc_e[2] <= cp_t ? c_a.s : c_a.s != c_b.s ? c_b.s : c_gt ^ c_b.s;
		cc_e[1] <= !c_na && !c_nb && (cp_t ? c_az : c_eq && (c_az || c_a.s == c_b.s));
		cc_e[0] <= c_na || c_nb;
		cc_eok  <= c_a.ok && (c_b.ok || cp_t);
	end
end
// (the register is at rest: for an operation that is on its way nothing is written later than this looks)
logic  st_nc;
assign st_ok = st_nc && !fstate_unimp && !fstate_e1 && !fstate_busy;
always_ff @(posedge clk) if (ce) st_nc <= fr_nice[st_rn[RW-1:0]];

//------------------------------------------------------------------------------------------------ issue

logic        req_pend;
wire         rq = req || req_pend;
logic  [3:0] qs_q;
always_ff @(posedge clk) if (n_ld) qs_q <= q_static(opmode_n, op_class_n, src_fmt_n);
wire   [3:0] qs = sel_x ? qs_q : q_static(opmode, op_class, src_fmt);
wire         q_aok = qs[1] ? din_nice : sel_x ? aok_x : okv[src_r[RW-1:0]];
wire         q_bok = qs[0] || (sel_x ? bok_x : okv[dst_r[RW-1:0]]);
// An integer operand goes through the pipeline by itself first, which normalises it (nm: this pass is in P1 ... P5).  The operation follows it
// as any that needs the result before, but reads nothing from the register file (nm[4]).  Only this one needs the other operand
wire         can   = (PIPE != 0) && ce && rq && idle_r && !frestore_unimp && !fstate_unimp && !fstate_e1 && !fstate_busy && en0;
wire         can_q = can && q_aok && q_bok;
logic  [4:0] nm;
wire         pipe_issue = can_q && (qs[2] || nm[4]);
wire         cr_iss  = rq && idle_r && op_class == 3'b100;
assign pdone    = pipe_issue || cr_iss;
// (with the other operand still in the pipeline: the result of that is no denormal, whatever comes.  At rest and not ordinary it goes to the state machine)
wire         d_fly = (p1_v && !p1_nw && p1_d[RW-1:0] == dst_r[RW-1:0]) || (p2_v && !p2_nw && p2_d[RW-1:0] == dst_r[RW-1:0]) || (p3_v && !p3_nw && p3_d[RW-1:0] == dst_r[RW-1:0]) ||
                     (p4_v && !p4_nw && p4_d[RW-1:0] == dst_r[RW-1:0]) || (p5_v && !p5_nw && p5_d[RW-1:0] == dst_r[RW-1:0]);
assign       nmw = can && qs[3] && (q_bok || d_fly);
wire         go_res = frestore_unimp && frestore_resume;
wire         fsm_acc = rq && idle_r && op_class != 3'b100 && !pbusy && !(can_q && (qs[2] || qs[3])) && !cls_v && !go_res;
assign taken    = pdone || fsm_acc;

// registers with a write in P1-P4, in P5, in P6 next clock (FCMP and FTST write none)
wire         p1_w_n = pipe_issue && !op_class[0] && !(kind_of(opmode) == K_CMP || kind_of(opmode) == K_TST);
wire   [7:0] pb14_n = ({7'd0, p1_w_n} << res_r[2:0]) | ({7'd0, p1_v && !p1_nw} << p1_d[2:0]) |
                      ({7'd0, p2_v && !p2_nw} << p2_d[2:0]) | ({7'd0, p3_v && !p3_nw} << p3_d[2:0]);
assign       wr_n   = pb14_n;

// a result will be ordinary (exponent before rounding 16324..16442), infinite or a quiet NaN
wire         p5_nice_n = p4_z || (p4_near ? p4_none || (p4_hok && !p4_el[9] && p4_el[8:0] >= {3'd0, p4_lz}) : p4_fok);
wire         p6_nice_n = p5_z || (p5_e >= 18'd16324 && p5_e <= 18'd16442) || &p5_e[14:13];
wire         pend_mz   = pend_wd[51:0] == 52'd0;
wire         pend_nice = (&pend_wd[67:53]) ? pend_wd[51] || pend_mz
                         : pend_wd[52] ? (pend_wd[67:53] >= 15'd16323 && pend_wd[67:53] <= 15'd16443)
                                       : (pend_mz && pend_wd[67:53] == 15'd0);          // (a store takes the exponent of a zero as it is)
// (asked for by register: the late signals meet two compares and not a flag for each register)
function automatic logic rdy(input logic [RW-1:0] r);
	rdy = !((p1_w_n && res_r[RW-1:0] == r) || (p1_v && !p1_nw && p1_d[RW-1:0] == r) || (p2_v && !p2_nw && p2_d[RW-1:0] == r) || (p3_v && !p3_nw && p3_d[RW-1:0] == r)) &&
	      (p4_v && !p4_nw && p4_d[RW-1:0] == r ? p5_nice_n : p5_v && !p5_nw && p5_d[RW-1:0] == r ? p6_nice_n : fp_reset && 5'(r) < 5'd8 ? 1'b1 :
	       rf_we && rf_wa == r ? p6_w && p6_nice : cls_v && pend_wa[RW-1:0] == r ? pend_nice : fr_nice[r]);
endfunction
assign aok_n = n_ld ? rdy(src_n[RW-1:0]) : rdy(src_r[RW-1:0]);
assign bok_n = n_ld ? rdy(dst_n[RW-1:0]) : rdy(dst_r[RW-1:0]);

always_ff @(posedge clk)
	if (!nreset) begin
		p1_v <= 1'b0; p2_v <= 1'b0; p3_v <= 1'b0; p4_v <= 1'b0; p5_v <= 1'b0; p6_v <= 1'b0;
		okv <= RN'(8'hFF); fr_nice <= RN'(8'hFF); fr_ns <= 8'd0; fr_valid <= ~RN'(8'hFF);        // (the default NaN; FP8 to FP31 have what they had)
		req_pend <= 1'b0; nm <= 5'd0;
		p1_u <= 1'b0; p2_u <= 1'b0; p3_u <= 1'b0; p4_u <= 1'b0; p5_u <= 1'b0; p6_u <= 1'b0;
	end
	else if (ce) begin
		p1_u <= tr_start || (tr_on && u_v); p2_u <= p1_u; p3_u <= p2_u; p4_u <= p3_u; p5_u <= p4_u; p6_u <= p5_u;
		p1_v <= pipe_issue; p2_v <= p1_v; p3_v <= p2_v; p4_v <= p3_v; p5_v <= p4_v; p6_v <= p5_v;
		for (int r = 0; r < RN; r++) okv[r] <= rdy(RW'(r));
		req_pend <= rq && !taken;
		nm <= {nm[3:0], can && qs[3] && nm == 5'd0} & {5{idle_r}};
		if (cls_v) begin fr_nice[pend_wa[RW-1:0]] <= pend_nice; if (5'(pend_wa) < 5'd8) fr_ns[pend_wa[2:0]] <= !pend_wd[52] && |pend_wd[51:0] && pend_wd[67:53] != 15'h7FFF; end
		if (rf_we) begin fr_nice[rf_wa] <= p6_w && p6_nice; if (5'(rf_wa) < 5'd8) fr_ns[rf_wa[2:0]] <= !p6_w; fr_valid[rf_wa] <= 1'b1; end
		if (fp_reset) begin fr_nice[7:0] <= 8'hFF; fr_ns <= 8'd0; fr_valid[7:0] <= 8'd0; end
	end

//------------------------------------------------------------------------------------------------ D: the operands

// the memory operand in the working format; an extended one rounded by the FPCR's mode (no status)
logic [16:0] q_e;
logic [52:0] q_m;
wire  [31:0] q_i  = (src_fmt == 3'd0) ? din[95:64] : (src_fmt == 3'd4) ? {din[95:80], 16'd0} : {din[95:88], 24'd0};
wire  [31:0] q_in = (q_i ^ {32{din[95]}}) + {31'd0, din[95]};
wire         q_xs = &din[94:80];
wire         q_xu = !q_xs && round_up(rnd_mode, din[95], din[11], din[10], |din[9:0]);
wire  [53:0] q_xm = {1'b0, din[63:11]} + {53'd0, q_xu};
wire  [16:0] q_e1 = {2'd0, din[94:80]} + 17'd1;
wire         q_int = (src_fmt == 3'd0) || (src_fmt == 3'd4) || (src_fmt == 3'd6);
always_comb
	case (src_fmt)
		3'd1: begin                                   // single; a denormal keeps integer bit 0
			q_e = (&din[94:87]) ? 17'h7FFF : {9'd0, din[94:88], din[87] | ~|din[94:87]} + 17'd16256;
			q_m = {|din[94:87] && !(&din[94:87]), din[86:64], 29'd0};
		end
		3'd5: begin                                   // double
			q_e = (&din[94:84]) ? 17'h7FFF : {6'd0, din[94:85], din[84] | ~|din[94:84]} + 17'd15360;
			q_m = {|din[94:84] && !(&din[94:84]), din[83:32]};
		end
		3'd0, 3'd4, 3'd6: begin                       // integer: P4 normalises it
			q_e = (src_fmt == 3'd0) ? 17'd16414 : (src_fmt == 3'd4) ? 17'd16398 : 17'd16390;
			q_m = {q_in, 21'd0};
		end
		default: begin
			q_e = q_xm[53] ? q_e1 : {2'd0, din[94:80]};    // (not a second carry chain behind the first)
			q_m = {q_xm[52] | q_xm[53], q_xm[51:1], q_xm[0] | (q_xs && |din[10:0])};
		end
	endcase

wire         chop = (fst == S_DEC) && x_sg && r_k == K_MUL && !(a_n || a_i || b_n || b_i) && !r_dn;    // FSGLMUL: 24-bit factors
always_ff @(posedge clk) if (ce) begin
	if (idle_r || rld_a || tr_on) begin
		p1_as <= (idle_r && op_class == 3'b010) ? din[95] : rf_a[68];
		p1_ae <= (idle_r && op_class == 3'b010) ? q_e : rld_a ? p6_e : {2'd0, rf_a[67:53]};
		p1_am <= (idle_r && op_class == 3'b010) ? q_m : rf_a[52:0];
	end
	if (idle_r || rld_b || tr_on) begin
		p1_bs <= rf_b[68];
		p1_be <= rld_b ? p6_e : {2'd0, rf_b[67:53]};
		p1_bm <= rf_b[52:0];
	end
	if (chop) begin p1_am[28:0] <= 29'd0; p1_bm[28:0] <= 29'd0; end
	if (tr_start && p1_ae[14]) p1_ae[13:10] <= 4'd0;     // from 2^1025 on (no double is) the constants have no row: another x of that mantissa
	if (idle_r) begin
		p1_d <= DW'(res_r[RW-1:0]);
		{p1_k, p1_nw, p1_neg, p1_abs} <= ((qs[3] && !nm[4]) || op_class == 3'b011) ? 5'd0 : ctl_of(opmode);
		p1_so  <= op_class == 3'b001;
		if (op_class[0]) p1_nw <= 1'b1;
		p1_io  <= op_class == 3'b011 && !go_res;       // (then op_class is an older command's)
		p1_if  <= {is_rz(opmode) && opmode[1], src_fmt[2:1]};
		p1_sgl <= prec_of(opmode, fpcr[7:6]) == 2'd1 && !(qs[3] && !nm[4]);
		p1_ni  <= op_class == 3'b010 && q_int && !nm[4];
		p1_fi  <= is_fint(opmode) && !(op_class == 3'b010 && q_int) && op_class != 3'b011;
		p1_rz  <= op_class == 3'b011 ? is_rz(opmode) : opmode[1];
		p1_af  <= op_class == 3'b010 ? nm[4] : p5_v && !p5_nw && p5_d[RW-1:0] == src_r[RW-1:0];
		p1_bf  <= p5_v && !p5_nw && p5_d[RW-1:0] == dst_r[RW-1:0];
	end
	else if (fst == S_CLS && !p1_io) begin
		// the state machine's operation; first a source integer is normalised by a move of its own
		{p1_k, p1_nw, p1_neg, p1_abs} <= (r_int && !r_nrm) ? 5'd0 : ctl_of(r_op);
		p1_ni  <= r_int && !r_nrm;
		p1_af  <= 1'b0;                      // (nm[4] when the state machine took it)
		p1_fi  <= is_fint(r_op) && !(r_int && !r_nrm);
		p1_rz  <= r_op[1];
		p1_sgl <= !(r_int && !r_nrm) && prec_of(r_op, fpcr[7:6]) == 2'd1;
	end
	else if ((FTRANS_HW || BANK) && fst == S_DEC) begin
		p1_ni <= (r_tr && a_u) || r_dn;      // a denormal is normalised by a move, as an integer, whole
		if ((r_tr && a_u) || r_dn) p1_sgl <= 1'b0;
		if (r_dn) {p1_k, p1_nw, p1_neg, p1_abs, p1_fi} <= '0;
	end
	else if (tr_start) begin             // x into the program's first register, whole
		p1_d   <= DW'(8);
		p1_sgl <= 1'b0;
		p1_ni  <= 1'b0;
	end
	else if (FTRANS_HW && fst == S_T0) p1_sgl <= x_pr == 2'd1;
	else if (tr_on) begin
		p1_d <= u_d;
		{p1_k, p1_nw, p1_neg, p1_abs} <= {u_k, 1'b0, u_neg, 1'b0};
		p1_sgl <= u_fin ? x_pr == 2'd1 : u_sgl;
		{p1_ni, p1_fi, p1_rz, p1_af, p1_bf} <= {1'b0, u_fi, 1'b0, u_af, u_bf};
	end
end

//------------------------------------------------------------------------------------------------ P1

wire         s1_as = p1_af ? p6_s : p1_as;
wire         s1_bs = p1_bf ? p6_s : p1_bs;
wire  [16:0] p6_ef = {p6_e[16], p6_e[16] && p6_e[15], p6_e[14:0]};      // (without the mark of an invalid operation)
wire  [16:0] s1_ae = p1_af ? p6_ef : p1_ae;
wire  [16:0] s1_be = p1_io ? 17'd16435 : p1_bf ? p6_ef : p1_be;          // (of an integer: how far it is to the place of 1)
wire  [52:0] s1_am = p1_af ? p6_m : p1_am;
wire  [52:0] s1_bm = p1_bf ? p6_m : p1_bm;
wire         s1_ao = p1_v && &s1_ae[14:13];                 // infinite or a NaN
wire         s1_bo = p1_v && &s1_be[14:13] && p1_k != 2'd0;
wire         s1_an = s1_ao && s1_am[51];                    // a NaN
wire         s1_bn = s1_bo && s1_bm[51];
wire         s1_o  = s1_ao || s1_bo;
wire         s1_n  = s1_an || s1_bn;
wire         s1_az = p1_x ? a_z : !s1_am[52] && !s1_ao;
wire         s1_bz = p1_x ? b_z : !s1_bm[52] && !s1_bo;
wire         s1_sa = (s1_as && !p1_abs) ^ p1_neg;
wire  [69:0] s1_ka = {!s1_ae[16], s1_ae[15:0], s1_am};      // signed exponent, mantissa: ordered as unsigned
wire  [69:0] s1_kb = {!s1_be[16], s1_be[15:0], s1_bm};
wire         s1_gt = s1_ka > s1_kb;
wire         s1_eq = s1_ka == s1_kb;
wire         s1_ii = p1_x ? a_i && b_i : s1_ao && s1_bo;    // both infinite
wire         s1_mv = (p1_k == 2'd0);
wire         aswap = !p1_io && (s1_mv || s1_bz || ((s1_ao && s1_bo) ? s1_an && !s1_bn : !s1_az && s1_gt));    // the source is the larger operand, or the result
wire  [16:0] s1_d1 = s1_ae - s1_be;
wire  [16:0] s1_d2 = s1_be - s1_ae;
wire         s1_es = (p1_k == 2'd1) && (s1_sa != s1_bs) && !s1_o;
wire         s1_iv = !s1_n && ((p1_k == 2'd1 && s1_ao && s1_bo && s1_sa != s1_bs) || (p1_k == 2'd2 && ((s1_ao && s1_bz) || (s1_bo && s1_az))));      // OPERR
wire         inj   = (fst == S_INJ);
logic [52:0] mul_x, mul_y;
logic [54:0] qv;
always_comb
	case (x_q)
		Q_DV:    qv = dv_q;
		Q_RSA:   qv = {sh_src[63:12], sh_src[11] | (&sh_src[94:80] && |sh_src[10:0]), sh_src[10:9] & {2{!(&sh_src[94:80])}}};
		Q_RSB:   qv = {sh_dst[63:12], sh_dst[11] | (&sh_dst[94:80] && |sh_dst[10:0]), sh_dst[10:9] & {2{!(&sh_dst[94:80])}}};
		default: qv = 55'd0;
	endcase

always_ff @(posedge clk) if (ce) begin
	mul_x   <= s1_am;
	mul_y   <= s1_bm;
	p2_d    <= p1_d;
	p2_nw   <= p1_nw && !inj;
	p2_so   <= p1_so && !inj; p3_so <= p2_so; p4_so <= p3_so; p5_so <= p4_so; p6_so <= p5_so;
	p2_sgl  <= inj ? x_sgl : p1_sgl && !s1_o;
	p2_mul  <= !inj && p1_k == 2'd2 && !s1_o;
	p2_es   <= !inj && s1_es;
	p2_near <= inj ? x_near : (p1_ni || (p1_fi && !s1_o) || (s1_es && (aswap ? s1_d1[16:1] == 16'd0 : s1_d2[16:1] == 16'd0)));
	p2_fi   <= p1_fi && !inj && !s1_o; p2_rz <= p1_rz || (p1_io && s1_an);
	p2_sx   <= !inj && !p1_ni && !p1_fi;                                  // a difference of zero takes the mode's sign
	p2_st   <= inj && (x_st || (x_q == Q_DV && dv_nz));
	p2_bo   <= inj && x_q == Q_DV && dv_neg;                              // the quotient or root is one less
	p2_bm   <= inj ? qv[54:2] : aswap ? s1_am : s1_bm;
	p2_bg   <= inj ? qv[1:0] : 2'd0;
	p2_io   <= p1_io && !inj; p2_if <= p1_if; p2_in <= s1_an; p2_big <= s1_d2[16] && !s1_az;
	p2_sm   <= inj ? w_m : ((s1_mv || s1_o) && !p1_io) ? 53'd0 : aswap ? s1_bm : s1_am;
	p2_sg   <= inj ? w_g : 3'd0;
	p2_sh   <= inj ? x_sh : aswap ? (|s1_d1[16:6] ? 6'd63 : s1_d1[5:0]) : (|s1_d2[16:6] ? 6'd63 : s1_d2[5:0]);
	if (p1_io && s1_an) p2_sh <= p1_if[0] ? 6'd45 : p1_if[1] ? 6'd37 : 6'd21;       // (its first bit at the top of the format)
	p2_e    <= inj ? x_e :
	           (p1_k == 2'd2 && !s1_o) ? {s1_ae[16], s1_ae} + {s1_be[16], s1_be} - 18'd16383 :
	           aswap ? {s1_ae[16], s1_ae} : {s1_be[16], s1_be};
	if (s1_iv) p2_e[15] <= 1'b1;
	if (s1_o && !s1_n && p1_k == 2'd3) p2_e[13] <= 1'b0;         // (FCMP: its result is not infinite)
	case (p1_k)
		2'd0:    begin p2_s <= s1_sa; p2_z <= s1_az && !p1_ni; end
		2'd1:    begin
			p2_s <= (s1_az && s1_bz) ? ((s1_sa == s1_bs) ? s1_sa : rnd_mode == 2'b10) : aswap ? s1_sa : s1_bs;
			p2_z <= s1_az && s1_bz;
		end
		2'd2:    begin p2_s <= s1_as ^ s1_bs; p2_z <= (s1_az || s1_bz) && !s1_o; end
		default: begin                                       // FCMP: N and Z of destination - source
			p2_z <= (s1_az && s1_bz) || (s1_as == s1_bs && (s1_eq || s1_ii) && !s1_n);
			p2_s <= (s1_az && s1_bz) ? s1_bs : s1_bz ? !s1_as : s1_az ? s1_bs : (s1_as != s1_bs) ? s1_bs :
			        s1_ii ? s1_bs : s1_eq ? 1'b0 : (s1_gt ^ s1_bs);
		end
	endcase
	if (s1_n || s1_iv) p2_s <= s1_bn ? s1_bs : s1_an && s1_as && !p1_io;
	if (inj) begin p2_s <= x_s; p2_z <= 1'b0; end
end

//------------------------------------------------------------------------------------------------ P2, P3: multiplier

// 53 x 53 bits from 24 x 17 (one DSP block each) and the two top bits of mul_y as a row
(* use_dsp = "yes" *) logic [40:0] m00, m01, m02, m10, m11, m12;
(* use_dsp = "yes" *) logic [21:0] m20, m21, m22;
logic [54:0]  m3;
// the three products of each 24 bits of mul_x are summed in their blocks' own adders, the part above 17 bits going to the next block
(* use_dsp = "yes" *) wire  [40:0] a01 = m01 + {17'd0, m00[40:17]};
(* use_dsp = "yes" *) wire  [40:0] a11 = m11 + {17'd0, m10[40:17]};
(* use_dsp = "yes" *) logic [40:0] a02, a12;
logic [33:0]  a0l, a1l;
logic [105:48] ps3;
always_ff @(posedge clk) if (ce) begin
	m00 <= mul_x[23:0]  * mul_y[16:0];
	m01 <= mul_x[23:0]  * mul_y[33:17];
	m02 <= mul_x[23:0]  * mul_y[50:34];
	m10 <= mul_x[47:24] * mul_y[16:0];
	m11 <= mul_x[47:24] * mul_y[33:17];
	m12 <= mul_x[47:24] * mul_y[50:34];
	m20 <= mul_x[52:48] * mul_y[16:0];
	m21 <= mul_x[52:48] * mul_y[33:17];
	m22 <= mul_x[52:48] * mul_y[50:34];
	m3  <= {2'd0, mul_x & {53{mul_y[51]}}} + {1'b0, mul_x & {53{mul_y[52]}}, 1'b0};
	a02 <= m02 + {17'd0, a01[40:17]};
	a0l <= {a01[16:0], m00[16:0]};
	a12 <= m12 + {17'd0, a11[40:17]};
	a1l <= {a11[16:0], m10[16:0]};
	ps3 <= {2'd0, m22, 12'd0, m20} + {19'd0, m21, 17'd0} + {m3, 3'd0};
end
wire  [105:0] prod = {31'd0, a02, a0l} + {7'd0, a12, a1l, 24'd0} + {ps3, 48'd0};

//------------------------------------------------------------------------------------------------ P2 to P4: add

// FINT: the bits below the place of 1 are bits fn - 1 to 0 (54: all of them, and a zero above)
wire  [63:0] f_m   = {11'd0, p3_bm};
logic [53:0] f_msk;
always_comb for (int i = 0; i < 54; i++) f_msk[i] = p3_fn > 6'(i);
wire         f_g   = p3_fn != 6'd0 && f_m[p3_fn - 6'd1];
wire         f_rs  = |(p3_bm & f_msk[53:1]);
wire         f_up  = p3_fi && round_up(p3_rz ? 2'b01 : p3_rm, p3_s, f_m[p3_fn], f_g, f_rs);

// a store of an integer: the place of 1 is bit 3 of the shifted operand.  Rounded and, if it is negative, negated by one adder
wire         i_g   = |p3_sv[2:0];
wire         i_up  = round_up(p3_rz ? 2'b01 : p3_rm, p3_s, p3_sv[3], p3_sv[2], |p3_sv[1:0]);
// ... its 33 bits in P4: does it fit
wire         i_us  = p4_if[2];
wire  [31:7] i_d   = p4_i[31:7] ^ {25{p4_i[32] && !i_us}};
wire         i_ov  = p4_hi || (i_us ? p4_i[32] : i_d[p4_if[0] ? 7 : p4_if[1] ? 15 : 31]) || (p4_if[1] && |i_d[31:16]) || (p4_if[0] && |i_d[15:8]);
wire  [31:0] i_sat = i_us ? {32{!p4_s}} : p4_if[0] ? {{25{p4_s}}, {7{!p4_s}}} : p4_if[1] ? {{17{p4_s}}, {15{!p4_s}}} : {p4_s, {31{!p4_s}}};

wire  [6:0]  n_lz = clz64({p3_nm, 9'd0});
wire  [54:0] n_sh = p4_nm << p4_lz;
always_ff @(posedge clk) if (ce) begin
	// P2
	p3_d <= p2_d; p3_nw <= p2_nw; p3_sgl <= p2_sgl; p3_near <= p2_near; p3_mul <= p2_mul; p3_es <= p2_es;
	p3_s <= p2_s; p3_z <= p2_z; p3_e <= p2_e; p3_bm <= p2_bm; p3_st <= p2_st; p3_sx <= p2_sx;
	p3_fi <= p2_fi; p3_rz <= p2_rz; p3_lo <= p2_fi && $signed(p2_e) < 18'sd16383;
	p3_fn <= !p2_fi ? (p2_sgl ? 6'd29 : 6'd0) :
	         p2_e[17:6] == 12'h100 ? (p2_e[5:0] <= 6'd51 ? 6'd51 - p2_e[5:0] : 6'd0) :
	         p2_e == 18'd16383 ? 6'd52 : p2_e == 18'd16382 ? 6'd53 : $signed(p2_e) < 18'sd16382 ? 6'd54 : 6'd0;
	p3_sv <= shr_sticky({p2_sm, p2_sg}, p2_sh);
	p3_nm <= {p2_bm, p2_bg} - (p2_sh[0] ? {1'b0, p2_sm, 1'b0} : {p2_sm, 2'd0}) - {54'd0, p2_bo};
	p3_io <= p2_io; p3_if <= p2_if; p3_in <= p2_in; p3_hi <= p2_big;
	// P3
	p4_io <= p3_io; p4_if <= p3_if; p4_in <= p3_in; p4_hi <= p3_hi || |p3_sv[55:35];
	p4_i  <= ({1'b0, p3_sv[34:3]} ^ {33{p3_s}}) + {32'd0, i_up ^ p3_s};
	p4_d <= p3_d; p4_nw <= p3_nw; p4_sgl <= p3_sgl; p4_near <= p3_near; p4_mul <= p3_mul; p4_es <= p3_es;
	p4_s <= p3_s; p4_z <= p3_z || (p3_lo && !f_up); p4_e <= p3_lo ? 18'd16382 : p3_e; p4_st <= p3_st; p4_sx <= p3_sx;
	p4_fs   <= {1'b0, p3_bm, 3'd0} + ({1'b0, p3_sv} ^ {57{p3_es}}) + {56'd0, p3_es};
	p4_nm   <= {p3_nm[54:2], p3_nm[1:0] | {2{f_up}}};               // (as guard and sticky they give the same rounding in P5)
	p4_mask <= f_msk[52:0]; p4_ix <= (p3_fi && (f_g || f_rs)) || (p3_io && i_g);
	{p4_none, p4_lz} <= n_lz;
	p4_el   <= p3_e[9:0] - 10'd964;                                // exponent - 16324, for exponents near the bias
	p4_hok  <= p3_e <= 18'd16442;
	p4_fok  <= (p3_e >= 18'd16325 && p3_e <= 18'd16441) || &p3_e[14:13];
	// P4
	p5_mask <= p4_mask; p5_ix <= p4_ix && !(p4_io && i_ov); p5_iov <= p4_io && i_ov; p5_io <= p4_io;
	p5_d <= p4_d; p5_nw <= p4_nw; p5_sgl <= p4_sgl;
	p5_s <= (p4_near && p4_none && p4_sx) ? (p4_rm == 2'b10) : p4_s;
	p5_z <= p4_z || (p4_near && p4_none);
	p5_st <= 10'd0;
	if (p4_mul) begin
		p5_e <= p4_e + {17'd0, prod[105]};
		{p5_m, p5_g, p5_r} <= prod[105] ? prod[105:51] : prod[104:50];
		p5_st[9] <= prod[105] && prod[50];
		for (int i = 0; i < 9; i++) p5_st[i] <= |(6'({4'd0, prod[49:0]} >> (6 * i)));
	end
	else if (p4_near) begin
		p5_e <= p4_e - {12'd0, p4_lz};
		{p5_m, p5_g, p5_r} <= n_sh;
		p5_st[0] <= p4_st;
	end
	else if (p4_fs[56]) begin
		p5_e <= p4_e + 18'd1;
		{p5_m, p5_g, p5_r} <= p4_fs[56:2];
		p5_st[1:0] <= p4_fs[1:0];
	end
	else if (p4_es && !p4_fs[55]) begin
		p5_e <= p4_e - 18'd1;
		{p5_m, p5_g, p5_r} <= p4_fs[54:0];
	end
	else begin
		p5_e <= p4_e;
		{p5_m, p5_g, p5_r} <= p4_fs[55:1];
		p5_st[0] <= p4_fs[0];
	end
end

//------------------------------------------------------------------------------------------------ P5: round

// one rounding position for 53 bits and one for single; the state machine's range limits
wire  [17:0] x_emax = (x_sg || x_pr == 2'd0) ? 18'd32766 : (x_pr == 2'd1) ? 18'd16510 : 18'd17406;
wire  [17:0] x_emin = (x_sg || x_pr == 2'd0) ? 18'd0     : (x_pr == 2'd1) ? 18'd16257 : 18'd15361;
wire         p5_grs = p5_g || p5_r || |p5_st;
wire         r_g  = p5_sgl ? p5_m[28] : p5_g;
wire         r_rs = p5_sgl ? (|p5_m[27:0] || p5_grs) : (p5_r || |p5_st);
always_ff @(posedge clk) if (ce) begin p1_uf <= tr_on && u_fin; p2_rm <= p1_uf ? fpcr[5:4] : rnd_mode; p3_rm <= p2_rm; p4_rm <= p3_rm; p5_rm <= p4_rm; end
wire         r_up = round_up(p5_rm, p5_s, p5_sgl ? p5_m[29] : p5_m[0], r_g, r_rs);
wire  [53:0] r_mi = {1'b0, p5_m | p5_mask} + 54'd1;                   // (the carry runs through the bits that go)
always_ff @(posedge clk) if (ce) begin
	p6_d    <= p5_d;
	p6_nw   <= p5_nw;
	p6_io   <= p5_io; p6_iov <= p5_iov;
	p6_s    <= p5_s;
	p6_z    <= p5_z;
	p6_nice <= p6_nice_n;
	p6_inx  <= p5_ix || (!p5_z && (!p5_nw || p5_so) && (r_g || r_rs));
	p6_up   <= r_up;
	p6_c    <= r_up && r_mi[53];
	p6_gt   <= !p5_z && $signed(p5_e) > $signed(x_emax);
	p6_eq   <= !p5_z && p5_e == x_emax;
	p6_lt   <= !p5_z && $signed(p5_e) < $signed(x_emin);
	p6_m[51:0] <= (r_up ? r_mi[51:0] : p5_m[51:0]) & ~p5_mask[51:0];      // (0 if p5_z)
	p6_m[52]   <= (r_up ? r_mi[53] | r_mi[52] : p5_m[52]) && !p5_z;
	if (p5_v && p5_e[15] && !p5_z) p6_m <= {53{1'b1}};
	p6_e    <= (r_up && r_mi[53]) ? p5_e[16:0] + 17'd1 : p5_e[16:0];
	if (p5_z) p6_e <= 17'd0;
end

// divide and square root: 9 and 12 clocks in S_DIV
ap68080_fdiv fdiv (.clk(clk), .ce(ce), .sq(dv_sq), .odd(!p1_ae[0]), .a(p1_am), .b(p1_bm), .cls(fst == S_CLS), .dec(fst == S_DEC), .run(dv_run), .inj(inj),
	.last(dv_last), .q(dv_q), .neg(dv_neg), .nz(dv_nz));

always_ff @(posedge clk)
	if (!nreset) begin p2_x <= 1'b0; p3_x <= 1'b0; p4_x <= 1'b0; p5_x <= 1'b0; p6_x <= 1'b0; end
	else if (ce) begin p2_x <= p1_x || inj; p3_x <= p2_x; p4_x <= p3_x; p5_x <= p4_x; p6_x <= p5_x; end

//------------------------------------------------------------------------------------------------ stores

// single and double: rounded, its range and its exponent field, while the operand is classified
wire         sd_isS = (r_fmt == 3'd1);
wire         sd_up  = sd_isS && round_up(rnd_mode, p1_as, p1_am[29], p1_am[28], |p1_am[27:0]);
wire  [23:0] sd_mi  = {1'b0, p1_am[51:29]} + 24'd1;
logic [51:0] sd_m;
logic [10:0] sd_E;
logic        sd_c, sd_x, sd_gt, sd_eq, sd_den, sd_ov;
always_ff @(posedge clk) if (ce) begin
	if (fst == S_CLS) begin
		sd_m   <= sd_isS ? {sd_up ? sd_mi[22:0] : p1_am[51:29], 29'd0} : p1_am[51:0];
		sd_c   <= sd_up && sd_mi[23] && p1_am[52];
		sd_x   <= sd_isS && |p1_am[28:0];
		sd_gt  <= p1_ae > (sd_isS ? 17'd16510 : 17'd17406);
		sd_eq  <= p1_ae == (sd_isS ? 17'd16510 : 17'd17406);
		sd_den <= p1_ae < (sd_isS ? 17'd16257 : 17'd15361);
	end
	if (fst == S_TAG) begin
		sd_ov <= sd_gt || (sd_eq && sd_c);
		sd_E  <= p1_ae[10:0] + (sd_isS ? 11'd128 : 11'd1024) + {10'd0, sd_c};
	end
	if (fst == S_X && p6_x) begin        // a denormal
		sd_m <= p6_m[51:0];
		sd_E <= {10'd0, p6_m[52]};       // (rounded up to the smallest normal number: its exponent)
		sd_x <= p6_inx;
	end
end
wire         sd_tomax = (rnd_mode == 2'b01) || (rnd_mode == 2'b10 && !p1_as) || (rnd_mode == 2'b11 && p1_as);
wire         sd_lim   = sd_ov && fst != S_SD;
wire  [10:0] sd_Eo = a_z ? 11'd0 : (a_n || a_i) ? 11'h7FF : sd_lim ? (sd_tomax ? 11'h7FE : 11'h7FF) : sd_E;
wire  [51:0] sd_F  = a_n ? {1'b1, p1_am[50:0]} : (a_z || a_i) ? 52'd0 : sd_lim ? {52{sd_tomax}} : sd_m[51:0];
wire  [95:0] sd_out = sd_isS ? {p1_as, sd_Eo[7:0], sd_F[51:29], 64'd0} : {p1_as, sd_Eo, sd_F, 32'd0};

//------------------------------------------------------------------------------------------------ state machine

assign fpcc        = fpsr[27:24];
assign cr_rdata    = (cr_sel == 2'd0) ? fpiar : (cr_sel == 2'd1) ? fpsr : fpcr;
assign bsun_enable = fpcr[15];
assign wb_ok       = wb_r && !en_any && !r_more;
assign accepted    = acc_r;
assign cur_vec     = fp_exception_vector(fpsr[15:8] & fpcr[15:8]);
assign soon = !r_more && (wb_r || fst == S_LD || (fst == S_X && r_xk == X_OP && (p3_x || p4_x || p5_x || p6_x)) ||
              ((fst == S_TAG || fst == S_DEC) && r_hw && !r_st && r_k != K_CMP && ((&sh_src[94:80]) || (r_dy && (&sh_dst[94:80])))));   // (infinity, NaN: S_LD)
wire   [6:0] fr_cmd_op  = (fstate_cmd1[6:0] == 7'h05) ? 7'h04 : fstate_cmd1[6:0];
wire         fr_hw      = op_in_hw(fr_cmd_op);
wire         fr_e1      = fr_hw || is_trans(fr_cmd_op);
assign frestore_resume  = frestore_busy && frestore_cusavepc == 8'hfe && (fstate_cmd1[15:13] == 3'd0 || fstate_cmd1[15:13] == 3'd2) && fr_hw;
assign frestore_e1_pend = (fstate_flags[2] || fstate_flags[1]) && fr_e1 && en_any;

assign rld_a = (fst == S_X) && p6_x && (r_xk == X_NRM || r_xk == X_RSA);
assign rld_b = (fst == S_X) && p6_x && r_xk == X_RSB;

wire         tomax = (rnd_mode == 2'b01) || (rnd_mode == 2'b10 && !p6_s) || (rnd_mode == 2'b11 && p6_s);
wire         sxor  = p1_as ^ p1_bs;
wire         sa    = (p1_as && !p1_abs) ^ p1_neg;
wire  [6:0]  rs_na = restore_shift(frestore_et15, fstate_et[94:80]);
wire  [6:0]  rs_nb = restore_shift(frestore_fpt15, fstate_fpt[94:80]);
logic  [6:0] rs_ca, rs_cb;

/* verilator lint_off BLKSEQ */    // nst, nacc and the local names of the named blocks are combinational inside
logic  [4:0] nst;                 // the next state
logic        nacc;
always_ff @(posedge clk) begin : fsm
	if (!nreset) begin
		fst <= S_IDLE; idle_r <= 1'b1; wb_r <= 1'b0; acc_r <= 1'b0;
		done <= 1'b0; unimp <= 1'b0; unsupp <= 1'b0; exc_req <= 1'b0; exc_vec <= 8'd0; dout <= 96'd0;
		fpcr <= 32'd0; fpsr <= 32'd0; fpiar <= 32'd0; en0 <= 1'b1; fpu_used <= 1'b0;
		fstate_unimp <= 1'b0; fstate_e1 <= 1'b0; fstate_busy <= 1'b0; fstate_wbte15 <= 1'b0;
		fstate_cmd1 <= 16'd0; fstate_cmd3 <= 16'd0; fstate_stag <= 3'd0; fstate_dtag <= 3'd0;
		fstate_flags <= 3'd0; fstate_grs <= 3'd0;
		fstate_fpiar_c <= 32'd0;
		p1_x <= 1'b0; pcap_q <= 1'b0; r_res <= 1'b0; i_st <= 4'd0; st_n <= 2'd0;
		r_tr <= 1'b0; r_c <= 1'b0; r_prog <= 1'b0; tr_on <= 1'b0; rm_q <= 2'd0; dv_run <= 1'b0;
	end
	else if (ce) begin
		nst  = fst;
		nacc = acc_r;
		done <= 1'b0; unimp <= 1'b0; unsupp <= 1'b0; exc_req <= 1'b0;
		p1_x <= 1'b0;

		if (p6_v && !p6_io && !st_w) begin
			if (!p6_so) fpsr[27:24] <= {p6_s, p6_z, &p6_e[14:13] && !p6_m[51], &p6_e[14:13] && p6_m[51]};
			fpsr[15:8]  <= {2'b00, p6_e[15], 3'b000, p6_inx, 1'b0};
			if (p6_inx) fpsr[3] <= 1'b1;
			if (p6_e[15]) fpsr[7] <= 1'b1;
		end
		if (taken) i_st[3] <= 1'b0;                  // (still there: its store failed)
		if (p5_v && p5_io) i_st <= {2'b10, p5_iov, p5_ix};
		if (st_w)          i_st <= {3'b100, p6_inx};
		st_n <= st_n + 2'(st_end && en0 && !i_st[3]) - 2'(p6_v && p6_so && !st_w);
		if (st_end && i_st[3]) begin
			i_st[3]    <= 1'b0;
			fpsr[15:8] <= {1'b0, i_st[2:1], 3'b000, i_st[0], 1'b0};
			if (|i_st[2:1]) fpsr[7] <= 1'b1;
			if (i_st[0])    fpsr[3] <= 1'b1;
		end
		if (cr_we && cr_sel == 2'd0) fpiar <= cr_wdata;
		if (cr_iss ? src_fmt[1] : cr_we && cr_sel == 2'd1) fpsr <= cr_wdata & 32'h0FFF_FFF8;
		if (cr_iss ? src_fmt[2] : cr_we && cr_sel[1]) begin fpcr <= cr_wdata & 32'h0000_FFFF; en0 <= cr_wdata[15:8] == 8'd0; rm_q <= cr_wdata[5:4]; end
		if (cr_we || cr_iss) fpu_used <= 1'b1;
		if (ia_we) fpiar <= ia_wdata;
		if (bsun_req) begin fpsr[15] <= 1'b1; fpsr[7] <= 1'b1; fpu_used <= 1'b1; end
		if (fm_we || use_set) fpu_used <= 1'b1;

		// an enabled exception was deferred: its frame, from the operation's shadow (the exception chosen first,
		// the frame filled the clock after)
		pcap_q <= pend_capture;
		if (pend_capture) begin
			pcap_v <= cur_vec;
			fstate_unimp <= 1'b1; fstate_e1 <= 1'b1;
		end
		if (pcap_q) begin : pcap
			logic st, sn;
			st = (sh_cmd[15:13] == 3'b011);
			sn = (pcap_v == 8'd54) || (pcap_v == 8'd52) || (pcap_v == 8'd50);
			fstate_cmd1 <= frame_cmd1(sh_cmd);
			fstate_cmd3 <= frame_cmd3(frame_cmd1(sh_cmd));
			fstate_stag <= sh_stag;
			w_x         <= 8'd0;
			fstate_dtag <= 3'd0;
			if (st || sn || !arith5(sh_cmd[6:0])) begin
				fstate_flags <= {1'b1, 1'b0, st};
				if (st || (sn && (sh_cmd[5:4] == 2'b10 || sh_cmd[6:0] == 7'h38))) fstate_dtag <= sh_dtag;
				else sh_dst <= (!sn && !is_fint(sh_cmd[6:0]) && !is_trans(sh_cmd[6:0])) ? w_img : 96'd0;
				if (st && pcap_v == 8'd54) sh_src[62] <= 1'b1;
				fstate_grs    <= (pcap_v == 8'd54) ? 3'd7 : 3'd1;
				fstate_wbte15 <= (pcap_v == 8'd54) || (st && pcap_v == 8'd51);
				fstate_busy   <= 1'b0;
			end
			else begin
				if (sh_cmd[5:4] == 2'b10) fstate_dtag <= sh_dtag;
				else sh_dst <= 96'd0;
				fstate_flags   <= 3'b010;
				fstate_grs     <= 3'd0;              // (WBTEMP's low bits hold guard, round and sticky)
				fstate_wbte15  <= pcap_v == 8'd51;
				fstate_fpiar_c <= fpiar;
				fstate_busy    <= 1'b1;
			end
		end
		if (fp_reset) begin
			fpcr <= 32'd0; fpsr <= 32'd0; fpiar <= 32'd0; en0 <= 1'b1; rm_q <= 2'd0;
			fpu_used <= 1'b0; fstate_unimp <= 1'b0; fstate_e1 <= 1'b0; fstate_busy <= 1'b0;
		end
		if (fsave_ack) fstate_unimp <= 1'b0;
		if (frestore_idle) begin fpu_used <= 1'b1; fstate_unimp <= 1'b0; end
		if (frestore_we) case (frestore_wf)
			4'd0:  begin w_s <= frestore_wd[31]; w_e[14:0] <= frestore_wd[30:16]; end
			4'd1:  w_m[52:21] <= frestore_wd;
			4'd2:  begin
				w_m[20:0] <= frestore_wd[31:11]; w_g <= {frestore_wd[10], frestore_wd[8], 1'b0}; w_up <= frestore_wd[0];
				w_x <= {frestore_wd[9], frestore_wd[7:1]};
			end
			4'd3:  fstate_fpiar_c    <= frestore_wd;
			4'd4:  fstate_cmd3       <= frestore_wd[31:16];
			4'd5:  begin fstate_stag <= frestore_wd[31:29]; fstate_grs <= frestore_wd[25:23]; end
			4'd6:  fstate_cmd1       <= frestore_wd[31:16];
			4'd7:  begin fstate_dtag <= frestore_wd[31:29]; fstate_wbte15 <= frestore_wd[20]; end
			4'd8:  fstate_flags      <= {frestore_wd[26], frestore_wd[25], frestore_wd[20]};
			4'd9:  sh_dst[95:64] <= frestore_wd;
			4'd10: sh_dst[63:32] <= frestore_wd;
			4'd11: sh_dst[31:0]  <= frestore_wd;
			4'd12: sh_src[95:64]  <= frestore_wd;
			4'd13: sh_src[63:32]  <= frestore_wd;
			4'd14: sh_src[31:0]   <= frestore_wd;
			default: ;
		endcase
		if (frestore_unimp) begin
			fpu_used     <= 1'b1;
			fstate_unimp <= 1'b1;
			fstate_busy  <= frestore_busy;
			fstate_e1    <= (fstate_flags[2] || fstate_flags[1]) && fr_e1;
		end

		if (idle_r) begin                    // (kept from the clock the command is taken in)
			r_cls <= op_class; r_fmt <= src_fmt; r_op <= opmode; r_dst <= res_r[RW-1:0]; r_din <= din; r_bk <= BANK && bk;
			r_nrm <= 1'b0; r_un2 <= 1'b0; r_res <= 1'b0; r_prog <= 1'b0;
		end
		r_int <= (idle_r ? op_class == 3'b010 && q_int : r_int);
		if (p5_x && !r_un2) begin            // the result as it goes into the rounding
			w_s <= p5_s; w_e <= p5_e; w_m <= p5_m; w_g <= {p5_g, p5_r, |p5_st}; w_up <= 1'b0;
		end

		case (fst)
			S_IDLE:
				if (go_res) begin
					// the FPSP asks for the frame's command to run on the frame's operands
					fpsr[15:8] <= 8'd0;
					fstate_unimp <= 1'b0; fstate_e1 <= 1'b0; fstate_busy <= 1'b0;
					r_res <= 1'b1; r_cls <= 3'b000; r_int <= 1'b0; r_fmt <= 3'd2;
					r_op  <= fr_cmd_op;
					r_dst <= RW'(fstate_cmd1[9:7]); r_bk <= 1'b0;
					sh_cmd <= fstate_cmd1;
					nst = S_RS0;
				end
				else if (pipe_issue) fpu_used <= 1'b1;
				else if (fsm_acc) begin
					fstate_unimp <= 1'b0; fstate_e1 <= 1'b0; fstate_busy <= 1'b0;
					if (!(op_class == 3'b010 && src_fmt == 3'd7) && !(op_class == 3'b011 && q_int && en0)) fpsr[15:8] <= 8'd0;     // (not FMOVECR)
					nst = S_CLS;
				end

			S_CLS: begin
				r_k  <= kind_of(r_op);
				r_hw <= op_in_hw(r_op) || (is_trans(r_op) && !(r_cls == 3'b010 && r_fmt == 3'd3));
				r_tr <= is_trans(r_op) && (r_cls == 3'b000 || (r_cls == 3'b010 && r_fmt != 3'd3 && r_fmt != 3'd7));
				r_c  <= FTRANS_HW && r_op[4];             // (FCOS, FSINCOS)
				r_dy <= kind_of(r_op) == K_ADD || kind_of(r_op) == K_MUL || kind_of(r_op) == K_DIV || kind_of(r_op) == K_CMP;
				r_a5 <= arith5(r_op);
				r_st  <= r_cls == 3'b011;
				r_mem <= r_cls == 3'b010;
				r_pk  <= r_cls == 3'b010 && r_fmt == 3'd3;
				r_cr  <= r_cls == 3'b010 && r_fmt == 3'd7;
				r_x   <= r_fmt == 3'd2;
				r_sd  <= r_fmt == 3'd1 || r_fmt == 3'd5;
				x_pr <= (r_cls == 3'b011) ? ((r_fmt == 3'd1) ? 2'd1 : 2'd2) : prec_of(r_op, fpcr[7:6]);
				x_sg <= r_cls != 3'b011 && (r_op == 7'h24 || r_op == 7'h27);
				if (r_int && !r_nrm) begin
					r_xk <= X_NRM;
					p1_x <= 1'b1;
					a_z  <= 1'b0;                // (P4 finds a zero)
					nst = S_X;
				end
				else begin
					if (!r_res && !(r_nrm && !r_int)) begin          // (r_dn: as it came)
						sh_cmd <= {r_cls, r_fmt, r_dst[2:0], r_op};
						sh_src <= (r_cls != 3'b010) ? ximg(p1_as, p1_ae[14:0], p1_am) :
						          (r_fmt == 3'd2) ? {r_din[95:80], 16'd0, r_din[63:0]} :
						          (r_fmt == 3'd3) ? {32'd0, r_din[63:0]} :
						          (r_fmt == 3'd7) ? 96'd0 : ximg(p1_as, p1_ae[14:0], p1_am);
						sh_dst <= (r_cls == 3'b011) ? ximg(p1_as, p1_ae[14:0], p1_am) :
						          (r_cls == 3'b010 && r_fmt == 3'd3) ? {32'd0, r_din[63:32], r_din[95:64]} :
						          ximg(p1_bs, p1_be[14:0], p1_bm);
					end
					nst = S_TAG;
				end
			end

			S_TAG: begin : tag
				logic ea1, eb1, fa0, fb0;
				ea1 = &sh_src[94:80]; fa0 = sh_src[62:0] == 63'd0;
				eb1 = &sh_dst[94:80]; fb0 = sh_dst[62:0] == 63'd0;
				a_n <= ea1 && !fa0; a_sn <= ea1 && !fa0 && !sh_src[62];
				a_i <= ea1 && fa0;
				a_z <= !ea1 && fa0 && !sh_src[63];
				a_u <= !ea1 && !fa0 && !sh_src[63];
				a_p2 <= fa0 && !r_tr;
				b_n <= eb1 && !fb0; b_sn <= eb1 && !fb0 && !sh_dst[62];
				b_i <= eb1 && fb0;
				b_z <= !eb1 && fb0 && !sh_dst[63];
				b_u <= !eb1 && !fb0 && !sh_dst[63];
				if (r_more) r_dst <= RW'(r_op[2:0]);
				if (r_tr) begin b_i <= 1'b0; b_z <= 1'b0; end      // (no operand; the second half of a program's result is in its place)
				// the exponent of a quotient or root, the shift of a store
				x_e <= dv_sq ? 18'($signed({p1_ae[16], p1_ae} + 18'd16383) >>> 1)
				             : {p1_be[16], p1_be} - {p1_ae[16], p1_ae} + 18'd16383;
				x_d <= x_emin - {1'b0, p1_ae};
				nst = S_DEC;
			end

			S_DEC: begin : dec
				logic nan, p2d;
				p2d = a_p2 && !dv_sq;
				sh_stag <= r_pk ? 3'd7 : r_cr ? 3'd1 :
				           frame_tag(a_n, a_i, a_z, a_u, r_mem && !r_x);
				sh_dtag <= r_pk ? 3'd0 : frame_tag(b_n, b_i, b_z, b_u, 1'b0);
				if (a_z && r_mem && !r_x) sh_src[94:80] <= 15'd0;
				cap_unimp <= 1'b0; cap_t <= 1'b0; cap_e1 <= 1'b0; cap_pk <= 1'b0;
				w_g <= 3'd0; w_s <= p1_as;
				// (a divisor that is a power of two: the dividend's mantissa, as a store's)
				w_m <= r_st ? p1_am : p2d ? p1_bm : 53'd0;
				x_near <= !r_st && !p2d; x_st <= 1'b0; x_q <= (r_st || p2d) ? Q_0 : Q_DV; x_s <= r_st ? p1_as : dv_sq ? 1'b0 : sxor;
				x_sgl <= (x_pr == 2'd1) && (!r_st || r_fmt == 3'd1);
				x_sh  <= !r_st ? 6'd0 : |x_d[17:6] ? 6'd63 : x_d[5:0];
				a_sel <= A_P6; at_n <= 1'b0; at_i <= 1'b0; at_z <= 1'b0;
				a_s   <= sxor;
				r_xk  <= X_OP;
				nan   = a_n || (r_dy && b_n);
				if (r_st) begin
					if (r_fmt == 3'd3 || r_fmt == 3'd7)  begin cap_t <= 1'b1; cap_e1 <= 1'b1; nst = S_CAP; end
					else if (a_u)                        begin fpsr[15:8] <= 8'd0; cap_t <= 1'b1; nst = S_CAP; end
					else if (r_x) begin
						dout <= sh_src;                  // (no status, so no trap)
						done <= 1'b1; nst = S_IDLE;
					end
					else if (r_sd) begin
						dout <= sd_out;
						if (a_n || a_i || a_z || !sd_den) begin
							if (a_sn) begin fpsr[14] <= 1'b1; fpsr[7] <= 1'b1; end
							if (!a_n && !a_i && !a_z) begin
								if (sd_ov) begin fpsr[12] <= 1'b1; fpsr[6] <= 1'b1; fpsr[3] <= 1'b1; end
								if (sd_x)  begin fpsr[9] <= 1'b1; fpsr[3] <= 1'b1; end
							end
							done <= en0;
							nst = en0 ? S_IDLE : S_STDONE;
						end
						else begin r_xk <= X_SD; nst = S_INJ; end
					end
					else if (a_n) begin                  // the quieted NaN's top bits
						dout[95:64] <= {p1_am[52], 1'b1, p1_am[50:21]} >> (r_fmt == 3'd6 ? 24 : r_fmt == 3'd4 ? 16 : 0);
						if (en0) i_st <= {1'b1, a_sn, !a_sn, 1'b0};
						else begin fpsr[a_sn ? 14 : 13] <= 1'b1; fpsr[7] <= 1'b1; end
						done <= en0;
						nst = en0 ? S_IDLE : S_STDONE;
					end
					else begin
						r_xk <= X_INT;                   // as the pipeline does it (p1_io)
						p1_x <= 1'b1;
						nst = S_X;
					end
				end
				else if (r_cr) begin cap_unimp <= 1'b1; nst = S_CAP; end    // FMOVECR
				else if (!r_hw) begin
					cap_unimp <= 1'b1;
					cap_pk    <= r_pk;
					nst = S_CAP;
				end
				else if (r_pk) begin cap_e1 <= 1'b1; nst = S_CAP; end
				else if (!r_res && !r_tr && ((a_u && !r_bk) || (r_dy && b_u))) nst = S_CAP;
				else if (r_dn) begin r_xk <= X_NRM; p1_x <= 1'b1; nst = S_X; end
				else begin
					if (a_sn || (r_dy && b_sn)) begin fpsr[14] <= 1'b1; fpsr[7] <= 1'b1; end
					nst = S_LD;
					if (nan) begin                       // the destination's NaN is preferred
						at_n  <= 1'b1;
						a_sel <= (r_dy && b_n) ? A_B : A_A;
						a_s   <= (r_dy && b_n) ? p1_bs : p1_as;
					end
					else if (FTRANS_HW && r_tr && r_k == K_MV) begin
						if (r_prog) begin nst = S_TU; tr_on <= 1'b1; end          // the sine of FSINCOS
						else if (a_i) begin
							a_sel <= A_DNAN; a_s <= 1'b0; at_n <= 1'b1;
							fpsr[13] <= 1'b1; fpsr[7] <= 1'b1;
						end
						else if (a_z) begin a_sel <= r_c ? A_ONE : A_A; a_s <= p1_as && !r_c; at_z <= !r_c; end
						else if (a_u && !r_nrm) begin r_xk <= X_NRM; p1_x <= 1'b1; nst = S_X; end
						else nst = S_T0;
					end
					else case (r_k)
						K_MV, K_TST: begin
							a_sel <= A_A; a_s <= sa; at_i <= a_i; at_z <= a_z;
							if (r_k == K_MV && !a_i && !a_z) begin a_sel <= A_P6; p1_x <= 1'b1; nst = S_X; end
						end
						K_CMP: begin p1_x <= 1'b1; nst = S_X; end
						K_SQ: begin
							a_sel <= A_A; a_s <= p1_as; at_i <= a_i; at_z <= a_z;
							if (!a_z && p1_as) begin
								a_sel <= A_DNAN; a_s <= 1'b0; at_n <= 1'b1; at_i <= 1'b0;
								fpsr[13] <= 1'b1; fpsr[7] <= 1'b1;
							end
							else if (!a_z && !a_i) begin a_sel <= A_P6; nst = S_DIV; end
						end
						K_ADD:
							if (a_i && b_i && sa != p1_bs) begin
								a_sel <= A_DNAN; a_s <= 1'b0; at_n <= 1'b1;
								fpsr[13] <= 1'b1; fpsr[7] <= 1'b1;
							end
							else if (a_i || b_i) begin
								at_i <= 1'b1; a_sel <= b_i ? A_B : A_A; a_s <= b_i ? p1_bs : sa;
							end
							else begin p1_x <= 1'b1; nst = S_X; end
						K_MUL:
							if ((a_i && b_z) || (a_z && b_i)) begin
								a_sel <= A_DNAN; a_s <= 1'b0; at_n <= 1'b1;
								fpsr[13] <= 1'b1; fpsr[7] <= 1'b1;
							end
							else if (a_i || b_i) begin at_i <= 1'b1; a_sel <= b_i ? A_B : A_A; end
							else begin p1_x <= 1'b1; nst = S_X; end
						default:                             // divide: b / a
							if ((a_i && b_i) || (a_z && b_z)) begin
								a_sel <= A_DNAN; a_s <= 1'b0; at_n <= 1'b1;
								fpsr[13] <= 1'b1; fpsr[7] <= 1'b1;
							end
							else if (b_i) begin at_i <= 1'b1; a_sel <= A_B; end
							else if (a_z) begin
								at_i <= 1'b1; a_sel <= A_INF0;
								fpsr[10] <= 1'b1; fpsr[4] <= 1'b1;
							end
							else if (b_z || a_i) begin at_z <= 1'b1; a_sel <= A_ZERO; end
							else nst = p2d ? S_INJ : S_DIV;
					endcase
					nacc = (nst == S_X || nst == S_DIV || nst == S_INJ || nst == S_T0 || nst == S_TU);
				end
			end

			S_T0: if (FTRANS_HW) begin
				r_xk <= X_OP;                            // (X_NRM behind a denormal)
				if (tr_start) begin
					r_prog <= 1'b1; tr_on <= 1'b1; rm_q <= 2'b00;
					nst = S_TU;
				end
				else if (r_c) begin         // a little below 1
					a_sel <= A_ONE; a_s <= 1'b0;
					fpsr[9] <= 1'b1; fpsr[3] <= 1'b1;
					nst = S_LD;
				end
				else begin
					p1_x <= 1'b1; nst = S_X;
					if (!p1_am[52]) begin fpsr[11] <= 1'b1; fpsr[5] <= 1'b1; end
				end
			end
			S_TU: if (FTRANS_HW) begin
				if (tr_fin) begin
					tr_on <= 1'b0;
					rm_q  <= fpcr[5:4];
					if (r_tan) r_k <= K_DIV;             // the sine is the dividend; a clock for the table
					else begin p1_x <= 1'b1; nst = S_X; end
				end
				else if (!tr_on) nst = S_TAG;
			end

			S_DIV: if (dv_last) nst = S_INJ;

			S_INJ: nst = S_X;

			S_X: if (p6_x) begin
				case (r_xk)
					X_NRM: begin
						r_nrm <= 1'b1;
						if (BANK && r_bk && !r_int && p6_z) sh_src[63:0] <= 64'd0;       // (none of its bits is among the 53)
						nst = (FTRANS_HW && r_tr && !r_int) ? S_T0 : S_CLS;
					end
					X_RSB: nst = S_RSA;
					X_RSA: begin r_nrm <= 1'b1; nst = S_RSH; end
					X_INT: begin
						if (en0) i_st <= {2'b10, p6_iov, p6_inx};
						else if (p6_iov) begin fpsr[13] <= 1'b1; fpsr[7] <= 1'b1; end
						else if (p6_inx) begin fpsr[9] <= 1'b1; fpsr[3] <= 1'b1; end
						done <= en0;
						nst = en0 ? S_IDLE : S_STDONE;
					end
					X_SD:  nst = S_SD;
					default: begin
						nst  = S_WB;
						nacc = 1'b0;
						a_s  <= p6_s;
						at_z <= p6_z || (r_un2 && p6_m == 53'd0);
						if (r_k != K_CMP && !r_un2 && (p6_gt || (p6_eq && p6_c))) begin
							fpsr[12] <= 1'b1; fpsr[6] <= 1'b1; fpsr[3] <= 1'b1;
							if (p6_inx) fpsr[9] <= 1'b1;
							a_sel <= tomax ? A_MAX : A_INF0;
							at_i  <= !tomax;
							nacc = 1'b1;
							nst  = S_LD;
						end
						else if (r_k != K_CMP && !r_un2 && p6_lt) begin
							fpsr[11] <= 1'b1;
							nacc = 1'b1;
							if (r_bk) begin                      // 0: a register of these never holds a denormal
								fpsr[9] <= 1'b1; fpsr[5] <= 1'b1; fpsr[3] <= 1'b1;
								a_sel <= A_ZERO; at_z <= 1'b1;
								nst = S_LD;
							end
							else begin r_un2 <= 1'b1; nst = S_UNF; end
						end
						else if (r_k != K_CMP && (p6_inx || r_tr)) begin     // (a sine is never exact)
							fpsr[9] <= 1'b1; fpsr[3] <= 1'b1;
							if (r_un2) fpsr[5] <= 1'b1;
						end
						if (r_a5 && !r_un2 && !p6_lt) begin   // WBTEMP rounded, the bits below it as they were
							w_e  <= {1'b0, p6_e};
							w_m[52:29] <= p6_m[52:29];
							if (x_pr != 2'd1) w_m[28:0] <= p6_m[28:0];   // (a single's low bits stay the unrounded ones)
							w_up <= p6_up;
						end
					end
				endcase
			end

			S_LD: begin nst = S_WB; nacc = 1'b0; end

			// a result below the precision's range: its unrounded value shifted to the smallest exponent, rounded there
			S_UNF: begin
				x_d <= x_emin - w_e;
				nst = S_USH;
			end
			S_USH: begin
				x_sh <= |x_d[17:6] ? 6'd63 : x_d[5:0];
				x_e  <= x_emin; x_near <= 1'b0; x_st <= 1'b0; x_q <= Q_0; x_s <= w_s;
				nst = S_INJ;
			end

			S_WB: begin
				if (r_more) ;
				else if (en_any) begin exc_req <= 1'b1; exc_vec <= cur_vec; end
				else done <= 1'b1;
				fpsr[27:24] <= {a_s, at_z, at_i, at_n};
				fpu_used <= 1'b1;
				nst = S_IDLE;
				if (r_more) begin r_c <= 1'b0; r_dst <= RW'(sh_cmd[9:7]); nst = S_DEC; end
			end

			S_SD: begin                                  // a denormal single or double
				dout <= sd_out;
				fpsr[11] <= 1'b1;
				if (sd_x) begin fpsr[9] <= 1'b1; fpsr[3] <= 1'b1; fpsr[5] <= 1'b1; end
				done <= en0;
				nst = en0 ? S_IDLE : S_STDONE;
			end
			S_STDONE: begin
				done <= 1'b1;
				if (en_any) begin exc_req <= 1'b1; exc_vec <= cur_vec; end
				nst = S_IDLE;
			end

			S_CAP: begin                                 // an unimplemented instruction or data type: its frame
				fstate_cmd1  <= frame_cmd1(sh_cmd);
				fstate_cmd3  <= frame_cmd3(frame_cmd1(sh_cmd));
				fstate_stag  <= sh_stag;
				fstate_dtag  <= sh_dtag;
				if (!cap_unimp && sh_stag == 3'd5) sh_src[80] <= 1'b0;      // $3F80, $3C00 (the FPSP puts in its own)
				fstate_grs   <= 3'd0;
				fstate_wbte15 <= 1'b0;
				fstate_unimp <= 1'b1;
				fpu_used     <= 1'b1;
				if (cap_unimp) begin
					fstate_flags <= {cap_pk, 2'b00};
					fstate_e1    <= 1'b0;
					fstate_busy  <= 1'b0;
					unimp        <= 1'b1;
				end
				else begin
					fstate_flags   <= {cap_e1, 1'b0, cap_t};
					fstate_e1      <= cap_e1;
					w_s <= 1'b0; w_e[14:0] <= 15'd0; w_m <= 53'd0; w_g <= 3'd0; w_up <= 1'b0; w_x <= 8'd0;   // (WBTEMP)
					fstate_fpiar_c <= ia_we ? ia_wdata : fpiar;
					fstate_busy    <= 1'b1;
					unsupp         <= 1'b1;
				end
				nst = S_IDLE;
			end

			// FRESTORE of a normalised BUSY frame: both operands denormalised (cut, a bit a clock) as the frames show
			// them, normalised and rounded into P1, and shifted back
			S_RS0: begin
				r_nrm <= 1'b0;
				if (rs_na != 7'd0) sh_src[94:80] <= 15'd0;
				if (rs_nb != 7'd0) sh_dst[94:80] <= 15'd0;
				sh_src[79:64] <= 16'd0; sh_dst[79:64] <= 16'd0;
				rs_ca <= rs_na; rs_cb <= rs_nb;
				w_m <= 53'd0; w_g <= 3'd0; x_sh <= 6'd0; x_sgl <= 1'b0;
				nst = S_RSH;
			end
			S_RSH: begin
				if (rs_ca != 7'd0) begin sh_src[63:0] <= {1'b0, sh_src[63:1]}; rs_ca <= rs_ca - 7'd1; end
				if (rs_cb != 7'd0) begin sh_dst[63:0] <= {1'b0, sh_dst[63:1]}; rs_cb <= rs_cb - 7'd1; end
				if (rs_ca == 7'd0 && rs_cb == 7'd0) nst = r_nrm ? S_CLS : S_RSL;
			end
			S_RSL: begin : rsl
				logic la, lb;
				la = !sh_src[63] && !rs_ca[6] && !(&sh_src[94:80]);
				lb = !sh_dst[63] && !rs_cb[6] && !(&sh_dst[94:80]);
				if (la) begin sh_src[63:0] <= {sh_src[62:0], 1'b0}; rs_ca <= rs_ca + 7'd1; end
				if (lb) begin sh_dst[63:0] <= {sh_dst[62:0], 1'b0}; rs_cb <= rs_cb + 7'd1; end
				if (!la && !lb) nst = S_RSB;
			end
			S_RSB: begin
				r_xk <= X_RSB; x_q <= Q_RSB; x_e <= {3'd0, sh_dst[94:80]} - {11'd0, rs_cb}; x_s <= sh_dst[95];
				x_near <= !(&sh_dst[94:80]); x_st <= !(&sh_dst[94:80]) && |sh_dst[8:0];
				nst = S_INJ;
			end
			S_RSA: begin
				r_xk <= X_RSA; x_q <= Q_RSA; x_e <= {3'd0, sh_src[94:80]} - {11'd0, rs_ca}; x_s <= sh_src[95];
				x_near <= !(&sh_src[94:80]); x_st <= !(&sh_src[94:80]) && |sh_src[8:0];
				w_m <= 53'd0; w_g <= 3'd0;
				nst = S_INJ;
			end
			default: nst = S_IDLE;
		endcase

		if (p4_io && (p4_v || p4_x)) dout[95:64] <= i_ov && !p4_in ? i_sat : p4_i[31:0];
		if (p4_io && p4_v) done <= 1'b1;

		// the result register: by a_sel as it was decided in S_DEC, or in S_X for a result out of range
		if ((fst == S_X && p6_x) || fst == S_LD) begin
			case (a_sel)
				A_A:     begin a_e <= p1_ae[14:0]; a_m <= p1_am; end
				A_B:     begin a_e <= p1_be[14:0]; a_m <= p1_bm; end
				A_MAX:   begin
					a_e <= x_emax[14:0];
					a_m <= (x_pr == 2'd1 && !x_sg) ? {{24{1'b1}}, 29'd0} : {53{1'b1}};
				end
				A_ZERO:  begin a_e <= 15'd0;       a_m <= 53'd0; end
				A_INF0:  begin a_e <= 15'h7FFF;    a_m <= 53'd0; end
				A_DNAN:  begin a_e <= 15'h7FFF;    a_m <= {53{1'b1}}; end
				A_ONE:   if (FTRANS_HW) begin                       // 1, or the number before it
					a_e <= 15'h3FFF; a_m <= {1'b1, 52'd0};
					if (!a_z && (rnd_mode == 2'b01 || rnd_mode == 2'b10)) begin a_e[0] <= 1'b0; a_m <= {{24{1'b1}}, {29{x_pr != 2'd1}}}; end
				end
				default: begin a_e <= p6_e[14:0];  a_m <= p6_m; end
			endcase
			if (at_n) a_m[51] <= 1'b1;
			if (at_i) a_e <= 15'h7FFF;
			if (at_z || (r_un2 && p6_m == 53'd0)) a_e <= 15'd0;
		end

		fst    <= nst;
		dv_run <= nst == S_DIV;
		idle_r <= nst == S_IDLE;
		wb_r   <= nst == S_WB;
		acc_r  <= nacc;
	end
end

/* verilator lint_on BLKSEQ */

//------------------------------------------------------------------------------------------------ simulation only

// synthesis translate_off
/* verilator lint_off UNUSEDSIGNAL */
logic        fr_s [0:RN-1];       // the registers, for the benches
logic [14:0] fr_e [0:RN-1];
logic [63:0] fr_m [0:RN-1];
/* verilator lint_on UNUSEDSIGNAL */
always_ff @(posedge clk)
	if (!nreset || (ce && fp_reset))
		for (int k = 0; k < 8; k++) begin fr_s[k] <= 1'b0; fr_e[k] <= 15'h7FFF; fr_m[k] <= 64'hFFFF_FFFF_FFFF_F800; end
	else if (ce && pend_we && !pend_u) begin
		fr_s[pend_wa[RW-1:0]] <= pend_wd[68]; fr_e[pend_wa[RW-1:0]] <= pend_wd[67:53]; fr_m[pend_wa[RW-1:0]] <= {pend_wd[52:0], 11'd0};
	end
logic [3:0][2:0] cc_s;
always_ff @(posedge clk) if (nreset && ce) begin
	if (sel_x && rq && (qs != q_static(opmode, op_class, src_fmt) || aok_x != okv[src_r[RW-1:0]] || bok_x != okv[dst_r[RW-1:0]])) begin
		$display("FAIL: ap68080_fpu: the outside selection disagrees (%b, %b%b)", qs, aok_x, bok_x); $finish;
	end
	if (BANK && ((p6_u && idle_r) || (pend_we && !pend_u && 5'(pend_wa) >= 5'd8 && pend_wd[67:53] != 15'h7FFF && !pend_wd[52] && |pend_wd[67:0]))) begin
		$display("FAIL: ap68080_fpu: a program beside the pipeline, or a denormal in FP%0d", pend_wa); $finish;
	end
	if (p6_z && |p6_m && (p6_t || (p6_x && r_k != K_CMP))) begin $display("FAIL: ap68080_fpu: a zero with a mantissa"); $finish; end
	if (st_end && en0 && !i_st[3] && (st_n == 2'd3 || !(rq || p1_so || p2_so || p3_so || p4_so || p5_so || p6_so))) begin $display("FAIL: ap68080_fpu: a store ends without a status"); $finish; end
	cc_s <= {cc_s[2:0], cc_p};
	if (p6_v && p6_nw && !p6_so && !p6_io && cc_s[3] != {p6_s, p6_z, &p6_e[14:13] && p6_m[51]}) begin $display("FAIL: ap68080_fpu: P6 has not the condition codes of P2"); $finish; end
	if (p6_w && (fm_we || wb_we)) begin $display("FAIL: ap68080_fpu: two register writes"); $finish; end
	if (p6_u && (u_cv || p6_v || rf_we)) begin $display("FAIL: ap68080_fpu: two register writes of a program"); $finish; end
	if (pbusy && !idle_r) begin $display("FAIL: ap68080_fpu: the state machine runs beside the pipeline"); $finish; end
end
// synthesis translate_on
endmodule

/* verilator lint_off DECLFILENAME */
// 8 (or 32, in as many LUTs) x 69 bits, one write port, two asynchronous read ports (two LUT RAM copies)
module ap68080_fpu_rf #(parameter int AW = 3) (
	input  wire         clk, we,
	input  wire [AW-1:0] wa, ra, rb,
	input  wire  [68:0] wd,
	output wire  [68:0] rda, rdb
);
(* ram_style = "distributed", ramstyle = "MLAB, no_rw_check" *) logic [68:0] bank_a [1 << AW];
(* ram_style = "distributed", ramstyle = "MLAB, no_rw_check" *) logic [68:0] bank_b [1 << AW];
assign rda = bank_a[ra];
assign rdb = bank_b[rb];
always_ff @(posedge clk) if (we) begin bank_a[wa] <= wd; bank_b[wa] <= wd; end
endmodule
`default_nettype wire
