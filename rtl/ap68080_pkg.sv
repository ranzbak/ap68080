// SPDX-License-Identifier: GPL-2.0-or-later
// Defaults of the core's parameters (doc/INTERFACES.md section 1).
`default_nettype none
package ap68080_pkg;
	parameter int PIPES    = 2;      // issue slots per clock, 1 or 2
	parameter bit FUSE     = 1'b1;   // with two pipes: a compare and its branch in one group (doc/ARCHITECTURE.md section 5)
	parameter bit PAIR_ST  = 1'b1;   // with two pipes (section 4): a store in slot 0 of a pair
	parameter bit PAIR_MA  = 1'b1;   // ... MOVEA.L Rn,An in slot 0 beside an address
	parameter bit PAIR_LU  = 1'b1;   // ... the last uop of a MOVE from memory to memory or a PEA in slot 0
	parameter bit PAIR_UN  = 1'b1;   // ... NEG, NEGX, NOT
	parameter bit PAIR_V   = 1'b0;   // with LSW=16: an integer instruction without an operand in memory beside an AMMX step
	parameter bit X080     = 1'b1;   // 68080 instructions
	parameter bit FINT_HW  = 1'b1;   // FINT and FINTRZ in hardware
	parameter int FPU_BANK = 0;      // 68080 before core 12969: FP8 to FP31 (E0 to E23) behind a BANK prefix.  1: two operands, 2: and three.  Without X080 or FINT_HW: as 0
	parameter bit FTRANS_HW = 1'b1;  // FSIN, FCOS, FSINCOS, FTAN in the core (ap68080_ftrans.sv); 0: vector 11, as a 68040
	parameter int PCR_MODE = 1;      // MOVEC PCR: 0 never, 1 after the key PCR_KEY was written to it, 2 always (doc/ISA.md C11)
	parameter int DC_KB    = 64;     // data cache
	parameter int IC_KB    = 32;     // instruction cache
	parameter int FPU_DIV  = 1;      // the FPU runs on every FPU_DIV-th clock
	parameter bit FPU      = 1'b1;   // 0 only for trial fits
	parameter int BTC_N    = 1024;   // branch target cache entries
	parameter int BTC_WAYS = 4;
	parameter int BHT_N    = 4096;   // gshare counters
	parameter int RAS_N    = 16;     // return stack entries
	parameter int SB_N     = 4;      // store buffer entries
	parameter bit EXT_WRITER = 0;    // a unit with registers at $DFF2xx reads and writes memory behind the data cache (doc/MEMORY.md section 4)
	parameter bit EXT_SCREEN = 0;    // with EXT_WRITER: a screen unit shows pictures that lie behind the cache; $DFF1F4 and $DFF1EC name them
	parameter bit EXT_MAP  = 0;      // with EXT_WRITER: only stores into blocks of 64 KB that the unit or the screen uses are write-through (else every store)
	parameter bit EXT_SOUND = 0;     // a unit that asks for 64 bytes before it reads them from memory (snd_*)
	parameter bit LONG_LINE = 0;     // a cached line is read with one request (mem_blk)
	parameter bit LINE_WB  = 0;      // the dirty blocks of a line leave in one request (mem_lreq)
	parameter bit STORE_B2B = 0;     // the bus unit takes the next store while it ends one
	parameter int LSW      = 4;      // bytes that one step moves between the data cache and the AMMX unit or the FPU: 4, or 16 (plan T087)
	parameter bit BLOCK_ST = 1;      // with LSW=16 and LINE_WB: stores that are not copyback go to the bus in blocks of 16 bytes, up to four in one job; 0: as long words
	parameter bit TWO_LN   = 1;      // with LSW=16: a load over the end of a line reads both lines at once (two block RAM tiles); 0: in two passes
	parameter int EXT_IDLE = 17;     // ... log2 of the clocks after its last use until stores are copyback again: 1.2 ms
	parameter bit AMMX128  = 1'b0;   // the 128-bit AMMX, V0 to V31 (plan T087); needs LSW=16 and X080.  0: its codes are line F
	parameter bit XC7      = 1'b0;   // Artix-7 primitives

	// Fetch unit (ap68080_fetch), doc/INTERFACES.md section 2
	typedef enum logic [1:0] { BR_COND, BR_JUMP, BR_CALL, BR_RET } brk_t;   // kinds of branch
	typedef struct packed {
		logic       br;            // the instruction starting here is a branch (or call, return)
		logic [2:0] len;           // its length in words, 1 to 5; 0: longer or not known, D1 works it out
	} pd_t;
	typedef struct packed {        // ... with what the second slot needs
		logic [1:0] len1;          // the length of an instruction that may go into lane 1 of D2, else 0
		logic       br;
		logic [2:0] len;
	} pdw_t;
	// PIPES=2 keeps a pdw_t in the four bits of a pd_t: len 6, 7 and what no other instruction has.  (A branch of one word that lane 1
	// does not take: RTR.  Its length is not known then)
	function automatic pd_t pd_enc(input logic br, input logic [2:0] len, input logic one);
		pd_enc = !br ? {one, len} : one ? (len == 3'd1 ? 4'd6 : len == 3'd2 ? 4'd7 : 4'd8) :
		         len == 3'd1 ? 4'd0 : len == 3'd2 ? 4'd14 : len == 3'd3 ? 4'd15 : {len != 3'd0, len};
	endfunction
	function automatic pdw_t pd_dec(input pd_t c);
		case (c)
			4'd6:    pd_dec = {2'd1, 1'b1, 3'd1};
			4'd7:    pd_dec = {2'd2, 1'b1, 3'd2};
			4'd8:    pd_dec = {2'd3, 1'b1, 3'd3};
			4'd9, 4'd10, 4'd11: pd_dec = {c[1:0], 1'b0, c[2:0]};
			4'd12, 4'd13:       pd_dec = {2'd0, 1'b1, c[2:0]};
			4'd14:   pd_dec = {2'd0, 1'b1, 3'd2};
			4'd15:   pd_dec = {2'd0, 1'b1, 3'd3};
			default: pd_dec = {2'd0, 1'b0, c[2:0]};
		endcase
	endfunction
	typedef struct packed {        // one aligned block of 16 bytes, F4 to D1; words outside start..stop-1 are not part of it
		logic [7:0][15:0] w;
		pdw_t [7:0]       pd;
		logic [31:4]      pc;
		logic [2:0]       start;       // first word
		logic             pred_taken;  // the block ends with a branch predicted taken
		logic [3:0]       stop;        // ... whose last word is stop-1 (1 to 8)
		logic [31:1]      pred_target;
		logic [1:0]       way;         // ... and its way in the branch cache
		logic [7:0]       known;       // bit n: the branch cache has a branch whose last word is n-1 (bit 0: word 7)
	} fq_t;
	typedef struct packed {
		logic        taken;        // fetch goes on at target
		logic [31:1] target;
		logic        known;        // the branch cache has this branch
		logic [1:0]  way;          // valid with taken
	} pred_t;
	typedef struct packed {        // D1 to D2: an instruction, or 5 words of a longer one
		logic [15:0]      opw;
		logic [3:0][15:0] ext;     // ext[0] is the word after opw
		logic [31:1]      pc;      // of the instruction, also in its later parts
		logic [2:0]       len;     // words here
		logic             more;    // the instruction goes on in the next slot
		logic             cont;    // this is a later part: the words are opw, ext[0], ...
		pred_t            pred;    // in the last part
	} dslot_t;
	typedef struct packed {        // a branch resolved in EX, in program order, right path only
		logic        v;
		brk_t        kind;
		logic        taken;
		logic        known;        // from pred
		logic [1:0]  way;          // from pred
		logic        retarget;     // predicted taken, to a wrong address
		logic [31:1] last;         // address of the branch's last word
		logic [31:1] target;
		logic        tk_r;         // `taken` of the one that redirects in this clock: a register
		logic        was;          // the redirect of this clock is that of the branch reported in the clock before (ex_t.lb)
	} bres_t;

	// Predecoder: what the operation word says about the length (brief index extensions assumed)
	typedef struct packed {
		logic       br;      // may be in the branch cache
		logic       one;     // lane 1 of D2 can do it, unless it is longer than 3 words or has a full extension word
		logic       fpg;     // FPU general instruction: the command word may drop the EA's words
		logic       imm;     // ... or EA0 is an immediate whose length depends on more than the size: fpg, or ammx
		logic       amw;     // AMMX immediate of one word (else four)
		logic       x0, x1;  // EA0, EA1 have an index extension
		logic [2:0] b;       // operation word, fixed words, immediate field
		logic [1:0] l0, l1;  // extension words of EA0, EA1
	} pdl_t;
	// extra words of a full-format index extension
	function automatic logic [2:0] pd_full(input logic [15:0] w);
		pd_full = !w[8] ? 3'd0 : {1'b0, w[5] & w[4], w[5] & !w[4]} + {1'b0, w[1] & w[0], w[1] & !w[0]};
	endfunction
	// words of an FPU immediate, from the command word
	function automatic logic [2:0] pd_fpimm(input logic [15:0] c);
		logic [2:0] r;
		r = (c[12:10] == 3'd0) ? 3'b001 : c[12:10];
		if (c[15:13] == 3'b100) pd_fpimm = {2'(r[0]) + 2'(r[1]) + 2'(r[2]), 1'b0};   // to control registers
		else if (c[15:13] != 3'b010) pd_fpimm = 3'd0;
		else case (c[12:10])
			3'd0, 3'd1: pd_fpimm = 3'd2;
			3'd2, 3'd3: pd_fpimm = 3'd6;
			3'd4, 3'd6: pd_fpimm = 3'd1;
			3'd5:       pd_fpimm = 3'd4;
			default:    pd_fpimm = 3'd0;
		endcase
	endfunction
	// words of EA0, a full-format extension's extra words not counted; c is the command word
	function automatic logic [2:0] pd_ea0(input pdl_t d, input logic [15:0] c);
		pd_ea0 = (d.fpg && c[15:13] == 3'b000) ? 3'd0 :          // FPm to FPn: the EA field is ignored
		         !d.imm ? {1'b0, d.l0} : d.fpg ? pd_fpimm(c) : d.amw ? 3'd1 : 3'd4;
	endfunction

	// Which PC the address error of a jump to an odd address stacks: the instruction's, 2 or 6 more, or the odd target
	typedef enum logic [1:0] {JC_PC, JC_JMP, JC_JMPX, JC_JSR} jclass_t;

	// What the fetch unit is told about a branch when it has been resolved (bres_t) and does not change on the way
	typedef struct packed {
		logic        v;            // the fetch unit knows this kind of instruction as a branch (pd_t.br)
		brk_t        kind;
		logic        pred;         // the front end continued at target
		logic        known;        // from pred_t
		logic  [1:0] way;
		logic        wrong;        // fetch had another target; D2 corrected it
		logic [31:1] last;         // address of the last word
		logic [31:1] target;       // the one the front end continued at
		jclass_t     jc;
	} bside_t;

	// An FPU instruction and its BANK prefix (FPU_BANK).  Without one s and b are 0; d is used with FPU_BANK=2 only
	typedef struct packed {
		logic        p;            // it has one
		logic  [1:0] s, b;         // the upper bits of the registers named by bits 12-10 and 9-7 of the command word
		logic  [4:0] d;            // the register written: that of bits 9-7, or with three operands another one
	} fbank_t;
	function automatic fbank_t fb_on(input fbank_t f, input int bank);       // what the option leaves of it: behind a queue, whose zeros synthesis does not see
		fb_on = bank == 0 ? '0 : bank == 1 ? {f[$bits(fbank_t)-1:5], 5'd0} : f;
	endfunction
	// a BANK prefix, 0111 ccc1 00CC AABB; three: also one whose CCccc is not 0
	function automatic logic is_bank(input logic [15:0] w, input logic three);
		is_bank = w[15:12] == 4'h7 && w[8:6] == 3'b100 && (three || (w[11:9] == 3'd0 && w[5:4] == 2'd0));
	endfunction

	// 68080: what ap68080_x080.sv says about an instruction
	typedef struct packed {
		logic        ill, lin;     // vector 4, 11
		logic        user;         // not privileged
		logic        noi;          // ... and without memory-indirect addresses
		logic        k;            // its routine is rt, not the table's
		logic  [9:0] rt;
		logic  [4:0] x, y;         // registers of the wide file that it runs on T4, T5 for
		logic  [1:0] rd, wr;       // load, write back: {y, x}
		logic  [3:0] ren, rny;     // these register fields are T4, T5: op[2:0], op[11:9], ext1[14:12], ext2[14:12]
		logic        pm;           // ext1[11:0] = sel
		logic [11:0] sel;
		logic        ba, ix;       // the operand's base, and nothing else, is x; LOADI: ext1[15:12] = ext1[11:8]
		logic        m2;           // ext2[15:12] = r2
		logic  [3:0] r2;
		fbank_t      fb;
	} x80_t;

	// D2's operation word table (tools/ucode.py)
	typedef struct packed {
		logic [8:0] ent;                          // 511: none; the attribute ROM has zeros there
		logic [1:0] szc, nfix;
		logic [2:0] immk;
		logic       ea0v, ea1v, leg1;
		logic [4:0] leg0;                         // EA0 is legal: bit 0 for modes 0 to 6, else bit r of mode 7
	} pdt_t;

	// a move of the 128-bit AMMX (ap68080_v128.sv): a V register is the source, the destination; 8 bytes; k: counted, the mask (vmove_dec); ill: vector 4;
	// one: both addresses are of the same register, which moves once, for the destination
	typedef struct packed {
		logic       v, ill, rs, rd, b8, one;
		logic [2:0] k;
	} mv128_t;
	// D2 to D3: an instruction, its address fields worked out
	typedef struct packed {
		logic [31:0] pc, npc;
		logic  [3:0] ilen;
		logic [15:0] opw, ext1, ext2;
		logic  [9:0] rt;           // first micro-instruction
		logic  [6:0] eop;
		logic  [3:0] econd;
		logic  [4:0] ccr;
		logic  [1:0] sz;
		logic  [7:0] exc;          // exception vector, 0: none (D3 adds EXC_MISS)
		logic [31:0] imm;
		ap68040_pkg::ea_t ea0, ea1;
		logic        mi;           // one of them goes through memory
		logic        t0;           // on the 68040's list for the T0 trace
		logic        br_v, pred, known, wrong;
		brk_t        kind;
		logic  [1:0] way;
		// 68080, registers of the wide file (x80_t).  rt loads them and goes on at rt2; po: POST_* follows, by wr
		logic  [9:0] rt2;
		logic        po;
		logic  [1:0] wr;
		logic  [3:0] ren;
		logic        ba;
		logic  [4:0] wx, wy;
		fbank_t      fb;
		logic        v;            // of the 128-bit AMMX
`ifndef SYNTHESIS
		logic [15:0] opc;          // for the commit port: opw, or the prefix in front of it
