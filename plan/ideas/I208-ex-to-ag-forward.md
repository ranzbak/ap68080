# I208 Forward an ALU result into the address stage

## Goal

Shorten the 4-clock wait when a result is used as an address.

## Needs

see Result

## Reads

- `doc/ARCHITECTURE.md` section 3
- `study/results/validation.txt`

## Files to create or change

- not decided

## Tests to write first

- not decided

## Acceptance

not decided

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

The wait is one of the three largest losses (6.7 % of the model's clocks on Dhrystone, 16 % on Ink AMMX). Forwarding from EX to AG puts the ALU and the address adder in one clock: not at 8.815 ns. A cheaper form: forward only moves and LEA results, which are known one stage earlier. Not modelled.
