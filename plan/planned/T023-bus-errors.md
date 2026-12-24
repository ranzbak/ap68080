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

From T014:
- Address registers move with the uop that uses them, never later (the AP68040 delays them): if the second access of MOVE (A0)+,<ea>, ADDX, SBCD, CMPM, PACK or UNPK faults, one register, that of the first uop, must be put back for the restart. MOVEM loads in order; a restart in its middle needs the stacked address (SSW CM), as on the 68040.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
