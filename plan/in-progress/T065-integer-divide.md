# T065 Divide in 18 clocks

## Goal

DIVU and DIVS, word and long, in at most 18 clocks from start to the next instruction (the 68080: up to 18). Today 36 + 5 for every size.

## Needs

T042

## Reads

- `doc/ARCHITECTURE.md` section 3, the divide row; `rtl/ap68040_muldiv.sv`
- `study/README.md` E15: IMath has five long divides in 105 instructions, about half of its clocks

## Files to create or change

- `rtl/ap68040_muldiv.sv` or a new `rtl/ap68080_div.sv`; `rtl/ap68080_units.sv`
- `doc/ARCHITECTURE.md` section 3

## Tests to write first

- Every quotient size, sign, overflow, divide by zero, 64/32 and the remainder registers against the reference model, random operands and corner values; the corpus sets of DIV; an interrupt during a divide
- The clocks of each form, as a limit in the test

## Acceptance

```
tb/run_tests.sh                             # and the DIV sets of the corpus
tb/tools/aibb.py run <dir> <sim> IMath      # at most 300 clocks a round with one pipe (408 before)
```
VM gate as for every task: margin not below +1.0 ns; at most 500 LUTs more. Two or three bits a clock, skipping leading zeros, or a reciprocal on DSP blocks: the implementer chooses; free DSP blocks are plenty, LUTs are not.

## If the gate fails

Word divides first (16 bits of quotient, half the steps); two bits a clock with a clock in between.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