`endif
	} drec_t;
	// a record of lane 1 (ap68080_dlane, LONG=0): the fields that none of its instructions has are zero
	function automatic drec_t lane1_rec(input drec_t r);
		lane1_rec = r;
		lane1_rec.ilen[3:2] = 2'd0; lane1_rec.ext2 = 16'd0; lane1_rec.exc = 8'd0; lane1_rec.mi = 1'b0; lane1_rec.t0 = 1'b0;
		lane1_rec.ea0.bs = 1'b0; lane1_rec.ea0.is = 1'b0; lane1_rec.ea0.mi = 2'd0; lane1_rec.ea0.od = 32'd0;
		lane1_rec.ea1.bs = 1'b0; lane1_rec.ea1.is = 1'b0; lane1_rec.ea1.mi = 2'd0; lane1_rec.ea1.od = 32'd0;
		lane1_rec.rt2 = 10'd0; lane1_rec.po = 1'b0; lane1_rec.wr = 2'd0; lane1_rec.ren = 4'd0; lane1_rec.ba = 1'b0; lane1_rec.wx = 5'd0; lane1_rec.wy = 5'd0; lane1_rec.fb = '0; lane1_rec.v = 1'b0;
	endfunction
	// ... and with two decoders, beside it: a direct branch to an odd address; the next instruction comes from decoder 1
	typedef struct packed {
		logic        odd, fol;
	} dord_t;

	// One uop of a register list of the 128-bit AMMX (ap68080_vlist.sv)
	typedef struct packed {
		logic        t, lt, last;  // a transfer, the last one: the base moves with it by amt (pinc); the list's last uop
		logic  [4:0] n;            // the register, in the list's own numbers: V0-V31, D0-D31, A0-A7 and B0-B7
		logic        low;          // it is in the integer file
		logic        tmp;          // T<k> instead of it: a load goes there, or a move comes from there
		logic  [1:0] k;
		logic        drop;         // what is loaded is not written
		logic        rs;           // not the transfer yet, but the read of a wide file's register for it, into T5
		logic  [9:0] off;          // bytes from the base
		logic [10:0] amt;
	} vlist_t;
	// The sequencer of slot 0 to its uop (ap68080_issue.sv to ap68080_iuop.sv)
	typedef struct packed {
		logic        s_use1, ptr, ptr1, ind0, ind1;       // memory-indirect addresses: this uop loads a pointer (EA1's); EA0's, EA1's is there
		logic        ixr;                                 // LOADI: the register's number has come
		logic        mv_act, mv_one, mv_an, mv_ld, mv_t11;       // MOVEM
		logic  [3:0] mv_n;
		logic  [6:0] mv_off, mv_add;
		logic [17:0] mv_mask;
		vlist_t      vl;
	} iseq_t;

	// Units beside the ALU (ap68080_units.sv).  Their uops stay in EX until the result is there; n is the number of
	// clocks, N_WAIT if it is not known at issue: then RR waits for the unit.
	typedef enum logic [1:0] {WS_AM, WS_FR, WS_FU} wst_t;    // LSW=16, a store of 8 bytes: of the AMMX unit, of an FP register, of the FPU's state machine
	typedef enum logic [2:0] {U_NONE, U_SH, U_MD, U_FP, U_AM, U_CT, U_BF, U_CM} unit_t;
	localparam logic [2:0] N_WAIT = 3'd7;

	// A uop whose result comes `late`, after its commit: it leaves EX at once and RR lets the next one follow.  n is then the
	// clocks from EX to the clock in which the result stands in the register and is written: 2 to 4
	localparam logic [2:0] N_SH = 3'd2, N_ROX = 3'd3, N_AM = 3'd4, N_MUL = 3'd4;
	localparam logic [2:0] N_ACC = 3'd5;          // MOVEC from or to an accumulator: the MACL right before it has finished
	typedef struct packed {        // a register of the wide file (AMMX); 32 to 63: V0-V31
		logic        v;
		logic  [5:0] r;
	} wreg_t;
	// An FPU uop.  ov: it may leave EX at once, for all that can be known at issue.  The registers that it reads (s, d) and writes (t; d without a third operand).
	// lng: the FPU's state machine does it, nothing goes beside it.  sys: a uop that writes FPCR or takes a state frame
	// st: the CHK of a store that needs no unit when the register is ordinary; sd: what follows it takes the same way (END: se).
	// si: the st of an integer: the FPU's pipeline makes it, and what follows waits in RR for the value
	// ni: arithmetic with an integer, two passes in the FPU's pipeline
	// u: what it writes may be denormal (not that of a move from an integer or a single)
	// r: s has to be in the register file, not only ready.
	// cw, cr: a write or read of FPCR or FPSR (sr) that is all of its instruction; rc: it reads FPCR (or FPSR) beside the pipeline, a store of a single for its rounding
	// cp: FCMP or FTST; bc: FBcc, which reads the condition codes in EX as a Bcc does
	typedef struct packed {
		logic        ov, lng, ni, sys;
		logic        s_v, d_v, w, u;
		logic        st, si, sd, se, r;
		logic        cw, cr, sr, rc;
		logic        cp, bc;
		logic  [4:0] s, d, t;
	} freg_t;
	// Where that FBcc finds them, bits 1-0 of its constant: in FPSR; in P2, or left there by the compare that is the last operation; or that compare
	// had an answer of its own before (ap68080_fpu.sv)
	localparam logic [1:0] CC_SR = 2'd0, CC_P2 = 2'd1, CC_E = 2'd2;
	localparam logic [7:0] EXC_MISS = 8'hFF;     // uop_t.u.exc: not an exception, but nothing this core can do yet

	// What a unit asks of write back, valid with its result: an exception (vec ...), or what STOP, RESET and the RTE of a
	// throwaway frame need after they have committed.  X_AGAIN: a CPUSH that an interrupt has ended early has not been done
	typedef enum logic [2:0] {X_EXC, X_STOP, X_RESET, X_RTE, X_AGAIN} xkind_t;
	typedef struct packed {
		logic        v;
		xkind_t      k;
		logic  [7:0] vec;
		logic        fv;         // fmt is the frame's format, else the vector says it
		logic  [3:0] fmt;
		logic        next;       // the stacked PC is the next instruction
		logic        keep;       // the uop's address register update stands
		logic [31:0] addr;       // the address field, with fv
		logic        nost;       // (also without v) the uop's store is not made
	} uexc_t;

	// Transfers that depend on what a unit has found (uop_t.rt): the bytes of a bit field at its first address (byte, word or long
	// word) and the one behind them (or none); the first store of CAS2 (or none); FMOVEM, the register in slot u.dynk; FSAVE and
	// FRESTORE, words of the frames longer than IDLE, and of BUSY only.  Settled between RR and AG
	typedef enum logic [2:0] {RT_NONE, RT_HEAD, RT_TAIL, RT_CAS2, RT_FMV, RT_FLONG, RT_FBUSY} rt_t;

	// One micro-operation (D3 to WB, doc/INTERFACES.md section 2).  u: the AP68040's fields and their meaning.
	typedef struct packed {
		ap68040_pkg::uop_t u;
		unit_t       un;
		logic  [2:0] n;
		rt_t         rt;
		logic        late;       // see N_SH
		logic  [1:0] frd;        // reads X; reads N, Z, V or C
		wreg_t       wa, wb, wd; // AMMX: registers read and written
		logic        v;          // AMMX: the 128-bit form
		logic  [2:0] amt_h;      // bits 10:8 of u.upd_amt (AMMX128)
		logic        wst;        // stores half of the wide register wb, or a long word of an FP register (OP_FPU): no unit, DC2 reads it
		freg_t       fp;
		fbank_t      fb;
		bside_t      bs;
		logic        rb_hi;      // operand B also reads the wide file
		logic  [2:0] fuse_kind;  // 0: not a fused pair
		logic        slot;       // the slot it was issued in
		logic        aq;         // ADDQ, SUBQ #,An beside a uop that has the address stage: ADD.L #imm,An in the ALU, without flags, and the
		                         // next group's address may use the sum as if it were an update (imm: -8 to 8; b_reg = d_reg)
		logic        swp;        // EXG: a goes to d_reg = b_reg as in any MOV.L, and b to a_reg, by the address updates' port.  It comes alone, without address
`ifndef SYNTHESIS
		logic [15:0] opw;        // the operation word, for the commit port
