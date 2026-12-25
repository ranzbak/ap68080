# T064 The V4 yardstick

## Goal

A table of clocks for each round of the same test on this core and on a real Vampire V4, for enough tests that tuning for one benchmark shows.

## Needs

nothing. Can run at any time, beside other tasks.

## Reads

- `study/README.md` E15: what is measured so far, how the V4's clocks are worked out from a screenshot
- `tb/tools/aibb.py`, `tb/tools/sysinfo.py`
- ApolloKnowledgeBase `core/cpu-68080/performance-counters.md` (clock counter CCC and the instructions issued in each pipe)

## Files to create or change

- `study/README.md` E15: one row for each test
- `sw/v4count/`: a small AmigaOS program for the owner of a V4: loops of our own (below), clocks from CCC, instructions of each pipe from IEP1 to IEP3, printed as text
- `tb/tools/aibb.py`: Sort (too long for the default timeout), EmuTest

## Tests to write first

- The loops of `sw/v4count` run in the bench too and give the same results as on the host: pairs of moves and adds, EXG, BSR/RTS, taken branches, MULS.L, DIVS.W and DIVS.L, FMOVE/FADD/FMUL/FDIV with and without dependence, FNOP, FP load and store, a copy loop

## Acceptance

Every test of E15 has a value for this core; the V4 column is filled for every test Paul has a result of. A test without a V4 value has no gate in T070. The program runs on today's core on the board first (it must refuse politely without the counters).

## If the gate fails

No V4 owner: the screenshots Paul has (SysInfo, AIBB) are the yardstick, and the program stays unused.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
