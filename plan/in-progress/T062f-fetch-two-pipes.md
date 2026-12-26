# T062f The fetch unit for two pipes

Part of T062, done before the second pipe itself (T060) is there. Only `rtl/ap68080_fetch.sv` and its bench change.

## Plan

1. T062 item 1: write enable of the window queue from `r_v`.
2. T062 item 2: a second copy of the read pointer.
3. If the loop is still long: a form that is shorter without costing a clock. Item 3 of T062 (queue written a clock later) only if that is not enough.
4. `tb_fetch` with two pipes: bus errors, which it did not have, and a counter for each case that only slot 1 has. Each with a planted fault.
5. One pipe the same clock for clock: whole trace of the bench, old RTL against new.
6. `syn/gate_t062f.sh`.

## Progress

- 2026-12-26: item 1 confirmed by reading. `r_v` without `q_we` means `!q_ne && pop`: the queue is empty, `q_w` does not move, so the row written is not
  valid and is written again before it is. The queue is never full with `r_v` and without `q_we` (full implies `q_ne`).
- 2026-12-26: item 2. `rp` selects 80 bits of words by 8:1 multiplexers in slot 0 (160 LUT inputs on each of its lower bits) besides the lengths (about 36). The
  copy `rp_w` takes the words, `rp` keeps the loop. Copies for rows a and b would have to double the whole cone from `rp` to `a_free`; what is left there is the
  fan-out of the last LUT, which the tools copy themselves.
- 2026-12-26: the loop itself, two pipes only. Slot 0's length, slot 1's length, the sum and the compare with `stop` came one after the other. Now the end of the group is
  worked out for all eight values of `rp` at once and `rp` picks last. Model of the cone from row a, row b and `rp` to `a_free` and the queue (yosys `abc -lut 6`): 9 levels and 87 LUTs
  before, 7 levels and 214 LUTs after. No clock is lost; one pipe does not have it.
- 2026-12-26: bus errors in the bench found a fault that was there before, with one pipe too: the length of an instruction was worked out at line fill from the word behind it even if that
  word had come with a bus error. If the word was good when its block was read again (the error of the first reading came only once), the instruction had a wrong length:
  `pc 00014cde (30bb): 4 words, should be 2`. Now such a word counts as not known, and D1 finds the length when it has it. The compare for "last word of the line" moved from
  the predecoder's output to its input register with it.
- 2026-12-26: `tb_fetch` with two pipes counts the cases that only slot 1 has (15, printed at the end) and fails if one never came. New besides: bus errors (every fourth
  seed), instructions that stay in EX for up to 90 clocks, `known`, `way` and `target` against the entries of the branch cache.
- 2026-12-26: the last part of a long instruction came with another instruction in slot 1, against `doc/INTERFACES.md` ("alone in slot 0"). Now it is alone. Two pipes only.
- 2026-12-26: whole trace of the bench, `+noerr`, RTL of `main` against 50b38ed: the same for one pipe (490,249 lines) and for two (429,785 lines): the loop's new form changes nothing.
- 2026-12-26: `IC_KB=8` fails the bench's check of `st_hit`: the table of lines that have left the tags holds six address bits and needs 16 KB or more, as the
  RTL says since T021. The small build of the bench is `IC_KB=16 BTC_N=64` from now on.
