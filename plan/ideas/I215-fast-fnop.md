# I215 FNOP that does not wait when it has nothing to wait for

## Goal

FNOP passes in a clock when no exception of the FPU is enabled and none is pending; otherwise it waits for the FPU as today.

## Needs

T029

## Reads

- `doc/ARCHITECTURE.md` section 9 ("Beside other instructions"): `fr_nice` is the same question for a store
- 68040 manual, FNOP: it synchronises and takes pending exceptions; FSAVE sees it (NULL frame, `doc/ISA.md`)

## Files to create or change

not looked up yet (the path of FNOP through issue and the FPU interface)

## Tests to write first

- A loop of 25 register operations, each followed by FNOP: clocks for each pair (today 16)
- FNOP behind an operation that raises an enabled exception takes it at the same PC as today; FSAVE after FNOP

## Acceptance

not decided

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

- 25 December 2026: found with SysInfo 4.4's MFLOPS test (25 FMOVE/FADD/FSUB between registers, each with an FNOP). M, core 31305a3, one pipe:
  402.5 clocks a pass, 82.5 with each FNOP replaced by a MOVE.W #0,D1; AP68040 (queue12, two slots) 252 and 102.
  SysInfo counts 50 instructions a pass: 14.1 MFLOPS at 113.44 MHz, about 69 without the wait. A Vampire V4 shows 81.67.
- Real programs seldom contain FNOP: this is worth a benchmark figure, not speed (E).

## Result

