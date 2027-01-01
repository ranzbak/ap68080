//--------------------------------------------------------------------------//
// AP68040 - pipelined MC68040                                               //
//                                                                          //
// ap68040_fpif.sv - the FPU at the EX stage                                //
//                                                                          //
// Wraps the floating point unit (ap040_fpu: registers, conversion,        //
// arithmetic, FSAVE state) for the pipeline.  Microcode moves the data    //
// (memory, Dn, FMOVEM, frames); the OP_FPU uops below run the FPU side in //
// EX, in program order, and act only once they are the oldest uop in     //
// flight (WB empty), so no FPU side effect is ever taken back by an older //
// exception.  Sub-operation in uop.cond:                                  //
//                                                                          //
//   CHK   first uop of every FPU instruction (the extension and operation //
//         words in uop.target): waits for a background operation, delivers a//
//         pending arithmetic exception (pre-instruction: format $0, PC =  //
//         this instruction), latches the words, raises the encoding       //
//         faults (F-line, illegal, unimplemented EA) before any side      //
//         effect, and records FPIAR where the 68040 does.  Fused (sz W):  //
//         the last uop of FPm/<ea>/Dn/#imm to FPn, DISP in the same visit //
//   EAL   latches the operand address (for later exception frames)        //
//   DISP  the FPU operation: FPm/<ea>/Dn to FPn, FMOVECR, FPn to <ea>;    //
//         A, B and the latch carry the operand's long words               //
//   GET   long word 1 or 2 (imm 4, 8) of a store result or FMOVEM register//
//   END   last uop of a store, FMOVEM, FSAVE or FRESTORE: raises a store  //
//         exception after the stores, acknowledges FSAVE, applies         //
//         FRESTORE                                                        //
//   CRR   CRW   control register slot read / write (imm / immb: 0 FPCR,  //
//         1 FPSR, 2 FPIAR; a slot not in the list does nothing).  Bit 3:  //
//         it is the only uop of its instruction, and takes a pending     //
//         exception as CHK does                                          //
//   LIST  FMOVEM: latches the register list (static, or Dn = A);          //
//         result: the signed byte adjustment of (An)+ / -(An)             //
//   MVR   MVW   FMOVEM: raw register read / write of the next slot; with a//
//         static list (CHK latches it: mv_l) of the next register in it   //
//   COND  FBcc / FScc / FTRAPcc;  DBCC  FDBcc (B = Dn).  FBcc: bit 3 of    //
//         immb, as CRR's; the predicate is imm                            //
//   SV0   SVW   FSAVE: frame size (signed for -(An)) / frame word imm/4   //
//   RS0   RSW   FRESTORE: header check, frame size / frame word immb/4    //
//                                                                          //
// An operation that cannot trap (no exception enabled, its operands seen)  //
// leaves EX at once (`left`) and has the FPU's request registers, or the //
// queue in front of them; every other uop waits until all of those are   //
// under way or done (fbusy).  Its instruction has committed.             //
//                                                                          //
// FMOVE/FADD/FSUB/FMUL on ordinary operands go into the FPU's pipeline,  //
// done at issue (one may follow every cycle); every other uop that reads  //
// or writes FPU state waits until the pipeline is empty (pbusy).         //
// Register-destination arithmetic past every datatype check is released  //
// to the background (as the 68040 runs its FPU beside the integer unit); //
// an enabled exception of a released operation becomes pending and is    //
// taken at the next FPU instruction.  The rules follow the previous       //
// core's corpus-validated FPU sequencing (WinUAE fpp.cpp).                 //
//--------------------------------------------------------------------------//

module ap68040_fpif
	import ap68040_pkg::*;
#(
	parameter logic [7:0] FPU_REVISION = 8'h41,
	parameter bit         FPU_PIPE     = 1,
	parameter bit         FINT_HW      = 0,   // FINT and FINTRZ in hardware
	parameter bit         FTRANS_HW    = 0,   // FSIN, FCOS, FSINCOS and FTAN in hardware
	parameter bit         X080         = 0,   // 68080: a double in a data register, FMOVERZ, FMOVEURZ, FDBcc.L
	parameter int         FPU_BANK     = 0    // FP8 to FP31 behind a BANK prefix (ap68080_pkg.sv)
)(
	input  logic        clk,
	input  logic        nreset,

	// the uop in EX
	input  logic        ex_v,           // an OP_FPU uop is in EX
	input  logic  [3:0] sub,
	input  logic        fuse,           // CHK: dispatch in the same uop
	input  logic        ea_we,          // an operand's first load leaves EX: latch its EA
	input  logic        lcnt,           // DBCC: the counter is all of Dn
	input  logic        eal,            // CHK: latch the EA as well (EAL in the same uop)
	input  logic  [7:0] imm,            // operand A constant
	input  logic  [7:0] immb,           // operand B constant
	input  logic [31:0] av,
	input  logic [31:0] bv,
	input  logic [15:0] aw,             // CHK's words: extension, operation
	input  logic [15:0] bw,             // (registers, no mux)
	input  ap68080_pkg::fbank_t fb,     // ... and what their BANK prefix adds
	input  logic [15:0] dw_a,           // the same words of the uop entering
	input  logic [15:0] dw_b,           // EX (DC2's), and EX not holding
	input  logic        dw_ld,          // (DC2 moving on or EX emptying: the
	                                    // decode is of the uop EX has next)
	input  logic [31:0] latch,          // the operand's third long word
	input  logic [31:0] ea,             // the uop's EA (EAL)
	input  logic [31:0] pc,
	input  logic        safe,           // no older uop is in flight
	input  logic        adv,            // the uop leaves EX this cycle
	input  logic        kill,
	input  logic        left,           // the uop has left EX and its group commits: it does not hold, and it does not trap

	output logic        hold,
	output logic [31:0] res,
	output logic        dkill,          // no register write
	output logic        taken,          // FBcc / FDBcc
	output logic  [7:0] xvec,           // exception, 0 none
	output logic  [3:0] xfmt,
	output logic        xnext,          // stacked PC: the next instruction
	output logic [31:0] xaddr,          // frame address field
	output logic        xcommit,        // the uop's address updates stand
	output logic        st_kill,        // stores of this instruction suppressed

	// for uops on their way: an operation whose CHK does not wait (`left`) goes on beside everything else
	output logic        jam,            // one of them may not have gone into the FPU's pipeline: no more of them, and wait
	output logic        jam_rr,         // the same for a uop in RR: it will find jam gone in EX, 5 clocks later (or be issued again)
	output logic        piped,          // an operation that has left EX went into the pipeline, the clock before
	output logic        slow,           // an exception is enabled or pending, or an operation released: every CHK waits in EX
	output logic        stsy,           // FPSR does not have everything yet (for a uop in RR, that reads it three clocks later)
	output logic        ccb,            // ... nor will have the condition codes in 5 clocks (or: jam then)
	// an FBcc that leaves EX in its first clock: its predicate, and where the condition codes are (ap68080_pkg.sv CC_*)
	input  logic        cp_v, cp_t,     // EX has an FCMP or FTST, FTST: its registers came by st_ra in the two clocks before
	input  logic  [1:0] bc_w,
	input  logic  [5:0] bc_p,
	output logic        bc_t,           // it is taken
	output logic        bc_un,          // ... signals
	output logic        bc_no,          // they are not there: issue it again
	output logic  [7:0] ns,             // registers that may hold an operand that traps
	// a store of a register that is ordinary (st_ok) needs no uop here but its CHK, which sends its status through the pipeline.
	// The value is read beside it, st_ra: format, register, long word; bsy: these registers do not have theirs yet
	input  logic  [4:0] st_rn,          // it is this one, a clock before its CHK comes
	output logic        st_ok,
	output logic  [7:0] bsy,            // by the low three bits of its number (for a uop in RR, that reads three clocks later)
	input  logic  [9:0] st_ra,
	output logic [31:0] st_rd,
	output logic [31:0] st_r2, get_r2,  // a double's second long word: with st_rd, and of the last DISP that was a store

	// dynamic cancels at AG
	output logic  [7:0] mv_slots,       // FMOVEM slots that hold a register
	output logic  [2:0] cr_slots,       // FMOVEM control slots FPCR FPSR FPIAR
	output logic  [4:0] sv_words,       // FSAVE frame long words
	output logic  [4:0] rs_words,       // FRESTORE frame long words
	output logic  [1:0] fr_kind         // that frame: 0 NULL, 1 IDLE, 2 UNIMP, 3 BUSY
);

