# T069 More pairs for the second pipe

## Goal

Close what is left between this core with two pipes and the V4's instructions per clock.

## Needs

T062 passed (two pipes ship), T065, T066

## Reads

- `doc/ARCHITECTURE.md` sections 4 and 5; ApolloKnowledgeBase `core/cpu-68080/superscalar-issue.md`, `prm/instruction-fusing.md`, `decoder/` (what may go in the second pipe)
- `study/README.md` E15; `plan/ideas/I206`, `I213`

## Files to create or change

- `rtl/ap68080_issue.sv`, `rtl/ap68080_exec.sv`; `doc/ARCHITECTURE.md` section 4

## Tests to write first

- Counters in the bench: for each clock with one instruction, which rule kept the second out. The list, sorted by clocks lost, over all tests of E15 decides the order of the work
- For each rule that is relaxed: the differential run of T060 (`PIPES=1` against `PIPES=2`) with pairs and near-pairs of that kind

## Acceptance

The clocks of T070 with no test of E15 and none of Dhrystone, Whetstone, mpega and Ink slower. Each relaxed rule is measured alone; one that brings less than 1 % on every test is taken out again. VM gate as for every task.

## If the gate fails

Keep the rules that fit the clock; T070 reports the rest.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
