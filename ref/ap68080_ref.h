// SPDX-License-Identifier: GPL-2.0-or-later
// Reference model of the AP68080: the 68040 part of doc/ISA.md, one instruction per step() (doc/VERIFICATION.md
// section 3).  Written from the manuals and the directed programs, not from the RTL: keep it that way.
//
// One step() is one of: an instruction with the exception processing it causes; the processing of a pending trace;
// the processing of an interrupt.  The 68080 additions (Config::x080) are from the 68080 manual's pages, named at each group.
#pragma once
#include <array>
#include <cstdint>
#include <vector>

namespace ap68080 {
using u8 = uint8_t;
using u16 = uint16_t;
using u32 = uint32_t;
using u64 = uint64_t;
namespace v128 { struct Row; }

// Memory as the processor's bus sees it.  An access lies inside one aligned long word; size 1, 2 or 4 bytes, the data
// right-aligned.  The answer is false for a bus error.
struct Bus {
	virtual ~Bus() = default;
	virtual bool read(u32 a, int size, int fc, u32 &d) = 0;
	virtual bool write(u32 a, int size, int fc, u32 d) = 0;
	virtual bool cached(u32, bool) { return true; }        // the wrapper's regions: data, or code, there may be cached (doc/MEMORY.md section 1)
	virtual void reset_out() {}                            // the RESET instruction
};

struct Config {
	int  fp_bits = 53;      // mantissa bits of the FPU: 53 (the core, decision D6) or 64 (a 68040, the imported programs)
	bool fint_hw = true;    // FINT and FINTRZ in hardware (doc/ISA.md section 5)
	bool ftrans_hw = false; // FSIN, FCOS, FSINCOS and FTAN in the core (T072)
	bool x080 = false;      // the 68080 additions (doc/ISA.md sections 3 and 6)
	bool ammx128 = false;   // with x080: the 128-bit AMMX, V0-V31, and the moves of 8 and 16 bytes (T087)
	bool lsw16 = false;     // the core's path of 16 bytes (LSW=16): a store of 8 bytes is one access, all of it or nothing when a part is protected
	int  fpu_bank = 0;      // FP8 to FP31 behind a BANK prefix (T082): 1 two operands, 2 also three
	int  pcr_mode = 1;      // MOVEC PCR: 0 never, 1 once PCR_KEY was written to it, 2 always (decision D4, task T043)
};

struct FpReg {
	u16 se = 0x7FFF;        // sign and exponent
	u64 m  = ~u64(0);
	bool operator==(const FpReg &) const = default;
};

struct Step {
	struct Store {
		u32  addr;
		int  size;
		u32  data;
		bool undefined;     // the value is not defined by the 68040 (parts of the access error frame)
		bool optional;      // the processor may leave this write out (CAS that compares unequal)
	};
	struct FpWrite { int reg; FpReg val; };
	u32  pc  = 0;           // of the instruction; for a trace or an interrupt the stacked one
	u16  opw = 0;
	int  vec = -1;          // the last exception processed in this step; 2 when it ends halted (double bus fault)
	bool insn = false;      // an instruction was started (not: a trace, an interrupt, stopped, halted)
	std::vector<Store>   stores;
	std::vector<FpWrite> fps;
};

class Ref {
public:
	Ref(Bus &b, Config c = {}) : bus(b), cfg(c) {}
	void reset();
	void reset_req();                              // rst_req: the bench asks for a reset (doc/MEMORY.md section 4)
	const Step &step();

	// Alone: the level on the IPL pins; the model takes the interrupt by the rules of MC68040UM 8.2.9.
	void set_ipl(int level);
	// Lock-step: the next step processes an interrupt of this level, by this vector.  false: it may not be taken here.
	bool inject_irq(int level, int vector);
	// In the next step the first read that touches this byte ends in a bus error.
	void inject_berr(u32 addr) { berrs.push_back(addr); }
	// Lock-step, before every step: the access error of a store that has left its instruction, or of a fetch, that this
	// step processes with this frame, or none.  The core says when: the errors of the model's own stores are dropped.
	struct AccErr { u32 fa = 0; u16 ssw = 0, wb1s = 0; u32 pd[4] = {}; };
	void set_access_error(const AccErr *e) { acc_errs.clear(); if (e) acc_errs.push_back(*e); }
	// Another master wrote here: the instruction cache drops the line.
	void snoop(u32 addr);
	// Lock-step: the core's value of a byte that is undefined, if the byte is in the data cache.
	void poke(u32 addr, u8 v) { if (Line *l = dc.find(addr)) l->b[addr & 15] = v; }

