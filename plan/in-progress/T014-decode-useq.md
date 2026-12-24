# T014 Decoder and microcode sequencer on the new stages

## Goal

Every 68040 operation word is turned into the right micro-operations by D1 to D3: single micro-operations directly, the others through the AP68040's microcode. No MMU sequences.

## Needs

T012

## Reads

- `doc/ARCHITECTURE.md` sections 2, 3 (stall `stall_d3`), 7
- `doc/ISA.md` sections 3, 4
- `tools/isa.py`, `tools/ucode.py`
- AP68040 `rtl/ap68040_useq.sv`, `ap68040_decode.sv` (imported)
- `doc/TRAPS.md` V1-V4

## Files to create or change

- `rtl/ap68080_decode.sv`, `rtl/ap68080_useq.sv` (from the imported file; MMU entries removed), `rtl/ap68080_issue.sv`
- `tools/isa.py`: rows for PFLUSH/PTEST/MOVEC of the MMU registers changed to the behaviour of `doc/ISA.md` section 4
- `tb/tb_decode.sv` pointed at the new decoder

## Tests to write first

- `tb/build_decode.sh` is the test: every operation word against `tools/ucode.py`'s model. Extend it first with a check that the registered attribute output equals the unregistered one of the imported decoder one clock later, for all 65,536 words.
- `tb/unit/tb_useq.sv`: for every microcoded instruction the sequence of micro-operations equals the AP68040's (golden lists dumped once from the imported `ap68040_useq.sv` in its own small bench)

## Acceptance

```
tb/build_decode.sh                  # DECODE PASS
tb/run_unit.sh useq                 # PASS
tb/run_tests.sh t_skel              # still ALL PASSED
tb/lint.sh
```
On the VM: `syn/ooc.sh skel_dec ap68080 <period chosen in T012> PIPES=1` : WNS not more than 0.2 ns below T012's.

## If the gate fails

If the microcode ROM address path sets the clock: the entry address is registered in D3 and the first micro-operation comes one clock later (a bubble per microcoded instruction; they are 5 to 15 % of the instructions).

## Notes from other tasks

From T003:
- Reads of the MMU registers in user mode depend on `X080` (ISA.md section 4 and C10). PFLUSH and PTEST take no exception in supervisor mode, vector 8 in user mode.

From T013:
- Lock step: `tb/run_lock.sh` (VERIFICATION.md 3a, 3b). Without the commit port field `last`, an instruction of several micro-operations that jumps to itself can give a false LOCK FAIL. Whoever adds a field connects it in `tb/lock_tap.sv`.
- `t_sbuf`: a read of $7030 overtakes a buffered store to its mirror $01007030 in the bench memory. Decide with T021 whether that is allowed.

## Plan

### What T012 already built, and what is missing (2026-12-24)

There, and proven by `t_skel` and the lock step: the operation word table and the attribute ROM behind registers; lengths, both
operand addresses with full-format extensions, branch targets, `Bcc.S+` and `DBcc.L`; the microcode ROM and its sequencer (in
`ap68080_issue.sv`: there is no `ap68080_useq.sv`, and none is needed); MOVEM; memory-indirect addresses; FPU, AMMX and MOVE16 short
routines; most exception vectors.

Missing or wrong, from comparing with `ap68040_decode.sv` and `ap68040_useq.sv` and from running every directed program in lock step:

| # | What | Found by |
|---|---|---|
| 1 | Nothing compares the micro-operations with the AP68040's: only `t_skel`'s instructions are proven | - |
| 2 | `X080`: MOVE from SR, ORI #$800,SR, ANDI #$F7FF,SR and MOVEC Rc,Rn in user mode take vector 8 (C8 to C10) | reading |
| 3 | MOVEC Rn,ACC0 (`$4E7B` with `$81C`) passes; only the read exists | reading |
| 4 | `X080`=0: the 68080 rows of the table are still legal; MOVE16 does not ignore address bits 3-0 (C21) | reading |
| 5 | FMOVE(M) of control registers to or from memory moves all three; dynamic FMOVEM does all eight registers instead of stopping the core | `t_fpmove` |
| 6 | The first micro-operation of a MOVEM that copies its address can carry `last` | `t_integer`, lock step |
| 7 | Uop fields never driven: function code, program space, lock, write intent, T0 trace, `first`, `dyn`, MACL's words | reading |
| 8 | PFLUSH, PTEST, BKPT still have the MMU's and the 68040 bus's microcode | reading |
| 9 | Timing: table to attribute ROM (6 LUT levels: alternate word, then "no entry" gives entry 0); I2's unit decode (10 levels) | T012's reports |
| 10 | Four messages of `syn/check_log.sh` | T012 |

### Steps

1. Tests: `tb/unit/tb_useq.sv` runs the imported decoder and sequencer beside the new ones on the same words. The two may split the
   work differently (the AP68040 delays address updates, MOVEM goes through temporaries), so not the lists are compared but what they
   do: both run on a small interpreter; registers, every access in order with its attributes, flags, unit operations in order, branch and
   vector must be equal. Every operation word, random and chosen extension words, both modes, both stacks, random stalls. Live instead of
   a golden file: nothing to keep up to date. `tb/tb_decode.sv`: the new decoder's registered attributes, all words, `X080` 0 and 1.
2. The list above. 3. Planted faults. 4. `syn/gate_t014.sh`. 5. Documents: `ap68080_useq.sv` does not exist.


## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
