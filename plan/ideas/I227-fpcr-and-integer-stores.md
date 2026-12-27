# I227 FMOVE to and from FPCR, and FMOVE.L FPn,<ea>, without holding the CPU

## Goal

FMOVE.L Dn,FPCR and back in 1 or 2 clocks instead of 17 and 19, FMOVE.B, .W, .L FPn,<ea> in a few instead of 26. The 68080 needs 1 and 2.

## Needs

nothing

## Reads

- `plan/in-progress/T066-one-step-exg.md` (or `done/`), part B; `plan/done/T068-fpu-moves.md` (the short way of FMOVE.S and .D to memory); `rtl/ap68080_fpif.sv`

## Files to create or change

- `rtl/ap68080_fpif.sv`, `rtl/ap68080_fpu.sv`, `rtl/ap68080_iuop.sv`

## Tests to write first

- `t_fpstore` for the integer formats: every rounding mode, the largest and smallest number that fits, one more, NaN, infinity; FPCR changed between two operations that are still under way; `t_overlap` clocks

## Acceptance

not decided. Whetstone (374,146 clocks a pass) up to 14 % faster: 2,100 moves of FPCR and 700 FMOVE.L; CplxTest 9 %, TranTest 8 %

## If the gate fails

n/a

## Plan

Not worked out. Writing FPCR: the rounding mode and precision go with each operation at its issue instead of waiting until the FPU is empty; a changed exception enable may keep the old way. FMOVE.L out: the rounding of FINT and a shift, as a
pipeline operation with its result for the integer side (T068 did that for a store, not for Dn). FMOVEM comes last: 4 %.

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
