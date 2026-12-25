# I214 FMOVE FPn,<ea> and FMOVEM to memory without holding the CPU

## Goal

A store of a single or double in 2 or 3 clocks instead of 17 and 21, FMOVEM of two registers out and in within 36 instead of 53: the limits of `t_fpmove_clk`.

## Needs

T029

## Reads

- `doc/ARCHITECTURE.md` section 9 ("Beside other instructions") and section 3 (a store of an AMMX register: `wst`)

## Files to create or change

- `rtl/ap68080_fpu.sv` (a third read port), `rtl/ap68080_units.sv`, `rtl/ap68080_agen.sv`, `rtl/ap68080_issue.sv`

## Tests to write first

- `t_fpmove_clk`; `t_overlap` loops 18 and 19 get lower limits; `t_fpu_dep` has the readers already (3, 4, 6, 16)
- Planted: the register read a clock too early; the way of the next store taken for one that is issued again

## Acceptance

not decided. Whetstone (`whet_2`) from 1.49 to about 1.8 times today's core (E: 10,810 stores in 1,116,526 clocks, 19 clocks each)

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

Worked out during T029, not tried:

- *Data.* DISP and GET become uops without a unit, as the AMMX stores (`wst`): the register is read beside the pipeline and joins in EX. A double or extended needs no rounding (53 bits inside),
  a single needs an adder of 24 bits and sets INEX2.
- *When.* The register file is written 9 clocks after the operation's EX. RR must hold the CHK until then (a registered busy bit for each register, beside `fv`), then `fr_nice` of the
  register says in EX that nothing can go wrong. If not: replay, and the store blocks as today.
- *Two ways for one instruction.* DISP, GET and END must take the way their CHK took, also when they are issued again after the CHK of the next store has passed RR.
  So the bit needs a copy of what has committed, set with `go`, that a kill restores (as `ccr_arch`).
- *Status.* The store clears the exception byte of FPSR and writes FPIAR in its turn: as an operation of its own in the FPU's pipeline that writes no register and no condition codes.
- *FMOVEM.* `fpif` counts through the list as MVR leaves EX. For stores that may be issued again the register number has to come with the uop.