	// The programmer's model.  r[15] is the active stack pointer; sp_of() finds the others.
	u32   r[16] = {};
	u32   pc = 0;
	u16   sr = 0x2700;
	u32   vbr = 0, cacr = 0, sfc = 0, dfc = 0, tt[4] = {};     // tt: ITT0 ITT1 DTT0 DTT1
	FpReg fp[32] = {};                                    // FP8 to FP31: E0 to E23 of the prefix, not those of the integer unit (doc/ISA.md 8.24)
	u32   fpcr = 0, fpsr = 0, fpiar = 0;
	bool  fp_cut = false;                                 // (for a bench) an extended operand from memory lost bits
	FpReg fp_to_reg(FpReg v, bool nearest) const;         // an extended operand to the register's precision
	bool  stopped = false, halted = false;
	// 68080: the upper halves of D0-D7, E0-E23, B0-B7, and ACC0/1: 8 bits of overflow, 32 bits, 8 bits below
	struct Wide {
		u32 hi[8] = {};
		u64 e[24] = {};
		u32 b[8] = {};
		int64_t acc[2] = {};
		bool operator==(const Wide &) const = default;
	} w;
	u64   q(int n) const { return n < 8 ? u64(w.hi[n]) << 32 | r[n] : w.e[n - 8]; }      // as AMMX numbers them: D0-D7, E0-E23
	void  set_q(int n, u64 v) { if (n < 8) { w.hi[n] = v >> 32; r[n] = u32(v); } else w.e[n - 8] = v; }
	using Vec = std::array<u8, 16>;
	Vec   vr[32] = {};      // V0-V31; byte 0 is the one at the lowest address
	// Proposal for T043: on a 68080 this write only switches superscalar execution on, as it is
	static constexpr u32 PCR_KEY = 0x04400101;
	u32   usp() const { return sr & S ? sp[0] : r[15]; }
	u32   isp() const { return (sr & (S | M)) == S ? r[15] : sp[1]; }
	u32   msp() const { return (sr & (S | M)) == (S | M) ? r[15] : sp[2]; }
	void  set_sp(int which, u32 v) { (which == bank(sr) ? r[15] : sp[which]) = v; }     // 0 USP, 1 ISP, 2 MSP
	void  set_sr(u16 v);

	static constexpr u16 T1 = 0x8000, T0 = 0x4000, S = 0x2000, M = 0x1000;

private:
	friend struct RefTest;
	static constexpr int C = 1, V = 2, Z = 4, N = 8, X = 16;

	Bus   &bus;
	Config cfg;
	Step   st;
	u32    sp[3] = {};      // USP, ISP, MSP while not active
	u32    ipc = 0;         // the instruction being executed
	u32    r0[16] = {};     // registers and SR to go back to if it has an access error
	u16    sr0 = 0;
	u16    op = 0;
	bool   flow = false;    // it is a change of flow for T0
	bool   trace_pend = false;
	u32    trace_addr = 0;
	int    new_vec = -1;    // the last step ended in this exception's handler (0: reset)
	int    ipl = 0, irq_force = 0, irq_vec = 0;
	bool   nmi = false;
	int    mask_before = 7; // the interrupt mask at the boundary before
	bool   pcr_open = false, pcr_ess = true;
	struct { bool p = false, z = false; int s = 0, b = 0, x = 0, tag = 0; } fb;  // an FPU instruction behind BANK: what the numbers of its fields get, and the destination by xor; z: a result below the range is 0; tag: the source's, for a frame
	int    ba = 0, bb = 0, eb = 0;          // BANK: its AA and BB, and the one for a Dn in the next effective address
	bool   no_ind = false;                  // the $0E00 forms: no memory indirect mode
	std::vector<u32> berrs;
	bool   berr_hit(u32 a, int n);
	std::vector<AccErr> acc_errs;           // failed stores and pushes, taken at the next boundary, the newest first

