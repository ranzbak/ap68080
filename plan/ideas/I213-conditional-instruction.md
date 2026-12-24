# I213 Bcc.S over one instruction as a conditional instruction

## Goal

`bcc.s` over exactly one instruction never costs a wrong prediction: the instruction goes down the pipeline and is dropped at execute when the branch is taken. The 68080 does this too (68080 PRM, optimizing chapter; ApolloKnowledgeBase `core/best-practices/predicated-bcc-over-one-instruction.md`).

## Needs

T028 (before it the gain is half as large); see Result

## Reads

- `study/model/predicate.py`, `study/model/cond.py` (E14)
- `doc/ARCHITECTURE.md` sections 2, 3

## Files to create or change

- not decided (decoder: recognise the pair; execute: drop the write of the second; predictor: leave it alone)

## Tests to write first

- not decided. At least: every condition, taken and not taken, over an instruction that writes a register, only flags, or memory; the skipped instruction must not fault, not change flags and not touch memory; an interrupt between the two; a jump straight to the second instruction

## Acceptance

not decided

## If the gate fails

Leave it out: speed only, no program depends on it.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

Model only (E14, 4096-counter gshare, one pipe, 113.44 MHz, 1.00 = today's core single issue):

| | mpega | Ink C | Dhrystone |
|---|---:|---:|---:|
| Wrong conditional branches per 1000 instructions | 13.4 | 2.4 | 7.9 |
| of these over one instruction | 5.5 | 0.07 | 0 seen (1.6 are over 2-6 bytes that never ran in the trace) |
| Speed with T028, today -> conditional | 3.13 -> 3.30 | 2.03 -> 2.03 | 1.80 -> 1.80 |
| Speed as built in T012 -> conditional | 1.64 -> 1.68 | 1.81 -> 1.81 | 1.79 -> 1.79 |

Leaving stores out loses nothing in these programs, and a store is the difficult case. Not in the model: a clock lost for the dropped instruction, any new wait for the flags. LUTs and timing not estimated.
