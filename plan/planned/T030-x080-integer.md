# T030 68080 integer additions

## Goal

The rows of `doc/ISA.md` section 2 marked "build" for the integer unit: BANK prefix, E and B registers, the 64-bit forms, the extended branches and DBcc.L, and the others listed there.

## Needs

T019

## Reads

- `doc/ISA.md` sections 1, 2, 6
- `doc/ARCHITECTURE.md` section 8
- `~/work/amiga/ApolloKnowledgeBase/core/cpu-68080/prm/` (third-party notes: cite, do not copy) and the official manual named in `doc/ISA.md` section 0
- AP68040 `doc/AMMX.md` (what exists already)

## Files to create or change

- `tools/isa.py` (new rows), `rtl/ap68080_decode.sv`, `ap68080_issue.sv` (these instructions issue alone), `ap68080_rf.sv`, `ap68080_exec.sv`
- `tb/asm/t_x080_*.s`, one per row

## Tests to write first

- One program per row of the table, written from the manual page before the RTL; each must FAIL (illegal instruction) first
- With `X080=0` every one of these opcodes traps exactly as on the 68040: `tb/asm/t_x080_off.s`

## Acceptance

```
tb/build_decode.sh                                  # DECODE PASS with the new rows
tb/run_tests.sh t_x080_* t_x080 t_bccsx t_m16u      # the last three: what the AP68040 has already
DEFS="+define+X080=0" tb/run_tests.sh t_x080_off
```

## If the gate fails

A manual page that leaves a result undefined (flags, upper halves): do not guess. Mark the row "trap" in `doc/ISA.md` and list it in Result for Paul.

## What must not get lost (Paul, 2026-12-24)

Today's AP68040 already runs 68080 programs. Everything it has beyond a 68040 must work here at least as well; its tests are imported:

| Instructions | Test |
|---|---|
| AMMX subset (`doc/ISA.md` 3.2, "have") | `t_ammx`, `t_ammx2`, `t_ammxi`, `t_ammxirq`, `sw/ammxtest` |
| MACL with ACC0/ACC1, DBcc.L, ADDIW.L, CMPIW.L, EXTUB.L, EXTUW.L | `t_x080`, `t_ammxi` |
| Bcc.S+, BRA.S+, BSR.S+ | `t_bccsx` |
| MOVE16 at any address and (Ay)+,(Ax)+ | `t_m16u`, `t_ammxi` |
| SR and ACC access in user mode, SR bit 11 | `t_ammxi` |

From the 68060 only FINT and FINTRZ are used by such programs (built with `-m68060`); today they trap to 68040.library, here
they become hardware (T036). A 68040 has all other user-mode instructions those programs use.

Before building the rows marked "build": count (static, nothing executed) which of them the current programs in
github.com/ApolloTeam-dev/ApolloSoftware use (DOpusUltimate, iGame 68080 build, RiVA 0.63, ApolloMon, processor.resource), as the survey of
2026-12-23 did for AMMX. Rows in use come first; this also shows whether they use core 12900 forms that `doc/ISA.md` leaves as traps.

## Notes from other tasks

From T014:
- All "have" rows of ISA.md section 3 decode, with `X080`=0 as on the 68040: the list at the top of `tb/unit/tb_useq.sv`; new rows get a line there. `t_bccsx` runs to its end, `t_x080` stops at the first MACL: OP_MUL with `cond[2]` needs the accumulators (`u.target` has the extension word), and MOVEC from ACC0/ACC1 reads 0 until then.

From T017 (corpus with X080=1 against the model, 2026-12-25):
- Defect: DBcc.L (odd displacement) compares and writes only 16 bits of its counter (`ap68080_exec.sv`): it miscounts silently. Today's AP68040 has it right. `t_dbccl.s` is red until this
  is fixed (1,614 differing DBcc rounds). It is the first thing to do here.
- 13 of the 47 X080=1 slices do not have the model's mismatch count: 8 are DBcc.W with odd displacements, 5 are ILLEGAL (instructions not built yet).

## Plan

(2026-12-25)
1. DBcc.L with a 32-bit counter. 2. What the AP68040 has: MACL and the accumulators; the rest runs already. 3. The static count. 4. The "build" rows.
- **Rows** in `tools/isa.py` with a mark `x080` (1: the AP68040 has it too, 2: new); both tables and the list of words to refuse with `X080=0` are made from it.
- **BANK** is swallowed in stage Q of the decoder and becomes a part of the instruction behind it (PC, length).
- **E and B registers**: no port to the wide file. The instruction runs its ordinary routine on two temporaries; short routines load them before and write
  them back behind it (`doc/ARCHITECTURE.md` section 8). B0-B7 live in the unused lower halves of D0-D7's entries in the wide file.
- **MOVEX, MOVEH, PERM**: one byte selector (`OP_PERM`) in the shift unit, with the flags of a MOVE. MOVE2, CLR8, CLR16: microcode.
- **Tests**: the model's unit tests (`ref/test_x080.cpp`, values from the manual) printed and made into one program per row; a random program in lock step
  that stores the wide registers, because the commit port does not show them.

## Progress

(dated lines, only added to)

- 2026-12-25: DBcc.L, `t_dbccl` green. MACL, MSAC, MASAC, MSSAC, MOVEC Rn,ACC: `t_x080` passes to test 246; 247 and 248 are bus errors in MOVE16 (T023).
- 2026-12-25: the "build" rows, their programs, the random program; the first runs found the lost write back (Result).

## Result

(test command, result, commit hash)
