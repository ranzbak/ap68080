# Interfaces

## 1. Top level `ap68080`

Parameters (defaults in brackets): `PIPES` (2), `FUSE` (1), `PAIR_ST` (1), `PAIR_MA` (1), `PAIR_LU` (1), `PAIR_UN` (1; these five for `PIPES=2` only), `PAIR_V` (0; with `PIPES=2` and `LSW=16`), `X080` (1), `FINT_HW` (1), `FTRANS_HW` (1; FSIN, FCOS, FSINCOS, FTAN), `FPU_BANK` (0; 1: FP8 to FP31 behind a BANK prefix, 2: three operands too; needs `X080` and `FINT_HW`; ISA.md 8.24), `PCR_MODE` (1; ISA.md C11), `DC_KB` (64), `IC_KB` (32),
`FPU_DIV` (1), `FPU` (1; 0 removes the FPU for trial fits only, never for a shipped image), `BTC_N` (1024),
`BTC_WAYS` (4), `BHT_N` (4096), `RAS_N` (16), `SB_N` (4), `XC7` (0), `EXT_WRITER` (0; 1: the data cache beside a unit that writes behind it, `MEMORY.md` section 4) with `EXT_IDLE` (17) and `EXT_SCREEN` (0; 1: and beside a screen unit, the same section), `EXT_MAP` (0; 1: write-through for their blocks only), `EXT_SOUND` (0; 1: a unit that asks for each line) and `LONG_LINE` (0; 1: a cached line is read with one request, `mem_blk`; `MEMORY.md` section 5) and `STORE_B2B` (0; 1: the bus unit takes the next store while it ends one, the same section) and `LINE_WB` (0; 1: the dirty blocks of a line leave in one job, `mem_lreq`, the same section), `LSW` (4; 16: bytes in one step between the data cache and AMMX or FPU, `MEMORY.md` section 3), `AMMX128` (0; 1: the 128-bit AMMX, needs `LSW=16` and `X080`; `ISA.md` 3.2a), and with `LSW=16` `TWO_LN` (1; 0: every access over a line's end takes two passes) and `BLOCK_ST` (1; 0: stores of 8 and 16 bytes go to the bus as long words; `MEMORY.md` section 3).

Ports. The memory port is the one today's wrapper already has; the full list with widths is in `MEMORY.md`,
section 5, and at the top of the superproject's `rtl/soc/ap68040_minimig.sv`.

| Group | Signals | Notes |
|---|---|---|
| Clock, reset | `clk`, `rst_n` | one clock. Synchronous reset, held 16 clocks at least. |
| Before a reset | `rst_req` (in), `rst_ack` (out) | `MEMORY.md` section 4, "Resets": a level until `rst_n` falls; tie it low if nothing uses it. |
| Memory request (out) | `mem_req`, `mem_write`, `mem_instr`, `mem_size[1:0]`, `mem_line`, `mem_addr[31:0]`, `mem_wdata[31:0]`, `mem_fc[2:0]`, `mem_cach`, `mem_blk[3:0]` | `mem_req` is a level until the last `mem_ack`; `mem_line` asks for a 16-byte burst, `mem_blk` with it for all 64 bytes (`LONG_LINE=1`, else 0) |
| Line write (out, in) | `mem_lreq`, `mem_wv` (out), `mem_lroom`, `mem_lno` (in) | `LINE_WB=1`, else 0 and to be tied to 0: `MEMORY.md` section 5 |
| Memory answer (in) | `mem_ack`, `mem_burst`, `mem_rdata[31:0]`, `mem_berr` | `mem_ack` is one clock per beat |
| Regions (in) | `z2ram_ena`, `z3ram_*`, `ichip_ena`, `chip8m`, `slow_cfg`, `z3ram_rtg` | which addresses are cachable, device or RTG: `MEMORY.md` section 1 |
| External writes (in) | `snoop_stb`, `snoop_addr[31:0]` | a write by the chipset to chip RAM, one clock, in every clock if need be: `MEMORY.md` section 4 |
| A unit behind the data cache (in) | `ext_stb`, `ext_addr[21:6]`, `ext_busy` | `EXT_WRITER=1` only, else tie them low. `ext_stb`: the unit has written into these 64 bytes and the memory controller has accepted it; one clock, at most every second one, none after `ext_busy` falls. The address is modulo 4 MB, the DDR3 address does. `ext_busy`: jobs run or wait, or a picture in cached memory is on the screen: `MEMORY.md` section 4 |
| A screen unit behind it (in) | `ext_scr` | `EXT_SCREEN=1` only, else tie it low. Level: a mode is on, so a store to the screen's address counts: `MEMORY.md` section 4 |
| For the map of blocks (in) | `ext_card`, `scr_n[6:0]`, `scr_all` | `EXT_MAP=1` only, else tie them low. `ext_card` with `ext_stb`: into the memory of the board that `z3ram_rtg` names. `scr_n`, `scr_all`: the picture's length in blocks of 64 KB, rounded up; it does not count, and `scr_n[0]` says that `ext_busy` is high for a picture. When: `MEMORY.md` section 4 |
| A unit that asks for each line (in, out) | `snd_req`, `snd_ln[31:6]`; `snd_ok` | `EXT_SOUND=1` only, else tie the inputs low. `snd_req` is a level with a steady `snd_ln` until `snd_ok`, which falls after `snd_req` has |
| Interrupts (in) | `ipl_n[2:0]` | level, synchronised in the wrapper; autovectors |
| Interrupt of vector 20 (in) | `ipl_v20` | High beside level 4 on `ipl_n`: that level goes to vector 20 (`VBR + $50`), not to autovector 28; at any other level it does nothing. Set and clear it in the same clock as `ipl_n`, or a clock beside it. The core has no second level 4: with two sources the wrapper shows the more urgent one. Tie it low if nothing uses it: the core is then the one without it (`tb/run_same.sh`) |
| State (out) | `cacr_out`, `vbr_out`, `nresetout`, `cache_maint` | as today |
| Debug (out) | `debug_*` | as today; the lock-step bench uses the commit port of section 3 |

The 68040 pin bus (TS, TA, TBI, TCI, bus arbitration) does not exist in this core.

## 2. Between the stages

One packed struct per boundary, declared in `ap68080_pkg.sv`. Names are fixed here so that task files can refer
to them.

| Struct | Boundary | Main fields |
|---|---|---|
| `fq_t` | F4 to D1, one row of the window | `w[8]` (an aligned block of 16 bytes), `pd[8]` (length 3 bits, branch 1 bit), `pc` of the block, `start` (first word used), `pred_taken` with `stop` (the branch's last word is `stop`-1), `pred_target`, `way`, `known` |
| `dslot_t` | D1 to D2 | `opw`, `ext[4]`, `pc`, `len`, `more`, `cont`, `pred` (`taken`, `target`, `known`, `way`) |
| `bres_t` | EX to fetch | a resolved branch: `v`, `kind`, `taken`, `known` and `way` from `pred`, `retarget`, `last`, `target`, `tk_r`, `was` |
| `drec_t` | D2 to D3 | an instruction: first micro-address `rt`, operation, size, `exc`, immediate, both operand addresses worked out, `t0` (on the 68040's T0 trace list), the branch's prediction; for E and B registers `rt2`, `po`, `wr`, `ren`, `wx`, `wy` (ARCHITECTURE.md section 8). With a BANK prefix `pc` and `ilen` are those of the prefix and the instruction together, and the commit port's operation word is the prefix. An exception routine, RTE's second round and the way out of STOP enter as a record too: the back end gives `x_rt` and `x_pc` with `x_v`, and write back has put what the routine reads into the temporaries T8 to T12. The branch target `tg` comes one clock later; its bit 0 is 1 for a direct branch to an odd address |
| `dord_t` | beside `drec_t`, `ro[lane]`, with two pipes | `odd`: a direct branch to an odd address (known early, it goes alone). `fol`, of lane 0: the next instruction comes from lane 1 |
| `iseq_t` | D3, sequencer to slot 0's `ap68080_iuop` | where the routine is: memory-indirect pointers, MOVEM's register, mask and offset, LOADI's number. Slot 1 has zeros |
| `uop_t` | D3 to RR | `u`: the AP68040's `uop_t` (field list: `ap68040_pkg.sv`), beside it `rb_hi` (reads the wide file), `fuse_kind`, `slot`, `swp` (EXG: operand b goes to a's register too), `aq` (ADDQ, SUBQ #,An beside a uop that has the address stage, ARCHITECTURE.md section 4), and for the commit port `opw`. `u` means what it means in the AP68040, with these differences: `ser` (which includes writes of SR) comes with `br` = BR_IMM to the next instruction; `upd2_*`, `dmv`/`dma`, `ras`, `bst`, `first`, `exr` are always 0. D3 builds `mfc`, `mprog`, `mlock`, `mlocke`, `mwi`, `dyn`/`dynk`, `t0cof`, but the back end does not use them yet (T016, T017, T018, T020). A direct branch to an odd address leaves D3 with `exc` = 3, taken or not. An operation the core has no unit for leaves with `exc` = `EXC_MISS` ($FF, no vector) and no effects, and the core halts at it: `miss` in `ap68080_issue.sv` has the list |
| `ex_t` | AG to WB | per slot: the fields of `uop_t` that operand read, ALU, branch and write back use |
| `ag_t` | AG to DC1 | `ea`, `size`, `rd`, `wr`, `su` (FC2), `lk` (locked), `wi` (CAS2's reads: must be writable), `upd_reg`, `upd_val`, and how the pass was issued (`part`, `hold`) |
| `acc_t` | DC1 to the bus unit | one access inside a line: line, double words, byte lanes |

D2 to D3 with two pipes: `r[lane]`, `r_v[lane]`, `ro[lane]`, and `tg[lane]` a clock later. When both lanes give a record in one clock, lane 1's is the *older* one (lane 1 runs a clock
behind lane 0); `fol` has the order. Lane 1 has only instructions that `lane1()` of `tools/ucode.py` allows; `lane1_rec` zeroes the fields that none of them has.

Load data (32 bits; T032 widens it to 64) and results are plain registers in `ap68080_exec.sv`.

Stall and flush wires, each a register (`ARCHITECTURE.md` section 3): `stall` (D3 to D1 and the fetch unit), `dec_v` (D2 to the fetch unit), `redir` (back end to all in front of it).

D3 to the back end (`ap68080_backend.sv`): `in_v[slot]`, `in_uop[slot]`, taken at the clock edge where `in_rdy` (a register)
is high; slot 0 is always filled first. `in_room` says that the uops of the next two clocks will fit too. `redir`, a register: uops offered in this clock are dropped. With `jump`
the front end continues at `target`, and from the next clock on only the right path may be offered. Without `jump` an exception (or STOP,
RESET) begins: `hold` is high from the next clock on, decode stays empty, fetch gets no address; what comes next is the record
of `x_v`, and the last uop of its routine jumps.
`res` (`bres_t`) reports every branch as it commits; a uop brings what it needs for that in `bs` (`bside_t`), which waits beside
the window. `inv_v`, `inv_all`, `inv_addr` ask for an invalidation (CINV, CPUSH). `halted`: a double fault, or an instruction the core cannot do yet (`EXC_MISS`); only a reset ends it.
`dc_addr` with `dc_su` (its FC2) is the data address in DC1; one clock later, from registers, the region logic answers with `dc_cach`, `dc_cb` (copyback) and `dc_wp`
(write protected). With `dc_mnt` the address is one of the cache's own (CINV, CPUSH, eviction) and the answer is "cached". `tt` has ITT0, ITT1, DTT0, DTT1, `dc_de` is CACR.DE.
Between units and data cache: `dc_do` (a pulse) starts `dc_op` (`dcop_t`: `all`, `page`, else the line; `push`: write what is dirty) at `cm_addr`; `dc_rdy` is low until it is done.

### Fetch unit: rules of its ports (`ap68080_fetch`)

- **D1 to D2.** `d1_v`, `d1[]` are registers; D2 takes them in every clock in which `stall` (a register of D3) is 0
  and neither `ex_v` nor `dec_v` is 1. `d1_nop` is what `d1[0].opw[15:3]` will be after a clock without `stall`: the address
  of D2's operation word table, so that the table's word comes with `d1`. With two pipes slot 1 is the next instruction in program order; it is never
  behind a taken branch, has at most 4 words, and the pair at most 9.
- **Long instructions.** A slot holds 5 words. A longer instruction (up to 11: full-format index extensions, FPU
  immediates) comes in parts, alone in slot 0: every part but the last has `more`, every part but the first `cont`; a
  later part's words are `opw`, `ext[0]`, ...; `pc` is always the instruction's own; `pred` belongs to the last part. A
  slot without `cont` replaces an unfinished instruction (D1 found a wrong prediction and fetched it again).
- **Lengths** are the AP68040 decoder's: an illegal operation word has one word, FPm to FPn no EA words. A 68080
  form gets its length with its row in `tools/isa.py` (T030).
- **`pred.taken`** is only ever set on something that looks like a branch (`pd.br`) and at its last word; a stale entry
  elsewhere is removed inside the unit. The target must still be checked in EX.
- **EX to fetch.** `res` reports each branch of the right path once, in program order, with `known` and `way` as
  delivered; `last` is the address of its last word. `ex_v` with `ex_pc` (a register) redirects; if a branch causes it,
  `res` comes in the same clock, or in the clock before with `was` in this one (a late branch, ARCHITECTURE.md section 5). `tk_r` is `taken` for a branch that
  comes in the clock of its redirect, from a register. A redirect reaches D1's output 5 clocks later. A fused or killed branch must not be reported
  twice.
- **D2 to fetch.** `dec_v` for a branch that is always taken, has a target D2 can compute, and came without `pred.taken`:
  `dec_kind`, `dec_last`, `dec_target`. A return goes to `ras_top` (valid in the clock of `dec_v`), which D2 keeps as the
  predicted target. EX still reports the branch.
- **Line fill** (bus unit). `fill_req` holds until `fill_last`; `fill_addr` is the 16-byte block that missed. Long
  words come with `fill_v`, gaps allowed, that block first, then on round the 64-byte line: 16 of them with
  `fill_keep` = 1 on the last, or, if the address may not be cached (region, ITT, CACR.IE), only the first 4 with
  `fill_keep` = 0: fetch keeps them for itself until the next redirect that no branch asks for (MEMORY.md section 2).
- **Devices.** `miss_addr` is the address of the block that missed. One clock later `miss_dev` says that it lies outside of
  all memory. Fetch then waits with `fill_req` until D1 has nothing to give out and `empty` (a register: no instruction in issue or
  in the back end's window) has been high for 8 clocks, the time an instruction takes through decode. A redirect cancels the wait.
- **Invalidation.** `inv_v` with `inv_addr` (a line) or `inv_all`, taken when `inv_rdy`; `inv_done` ends it, `inv_hit`
  says whether the line was there. What was fetched before stays in the pipeline: for self-modifying code the back end
  redirects after `inv_done`.
- **Stores.** `st_ln` is the line of the store in DC2; `st_hit`, one clock later, says that instructions of it may be in the cache or in the pipeline;
  `st_new` says at any time that a fill begins: a store that still waits in EX counts as one into code then.

## 3. Commit port (bench only)

`cmt[1:0]`, one `commit_t` (`ap68080_pkg.sv`) per slot: `valid`, `pc`, `opw`, `fused`, `last`, `reg_we`, `rnum`, `val[127:0]`, `sr`,
`store` with `st_addr`, `st_size` (log2 of the bytes), `st_be` and `st_data[127:0]`, `exc` with `vec`, and `upd_we`, `upd_reg`, `upd_val`: a uop with (An)+ or
-(An) changes a second register. Register numbers have 6 bits; bit 5 is not used (the wide registers: below). `val` is the whole register.
The reference model compares against exactly these (`VERIFICATION.md` section 3). The port is under
`` `ifndef SYNTHESIS `` so that it costs nothing in an image.

The commits come in program order, also of uops whose result is late (`ARCHITECTURE.md` section 3): `ap68080_cmtq.sv` (simulation only) keeps
the groups between WB and the port until the register and the flags they show have come, with everything behind them. So the port may be up to
some clocks behind WB. A bench that joins it with something else, bus accesses or a redirect, must count: `np` groups have gone in, `ne` have come out
(`tb/lock_tap.sv`). `u_late` and the counters of `ap68080.sv` are not behind.

What the lock step (T013, `tb/lock_tap.sv`) needs from the port, and what is still missing; the task that adds a field also
connects it in the tap:

| Field | Meaning | State |
|---|---|---|
| `sr` | the SR after this uop; only the instruction's last commit counts | all 16 bits (T017) |
| `exc`, `vec` | an exception was processed in this instruction: its commits are the instruction's own, then those of the exception routine, all with the instruction's `pc` and one `last`. If the handler's address is odd the address error's routine follows, with `vec` 3, still without `last` before it. An interrupt: one instruction of its own, `pc` = the stacked PC, `vec` 25 to 31. A trace: the same with `vec` 9. A double bus fault: `vec` 2, then the core halts. The routine that leaves STOP (`UA_EXC_RESUME`) does not appear | as described (T017) |
| access errors | Not on the port. The tap gives the model the operand's address of a load (`lock_bus` with `err`), and of a store or a fetch the frame (`lock_frame`): the model takes it at the commit where the core did, and compares what was stacked. WB1D is taken over, not checked: `t_berr` does that | T023 |
| `last` | this commit ends its instruction | `u.last` of the uop (T012) |
| FP registers | not in the port: an operation may write its register after its instruction has committed. The tap hands over every write of the FPU's register file in order (`lock_fp`), and the harness compares that stream with the model's writes; one may be at most 16 instructions late | T018, one pipe |
| `fused` | always 0: with `FUSE=1` compare and branch are two uops of one group, each with its own commit | - |
| the 68080 registers | Not on the port. `tb/lock_tap.sv` reads the write port of the wide file (`lock_wide`): bits 63-32 of D0-D7, E0-E23, B0-B7. The harness compares the values each register gets, in order, not the instruction they belong to; a write that changes nothing may be missing. It must come within 32 instructions of the model's | T032 |
| two results | BFLYB/W, TRANSHI/LO, UNPACK1632 and MOVE2: each write as above | T032 |
| masked stores | STOREM, STOREILM, STOREM3, STOREC read eight bytes, merge and write all eight, also with a mask of 0. The harness takes a byte written with its old value where the model has none. T021 may use byte enables instead | T032 |
| accumulators, PCR | not in the port: they are compared when MOVEC reads them | - |
| reset routine | commits with `pc` 0 before the first instruction | as T012 does |

## 4. Units with a start/done hand-over

**Late results** (T028; `late` in `uop_t`). `go` as below, then the uop leaves EX. `n` clocks after EX the unit has the result in `u_res`; in that clock `lw`
(`late_t`) says which register it is for, which flags it brings and the tag of its uop, and the backend writes it. `ln_v`, `ln_d`: the same register one clock ahead. `u_late`: a
result comes in a later clock than this one. A unit that does this must keep to `n` always, take uops in any distance that RR allows, and never trap.
`frd` of a uop says which flags it reads (X; N Z V C), `wa`, `wb`, `wd` which AMMX registers it reads and writes, `wst` that it stores one.

What a unit asks of write back comes as `ux` (`uexc_t`), a register beside `u_res`: an exception (`X_EXC`: vector, frame format if
the vector does not say it, `next`: the stacked PC is the next instruction, `keep`: the uop's address register update stands),
or what STOP, RESET and the RTE of a throwaway frame need once they have committed. `nost` holds also without an exception: the
uop's store is not made (an FMOVE to memory that ends in SNAN, OPERR or an unsupported data type). A unit that finds an exception fills in
`ux` and nothing else; an operation that is not built yet goes into `miss`, never into `ux`.

All of them sit in `ap68080_units.sv`; towards EX there is one hand-over. `go` in the uop's first clock in EX (T), with its
operands `a`, `b`, load data and address: the uop will commit. `fin` in its last clock but one, with `dk` (no register write)
and `tk` (branch taken); `u_res`, `u_fl` and `u_fm` (which flags come from the unit) are registers, valid in the clock
after. A uop carries its unit `un` and the number of clocks `n`: `fin` comes in T + `n` - 1. `n` = `N_WAIT` if the length is not
known, if the uop may leave its register alone, or if it stores: then RR waits for `fin_wait` (the FPU's stores may have a fixed `n`: END is behind them). `n` = 0: the uop only writes
the unit's state and does not wait. A divide has `N_WAIT` because it may trap; without a trap `wake`, 4 clocks before `fin`, lets RR go on as for a fixed `n`, and `no` with `fin` says that it writes nothing. `rej` in T: the group is to be issued again and `go` stays 0; `rej_x`: and is to wait in EX then (FPU operations, ARCHITECTURE.md 9). `rej_d` says the same of the operand, later in the clock: `go` comes all the same, and the FPU does not see the uop.

| Unit | Start | Done | Clocks |
|---|---|---|---|
| `ap68080_div` (divide) | `start` in T+1, operands, which stay | `wake` in T+9, `done` in T+13 with quotient and overflow; the remainder's high half one clock later; all stay until the next divide | 12 from `start` to `done` |
| multiplier (in `ap68080_units.sv`) | registered operands (T+1), 33 bits with sign | product register in T+3, `u_res` in T+4 | 4, one accepted per clock |
| `ap68080_slow` (shifts, BCD, PACK/UNPK) | `go` with operation, size and count in the clock before the registered operands | next clock; ROXL, ROXR 1 more | 1 to 2 |
| `ap68080_bf` (bit fields) | `go` with `cond` in the clock before the registered operands; the last byte of 3 or 5 from the latch (OP_LATCH) | `res`, `fl` after 3 clocks, BFINS 4; `nb` two clocks after BFSET's T, kept until the next BFSET | 2 (BFSET), 4, 5 |
| compare for CAS, CAS2, CHK2 (in `ap68080_units.sv`) | registered operands (T+1); CAS and CHK2 take the second value from the latch | T+2; `cas2_eq` kept until the next CAS2C | 2 to 3 |
| FPU (`ap68080_fpu`) through `ap68040_fpif` | `fp_start` (on a clock where the FPU enable is high, if `FPU_DIV` = 2) | `fp_done` | FADD/FSUB/FMUL 5 to 6 for a dependent one, one accepted per clock; FDIV 21, FSQRT 24; others: T026 |
| `ap68080_ammx` | `sub_n`, `opw_n`, `ext_n` in T; `ex_v` with the uop, registered operands (T+1) | `res` in T+3 | 3, one accepted per clock; a reader of its register not right behind it |
| `ap68080_ammxv` (`AMMX128=1`) | the same ports; `v_n` in T: a step of the 128-bit form; `ldw_n`, `ldw`: an operand of 8 or 16 bytes | the same; `st_be` in T+2: the bytes that STOREMask writes | the same |
| `ap68080_biu`, instruction line | `fill_req` (level), `fill_addr[31:4]`, `fill_cach` | `fill_v` with `fill_data` per long word: the 16 bytes at `fill_addr` first, then on, round the line; `fill_last` with the 16th, or the 4th without `fill_cach`; `fill_keep`: the line may be kept | by the memory |
| `ap68080_biu`, data | `dw_v` (store, taken when `dw_rdy`), `dr_v` (level until `dr_done`) | `dr_beat`, `dr_done` | by the memory |