	// exceptions, thrown
	struct Trap  { int vec, fmt; u32 pc, addr; };
	// done, v: registers that a MOVEM had loaded before the fault; wb1s: a store that waits for the handler (AccErr)
	struct Fault { u32 fa; u16 ssw; bool push; u8 line[16]; u16 done; u32 v[16]; u16 wb1s; };
	struct Halt  {};
	[[noreturn]] void illegal() { throw Trap{4, 0, ipc, 0}; }
	[[noreturn]] void fline()   { throw Trap{11, 0, ipc, 0}; }
	void super() { if (!(sr & S)) throw Trap{8, 0, ipc, 0}; }
	static int bank(u16 s) { return !(s & S) ? 0 : s & M ? 2 : 1; }
	void raise(int vec, int fmt, u32 fpc, u32 addr, const Fault *f = nullptr);
	void interrupt(int level);
	void jump(u32 target, u32 frame_pc);
	bool irq_ok(int level) const;

	// memory: caches and transparent translation
	struct Line { u32 tag = 0; bool v = false, d = false; u8 b[16]; };
	struct Cache { Line l[64][4]; int next = 0; Line *find(u32 a); } dc, ic;
	struct Acc { u32 a; int n; int fc; bool rd, lock, noalloc; int tt; bool wi = false; };       // one operand access; wi: a read, a write follows
	[[noreturn]] void fault(const Acc &, bool atc, bool ma = false);
	bool  brd(u32 a, int n, int fc, u32 &d);
	int   mode_of(const Acc &, bool code, int off = 0);
	void  push(Line &, int fc);
	void  rd_part(const Acc &, int mode, u32 a, int n, u8 *out);
	bool  wr_part(const Acc &, int mode, u32 a, int n, const u8 *in);
	u32   load(const Acc &);
	void  store(const Acc &, u32 d);
	void  store_error(u32 a, int n, u16 ssw, u32 d);
	int   dfcode() const { return sr & S ? 5 : 1; }
	u32   rd(u32 a, int n) { return load({a, n, dfcode(), true, false, false, 0}); }
	void  wr(u32 a, int n, u32 d) { store({a, n, dfcode(), false, false, false, 0}, d); }
	void  move16(u32 from, u32 to, bool whole = false);
	void  cache_op();
	u16   ifetch(u32 a);
	u16   fetch() { u16 w = ifetch(pc); pc += 2; return w; }
	u32   fetch32() { u32 h = fetch(); return h << 16 | fetch(); }
	void  pushl(u32 d) { r[15] -= 4; wr(r[15], 4, d); }
	u32   popl() { u32 v = rd(r[15], 4); r[15] += 4; return v; }

	// effective addresses.  Registers: 0 to 15 D and A, then the 68080's: 16 to 39 E0-E23, 40 to 47 B0-B7
	struct Ea { enum Kind { Reg, Mem, Imm } k; int reg; u32 a; u32 imm; };
	u32   gr(int n) const { return n < 16 ? r[n] : n < 40 ? u32(w.e[n - 16]) : w.b[n - 40]; }
	static int banked(int n, int bank) { return bank ? 8 + 8 * bank + n : n; }
	Ea    ea(int size, int modes);                   // the operation word's bits 5..0; modes: which are legal
	Ea    ea(int mode, int reg, int size, int modes);
	u32   index(u32 base);
	u32   get(const Ea &, int size, bool lock = false, bool wi = false);
	u32   modify(const Ea &e, int size, bool really = true) { return get(e, size, false, really); }      // the read of an operand that is written too
	void  put(const Ea &, int size, u32 v, bool lock = false);
	void  set_d(int n, int size, u32 v);

