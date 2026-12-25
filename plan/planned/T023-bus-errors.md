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

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
