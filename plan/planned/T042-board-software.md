# T042 On the board: the software list and the speed gate

## Goal

The programs of `doc/VERIFICATION.md` section 7 run, and the measured speed is compared with the model before the second pipe is built.

## Needs

T041, T030, T032, T036 (FINT and FINTRZ: programs built for a 68060 use them)

## Reads

- `doc/VERIFICATION.md` section 7
- `doc/FEASIBILITY.md` section 6 (stop condition 4)
- `doc/BUDGET.md` section 5
- project notes `cputest-board`, `ammx-in-the-wild`

## Files to create or change

- `doc/BUDGET.md` section 5: a column "measured on the board"

## Tests to write first

- none

## Acceptance

Recorded in Result: `sw/ammxtest` log (all pass); cputest on the board; xSysInfo (Dhrystone, MIPS, MFLOPS) against today's image on the same board; AIBB; Ink in C and AMMX (fps); MP3 playback with mpega.library; `fpacc` of T027 on the board, same table as in simulation; the backlog's demos; HRTmon freeze and single step.
Gate: xSysInfo Dhrystone >= 1.4x today's shipping image at 113.44 MHz (>= 1.2x at 94.53 MHz).

## If the gate fails

Below the gate: stop condition 4. Take a trace of the slow program in simulation and compare the loss table with `study/results/validation.txt` before changing anything.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