`endif
	} uop_t;

	// The part of a uop that ALU and write back use, one per slot, inside the back end
	typedef struct packed {
		logic  [6:0] op;
		logic  [1:0] sz;
		logic  [3:0] cond;
		logic  [4:0] ccr_we;
		logic  [1:0] a_src;
		logic  [4:0] a_reg;
		logic        a_sxw, a_upd;
		logic  [1:0] b_src;
		logic  [4:0] b_reg;
		logic        b_upd;
		logic [31:0] imm;
		logic [16:0] imm_b;
		logic        d_v;
		logic  [4:0] d_reg;
		logic  [2:0] br;
		logic        pred;
		logic [31:0] alt;        // where a wrong prediction of a Bcc continues; else the predicted target; FPU, AMMX: {ext1, opw}
		fbank_t      fb;
		unit_t       un;
		logic  [2:0] n;
		logic        late, wst, swp;
		logic        v;          // uop_t.v
		logic        last;       // of its instruction
		logic        lb;         // slot 1: a Bcc that reads the flags of slot 0.  It is resolved in WB, from the CCR (FUSE)
	} ex_t;

	// ... and what of it is left in EX
	typedef struct packed {
		logic  [6:0] op;
		logic  [1:0] sz;
		logic  [3:0] cond;
		logic  [4:0] ccr_we;
		logic  [7:0] imm, imm_b;
		logic        d_v;
		logic  [4:0] d_reg;
		logic  [2:0] br;
		logic        pred;
		logic [31:0] alt;
		fbank_t      fb;
		unit_t       un;
		logic  [2:0] n;
		logic        late;       // d_v and ccr_we are 0 then, and these say what the unit writes:
		logic        l_d;
		logic  [4:0] l_we;
		logic        v;          // uop_t.v
		logic        last;
		logic        lb;         // (br is BR_NONE then)
	} ee_t;

	// A result that comes late, in the clock in which it is in the unit's result register
	typedef struct packed {
		logic        v;
		logic        d_v;        // it goes to register d
		logic  [4:0] d;
		logic  [4:0] we;         // ... and to these flags, where the uop with this tag still owes them
		logic  [2:0] tag;
		logic  [4:0] f;
	} late_t;

	// A uop at a unit: from the clock after its first one in EX until the unit has finished
	typedef struct packed {
		unit_t       un;
		logic  [6:0] op;
		logic  [1:0] sz;
		logic  [3:0] cond;
		logic  [7:0] imm, imm_b;
		logic [31:0] w;          // {ext1, opw}
		fbank_t      fb;
		logic        ea_we;      // an FPU operand's first load
	} ux_t;

	// AG to DC1, one per group: address, access and address-register update
	typedef struct packed {
		logic [31:0] ea;
		logic  [2:0] ie;         // bits 5:3 of ea + 4: the double word whose bytes 0 to 3 the access uses
		logic [13:3] row1, row2; // LSW=16: bits 13:3 of ea + 8, ea + 16; with `part` they stay in ea's line
		logic  [1:0] size;
		logic  [1:0] wide;       // LSW=16: 1: 8 bytes, 2: 16; `size` is a long word then.  0: as `size` says
		logic        rd, wr;
		logic        su;         // FC2: supervisor data
		logic        lk;         // part of a locked sequence
		logic        wi;         // a load that must be allowed to write (CAS2)
		logic        l16;        // a MOVE16's: a bus error names the line
		logic        sxw;        // sign-extend a word load
		logic        nofw;       // its load cannot take a store's data in EX
		logic        slot;       // the slot that owns the access
		logic        part;       // the pass over the second line of an access that crosses lines: ea is 4 higher, with LSW=16 64
		logic        hold;       // first group after a replay: the hold register counts
		logic        upd_v;
		logic  [4:0] upd_reg;
		logic [31:0] upd_val;
	} ag_t;

	// CINV, CPUSH and what the data cache does for itself: which lines, and what becomes of dirty blocks
	typedef struct packed {
		logic        all, page;      // the whole cache; the 4 KB around the address; else the line
		logic        push;           // dirty blocks are written; else they are dropped: for a line only the addressed 16 bytes
		logic        vic;            // the way that a fill takes, of the address's set; it stays valid
		logic        keep;           // the line stays valid
	} dcop_t;

	// One access as cache, store buffer and bus unit see it: at most 8 bytes inside one line.  Byte lane l holds the
	// byte at address offset l of a double word; lanes 0-3 lie in double word ie of the line, lanes 4-7 in io.
	typedef struct packed {
		logic [31:6] ln;
		logic  [2:0] ie, io;
		logic  [0:7] be;
		logic        su;         // FC2
		logic        cach;       // the memory port may cache it
		// LSW=16, inside the data cache only, for operands of 1 to 16 bytes (else 0, and of more than 4 bytes ie, io, be say nothing)
		logic  [5:0] o, t;       // the operand's address in its (first) line; the last byte in this one
		logic        sec;        // this is the operand's second line: it begins at byte 0, else at o
		logic  [3:0] pm;         // the long words of the operand, counted from o, that have a byte in this line
	} acc_t;

	// Of a store on its way to the bus, for the frame of a bus error (ap68080_werr.sv)
	typedef struct packed {
		logic        lk;
		logic  [1:0] size;       // of the operand; 3: a long word of 16 bytes that leave the data cache
		logic        sec;        // the second line of an operand that crosses lines
	} winfo_t;

`ifndef SYNTHESIS
	// The commit port, one per slot (doc/INTERFACES.md section 3).  Register numbers from 32 on: V0 to V31.  Values and store data of up to 8 bytes are in the lower bits.
	typedef struct packed {
		logic        valid;
		logic [31:0] pc;
		logic [15:0] opw;
		logic        fused;
		logic        last;       // the last micro-operation of its instruction
		logic        reg_we;
		logic  [5:0] rnum;
		logic [127:0] val;
		logic        upd_we;     // the address register that (An)+, -(An) or LEA changed
		logic  [5:0] upd_reg;
		logic [31:0] upd_val;
		logic [15:0] sr;
		logic        store;
		logic [31:0] st_addr;
		logic  [2:0] st_size;    // log2 of the bytes, 0 to 4
		logic [15:0] st_be;      // bit 15: the operand's first byte is written, and so on
		logic [127:0] st_data;
		logic        exc;
		logic  [7:0] vec;
	} commit_t;
`endif
endpackage
`default_nettype wire