localparam logic [7:0] VEC_ILL = 8'd4, VEC_TRAPCC = 8'd7, VEC_FLINE = 8'd11,
                       VEC_FMTERR = 8'd14, VEC_BSUN = 8'd48, VEC_OPERR = 8'd52,
                       VEC_SNAN = 8'd54, VEC_UNSUP = 8'd55;

localparam bit          REV40       = (FPU_REVISION == 8'h40);
localparam logic [31:0] IDLE_HDR    = {FPU_REVISION, 24'd0};
localparam logic [31:0] UNIMP_HDR   = {FPU_REVISION, REV40 ? 8'h28 : 8'h30, 16'd0};
localparam logic [31:0] BUSY_HDR    = {FPU_REVISION, 8'h60, 16'd0};
localparam logic [4:0]  UNIMP_WORDS = REV40 ? 5'd11 : 5'd13;

//--------------------------------------------------------------------------
// helpers
//--------------------------------------------------------------------------
function automatic logic [3:0] fp_bytes(input logic [2:0] f);
	case (f)
		3'd0, 3'd1: fp_bytes = 4'd4;
		3'd4:       fp_bytes = 4'd2;
		3'd6:       fp_bytes = 4'd1;
		3'd5:       fp_bytes = 4'd8;
		default:    fp_bytes = 4'd12;
	endcase
endfunction

// a memory operand the FPU pipeline takes (ap040_fpu q_n): an integer, or
// a zero or normalized single/double/extended with an unbiased exponent
// within +-60, an infinity or a quiet NaN (formed here, as the operand is
// registered, so the FPU's dispatch starts from a register)
function automatic logic nice_mem(input logic [95:0] d, input logic [2:0] f);
	case (f)
		3'd0, 3'd4, 3'd6: nice_mem = 1'b1;
		3'd1: nice_mem = (&d[94:87]) ? d[86] || d[85:64] == 22'd0
		                 : (d[94:64] == 31'd0) || (d[94:87] >= 8'd67 && d[94:87] <= 8'd187);
		3'd5: nice_mem = (&d[94:84]) ? d[83] || d[82:32] == 51'd0
		                 : (d[94:32] == 63'd0) || (d[94:84] >= 11'd963 && d[94:84] <= 11'd1083);
		3'd2: nice_mem = (&d[94:80]) ? d[62] || d[61:0] == 62'd0
		                 : d[63] ? (d[94:80] >= 15'd16323 && d[94:80] <= 15'd16443) : (d[62:0] == 63'd0 && !(&d[94:93]));
		default: nice_mem = 1'b0;
	endcase
endfunction

// IEEE predicate over the FPSR condition codes {N, Z, I, NAN}
function automatic logic fp_cond(input logic [5:0] pred, input logic [3:0] cc);
	logic n, z, nan;
	n = cc[3]; z = cc[2]; nan = cc[0];
	case (pred[3:0])
		4'h0: fp_cond = 1'b0;
		4'h1: fp_cond = z;
		4'h2: fp_cond = !(nan | z | n);
		4'h3: fp_cond = z | !(nan | n);
		4'h4: fp_cond = n & !(nan | z);
		4'h5: fp_cond = z | (n & !nan);
		4'h6: fp_cond = !(nan | z);
		4'h7: fp_cond = !nan;
		4'h8: fp_cond = nan;
		4'h9: fp_cond = nan | z;
		4'hA: fp_cond = nan | !(n | z);
		4'hB: fp_cond = nan | z | !n;
		4'hC: fp_cond = nan | (n & !z);
		4'hD: fp_cond = nan | z | n;
		4'hE: fp_cond = !z;
		default: fp_cond = 1'b1;
	endcase
endfunction

// operand window: A, B, latch, left aligned by the source format
function automatic logic [95:0] din_of(input logic [2:0] f, input logic [31:0] a,
                                       input logic [31:0] b, input logic [31:0] c);
	case (f)
		3'd4:       din_of = {a[15:0], 80'd0};
		3'd6:       din_of = {a[7:0], 88'd0};
		3'd5:       din_of = {a, b, 32'd0};
		3'd2, 3'd3: din_of = {a, b, c};
		default:    din_of = {a, 64'd0};
	endcase
endfunction

//--------------------------------------------------------------------------
// the FPU
//--------------------------------------------------------------------------
logic        f_crwe, f_iawe, f_bsun, f_fmwe, f_rst, f_use;
logic        f_fsave_ack, f_rest_idle, f_rest_unimp, f_pendcap;
logic  [2:0] f_class, f_fmt, f_fmsel;
logic  [4:0] f_srcr, f_dstr, f_resr, n_srcr, n_dstr, n_resr;     // (n_: as they will be next cycle)
logic        f_bk, n_bk;
logic        n_aok, n_bok;    // the source and destination can be read next cycle,
logic        f_aok, f_bok;    // ... registered
logic  [6:0] f_opm;
logic  [2:0] n_class, n_fmt;   // ... f_class, f_fmt and f_opm as they will be next cycle
logic  [6:0] n_opm;
// (f_din also carries FMOVEM's register data and what is written to a control register: an operation's instruction
// waits until the FPU has taken its operand, so FMOVEM's writes come later)
logic [95:0] f_din;
logic        f_dnice;          // f_din is an ordinary operand (the FPU pipeline)
logic  [1:0] f_crsel;
logic [31:0] f_iapc;
logic        f_done, f_accepted, f_unimp, f_unsupp, f_excreq, f_used, f_wbok;
logic        f_pbusy;          // pipelined operations in flight
logic        f_soon;           // the state machine is about to finish
logic        f_pdone;          // the request went into the pipeline (this cycle)
logic        f_taken;          // ... or the state machine has it
logic        en0;
logic        f_nmw;            // ... it will take it soon
logic  [7:0] f_wn;             // registers that the pipeline writes later than in 3 clocks
logic        hv, hl;           // the request registers (f_class ... f_dnice) hold a request; it is one that has `left`
logic        ld;               // they can be loaded
logic        frun;             // the state machine works on one that has left
logic        fbusy;            // not all that have left are in the pipeline or done: every other uop waits
// the released operation ends cleanly: done, or its F_WB without an
// enabled exception (a cycle sooner)
wire         f_end = (f_done || f_wbok) && !f_excreq;
logic        fresh;            // a fused CHK's request went out last cycle
logic  [7:0] f_excvec, f_curvec;
logic [95:0] f_dout, f_fmrd;
logic  [3:0] f_cc;
logic  [2:0] f_cce, f_ccp;     // {N,Z,NAN} of the last compare, before its operation; in P2 or left there
logic        f_cceok, f_p1v;
logic        cc_sm;            // ... the state machine has or had that one: nothing in P2
logic [31:0] f_crrd;
logic        f_bsun_en;
logic        s_unimp, s_busy, s_wbte15, s_e1pend, s_resume;
logic [15:0] s_cmd1, s_cmd3;
logic  [2:0] s_stag, s_dtag, s_flags, s_grs;
logic [95:0] s_fpt, s_et, s_wbt;
logic [31:0] s_fpiarc;
// FRESTORE: the frame's words go to the FPU's frame registers as they are
// read (f_rwe/f_rwf/f_rwd); the resume decision's few bits stay here
logic        f_rwe;
logic  [3:0] f_rwf;
logic [31:0] f_rwd;
logic  [7:0] r_cusavepc;
logic        r_et15, r_fpt15, r_busy;
wire         fse;              // the END of a store that did not fail (below)

ap68080_fpu #(.PIPE(FPU_PIPE), .FINT_HW(FINT_HW), .FTRANS_HW(FTRANS_HW), .X080(X080), .BANK(FPU_BANK != 0)) fpu (
	.clk(clk), .nreset(nreset), .ce(1'b1),
	.req(hv), .op_class(f_class), .opmode(f_opm), .wb_ok(f_wbok),
	.src_fmt(f_fmt), .src_r(f_srcr), .dst_r(f_dstr), .res_r(f_resr), .bk(f_bk),
	.din(f_din), .din_nice(f_dnice), .done(f_done), .accepted(f_accepted),
	.unimp(f_unimp), .unsupp(f_unsupp),
	.exc_req(f_excreq), .exc_vec(f_excvec), .dout(f_dout),
	.fpcc(f_cc), .cp_v(cp_v), .cp_t(cp_t), .cc_e(f_cce), .cc_eok(f_cceok), .cc_p(f_ccp), .p1_busy(f_p1v),
	.cr_sel(f_crsel), .cr_we(f_crwe), .cr_wdata(f_din[95:64]), .cr_rdata(f_crrd),
	.bsun_req(f_bsun), .bsun_enable(f_bsun_en),
	.ia_we(f_iawe), .ia_wdata(f_iapc),
	.fm_sel(f_fmsel), .fm_we(f_fmwe), .fm_wdata(f_din), .fm_rdata(f_fmrd),
	.st_end(fse), .use_set(f_use), .fpu_used(f_used), .pbusy(f_pbusy), .soon(f_soon), .pdone(f_pdone),
	.src_n(n_srcr), .dst_n(n_dstr), .aok_n(n_aok), .bok_n(n_bok), .sel_x(1'b1), .aok_x(f_aok), .bok_x(f_bok),
	.opmode_n(n_opm), .op_class_n(n_class), .src_fmt_n(n_fmt), .n_ld(ld), .taken(f_taken), .fr_ns(ns), .en0(en0), .nmw(f_nmw), .wr_n(f_wn), .st_rn(st_rn), .st_ok(st_ok), .st_ra(st_ra), .st_rd(st_rd), .st_r2(st_r2),
	.fstate_unimp(s_unimp),
	.fstate_cmd1(s_cmd1), .fstate_cmd3(s_cmd3),
	.fstate_stag(s_stag), .fstate_dtag(s_dtag), .fstate_flags(s_flags),
	.fstate_fpt(s_fpt), .fstate_et(s_et),
	.fsave_ack(f_fsave_ack), .frestore_idle(f_rest_idle), .frestore_unimp(f_rest_unimp),
	.pend_capture(f_pendcap), .cur_vec(f_curvec),
	.frestore_e1_pend(s_e1pend), .frestore_resume(s_resume),
	.frestore_cusavepc(r_cusavepc), .frestore_et15(r_et15), .frestore_fpt15(r_fpt15),
	.fstate_grs(s_grs), .fstate_wbte15(s_wbte15),
	.fstate_busy(s_busy), .fstate_wbt(s_wbt), .fstate_fpiar_c(s_fpiarc),
	.frestore_busy(r_busy),
	.frestore_we(f_rwe), .frestore_wf(f_rwf), .frestore_wd(f_rwd),
	.fp_reset(f_rst)
);

//--------------------------------------------------------------------------
// state
//--------------------------------------------------------------------------
logic [15:0] opw_q, ext_q;     // the instruction's words (latched by CHK)
logic        fsr_q;            // ... it is FSAVE or FRESTORE (for END's hold)
logic [31:0] lst_q;            // ... FMOVEM's LIST result for a static list: its
                               // bytes, negated for -(An)
logic        bg;               // a released operation is running
logic        pend;             // its enabled exception, for the next FPU instruction
logic  [7:0] pend_vec;
logic        go;               // DISP: the request is out
logic        done_q;           // DISP (store): the outcome is known
// the operation in EX ended with an enabled arithmetic exception (the
// FPU's one-cycle exc_req): it is pending for the next FPU instruction,
// as a released operation's is (MC68040UM 9.7: arithmetic exceptions are
// taken pre-instruction at the next FPU instruction; WinUAE fp_exp_pend),
// and the instruction completes
logic        fx_q;
logic [31:0] eaa;              // the operand address
logic        eav;
logic        sx_v;             // a store's exception, raised by END
logic  [7:0] sx_vec;
logic  [3:0] sx_fmt;
logic [31:0] sx_addr;
logic        sx_kill;          // the stores are suppressed
logic  [7:0] list;             // FMOVEM: the register list
logic        mv_lsb, mv_rev, mv_st, mv_m1;
logic        mv_on;            // it is an FMOVEM: the raw read port has the next register (cur_reg)
logic        mv_l;             // only the list's registers are visited (mv_slots: those left)
logic  [2:0] slot;
logic        crr_wait;         // CRR: the control register read's cycle
logic [95:0] get_q;            // the long words GET returns
assign get_r2 = get_q[63:32];

// an operation that has left EX, in its one clock here
wire        fst = ex_v && left && sub == FC_CHK && fuse;
// ... and a store that has, and whose other uops need nothing here (imm): the pipeline gets its status only (opclass 001)
wire        fss = ex_v && left && sub == FC_CHK && !fuse && imm[0];
// (the status, which the pipeline has or will have, and FPIAR come with the END: the store may fail, and then there was no instruction)
assign      fse = ex_v && adv && !sx_v && sub == FC_END && bw[15:6] == 10'b1111_0010_00 && aw[15:13] == 3'b011 && (left || (!aw[10] && aw[12:11] != 2'b01));
// ... and a write of FPCR or FPSR: the FPU does it in the order of the operations (class 100)
wire        fcr = ex_v && left && sub == FC_CRW && immb[3];
wire        fsq = fst || fss || fcr;
// the words decoded: CHK's own, else the latched ones
wire [15:0] opw = (sub == FC_CHK) ? bw : opw_q;
wire [15:0] ext = (sub == FC_CHK || sub == FC_CRW) ? aw : ext_q;
wire  [2:0] eam = opw[5:3];
wire  [2:0] ear = opw[2:0];
wire  [2:0] ocl = ext[15:13];
wire  [2:0] fmt = ext[12:10];
wire        fsi = !fmt[0] && fmt != 3'd2;       // the store of an integer: the pipeline makes that (opclass 011)
wire  [6:0] opm = ext[6:0];
wire        is_gen   = (opw[15:6] == 10'b1111_0010_00);
wire        is_cc    = (opw[15:6] == 10'b1111_0010_01);   // FScc FDBcc FTRAPcc
wire        is_bcc   = sub == FC_COND && immb[3];
wire        is_fsave = (opw[15:6] == 10'b1111_0011_00);
wire        is_frest = (opw[15:6] == 10'b1111_0011_01);
wire        is_ftrap = is_cc && (eam == 3'd7) && (ear >= 3'd2) && (ear <= 3'd4);
wire        ea_dn    = (eam == 3'd0);
wire        ea_an    = (eam == 3'd1);
wire        ea_pi    = (eam == 3'd3);
wire        ea_pd    = (eam == 3'd4);
wire        ea_imm   = (eam == 3'd7) && (ear == 3'd4);
wire        ea_pcrel = (eam == 3'd7) && (ear == 3'd2 || ear == 3'd3);
wire        ea_dalt  = (eam >= 3'd2) && !(eam == 3'd7 && ear >= 3'd2);
// control registers of FMOVE(M): FPCR FPSR FPIAR; an empty list is FPIAR
wire  [2:0] crl      = (ext[12:10] == 3'd0) ? 3'b001 : ext[12:10];

//--------------------------------------------------------------------------
// CHK: the encoding faults, in the 68040's order (old core S_FPU_DEC)
//--------------------------------------------------------------------------
// (a function of the two words: CHK's come with the uop, known in DC2, so the
// decode is registered as the uop enters EX -- off the hold and exception
// paths; the live decode checks it in simulation)
function automatic logic hw_op(input logic [6:0] op);
	hw_op = op_in_hw(op) || (FINT_HW && (op == 7'h01 || op == 7'h03)) || (FTRANS_HW && trans_op(op));
endfunction
function automatic logic [6:0] chk_dec(input logic [15:0] ow, input logic [15:0] ew);
	logic [1:0] oc;
	logic [2:0] em, er, ol, fm, cl;
	logic       dn, an, pi, pd, im, pc, dalt, x, ill, un, ia;
	em = ow[5:3]; er = ow[2:0];
	ol = ew[15:13]; fm = ew[12:10];
	cl = (ew[12:10] == 3'd0) ? 3'b001 : ew[12:10];
	dn = (em == 3'd0); an = (em == 3'd1); pi = (em == 3'd3); pd = (em == 3'd4);
	im = (em == 3'd7) && (er == 3'd4);
	pc = (em == 3'd7) && (er == 3'd2 || er == 3'd3);
	dalt = (em >= 3'd2) && !(em == 3'd7 && er >= 3'd2);
	x = 1'b0; ill = 1'b0; un = 1'b0; ia = 1'b0;
	oc = opmode_class(ew[6:0]);
	if (ow[15:6] == 10'b1111_0010_00) case (ol)
		3'b000: begin
			if (oc == 2'd1) x = 1'b1;
			else if (oc == 2'd2) begin x = 1'b1; ill = 1'b1; end
		end
		3'b001: x = 1'b1;
		3'b010: begin
			if (fm != 3'd7 && oc == 2'd1) x = 1'b1;
			else if (fm != 3'd7 && oc == 2'd2) begin x = 1'b1; ill = 1'b1; end
			else if (fm == 3'd7) begin
				// FMOVECR: an <ea> field other than 0 is not one; F-line
				// (format $0; the M68040FPSP's x_fline.sa handles "an
				// fmovecr with a non-zero <ea> field")
				if (ow[5:0] != 6'd0) x = 1'b1;
			end
			else if (dn && fp_bytes(fm) > 4'd4 && !(X080 && fm == 3'd5 && hw_op(ew[6:0]))) begin
				// an unimplemented Dn source format records FPIAR first;
				// a software opmode reports through the FPSP route
				x = 1'b1; ia = 1'b1;
				un = !(hw_op(ew[6:0]) || fm == 3'd3);
			end
			else if (an) begin
				x = 1'b1; ia = 1'b1; un = !hw_op(ew[6:0]);
			end
		end
		3'b011: begin
			if (dn) begin
				if (!(fm == 3'd3 || fm == 3'd7 || (X080 && fm == 3'd5)) && fp_bytes(fm) > 4'd4) x = 1'b1;
			end
			else if (!dalt) x = 1'b1;
		end
		3'b100, 3'b101: begin
			if (dn && !(cl == 3'b100 || cl == 3'b010 || cl == 3'b001)) x = 1'b1;
			else if (an && cl != 3'b001) x = 1'b1;
			else if (ew[13] && (im || pc)) x = 1'b1;
		end
		default: begin   // FMOVEM data registers
			if (em < 3'd2 || im) x = 1'b1;
			else if (ew[13] && (pi || pc)) x = 1'b1;
			else if (!ew[13] && pd) x = 1'b1;
		end
	endcase
	// with FSAVE/FRESTORE (CHK's pending rule) and the conditionals
	chk_dec = {(ow[15:6] == 10'b1111_0010_00) && ew[15], x, ill, un, ia,
	           (ow[15:7] == 9'b1111_0011_0),
	           (ow[15:6] == 10'b1111_0010_01)};
endfunction
logic [6:0] cq;                 // chk_dec of the uop in EX (CHK's words)
always_ff @(posedge clk)
	if (!nreset) cq <= '0;
	else if (dw_ld) cq <= chk_dec(dw_b, dw_a);
wire chk_st  = cq[6];           // FMOVEM, control registers: none of their uops waits for the pipeline, this one does
wire chk_x   = cq[5];
wire chk_ill = cq[4];
wire chk_un  = cq[3];
wire chk_ia  = cq[2];
wire chk_fs  = cq[1];           // FSAVE or FRESTORE
// synthesis translate_off
always_ff @(posedge clk)
	if (nreset && ex_v && sub == FC_CHK && cq != chk_dec(bw, aw)) begin
		$display("FAIL: fpif: CHK's registered decode %b, its words decode %b", cq, chk_dec(bw, aw));
		$finish;
	end
// synthesis translate_on

// FMOVEM slot -> list bit -> register
function automatic logic [2:0] slot_bit(input logic [2:0] k, input logic lsb);
	slot_bit = lsb ? k : (3'd7 - k);
endfunction
// mv_slots: list in slot order, a register of its own (set with list and
// mv_lsb, so the same value a cycle earlier than a decode of them: it feeds
// AG's dynamic cancel, and so the register file's write enable)
wire [2:0] cur_bit = slot_bit(slot, mv_lsb);
wire [2:0] cur_reg = (!mv_st || mv_m1) ? (3'd7 - cur_bit) : cur_bit;  // loads: bit 7 = FP0
wire       cur_on  = list[cur_bit];
assign cr_slots = {crl[0], crl[1], crl[2]};       // bit 0 = FPCR slot
function automatic logic [1:0] crsel_of(input logic [1:0] k);   // the FPU's cr_sel
	crsel_of = (k == 2'd0) ? 2'd2 : (k == 2'd1) ? 2'd1 : 2'd0;
endfunction

// LIST's result from the instruction's words as CHK latches them
function automatic logic [31:0] lst_of(input logic [15:0] ow, input logic [15:0] xw);
	logic [3:0] n;
	logic [6:0] b;
	n = 4'd0;
	for (int i = 0; i < 8; i++) n = n + {3'd0, xw[i]};
	b = 7'(n) * 7'd12;
	lst_of = (ow[5:3] == 3'd4) ? -{25'd0, b} : {25'd0, b};
endfunction
// ... and for a dynamic list (Dn): from the operand, the words latched
function automatic logic [31:0] lst_dyn(input logic [15:0] ow, input logic [7:0] l);
	logic [3:0] n;
	logic [6:0] b;
	n = 4'd0;
	for (int i = 0; i < 8; i++) n = n + {3'd0, l[i]};
	b = 7'(n) * 7'd12;
	lst_dyn = (ow[5:3] == 3'd4) ? -{25'd0, b} : {25'd0, b};
endfunction
// FMOVEM list and adjustment (LIST, combinational for its result)
logic [7:0] l_now;
logic [6:0] l_bytes;
always_comb begin
	logic [3:0] n;
	l_now = ext[11] ? av[7:0] : ext[7:0];
	n = 4'd0;
	for (int i = 0; i < 8; i++) n = n + {3'd0, l_now[i]};
	l_bytes = 7'(n) * 7'd12;
end

// FSAVE frame
logic [1:0] sv_now;
always_comb begin
	if (!f_used)                sv_now = 2'd0;
	else if (s_unimp && s_busy) sv_now = 2'd3;
	else if (s_unimp)           sv_now = 2'd2;
	else                        sv_now = 2'd1;
end
function automatic logic [6:0] kbytes(input logic [1:0] k);
	kbytes = (k == 2'd3) ? 7'd100 : (k == 2'd2) ? {UNIMP_WORDS, 2'b00} : 7'd4;
endfunction
assign sv_words = (fr_kind == 2'd3) ? 5'd25 : (fr_kind == 2'd2) ? UNIMP_WORDS : 5'd1;
assign rs_words = sv_words;
function automatic logic [1:0] rs_kind_of(input logic [31:0] h);
	rs_kind_of = (h == BUSY_HDR) ? 2'd3 : (h == UNIMP_HDR) ? 2'd2 :
	             (h[31:24] == 8'd0) ? 2'd0 : 2'd1;
endfunction
wire rs_ok = (av[31:24] == 8'd0) || (av == IDLE_HDR) || (av == UNIMP_HDR) || (av == BUSY_HDR);

function automatic logic [31:0] busy_word(input logic [4:0] n);
	case (n)
		5'd0:  busy_word = BUSY_HDR;
		5'd6:  busy_word = {s_wbt[95:80], 16'd0};
		5'd7:  busy_word = s_wbt[63:32];
		5'd8:  busy_word = s_wbt[31:0];
		5'd10: busy_word = s_fpiarc;
		5'd13: busy_word = {s_cmd3, 16'd0};
		5'd15: busy_word = {s_stag, 3'd0, s_grs, 23'd0};
		5'd16: busy_word = {s_cmd1, 16'd0};
		5'd17: busy_word = {s_dtag, 8'd0, s_wbte15, 20'd0};
		5'd18: busy_word = {5'd0, s_flags[2], s_flags[1], 4'd0, s_flags[0], 20'd0};
		5'd19: busy_word = s_fpt[95:64];
		5'd20: busy_word = s_fpt[63:32];
		5'd21: busy_word = s_fpt[31:0];
		5'd22: busy_word = s_et[95:64];
		5'd23: busy_word = s_et[63:32];
		5'd24: busy_word = s_et[31:0];
		default: busy_word = 32'd0;
	endcase
endfunction
function automatic logic [31:0] unimp_word(input logic [4:0] n0);
	logic [4:0] n;
	n = (REV40 && n0 != 5'd0) ? n0 + 5'd2 : n0;   // $40 omits words 1 and 2
	case (n)
		5'd0:  unimp_word = UNIMP_HDR;
		5'd1:  unimp_word = {s_cmd3, 16'd0};
		5'd3:  unimp_word = {s_stag, 3'd0, s_grs, 23'd0};
		5'd4:  unimp_word = {s_cmd1, 16'd0};
		5'd5:  unimp_word = {s_dtag, 8'd0, s_wbte15, 20'd0};
		5'd6:  unimp_word = {5'd0, s_flags[2], s_flags[1], 4'd0, s_flags[0], 20'd0};
		5'd7:  unimp_word = s_fpt[95:64];
		5'd8:  unimp_word = s_fpt[63:32];
		5'd9:  unimp_word = s_fpt[31:0];
		5'd10: unimp_word = s_et[95:64];
		5'd11: unimp_word = s_et[63:32];
		5'd12: unimp_word = s_et[31:0];
		default: unimp_word = 32'd0;
	endcase
endfunction

//--------------------------------------------------------------------------
// the uop in EX
//--------------------------------------------------------------------------
wire chk_pend = pend && !chk_fs;     // (CHK's) FSAVE/FRESTORE: their own rules
// uops with no FPU side effect need not wait to be the oldest: GET reads
// the latched result, MVR an FP register; END of an instruction with no store exception
// pending and not FSAVE/FRESTORE does nothing (a fault of an older uop
// discards it with the rest)
// (END's instruction is the latched one: fsr_q, not the opcode decode)
wire nosafe = (sub == FC_GET) || (sub == FC_MVR) || (sub == FC_END && !sx_v && !fsr_q);
// synthesis translate_off
always_ff @(posedge clk)
	if (nreset && ex_v && sub == FC_END && fsr_q != (is_fsave || is_frest)) begin
		$display("FAIL: fpif: fsr_q %b, the instruction's FSAVE/FRESTORE %b", fsr_q, is_fsave || is_frest);
		$finish;
	end
// synthesis translate_on

wire  [31:0] bv_m1    = bv - 32'd1;
wire  [31:0] dbcc_res = {lcnt ? bv_m1[31:16] : bv[31:16], bv_m1[15:0]};
logic [31:0] res_g;            // the result as the hold logic forms it (checked, then unused)
always_comb begin
	hold    = 1'b0;
	res_g   = 32'd0;
	dkill   = 1'b0;
	taken   = 1'b0;
	xvec    = 8'd0;
	xfmt    = 4'd0;
	xnext   = 1'b0;
	xaddr   = pc;
	xcommit = 1'b0;
	st_kill = sx_kill;
	if (ex_v && !fst) begin
		if ((!safe && !nosafe) || (fbusy && !go && !left)) hold = 1'b1;
		// FPU state (registers, FPSR, condition codes, control registers,
		// frames) is current only once the pipelined operations complete:
		// only a new operation (CHK, EAL, DISP) goes ahead of them
		else if (f_pbusy && !left && !((sub == FC_CHK && !chk_st) || sub == FC_EAL || sub == FC_DISP || sub == FC_GET))
			hold = 1'b1;
		else case (sub)
			FC_CHK: begin
				// the released operation completing this cycle without an
				// exception lets CHK go (one that raises one makes it pending
				// at this edge: CHK waits and delivers it)
				// the FPU sees it now: done at once if it went into the
				// pipeline (pdone: the registered done of this cycle may be
				// a released operation's, which fresh masks)
				if (fuse && go && fresh && !f_pdone) hold = 1'b1;
				else if (fuse && go) begin
					// dispatched (below): DISP's outcome
					if (f_unimp) begin
						xvec = VEC_FLINE; xfmt = 4'd2; xnext = 1'b1;
						xaddr = eav ? eaa : 32'd0; xcommit = 1'b1;
					end
					else if (f_unsupp) begin
						xvec = VEC_UNSUP; xfmt = 4'd3; xnext = 1'b1;
						xaddr = eav ? eaa : 32'd0; xcommit = 1'b1;
					end
					else if (f_excreq || fx_q) ;   // pending: the instruction completes
					else if (!(f_accepted || f_done || f_pdone)) hold = 1'b1;
				end
				else if (bg && !f_end) hold = 1'b1;
				else if (chk_pend) begin
					xvec = pend_vec;
				end
				else if (chk_x) begin
					xvec = chk_ill ? VEC_ILL : VEC_FLINE;
					if (chk_un) begin xfmt = 4'd2; xnext = 1'b1; xaddr = 32'd0; end
				end
				else if (fuse) hold = 1'b1;    // dispatching this cycle
			end
			FC_DISP: begin
				if (ocl == 3'b011) begin
					// a store: its outcome first; its exception comes from END
					// (a clean one leaves as it is done; the rest the cycle
					// after, when sx_kill can hold back the stores)
					if (!done_q && !(go && f_done && !f_excreq && !f_unimp && !f_unsupp)) hold = 1'b1;
					if (ea_dn) begin
						case (fmt)
							3'd4:    res_g = {bv[31:16], f_dout[79:64]};
							3'd6:    res_g = {bv[31:8], f_dout[71:64]};
							default: res_g = f_dout[95:64];
						endcase
						dkill = sx_kill;
					end
					else res_g = f_dout[95:64];
				end
				else if (go && f_unimp) begin
					xvec = VEC_FLINE; xfmt = 4'd2; xnext = 1'b1;
					xaddr = eav ? eaa : 32'd0; xcommit = 1'b1;
				end
				else if (go && f_unsupp) begin
					xvec = VEC_UNSUP; xfmt = 4'd3; xnext = 1'b1;
					xaddr = eav ? eaa : 32'd0; xcommit = 1'b1;
				end
				else if (go && (f_excreq || fx_q)) ;   // pending: the instruction completes
				else if (!(go && (f_accepted || f_done || f_pdone))) hold = 1'b1;
			end
			FC_GET: begin
				res_g = imm[2] ? get_q[63:32] : get_q[31:0];
				dkill = sx_kill;              // (a double to Dn)
			end
			FC_END: begin
				if (sx_v) begin
					xvec = sx_vec; xfmt = sx_fmt; xnext = 1'b1; xaddr = sx_addr;
					xcommit = 1'b1;
				end
			end
			FC_CRR: begin
				res_g = f_crrd;
				dkill = !imm[3] && !cr_slots[imm[1:0]];
				if (imm[3] && bg) hold = 1'b1;
				else if (imm[3] && pend) begin xvec = pend_vec; dkill = 1'b1; st_kill = 1'b1; end
				else if (!crr_wait) hold = 1'b1;
			end
			FC_CRW: if (immb[3] && !left) begin
				if (bg) hold = 1'b1;
				else if (pend) xvec = pend_vec;
			end
			FC_LIST: res_g = (ea_pd) ? -{25'd0, l_bytes} : {25'd0, l_bytes};
			FC_MVR: begin
				res_g = mv_rev ? f_fmrd[31:0] : f_fmrd[95:64];
			end
			FC_COND, FC_DBCC: begin
				logic [5:0] pred;
				logic c;
				pred = is_bcc ? imm[5:0] : ext[5:0];
				c = fp_cond(pred, f_cc);
				if (is_bcc && bg) hold = 1'b1;
				else if (is_bcc && pend) xvec = pend_vec;
				else if (pred[4] && f_cc[0] && f_bsun_en) begin
					xvec = VEC_BSUN; dkill = 1'b1; st_kill = 1'b1;     // (taken in front of the instruction: nothing is written)
				end
				else if (sub == FC_DBCC) begin
					res_g = dbcc_res;
					dkill = c;
					taken = !c && (bv[15:0] != 16'd0 || (lcnt && bv[31:16] != 16'd0));
				end
				else if (is_bcc) taken = c;
				else if (is_ftrap) begin
					if (c) begin xvec = VEC_TRAPCC; xfmt = 4'd2; xnext = 1'b1; end
				end
				else res_g = {bv[31:8], {8{c}}};      // FScc
			end
			FC_SV0: begin
				if (bg) hold = 1'b1;
				else if (pend && !s_unimp) begin
					// frameless fallback: an earlier FSAVE already took the
					// pending exception's frame
					xvec = pend_vec;
				end
				res_g = ea_pd ? -{25'd0, kbytes(sv_now)} : {25'd0, kbytes(sv_now)};
			end
			FC_SVW: res_g = (fr_kind == 2'd3) ? busy_word(imm[6:2]) :
			              (fr_kind == 2'd2) ? unimp_word(imm[6:2]) :
			              (fr_kind == 2'd1) ? IDLE_HDR : 32'd0;
			FC_RS0: begin
				if (bg) hold = 1'b1;
				res_g = {25'd0, kbytes(rs_kind_of(av))};
				// an unknown frame is a format error at the FRESTORE
				if (!rs_ok) xvec = VEC_FMTERR;
			end
			default: ;
		endcase
	end
end

// the result, by the sub-operation only: EX takes it when the uop
// completes, so it need not wait for the hold's conditions (ex_v, safe,
// the pipeline): those stay off the result's path to the register file
always_comb begin
	res = 32'd0;
	case (sub)
		FC_DISP: if (ocl == 3'b011) begin
			res = f_dout[95:64];
			if (ea_dn && fmt == 3'd4) res[31:16] = bv[31:16];
			if (ea_dn && fmt == 3'd6) res[31:8]  = bv[31:8];
		end
		FC_GET:  res = imm[2] ? get_q[63:32] : get_q[31:0];
		FC_CRR:  res = f_crrd;
		FC_LIST: res = ext_q[11] ? lst_dyn(opw_q, av[7:0]) : lst_q;
		FC_MVR:  res = mv_rev ? f_fmrd[31:0] : f_fmrd[95:64];
		FC_DBCC: res = dbcc_res;
		FC_COND: res = {bv[31:8], {8{fp_cond(ext[5:0], f_cc)}}};   // FScc
		FC_SV0:  res = ea_pd ? -{25'd0, kbytes(sv_now)} : {25'd0, kbytes(sv_now)};
		FC_SVW:  res = (fr_kind == 2'd3) ? busy_word(imm[6:2]) :
		               (fr_kind == 2'd2) ? unimp_word(imm[6:2]) :
		               (fr_kind == 2'd1) ? IDLE_HDR : 32'd0;
		FC_RS0:  res = {25'd0, kbytes(rs_kind_of(av))};
		default: ;
	endcase
end
// synthesis translate_off
always_ff @(posedge clk)
	if (nreset && ex_v && res_g != res && res_g != 32'd0) begin
		$display("FAIL: fpif result %h, the gated one %h (sub %0d)", res, res_g, sub);
		$finish;
	end
// synthesis translate_on

//--------------------------------------------------------------------------
// sequential
//--------------------------------------------------------------------------
wire act = ex_v && (safe || nosafe) && (left || !fbusy || go) && !fst && !fcr;
wire req = act && !go && (sub == FC_DISP || (sub == FC_CHK && fuse && !(bg && !f_end) && !chk_pend && !chk_x));

//--------------------------------------------------------------------------
// the FPU's request registers, and the queue in front of them.  An operation that has left EX goes into the registers, or
// behind others that wait there.  That happens when one of them turns out not to be for the pipeline.  `jam` says so from the
// next clock on, and an operation that comes to EX then is issued again, so there are never more than two in the queue
//--------------------------------------------------------------------------
typedef struct packed {
	logic  [2:0] cls, fmt;
	logic  [4:0] src, dst, res;
	logic        bk;
	logic  [6:0] opm;
	logic        nice;
	logic [95:0] din;
} req_t;
req_t       rn, qo, qo_m;
logic [2:0] qw, qr;
wire        q_ne = qw != qr;
wire        push = fsq && (q_ne || !ld);
ap68080_lutram #(.AW(2), .DW($bits(req_t))) queue (.clk, .we(push), .wa(qw[1:0]), .wd(rn), .ra(qr[1:0]), .q(qo_m));
always_comb begin
	qo = qo_m;
	if (FPU_BANK == 0) begin qo.bk = 1'b0; qo.src[4:3] = 2'd0; qo.dst[4:3] = 2'd0; end
	if (FPU_BANK != 2) qo.res = qo.dst;
end
always_comb begin
	rn.cls = ocl; rn.fmt = fmt; rn.opm = opm;
	rn.bk = fb.p;
	rn.dst = {fb.b, ext[9:7]};
	rn.res = FPU_BANK == 2 ? fb.d : rn.dst;
	rn.src = ((sub == FC_DISP || fss) && ocl == 3'b011) ? rn.dst : {fb.s, ext[12:10]};
	if (fss && !fsi) begin rn.cls = 3'b001; rn.opm = fmt == 3'd1 ? 7'h40 : 7'h44; end       // (rounds as FSMOVE or FDMOVE)
	rn.din = din_of(fcr ? 3'd0 : fmt, av, bv, latch);
	rn.nice = nice_mem(rn.din, fmt);
end
assign ld    = !hv || f_taken;
assign fbusy = (hv && hl) || q_ne || frun;
assign slow  = !en0 || pend || bg || !f_used;       // (unused: a read of a control register, too, must be seen by the next FSAVE)
always_ff @(posedge clk)
	if (!nreset) begin qw <= '0; qr <= '0; hv <= 1'b0; hl <= 1'b0; frun <= 1'b0; jam <= 1'b0; jam_rr <= 1'b0; stsy <= 1'b0; ccb <= 1'b0; piped <= 1'b0; bsy <= '0; end
	else begin
		if (push) qw <= qw + 3'd1;
		if (q_ne && ld) qr <= qr + 3'd1;
		if (ld) begin hv <= q_ne || fsq || req; hl <= q_ne || fsq; end
		frun <= (hv && hl && f_taken && !f_pdone) || (frun && !f_done);
		piped <= hv && hl && f_pdone && !f_class[2];
		if (hv && hl && f_taken) cc_sm <= !f_pdone;
		stsy <= fsq || hv || q_ne || (frun && !f_done) || f_pbusy;
		ccb  <= fsq || hv || q_ne || (frun && !f_done && !f_soon);
		jam  <= (hv && hl && !f_pdone && !f_nmw) || q_ne || push || (frun && !f_done);
		jam_rr <= (hv && hl && ((!f_pdone && !f_nmw) || f_class == 3'b011)) || q_ne || push || (frun && !f_done && !f_soon);
		bsy  <= f_wn | {8{(hv && hl && !f_pdone) || q_ne || push || (frun && !f_done)}} | ({7'd0, fst && opm != 7'h38 && opm != 7'h3A} << rn.res[2:0]);
	end
// synthesis translate_off
always_ff @(posedge clk) if (nreset) begin
	if (push && 3'(qw - qr) == 3'd4) begin $display("FAIL: fpif: the queue is full"); $finish; end
	if (((hv && hl) || frun) && (f_unimp || f_unsupp || f_excreq)) begin $display("FAIL: fpif: an operation that has left EX traps"); $finish; end
	if (ex_v && left && !fst && (hold || xvec != 8'd0)) begin $display("FAIL: fpif: uop %0d has left EX, but waits or traps", sub); $finish; end
	if (fsq && slow) begin $display("FAIL: fpif: an operation has left EX in the slow state"); $finish; end
end
// synthesis translate_on

// FBcc in EX.  Behind a compare that did not go straight through the pipeline P2 has nothing for it; an unusual operand has no early answer
wire  [2:0] bcc = bc_w == ap68080_pkg::CC_E ? f_cce : bc_w == ap68080_pkg::CC_P2 ? f_ccp : {f_cc[3:2], f_cc[0]};
assign bc_t  = fp_cond(bc_p, {bcc[2:1], 1'b0, bcc[0]});
assign bc_un = bc_p[4] && bcc[0];
assign bc_no = bc_w == ap68080_pkg::CC_E ? !f_cceok : jam || (bc_w == ap68080_pkg::CC_P2 && (hv || f_p1v || cc_sm));

// the source and destination registers as they will be next cycle (CHK
// with DISP, DISP, the MVR read): the FPU's register-ready flags are
// selected by them ahead, into flip-flops (f_aok, f_bok), so its dispatch
// -- pdone, and with it the core's stall path -- starts from those
// (and the operation's class, opmode and format: the FPU registers whether
// the request can go into its pipeline from them, a cycle ahead)
always_comb begin
	n_srcr  = mv_on ? {2'd0, cur_reg} : f_srcr;
	n_resr  = f_resr;
	n_bk    = f_bk;
	n_dstr  = f_dstr;
	n_class = f_class;
	n_opm   = f_opm;
	n_fmt   = f_fmt;
	if (q_ne)            {n_class, n_fmt, n_srcr, n_dstr, n_resr, n_bk, n_opm} = {qo.cls, qo.fmt, qo.src, qo.dst, qo.res, qo.bk, qo.opm};
	else if (fsq || req) {n_class, n_fmt, n_srcr, n_dstr, n_resr, n_bk, n_opm} = {rn.cls, rn.fmt, rn.src, rn.dst, rn.res, rn.bk, rn.opm};
end

// FMOVEM: the list l, its registers in slot order, and the first of them
// (LIST starts at slot 0 instead, and visits all eight)
function automatic logic [2:0] ffs8(input logic [7:0] m);
	ffs8 = 3'd0;
	for (int k = 7; k >= 0; k--) if (m[k]) ffs8 = 3'(k);
endfunction
function automatic logic [7:0] slots_of(input logic [7:0] l, input logic lsb);
	for (int k = 0; k < 8; k++) slots_of[k] = l[slot_bit(3'(k), lsb)];
endfunction
task automatic mv_begin(input logic [7:0] l);
	list     <= l;
	mv_slots <= slots_of(l, ext[13] && ea_pd);
	slot     <= ffs8(slots_of(l, ext[13] && ea_pd));
	mv_st    <= ext[13];
	mv_m1    <= ext[12];
	mv_lsb   <= ext[13] && ea_pd;
	mv_rev   <= ext[13] && (ext[12] == ea_pd);
endtask
// ... and on to the next
wire [7:0] mv_rest = mv_slots & (mv_slots - 8'd1);
task automatic mv_next();
	if (mv_l) begin
		mv_slots <= mv_rest;
		slot     <= ffs8(mv_rest);
	end
	else slot <= slot + 3'd1;
endtask

always_ff @(posedge clk) begin
	if (!nreset) begin
		opw_q <= '0; ext_q <= '0; fsr_q <= 1'b0; lst_q <= '0;
		bg <= 1'b0; pend <= 1'b0; pend_vec <= '0; fresh <= 1'b0;
		go <= 1'b0; done_q <= 1'b0; fx_q <= 1'b0; eaa <= '0; eav <= 1'b0;
		sx_v <= 1'b0; sx_vec <= '0; sx_fmt <= '0; sx_addr <= '0; sx_kill <= 1'b0;
		list <= '0; mv_slots <= '0; mv_lsb <= 1'b0; mv_rev <= 1'b0; mv_st <= 1'b0; mv_m1 <= 1'b0; mv_l <= 1'b0;
		slot <= '0; mv_on <= 1'b0; crr_wait <= 1'b0; get_q <= '0;
		fr_kind <= '0;
		f_crwe <= 1'b0; f_iawe <= 1'b0; f_bsun <= 1'b0; f_fmwe <= 1'b0; f_rst <= 1'b0; f_use <= 1'b0;
		f_fsave_ack <= 1'b0; f_rest_idle <= 1'b0; f_rest_unimp <= 1'b0; f_pendcap <= 1'b0;
		f_class <= '0; f_fmt <= '0; f_srcr <= '0; f_dstr <= '0; f_resr <= '0; f_bk <= 1'b0; f_fmsel <= '0; f_opm <= '0;
		f_aok <= 1'b0; f_bok <= 1'b0;
		f_din <= '0; f_dnice <= 1'b0; f_crsel <= '0; f_iapc <= '0;
		f_rwe <= 1'b0; f_rwf <= '0; f_rwd <= '0; r_cusavepc <= '0;
		r_et15 <= 1'b0; r_fpt15 <= 1'b0; r_busy <= 1'b0;
	end
	else begin
		f_crwe <= 1'b0; f_iawe <= 1'b0; f_bsun <= 1'b0; f_fmwe <= 1'b0; f_use <= 1'b0;
		f_rwe <= 1'b0;
		f_rst <= 1'b0; f_fsave_ack <= 1'b0; f_rest_idle <= 1'b0; f_rest_unimp <= 1'b0;
		f_pendcap <= 1'b0;
		fresh     <= 1'b0;

		// a released operation: completion, or its enabled exception
		// pending for the next FPU instruction (the FPU prepares the frame)
		if (bg && f_done) bg <= 1'b0;
		if (bg && f_excreq) begin
			bg        <= 1'b0;
			pend      <= 1'b1;
			pend_vec  <= f_excvec;
			f_pendcap <= 1'b1;
		end
		// the operation in EX (a fused CHK, or a DISP that is not a store):
		// its enabled exception likewise pends, with the frame prepared
		if (ex_v && go && !bg && f_excreq &&
		    ((sub == FC_CHK && fuse) || (sub == FC_DISP && ocl != 3'b011))) begin
			pend      <= 1'b1;
			pend_vec  <= f_excvec;
			f_pendcap <= 1'b1;
			fx_q      <= 1'b1;
		end
		if (adv || kill) fx_q <= 1'b0;

		if (ld) begin
			f_srcr  <= n_srcr;
			f_dstr  <= n_dstr;
			f_resr  <= n_resr;
			f_bk    <= n_bk;
			f_class <= n_class;
			f_opm   <= n_opm;
			f_fmt   <= n_fmt;
			if (q_ne || fsq || req) begin
				f_din   <= q_ne ? qo.din : rn.din;
				f_dnice <= q_ne ? qo.nice : rn.nice;
			end
		end
		f_aok  <= n_aok;
		f_bok  <= n_bok;
		if (fst || fse) begin       // nobody reads FPIAR before all that have left are done
			f_iawe <= 1'b1;
			f_iapc <= pc;
		end
		if (fst || fss) mv_on <= 1'b0;

		if (ea_we) eaa <= ea;
		if (act) case (sub)
			FC_CHK: if (req) begin
				// CHK's latching and DISP's request at once
				opw_q   <= opw;
				fsr_q   <= is_fsave || is_frest;
				lst_q   <= lst_of(opw, ext);
				ext_q   <= ext;
				mv_on   <= 1'b0;
				// (an operand of one long word or less is this uop's own
				// access; a longer one's first load has latched the address)
				eav     <= (ocl == 3'b010) && !ea_dn && !ea_imm;
				if (fp_bytes(fmt) <= 4'd4) eaa <= ea;
				sx_v    <= 1'b0;
				sx_kill <= 1'b0;
				done_q  <= 1'b0;
				go      <= 1'b1;
				f_iawe  <= 1'b1;
				f_iapc  <= pc;
				fresh   <= 1'b1;
			end
			else if (fuse && go) begin
				if (adv) begin
					go <= 1'b0;
					if (f_accepted && !f_done && !f_excreq) bg <= 1'b1;
				end
			end
			else if (adv) begin
				opw_q <= opw;
				fsr_q <= is_fsave || is_frest;
				lst_q <= lst_of(opw, ext);
				ext_q <= ext;
				// (an immediate operand has no address: its frames, EA 0)
				eav   <= eal && !ea_imm;
				if (eal) eaa <= ea;
				sx_v  <= 1'b0;
				sx_kill <= 1'b0;
				go    <= 1'b0;
				done_q <= 1'b0;
				// FMOVEM with a static list (eal: its routine)
				mv_l     <= eal && (ocl[2:1] == 2'b11);
				mv_on    <= is_gen && (ocl[2:1] == 2'b11);
				mv_begin(ext[7:0]);
				if (chk_pend) pend <= 1'b0;
				// the encodings that fault after recording FPIAR.  The
				// conditionals (FBcc FScc FDBcc FTRAPcc) leave it alone:
				// their only exception is BSUN, and the M68040FPSP copies
				// the stacked PC to FPIAR "for MC68881/MC68882
				// compatibility" (MC68040UM 9.7.1, x_bsun.sa)
				else if (chk_x && chk_ia) begin
					f_iawe <= 1'b1;
					f_iapc <= pc;
					f_use  <= chk_un;
				end
			end
			FC_EAL: begin
				// an immediate operand has no address (its frames: EA 0)
				eaa <= ea;
				eav <= !ea_imm;
			end
			FC_DISP: begin
				if (!go) begin
					go      <= 1'b1;
					f_iawe  <= 1'b1;
					f_iapc  <= pc;
				end
				else if (ocl == 3'b011) begin
					if (f_unimp || f_unsupp || f_done) begin
						done_q <= 1'b1;
						get_q  <= f_dout;
					end
					if (f_unimp) begin
						sx_v <= 1'b1; sx_vec <= VEC_FLINE; sx_fmt <= 4'd2;
						sx_addr <= eav ? eaa : pc; sx_kill <= 1'b1;
					end
					else if (f_unsupp) begin
						sx_v <= 1'b1; sx_vec <= VEC_UNSUP; sx_fmt <= 4'd3;
						sx_addr <= ea_dn ? 32'd0 : eaa; sx_kill <= 1'b1;
					end
					else if (f_done && f_excreq) begin
						// an enabled SNAN/OPERR integer store writes nothing;
						// otherwise the destination is written, then the trap
						// (post-instruction, WinUAE fp_exception_pending(false));
						// the FPU prepares the E1/T frame the handler's FSAVE
						// takes (table 9-16, opclass 011)
						f_pendcap <= 1'b1;
						sx_v <= 1'b1; sx_vec <= f_excvec; sx_fmt <= 4'd3;
						sx_addr <= ea_dn ? 32'd0 : eaa;
						sx_kill <= (f_excvec == VEC_SNAN || f_excvec == VEC_OPERR) &&
						           (fmt == 3'd0 || fmt == 3'd4 || fmt == 3'd6);
					end
				end
				else if (adv && f_accepted && !f_done && !f_excreq) bg <= 1'b1;
			end
			FC_CRR: begin
				// the FPU reads the selected register combinationally:
				// select, then take it the next cycle
				if (adv) begin
					crr_wait <= 1'b0;
					if (imm[3]) begin
						if (pend) pend <= 1'b0;
						else f_use <= 1'b1;
					end
				end
				else begin
					f_crsel  <= crsel_of(imm[1:0]);
					crr_wait <= 1'b1;
				end
			end
			FC_CRW: if (adv) begin
				if (immb[3] && pend) pend <= 1'b0;
				else begin
					f_crsel <= crsel_of(immb[1:0]);
					f_crwe  <= immb[3] || cr_slots[immb[1:0]];
					f_din   <= {av, bv, latch};
				end
			end
			FC_LIST: if (adv) begin
				mv_begin(l_now);
				slot <= 3'd0;
			end
			FC_MVR: if (adv) begin
				// the raw image comes through the source-register port
				get_q <= mv_rev ? {f_fmrd[31:0], f_fmrd[63:32], f_fmrd[95:64]} : f_fmrd;
				mv_next();
			end
			FC_MVW: if (adv) begin
				if (cur_on) begin
					f_fmsel <= cur_reg;
					f_fmwe  <= 1'b1;
					f_din   <= {av, bv, latch};
				end
				mv_next();
			end
			FC_COND, FC_DBCC: if (adv) begin
				logic [5:0] pred;
				pred = is_bcc ? imm[5:0] : ext[5:0];
				// a signaling predicate on unordered sets BSUN
				if (is_bcc && pend) pend <= 1'b0;
				else if (pred[4] && f_cc[0]) f_bsun <= 1'b1;
			end
			FC_END: if (adv) begin
				sx_v <= 1'b0; sx_kill <= 1'b0;
				f_use <= !fsr_q;               // (a store, FMOVEM, a control register: no NULL frame from now on)
				if (is_fsave) f_fsave_ack <= (fr_kind >= 2'd2);
				if (is_frest) case (fr_kind)
					2'd0: begin f_rst <= 1'b1; pend <= 1'b0; end
					2'd1: begin f_rest_idle <= 1'b1; pend <= 1'b0; end
					2'd2: begin
						// a restored arithmetic E1 frame re-arms its exception
						// for the next FPU instruction
						r_busy <= 1'b0;
						f_rest_unimp <= 1'b1;
						pend     <= s_e1pend;
						pend_vec <= f_curvec;
					end
					default: begin
						// BUSY: CU_SAVEPC $fe resumes the prepared command
						r_busy <= 1'b1;
						f_rest_unimp <= 1'b1;
						bg       <= s_resume;
						pend     <= !s_resume && s_e1pend;
						pend_vec <= f_curvec;
					end
				endcase
			end
			FC_SV0: if (adv) begin
				fr_kind <= sv_now;
				// a frame extraction consumes the pending exception; the
				// frameless fallback was taken as this uop's exception
				pend <= 1'b0;
			end
			FC_RS0: if (adv) begin
				fr_kind <= rs_kind_of(av);
				r_busy  <= (av == BUSY_HDR);
			end
			FC_RSW: if (adv) begin
				logic [4:0] k;
				logic [4:0] f;             // the field it holds (ap040_fpu's frestore_wf)
				k = immb[6:2];
				f = 5'h1F;
				if (fr_kind == 2'd3) case (k)
					5'd2:  r_cusavepc <= av[31:24];
					5'd6:  f = 5'd0;
					5'd7:  f = 5'd1;
					5'd8:  f = 5'd2;
					5'd10: f = 5'd3;
					5'd13: f = 5'd4;
					5'd15: begin f = 5'd5; r_et15 <= av[28]; end
					5'd16: f = 5'd6;
					5'd17: begin f = 5'd7; r_fpt15 <= av[28]; end
					5'd18: f = 5'd8;
					5'd19: f = 5'd9;
					5'd20: f = 5'd10;
					5'd21: f = 5'd11;
					5'd22: f = 5'd12;
					5'd23: f = 5'd13;
					5'd24: f = 5'd14;
					default: ;
				endcase
				else if (fr_kind == 2'd2) case (REV40 ? k + 5'd2 : k)
					5'd1:  f = 5'd4;
					5'd3:  f = 5'd5;
					5'd4:  f = 5'd6;
					5'd5:  f = 5'd7;
					5'd6:  f = 5'd8;
					5'd7:  f = 5'd9;
					5'd8:  f = 5'd10;
					5'd9:  f = 5'd11;
					5'd10: f = 5'd12;
					5'd11: f = 5'd13;
					5'd12: f = 5'd14;
					default: ;
				endcase
				f_rwe <= (f != 5'h1F);
				f_rwf <= f[3:0];
				f_rwd <= av;
			end
			default: ;
		endcase
		if (!(ex_v && sub == FC_CRR)) crr_wait <= 1'b0;
		// a request is done with when its uop leaves (a fused CHK may follow)
		if (act && adv && sub == FC_DISP) go <= 1'b0;
		if (kill) begin
			go <= 1'b0; crr_wait <= 1'b0;
			// (a store that faults ends here: its own exception goes with it,
			// and the access error's frame must not be held back)
			sx_v <= 1'b0; sx_kill <= 1'b0;
		end
	end
end

endmodule
