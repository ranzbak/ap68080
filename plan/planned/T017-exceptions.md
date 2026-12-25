# T017 Exceptions, interrupts, trace, privileged instructions

## Goal

The supervisor model of the 68040: all vectors and stack frames (formats $0, $2, $3, $7 for bus errors comes in T023), interrupts with the M bit, both trace bits, STOP, RESET, RTE, MOVEC, MOVE to and from SR and USP, the unimplemented and illegal traps.

## Needs

T016

## Reads

- `doc/ISA.md` sections 3, 4, 6 (C5, C6, C8 to C10 with `X080=0`)
- `doc/ARCHITECTURE.md` sections 3 (flushes), 6
- AP68040 `rtl/ap68040_backend.sv` (imported): the frame sequencing is taken from here
- `doc/TRAPS.md` S1-S5

## Files to create or change

- `rtl/ap68080_commit.sv`, `ap68080_useq.sv`
- `ref/ap68080_ref.cpp` (interrupt injection)

## Tests to write first

- `tb/run_lock.sh` on `t_exc*`, `t_trace*`, `t_irq*`, `t_priv*`, `t_stop*` fails first
- New `tb/asm/t_irq_fuzz.s` with `+irq=rand`: interrupts at random commits for 100,000 instructions; the model takes each at the same commit; the handler counts them (none lost, none doubled)
- Trace on a taken branch, on a microcoded instruction, on an instruction that traps: PC in the frame as on the 68040

## Acceptance

```
tb/run_tests.sh $(cat tb/sets/sup.txt)
tb/run_lock.sh t_irq_fuzz +irq=rand +seeds=50
tb/run_cputest.py data040.zip --full --sample 300:24 --jobs 2 $(sed 's/^/--instruction /' tb/sets/sup_insn.txt)
tb/run_cputest.py data040.zip --full --sample 300:24 --jobs 2 --group ODD_EXC --group ODD_IRQ
```

## If the gate fails

The open item of the project notes (interrupt taken late, `irq-boundary fuzz seeds`) may show up again: an interrupt is recognised in WB only; record the latency in clocks in Result.

## Notes from other tasks

From T016:
- CHK2 out of bounds and DIV by zero stop the core through `halt` of `ap68080_units.sv` (`cm_trap`, `div0`): make them vectors 6 and 5 (format $2). CHK2's flags must reach
  CCR first; DIV by zero changes no register.
- `tb/asm/t_movem_irq.s` waits for this task (`tb/sets/int_wait.txt`): put it into the set. An interrupt is taken at a MOVEM's start or end, never in its middle; proven on the AP68040 and the model.
- Corpus slices of `tb/sets/int_all_insn.txt` that print EMPTY with `--noexc` have not run at all: see T016's Result.

From T015:
- When the core takes exceptions, take `NOEXC` out of `tb/tb_cputest.sv`, `tb/asm/cputest_mon.s` and `tb/run_cputest.py`, and run the corpus of `tb/sets/int_*_insn.txt` again without `--noexc`: only that checks SR's high byte, frames, traces, odd addresses (AE, ODD_STK) and interrupts (IRQ, ODD_IRQ) for them.
- A jump to an odd address runs on at the even one today; the model takes vector 3.

From T014:
- An exception routine can start as a record at `ap68080_issue`: `rt` = UA_EXC_*, all else 0, after the flush; S must be set by then, for S_SSP is the stack that S and M select. `tb/unit/tb_useq.sv` runs all six that way. The uops carry no `exr`.
- `u.exc` comes from D2 (vectors 4, 8, 10, 11, 32 to 47) with `pc` and `ilen`; at present it is also 4 for what the core cannot do yet (`miss` in `ap68080_issue.sv`): that must be gone or told apart before vector 4 is taken.
- A direct branch to an odd address has bit 0 of `u.target` set: address error if it is taken. D2 redirects fetch to the even address meanwhile (`t_ijump`, and `t_bccsx` with `X080`=0).
- `u.t0cof` marks the instructions of the 68040's T0 trace list; taken branches are not marked.

From T003:
- MOVEC reads in user mode depend on `X080`; writes always take vector 8. PFLUSH and PTEST still take the T0 trace. CINV/CPUSH with scope 00 takes vector 11.

From T013:
- The commit port needs the full SR (then `SR_MASK` = FFFF) and `exc`/`vec`.
- `t_exceptions` 142/143 want the interrupt before the trace, UM 8.2.6 says the reverse: settle this with the manual and the corpus before the RTL; do not just follow the test.
- The odd-vector address error frame: the corpus only used VBR = 0.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
