// Defaults of the core's parameters (doc/INTERFACES.md section 1).
`default_nettype none
package ap68080_pkg;
	parameter int PIPES    = 1;      // issue slots per clock
	parameter bit FUSE     = 1'b0;   // fuse instruction pairs
	parameter bit X080     = 1'b1;   // 68080 instructions
	parameter bit FINT_HW  = 1'b1;   // FINT and FINTRZ in hardware
	parameter int DC_KB    = 64;     // data cache
	parameter int IC_KB    = 32;     // instruction cache
	parameter int FPU_DIV  = 1;      // the FPU runs on every FPU_DIV-th clock
	parameter bit FPU      = 1'b1;   // 0 only for trial fits
	parameter int BTC_N    = 1024;   // branch target cache entries
	parameter int BTC_WAYS = 4;
	parameter int BHT_N    = 4096;   // gshare counters
	parameter int RAS_N    = 16;     // return stack entries
	parameter int SB_N     = 4;      // store buffer entries
	parameter bit XC7      = 1'b0;   // Artix-7 primitives

	// One micro-operation (D3 to WB, doc/INTERFACES.md section 2).  u: the AP68040's fields and their meaning.
	typedef struct packed {
		ap68040_pkg::uop_t u;
		logic        rb_hi;      // operand B also reads the wide file
		logic  [2:0] fuse_kind;  // 0: not a fused pair
		logic        slot;       // the slot it was issued in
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
		logic [31:0] alt;        // where a wrong prediction of a Bcc continues; else the predicted target
	} ex_t;

	// AG to DC1, one per group: address, access and address-register update
	typedef struct packed {
		logic [31:0] ea;
		logic  [2:0] ie;         // bits 5:3 of ea + 4: the double word whose bytes 0 to 3 the access uses
		logic  [1:0] size;
		logic        rd, wr;
		logic        sxw;        // sign-extend a word load
		logic        nofw;       // its load cannot take a store's data in EX
		logic        slot;       // the slot that owns the access
		logic        part;       // the pass over the second line of an access that crosses lines
		logic        hold;       // first group after a replay: the hold register counts
		logic        upd_v;
		logic  [4:0] upd_reg;
		logic [31:0] upd_val;
	} ag_t;

	// One access as cache, store buffer and bus unit see it: at most 8 bytes inside one line.  Byte lane l holds the
	// byte at address offset l of a double word; lanes 0-3 lie in double word ie of the line, lanes 4-7 in io.
	typedef struct packed {
		logic [31:6] ln;
		logic  [2:0] ie, io;
		logic  [0:7] be;
		logic        cach;       // the memory port may cache it
	} acc_t;

`ifndef SYNTHESIS
	// The commit port, one per slot (doc/INTERFACES.md section 3).  Register numbers: bit 5 is the wide file.
	typedef struct packed {
		logic        valid;
		logic [31:0] pc;
		logic [15:0] opw;
		logic        fused;
		logic        reg_we;
		logic  [5:0] rnum;
		logic [63:0] val;
		logic        upd_we;     // the address register that (An)+, -(An) or LEA changed
		logic  [5:0] upd_reg;
		logic [31:0] upd_val;
		logic [15:0] sr;
		logic        store;
		logic [31:0] st_addr;
		logic  [1:0] st_size;
		logic [63:0] st_data;
		logic        exc;
		logic  [7:0] vec;
	} commit_t;
`endif
endpackage
`default_nettype wire