	// integer instructions
	void  exec();
	void  op0(), op_move(), op4(), op5(), op_bcc(), op8(), op9d(), opb(), opc(), ope(), opf();
	void  bitfield(), movem(bool load), movep(), moves(), movec(bool to), cas(), cas2(), chk2(), mul_div_l(), rte(), bitop(int kind, u32 bit, bool imm);
	void  div_w(bool sgn);
	bool  cond(int c) const;
	void  flags(int mask, int v) { sr = (sr & ~mask) | (v & mask); }
	void  nz(u32 v, int size);                       // N, Z; V = C = 0
	u32   add(u32 a, u32 b, int size, bool ext);
	u32   sub(u32 d, u32 s, int size, bool ext, bool cmp);
	u32   bcd_add(u32 a, u32 b), bcd_sub(u32 d, u32 s);
	u32   shift(int type, bool left, u32 v, int n, int size);
	void  creg_write(int c, u32 v);
	u32   creg_read(int c);

	// 68080 additions
	void  bank_prefix(), mac(), ammx(), perm();
	bool  move080();                                 // the $0E00 group; false: it is a MOVES
	Ea    nea(int size, int bank, bool dest, bool mem_only);
	void  ammx128(u16 x, const v128::Row &t);
	bool  vmove();                                   // VMOVE8, VMOVE16 and the counted ones; false: it is a CAS, CMP2 or CHK2
	void  rd_v(u32 a, u8 *p, int n), wr_v(u32 a, const u8 *p, int n, u32 on = ~0u);
	void  store_q(u32 a, u64 v, int mask = -1);      // mask: bit 7 is the first byte; -1: none

	// FPU (ref_fpu.cpp)
	struct FpOp;
	struct FpFrame { int type = 0; u32 w[25] = {}; bool packed = false; };   // 0 none, $30 or $60; the words of the BUSY frame
	FpFrame ff;
	bool   fp_used = false; // FSAVE gives IDLE, not NULL
	int    fp_pend = 0;     // the vector the next FPU instruction takes
	void   fp_reset();
	void   fp_general(), fp_command(), fp_cond_insn(), fsave(), frestore(), fp_pending();
	void   fp_store(u16 cmd), fp_ctrl(u16 cmd), fp_movem(u16 cmd);
	void   fp_arith(u16 cmd, const FpReg &src, const FpReg &dst, const FpReg &raw, int dn);
	void   fp_trans(u16 cmd, const FpReg &src, const FpReg &raw, int stag);
	bool   fp_cond(int predicate);
	static FpOp fp_unpack(const FpReg &v), fp_sum(FpOp a, FpOp b), fp_product(const FpOp &a, const FpOp &b), fp_quotient(const FpOp &a, const FpOp &b);
	FpReg  fp_round(FpOp &, int bits, int emin, int emax, u32 &exc);
	bool   fp_bank_ok(u16 cmd) const;
	FpReg  fp_round_to(FpOp &, int prec, u32 &exc);
	FpReg  fp_nan() const { return {0x7FFF, ~u64(0) << (64 - cfg.fp_bits)}; }     // the default NaN
	static FpReg fp_convert(int fmt, const u32 *w, int &tag);
	void   fp_status(u32 exc);
	int    fp_enabled(u32 exc) const;                     // the vector of the first enabled one, 0
	void   fp_frame(int type, u16 cmd, const FpReg &src, int stag, const FpReg &dst, int dtag, u32 e, u16 packed_low = 0);
	void   fp_write(int n, const FpReg &v) { fp[n] = v; st.fps.push_back({n, v}); }
	[[noreturn]] void fp_datatype(u16 cmd, const FpReg &src, int stag, const FpReg &dst, int dtag, u32 e, u32 addr, u16 packed_low = 0);
	bool   fp_unimplemented(int opm) const;
	bool   fp_hardware(int opm) const;
	bool   fp_tr(int opm) const;                          // FSIN, FCOS, FSINCOS, FTAN, and the core has them
};
}  // namespace ap68080
