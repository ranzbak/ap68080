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

- 2026-12-25: `t_x080_ammx` took longer than the limit with the slowest memory: three programs. main again (T020). `tb_backend` had failed in between, also without this task (T030, fixed with T020).

## Result

(2026-12-25, in simulation, with T020 and T030 merged; the clock and the LUTs are not measured: `syn/gate_t032.sh`)

| Command | Result |
|---|---|
| `tb/run_tests.sh 't_ammx*' 't_x080_ammx*'`, four port modes | **FAILURES**: `t_ammx`, `t_ammx2`, `t_ammxirq` fail in all four at 483, 422, 301, their first bus error (T023). `t_ammxi` (75 files, 4,860 cases), `t_ammx_ops`, `t_ammx_rand`, `t_x080_ammx`, `2`, `3`, `_trap` (606 and 253 tests) pass |
| `tb/run_lock.sh t_ammx_rand +seeds=50 +wait=rand` | LOCK PASS 50 seeds, 788,050 instructions |
| `gen_ammx.py rand` 2 to 301, `+wait=rand`, lock step | 300 LOCK PASS, 4,720,443 instructions |
| `gen_x080_rnd.py` 1001 to 1060, 5,000 instructions, half with `+irq=rand` | 60 LOCK PASS, 1,128,681 instructions |
| Lock step of `int_all`, `sup`, `fpu`, `ammx`, `+wait=0` and `rand`, `+cap=3` | 183 of 185 LOCK PASS, 18,056,783 instructions; `t_fpu` fails twice as before (T018, T030) |
| `t_ammxi` with MOVE16 (AMMX) replaced by `$F620` | in step to the end, 2,308,082 instructions (it fails its own check 5604, which is about the word replaced) |
| `tb/lint.sh`; `tb/build_decode.sh`; `ref/test_x080` | LINT PASS; DECODE PASS, 65,536; PASS, 1,532 tests |
| `tb/run_unit.sh` ammx, backend, useq, slow, alu; useq with `X080=0` | PASS |
| `X080=0`: `t_x080_off`, four port modes, and in lock step | ALL PASSED; LOCK PASS |
| `ref/run_ref.sh all` | REF FAIL for `t_overlap` only (measures clocks, T030's note); `t_ammx` runs to its end now |
| `gen_ammx.py enc` against vasm | 1,434 forms, 120 differ: PCMPGE, PCMPGT only, which vasm 1.8i on this PC has at other codes. It has no names for LSLQ, LSRQ, MINTERM, STOREM3: not compared |

**All rows of ISA.md 3.2 marked "build" are in the core** (now "have"), with every operand form: registers, memory with all modes, `#imm.Q`, `#imm.W`, B registers
as base. PMULA, BFLYB, LSLQ, LSRQ: as fast as PMUL, BFLYW, the logic operations. MINTERM: two uops. LOADI, STOREI wait until the register's number is there.
Where the manual is silent the core does what the model does; section 8 of `ISA.md` has the points (8 to 10, new 8a to 8c). `$FE09,$1104` runs now.

**C2P with a b register traps now** (the AP68040 ignores it): the page has 0 there and names no second operand.

**Red first.** On the old core `t_x080_ammx` stops at its first B register, `t_ammx_ops`, `t_ammx_rand` and `t_ammx` at their first new form.

**Planted faults** (each in a copy, with `t_x080_ammx`, `t_ammx_ops`, `t_ammx_rand` in lock step): saturation and alpha 255 of PMULA; BFLYB's borrow; MINTERM's bypass, index and
wait; two in the shifter; LOADI to An, to no register, to E, to (Bn)+'s own Bn, D register write; STOREI's bank and register form; -(Bn); B as base: 17 of 18 found,
3 of them by one of the three programs only. The other one (LOADI to A7 in supervisor mode) has a test now, which finds it. `tb_ammx`: a missing borrow in BFLYW found.

**Unit.** yosys, both with distributed RAM: 3,093 LUTs, before 2,454 (+639). Vivado made about 1,710 of the old one, so 2,200 to 2,350 are expected (budget 2,500, limit 2,800).
The register files are `ap68080_lutram` now, no vendor primitive: 2 RAMB36 less for about 90 LUTs.

**Defects found**
- The lock step never compared the wide registers (their writes were to come on the commit port, `rnum` >= 32, and never did). `tb/lock_tap.sv` takes them from the write port now.
- `ref/test_x080.cpp` dumped no memory byte that a test sets to what was there before: such a test checked less on the core.
- `tb_useq`, `tb_backend` are not in T030's list: `tb_backend` failed from T030 to T020 (DBcc.L).

**Paths made longer:** issue: the jump condition has four terms more (`ixr`, `ixk`); the record's `ext1`, `opw`, `wy`, `ren`, `po` one more input (the number); the base's register
number `mn.bre` a selection; the uop's `d_v` one term; LOADI's An. decode: `am_ok`, LOADI's and STOREI's register field in S. AMMX unit: a and b to the DSP inputs one LUT; `lt` (new
register) from the operation and MINTERM's table, T+1; `lo` two terms more and a truth table instead of fixed logic; shifter about six levels (new). subt to `sel_q` is unchanged.

**For later tasks**
- T023: `t_ammx` (483), `t_ammx2` (422), `t_ammxirq` (301) stop at their first bus error in an AMMX access; everything in front of it passes.
- T021: a masked store reads eight bytes, merges and writes all eight. Another bus master's write in between would be lost, and it costs a load. Byte enables in the store buffer would remove both.
- T041: `sw/ammxtest` has eight new files; a real 68080 has not run them.
- MOVE16 (AMMX) `$0ED8` (section 8, 1): the lock step of `t_ammxi` stops there; with it replaced by `$F620` the whole program is in step.

**Not checked:** the clock and the LUTs; two pipes; bus errors inside the new instructions; a real 68080.

### Gate on the VM (main session, 2026-12-25)

`syn/gate_t032.sh` on 099dd2d: skel_137 WNS +0.053 at 7.315 ns, full_128 +0.231 at 7.815 ns with 13 filler blocks: **+1.23 ns at 8.815 ns in a full device** (T020 +1.44).
Core 23,191 LUTs (T020 22,515), 43.5 BRAM (45.5), 21 DSP; AMMX unit 2,452 LUTs (budget 2,500, limit 2,800). Log clean.
The script says WORSE for the core alone: 0.039 ns under its limit of 0.092, on `fetch/rp` to the queue's write enable, which T032 does not touch. Accepted.
The full device is fuller than before: 55,408 LUTs and 103.5 BRAM instead of 47,295 and 131.5, because each filler block holds a copy of the
AMMX unit: 1,905 to 2,484 LUTs (new instructions, and the register file in LUTs instead of 4 RAMB18).
Open: `t_ammx`, `t_ammx2`, `t_ammxirq` stop at their first bus error (T023).
