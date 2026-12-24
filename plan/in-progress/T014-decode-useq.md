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

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
