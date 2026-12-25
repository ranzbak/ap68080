# T032 The complete 64-bit AMMX

## Goal

Every instruction of the AMMX list in `doc/ISA.md` section 2 marked "build", with all operand forms (register, memory, immediate, B registers as base).

## Needs

T030

## Reads

- `doc/ISA.md` section 2 (the list with its documentation status)
- `doc/ARCHITECTURE.md` section 10
- AP68040 `doc/AMMX.md`, imported `rtl/ap68040_ammx.sv`, `tb/asm/t_ammx*.s`, `tb/tools/gen_ammx.py`, `sw/ammxtest`
- project rule: AMMX code must run unmodified on a real 68080; no invented instruction

## Files to create or change

- `rtl/ap68080_ammx.sv`, `tools/isa.py`, `tb/tools/gen_ammx.py` (new rows)
- `sw/ammxtest` (new rows; this program also runs on a real 68080)

## Tests to write first

- `gen_ammx.py` computes the expected result of each instruction from its definition for 1,000 random operands; the generated programs fail first
- An encoding check against a second assembler: assemble each instruction with vasm (`-m68080`) and compare the bytes with `tools/isa.py`'s pattern

## Acceptance

```
tb/run_tests.sh t_ammx*
tb/run_lock.sh t_ammx_rand +seeds=50          # needs the model's AMMX group from T033; until then PASS of the self-checking programs is the gate
```
On the VM: `syn/ooc.sh core_ammx ap68080 <period>`: WNS not below the last recorded core fit by more than 0.2 ns; AMMX unit <= 2,800 LUTs.

## If the gate fails

PADDUSW/PSUBUSW: unsigned (decision D5); the signed variant is blocked task T048.

## Notes from other tasks

From T028:
- AMMX uops are pipelined, one a clock. A new one needs: its registers in `am_a`, `am_b`, `am_d` in `ap68080_issue.sv` (the same numbers as `ra_n`, `rb_n`, `d2` in `ap68080_ammx.sv`), and a fixed length: result in T+3. A two-clock multiply as one uop would need `n` = 5 and an entry in `lc`.
- Plain stores of a register (STH, STL) are ordinary stores that read the AMMX file in DC2 (`wst`). PACKUSWB and PACK3216 to memory and the masked stores hold EX as before.
- Found with random programs: `$FE09,$1104` (STORE to a register with bits in the d field, STOREI) traps in the core with vector 11, the model does it. `t_ammx`, `t_ammxi` stop at the first masked store (not on the commit port), `t_ammx2` fails test 422: all three as before T028.

## Plan

(2026-12-25)
State at the start (on 766a350): nothing of what the AP68040 has is missing. `t_ammx` runs to 481, `t_ammx2` to 422, `t_ammxirq` to 301: their first bus error (T023).
`t_ammxi` fails only in TRAPMAC, whose data expects MAC with An and E registers to trap (T030 built them). In lock step the masked stores differ: the core reads,
merges and writes all eight bytes. Rows still to build: PMULA, BFLYB, MINTERM, LSLQ, LSRQ, LOADI, STOREI, B registers as base.

1. **Tests.** `tb/tools/gen_x080_rows.py` makes `t_x080_ammx` out of the model's AMMX unit tests (values from the manual). `gen_ammx.py`: the new instructions;
   `ops` = 1,000 operands for each instruction with a check sum computed from the definitions (`t_ammx_ops`); `rand` with B registers, LOADI, STOREI (`t_ammx_rand`).
   `sw/ammxtest`: new rows in `all`. `enc` against vasm. The lock step accepts a byte that a masked store writes back unchanged.
2. **Unit** (`rtl/ap68080_ammx.sv`): logic operations as a truth table of three inputs, which is MINTERM and BSEL too (q keeps <vea>); PMULA on the four
   multipliers, each 25 x 18: alpha times two colour bytes side by side; BFLYB through the adder and BFLYW's subtracters; one 64-bit shifter for both directions.
   Register file copies back to distributed RAM (`ap68080_lutram`).
3. **B registers as base:** T030's wrapper (PRE_X, POST_X), the base alone renamed to T4.
4. **LOADI, STOREI:** the number goes by LATCH into the unit; `issue` holds the instruction's next word until it is there, puts it into the record's register
   field and goes on as LOAD or STORE. So every wait in RR sees the real register.

## Progress

(dated lines, only added to)

- 2026-12-25: documents, core, model and tests read; baseline run (see Plan).
- 2026-12-25: the new tests red on the old core: `t_x080_ammx` stops at test 228 (LOAD (b0)), `t_ammx_ops`, `t_ammx_rand` and `t_ammx` at their first new form.
- 2026-12-25: all rows built. B registers as base with T030's wrapper; LOADI and STOREI put the number into the record. The lock step compares the wide registers.
- 2026-12-25: the unit a second time, smaller: every logic operation through one truth table, the shifter in four steps, the files in distributed RAM.
- 2026-12-25: `sw/ammxtest`: eight new files, the trap lists reduced to what still traps; `t_ammxi` passes. The model runs `t_ammx` to its end.
- 2026-12-25: planted faults on the VM; main (T030 done) merged; the acceptance set.

## Result

(test command, result, commit hash)
