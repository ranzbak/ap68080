# T033 Reference model: 68080 groups

## Goal

The model knows the 68080 additions, written from the manual by an agent that has not read the RTL of those instructions.

## Needs

T013

## Reads

- `doc/ISA.md` sections 1, 2, 6
- `doc/VERIFICATION.md` section 3
- the manual pages named in `doc/ISA.md`. **Do not read `rtl/ap68080_ammx.sv`, `rtl/ap68080_exec.sv` or the tests of T030/T032.**

## Files to create or change

- `ref/ap68080_ref.cpp` (groups: bank and registers; 64-bit integer; AMMX; FPU additions)
- `ref/test_x080.cpp`: the examples that the manual pages give, as unit tests

## Tests to write first

- `ref/test_x080.cpp` first, from the manual's own examples

## Acceptance

```
make -C ref test                 # all unit tests pass
tb/run_lock.sh t_x080_* ; tb/run_lock.sh t_ammx*     # every difference is listed in Result with the manual's sentence; each is resolved as "RTL wrong", "model wrong" or "manual unclear"
```

## If the gate fails

"Manual unclear" cases go to Paul as a list; the instruction stays as the RTL has it if it matches the AP68040 build that already runs real AMMX programs.

## Notes from other tasks

From T013:
- The model has only PADDB on the low halves of the data registers from the 68080 part.

## Plan

1. `ref/test_x080.cpp` first: one step on a small memory, the whole programmer's model and the whole memory compared, so an unwanted
   side effect (flags, another register, a byte too many) fails too. Values from the manual pages; where a page has no example,
   an ordinary value and the edge worked out from its text. Then the lists of what must trap, with `X080` 1 and 0.
2. `Ref::Wide` (upper halves of D0-D7, E0-E23, B0-B7, ACC0/1) in `ref/ap68080_ref.h`; one numbering for the operand code, so that
   BANK only changes register numbers. Groups in `ref/ap68080_ref.cpp`: AMMX, BANK, B registers, `$0E00` moves, MAC, branches,
   MOVE16, SR/MOVEC/PCR; in `ref/ref_fpu.cpp`: FMOVE.D Dn, FMOVERZ, FDBcc.L. All behind `Config::x080`.
3. Planted faults in copies of the model: every one must be caught by the unit tests.
4. The programs of the AP68040 on the model (`ref/run_ref.sh`), only now compared with it. Differences sorted.
5. `tb/lockstep.cpp`: the wide registers, tried with the model against itself; proposal for the commit port.

## Progress

- 2026-12-25: documents read (PRM pages, decoder sheets, the PDF of 2024, developer's notes), plan written. No file of `rtl/` opened.
  Seen of the RTL side: the operand sets of the first rows of `tools/isa.py`, by accident; not used.
- 2026-12-25: `ref/test_x080.cpp` written first: 857 of 1,489 tests fail on the model of T013 (the rest are words that trap
  before and after). With the groups in place 7 failed, all seven errors of the tests (checked one by one against the pages).
- 2026-12-25: planted faults: 19 of 159 missed. 4 change nothing that can be seen, 15 were holes in the tests: filled.
- 2026-12-25: programs of the AP68040 run, `rtl/` still not read. One error of the model (MAC refused `([...])`), corrected.
- 2026-12-25: lock step extended; the first numbers for B0-B7 (24 to 31) are temporaries of the core: 64 to 71 now.

## Result

| Command | Result |
|---|---|
| `make -C ref test` | PASS: 1515 tests, 0 failed |
| planted faults, in a copy (174: one changed expression in the model each) | 170 caught, 4 without any effect |
| `ref/run_ref.sh all` | REF PASS: 86 passed (the 82 of T013, the two of T015, `t_ammx2+x080`, `t_bccsx+x080`), 6 empty, 5 stop at a known difference, 0 failed |
| `python3 ref/check_decode.py` | DECODE PASS |
| model of T013 against this one, `x080` off: every operation word in 60 random contexts | the same after 3.9 million instructions |
| the same instructions with `x080` on against off, one step each, 14 contexts | differences only for the words of ISA.md section 3, and where SR bit 11 can be written (MOVE and EORI to SR, STOP) |
| the 82 programs of a 68040 with `x080` on | 81 pass; `t_fpu` 78 wants a double in Dn to trap |
| `tb/run_lock.sh` (the RTL, after the merge of T015): `t_skel`, `t_btb`, `t_s1fwd`, `t_sbcnt`, `t_ea`, `t_ea_line` | LOCK PASS each |
| `tb/run_lock.sh t_ammx2 +self`, `t_bccsx +self`; with `+corrupt=wide` | LOCK PASS; LOCK FAIL at the commit that was spoiled |

**The AP68040's programs against the model.** Every value agrees: all data files of `sw/ammxtest`, 95 MOVE16 sequences with
interrupts, the interrupt and bus error cases of `t_ammxirq`. Exceptions stopped five programs at the first word that one side
has and the other has not. To see behind it, copies outside the repository were run with that word replaced or skipped:

| Program, first stop | Kind | Reason | Copy |
|---|---|---|---|
| t_ammxi, MAC cases 61, 62 of five files | **model wrong** | `address-modes.md`: `<nea>` is identical to `<ea>`; corrected | - |
| t_ammx 411 to 474, t_ammxi TRAPOP, TRAPBN | program: subset | LOADI, STOREI, PMULA, BFLYB, MINTERM, LSLQ, LSRQ, B registers as a base must trap there; ISA.md 3.2 builds them | t_ammx passes; TRAPBN: 22 cases seen, then its stores through B0 = 0 destroy the vectors |
| t_ammxi MOVE16, UNDEF 1-32, t_ammxirq 314, t_m16u 5, t_x080 191-246 | program: outside ISA.md | MOVE16 (AMMX) `$0ED8` | t_m16u, t_ammxirq, t_x080 pass with `$F620` in its place |
| t_x080 46 | AP68040 differs | MOVEC in user mode: `movec.md`, ISA.md C10: allowed | as above |
| t_x080 52, 53, t_ammxi TRAPMAC 2-5, 10 | AP68040 differs | MAC with E registers (`mac.md`: A and B extend) and with An | as above |
| t_x080 first stop | **manual unclear** | MASAC with one accumulator; the AP68040 adds once, the model refuses | passes with MAAC in its place |

**Of the RTL** the lock step has compared one 68080 instruction, the PADDB of `t_skel`, on the low halves: the core runs no
other yet (T030, T032).

**Not checked:** a real 68080 (every "manual unclear" case of ISA.md section 8); the cputest corpus was not run again
(replaced by the comparison with the model of T013); TRAPBN cases 23 on; memory as V registers and all of ISA.md 7.

Commits: 6e81a89, 34f4906 and the ones after them on branch `t033`.
