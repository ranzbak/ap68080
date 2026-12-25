# T023 Bus errors and the format $7 frame

## Goal

A bus error or a write-protect fault on any access of any instruction gives the 68040's access error frame, and RTE continues correctly.

## Needs

T021

## Reads

- `doc/ARCHITECTURE.md` section 6
- `doc/ISA.md` section 4 (access errors), C6
- MC68040 user's manual, access error stack frame and the SSW
- AP68040 `doc/STATUS.md` on the $7 frame; imported `tb/asm/t_berr*.s`, `audit_ae*`

## Files to create or change

- `rtl/ap68080_commit.sv`, `ap68080_dcache.sv`, `ap68080_fetch.sv` (instruction fetch fault)

## Tests to write first

- `tb/asm/t_berr*.s` with `+berr=<addr>` fail first
- New `t_berr_sweep.s`: the faulting address placed on each access of MOVEM, MOVE16, CAS2, a bit field over two longs, a misaligned long over a line end, and an instruction fetch; after the handler repairs the address and executes RTE the result equals the fault-free run

## Acceptance

```
tb/run_tests.sh t_berr* audit_ae*
tb/run_lock.sh t_berr_sweep
tb/run_cputest.py data040.zip --full --sample 300:24 --jobs 2 $(sed 's/^/--instruction /' tb/sets/buserr_insn.txt)
```

## If the gate fails

The 68040 completes some writes in the handler through the frame's write-back slots. Here no store has left the store buffer at the fault, so the frame reports no pending write-backs. If a corpus slice requires a write-back slot, list it with the reason; it is a real difference and goes to `doc/ISA.md` section 6 as a new row.

## Notes from other tasks

From T021:
- `t_halt` stops with 98: phase 0 needs a bus error. Its test 5, the data cache over a reset, is `t_reset` here (MEMORY.md section 4, "Resets").
- The RESET instruction and `rst_req` write dirty lines with the pushes of CPUSHA. An error on one is ignored like there; a memory that never answers holds `rst_ack` back for ever.
- An instruction fill with an error must still end `fill_req`, or `is` in `ap68080_dcache.sv` waits for ever.

From T020:
- Format $7 exists for write protection: `ex_flt` (data cache, EX) kills the group in WB, `wb_ea` and `wb_ssw` go to T11 and T13, routine `UA_EXC_FMT7`. A bus error can enter at the same place.
  SSW now: ATC always set, LK, RW, SIZE, TM. Missing: CP, CU, CT, CM, MA, and SIZE and TT of MOVE16. The frame's effective address field is 0; the write-back slots are 0.
