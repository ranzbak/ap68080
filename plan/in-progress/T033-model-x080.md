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

## Result

(test command, result, commit hash)