- (An)+ or -(An) of an EARLIER uop of the faulting instruction is not put back (T014's note); of the same uop it is.
- A protected address while an exception frame is stacked: the vector 2 frame gets the first exception's PC; if that faults too, the core halts (`nestf`). `t_dblfault` 5 has it with a DTT.
- An error on a push is ignored (`audit_push_frame +cb` fails). A line whose fill had an error does not become valid and its load asks for it again, for ever. `t_cache2` stops at test 2, an error on a fill.
  Its tests 5 to 7 count locked accesses as noncachable; here TAS, CAS and CAS2 use the cache, which no program can see.

From T017:
- `MISC 6` and the frame's fields for format $7 are out of the routines (T017 writes T8 to T12 in `ap68080_commit.sv`); RTE of a format $7 frame takes 60 bytes off and does nothing with the SSW (CM, CT, CU ignored).
- A second exception that cannot be stacked halts (`t_dblfault`, on odd addresses; a bus error while stacking or reading the vector must join it). `tb/sets/sup.txt` runs `t_exceptions` with `+cap=3`, which leaves the tests with bus errors out: take it off. Red until then: `t_xnest`, `t_halt`, `audit_rte_natural_*`, `audit_rte_fault_*`.

From T014:
- Address registers move with the uop that uses them, never later (the AP68040 delays them): if the second access of MOVE (A0)+,<ea>, ADDX, SBCD, CMPM, PACK or UNPK faults, one register, that of the first uop, must be put back for the restart. MOVEM loads in order; a restart in its middle needs the stacked address (SSW CM), as on the 68040.

From T029:
- A bus error on the operand of an FPU operation must hold back `go`, as `rej` does, or the operation runs twice. FMOVEM.X FP1-FP3,-(An) to a write-protected region: the core's
  frame has the lowest address of the operand as FA, the model the first long word it writes.

### Answers

- **T014**, the second of two address updates: one undo entry in `ap68080_commit.sv` puts the earlier one back (`t_berr_sweep` p_adx, p_cpm, p_mm). MOVEM: starts again from its beginning; a base or index in the
  list is loaded through T2 and T3 and written last, so CM is not needed (p_mmb, p_mmi; `t_movem`).
- **T017**, frame fields: `UA_EXC_FMT7` writes WB1S, WB1A, WB1D, PD0 to PD3; RTE of format $7 reads the EA and the last long word, ignores the SSW and restarts. A bus error while stacking or reading the vector of
  another exception is an access error of its own (`t_berr` 29, 30), in the routine of an access or address error or the reset it halts (`t_halt`, `t_dblfault`). `+cap=3` is off all sets. `t_xnest`, `t_halt`,
  `audit_rte_natural_*`, `audit_rte_fault_*` pass and are in `sup`.
- **T020**, the same entry: bus errors of reads use `ex_flt`. SSW: ATC is clear for a bus error, SIZE and TT of MOVE16 are there; CP, CU, CT, CM, MA are never set (`doc/ISA.md` C23). An earlier uop's (An)+ is put back.
  `nestf` holds for bus errors too. A push that fails is taken (`t_berr` 25, `audit_push_frame +cb`). A fill with an error is asked for once, the load that needs the bad long word ends in the exception. `t_cache2`: the tests on
  locked accesses expect what this core does (they use the cache), and it is in `mem`.
- **T021**: `t_halt` passes. An error on RESET's or `rst_req`'s pushes: `rst_req` ignores it (the core is reset); behind the RESET instruction it is an access error at the next boundary. A fill with an error ends `fill_req` like any other.
- **T029**: `ex_flt` is always also `ex_slow`, so `go` is held back (`t_berr_sweep` p_fpr, p_fpd with the overlap). FMOVEM's FA: the UM does not give the order of the accesses inside the operand, both addresses are ones that
  were refused; left as it is.

## Plan

Two kinds, because stores are posted (the store buffer is what makes the core fast; chip RAM is CM=10 on the Amiga):

1. **Loads and instruction fetches are precise.** The bus unit gives an error flag with each beat. A single read with an error, or a fill beat with an
   error whose long word the operand needs, sets a register in the data cache; the group is issued again as after every slow access and `m3.flt` takes
   the flag then, the place where write protection enters today: EX and WB get no new path. An error elsewhere in the line only stops the fill:
   the load then reads its long word alone, a copyback store goes to the bus. The frame: FA, SSW with ATC=0, RW=1, SIZE, TT and TM; PC of the instruction.
2. **Stores are imprecise**, as "Normal Write Physical Bus Error" of the user's manual: the exception comes at the next instruction boundary, PC is the
   next instruction, SSW RW=0, WB1S valid with WB1A and WB1D: the handler completes the write. Several stores can fail before that boundary (MOVEM, FMOVEM):
   a small stack (32 entries, LUT RAM) keeps them, each gets its own frame, the newest first, so that the oldest is completed first.
   A push (copyback line) that fails: SIZE = line, TT = TM = 0, PD0 to PD3, FA the 16 bytes; the same way.
3. **Restart.** One entry in WB undoes the (An)+ or -(An) of an earlier uop of the instruction. A MOVEM load whose base or index is in its list loads that
   register last, through a temporary: from scratch is then always right and RTE needs no CM support. MOVE2 loads: the same idea.
4. **Fetch errors** are asked for once more when the instruction is really needed, then become an exception of the front end (vector 2, format 7).
5. **Double fault**: an access error in a routine of vector 2 or 3 or of the reset, or before its handler's first instruction has committed, halts.
6. CU, CT, CP are never set: those exceptions are taken first, and the access error is stacked in front of their handler. MA: with ATC only.
7. Lock step: a tap at the fault tells the reference model the address (loads, fetches) or the whole frame (stores), not the bus.
8. Old tests that expect a store to be restarted by a plain RTE get a handler that completes WB1, as the user's manual demands.

Order: bench register and tests, dcache and biu, commit, microcode, fetch, MOVEM, model and lock step, old tests, documents, gate script.

## Progress

(dated lines, only added to)

- 2026-12-25: plan written.
- 2026-12-25: RTL, bench register `$F2E0`, model and lock step. RTE has to read the EA and the SSW of a format $7 frame (`audit_rte_fault_3008`): routine `RTE7`.
- 2026-12-25: the old tests that waited for bus errors pass; those whose store was restarted by a plain RTE now complete WB1.
- 2026-12-25: a load behind a store that failed read the old memory and committed before the exception (`audit_negx_1`, `audit_roxl_1` in lock step): it ends at the boundary now (`we_ld`).
- 2026-12-25: `t_berr_sweep` found a fetch error that was taken while the instructions in front of it were still on their way (`none` in fetch, CAS.W at the end of a block);
  `t_berr` 23 found that a STOP behind a failing store had already loaded the SR, so its interrupt could be lost in the handler: the STOP does nothing then and comes again.
- 2026-12-25: merged with main (T021, T029). The model alone still took a store's error as precise: it takes it at the next boundary now, like the core; its bench has `$F2E0`.
- 2026-12-25: merged with main again (T022): the held block goes on behind an invalidation, but not behind a bus error (`force_x` in fetch).
- 2026-12-25: merged with main a third time (T036).

## Result

Bus errors of loads, stores, pushes and fetches give the 68040's format $7 frame, and RTE continues correctly. Timing: `syn/gate_t024.sh` ran on a tree with T023 (without T036): +1.39 ns at 8.815 ns
in the full device (T024, Result). `syn/gate_t023.sh` has not run.

Verilator, one pipe where nothing else is said. The trees: **A** 760c541 (T021, T029), **B** da85f67 (A with T022, the code of T023 that is in main), **C** ca7f730 (main dbe5b93 with T024 and T036 merged).
The main session reports that all sets, units and lock steps passed on the merged tree in main; from here only the last row is of tree C.

| Command | Tree | Result |
|---|---|---|
| `tb/run_tests.sh` with `t_berr`, `t_berr_sweep`, `audit_rte_fault_*`, `audit_rte_natural_0000`, `audit_rte_natural_300c`, `audit_push_frame`, `audit_negx_1`, `audit_roxl_1`; `audit_push_frame +cb` | B | ALL PASSED, 4 port modes |
| the same with `t_exceptions`, `t_halt`, `t_xnest` and `+snoop=3` (a chipset write every 3 clocks) | B | ALL PASSED |
| `tb/run_lock.sh t_berr_sweep` | B | LOCK PASS, 263,011 instructions |
| `tb/run_tests.sh`, sets `sup`, `mem`, `ammx`, `fpu`, `int_all` | A, B | ALL PASSED |
| `tb/run_lock.sh`, `+wait=0` and `+wait=rand`: every program of `sup`, `mem`, `ammx`, `fpu` | B | LOCK PASS, but **FAIL** for `t_reset` and `t_fpu` (on main too, T029) and for `t_x080`, `t_ammxirq`, `t_m16u`, which end at MOVE16 `$0ED8` (VERIFICATION.md 3a) |
| `DEFS=+define+X080=0 tb/run_cputest.py data040 --full --sample 300:24 --jobs 6 $(sed 's/^/--instruction /' tb/sets/buserr_insn.txt)` | B | **234 of 234 slices pass**, 269,237 rounds, 0 mismatches |
| the same with `X080=1`, the default | A | **195 of 234 pass, 39 FAIL**: AE Bcc.B (14) and DBcc.W (10), MOVES (10), MOVE16 (5). All 39 pass with `X080=0`: these words mean something else on a 68080. Not compared with main |
| `tb/run_unit.sh` `useq`, `mem_port_model`, `slow`, `backend` and `snoop` (`PIPES` 1 and 2) | B | PASS |
| `tb/run_unit.sh fetch` (`PIPES` 1 and 2) | B | PASS with `+seeds=60`; **FAIL** with its default of 10 seeds, "only 299 device blocks" of 1,000, as on main |
| `tb/lint.sh` | B | LINT PASS |
| `ref/run_ref.sh all` | A | 136 passed, 5 stop at a known difference, **3 failed: `t_cmodes`, `t_overlap`, `t_reset`, as on main** |
| `make -C ref test`; `ref/run_ref.sh` with `t_berr`, `t_berr_sweep`, `t_cache2`, `t_ammx`, `t_ammxirq`, `t_halt`, `t_xnest`, `t_fint`, `t_fpu` | C | 1,534 tests PASS; REF PASS |

`audit_ae*` does not exist, here or in the AP68040; its place take `audit_rte_fault_*`, `audit_rte_natural_*`, `audit_push_frame`, `audit_negx_1`, `audit_roxl_1`. The corpus has no groups with bus errors
(its AE groups are address errors): `tb/sets/buserr_insn.txt` has the instructions whose routine or restart T023 changed. No slice needs a write-back slot.

`t_berr` and `t_berr_sweep` on the RTL of main: both FAIL at test 1. Before T022, clocks with `+wait=1` are those of main: `bench_kern` 38,301, `bench_insn` 365,467, `bench_loop` 44,389, `t_mix` 2,302,638, `t_ea` 2,171,896.

**Planted faults,** each in a copy (tree A or earlier):

| Fault | Found by |
|---|---|
| The earlier address register is not put back; the second line's address of a failed store wrong; MOVEM's base or index loaded in place | `t_berr_sweep` |
| A load behind a failed store commits | `t_berr` 21 |
| A fetch error taken while instructions in front of it are under way | `t_berr` 28 |
| An error on any beat of a fill counts; the line becomes valid in spite of it; ATC always set | `t_berr` 11, 9, 1, and `t_berr_sweep` |
| STOP loads the SR behind a failed store; a push's error dropped | `t_berr` 23 (never ends), 25 |
| No halt for a failed store of an access error's own routine | `t_halt` |
| A trace taken before a store's error (`!x_we` in `is_tr`) | not found: with T1 set every boundary stops anyway, it is a guard |

**Decisions** (`doc/ISA.md` 4.1 and C23):
- A store's error is imprecise: next boundary, WB1 is for the handler, several failed stores are taken newest first. A failed MOVE16 store is reported as long writes.
- MOVEM starts again from its beginning; CM, CU, CT, CP and MA are never set, the EA field is 0.
- A store's error in the routine of vector 2 or 3 or of the reset halts.
- A noncachable load behind a failed store is dropped and read again after RTE: a device register sees two reads.

**Limits:** `ap68080_werr.sv` keeps 32 long words (CPUSHA with more than 8 failing 16-byte blocks before one boundary halts); a fetch error's FA is good to 16 bytes.

**Defects in earlier work:** `run_unit.sh fetch` with its default seeds and `ref/run_ref.sh all` fail on main (above). DTT write protection looks at the first line of an access only (T020); not changed.

**Paths made longer or added:** `m3.flt` (`aerr`, `we_ld`) in the data cache; `dw_go`, `dw_rdy` with the freeze of a failed store; `dw_busy` in the bus unit; `x_any`, `kill`, `att` with the fetch
error; `t_val`, `x_pc` in commit; `x_hold` in fetch; MOVEM's mask, 18 bits; the SR enable of STOP in the units. The error itself comes out of a register.

**Not covered:** `PIPES=2` beyond the unit benches; a bus error on the real bus of the Amiga (the pin is tied off).

**For later tasks:** T031: C23 is where this core differs from the 68040.
