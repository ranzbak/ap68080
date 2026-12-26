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
- 2026-12-26: planted faults, each in a copy, `PIPES=2 +seeds=26`. Without a plant the bench passes. Four ran on b226b3c (slot 1 behind a taken branch, over the edge, of 5 words, beside a first part), the others on earlier states of the bench; one did not run. The first form of the bench missed three: 7 (nothing stayed in EX long
  enough), 11 (nothing looked at `known`), and 10 only by its side effect on returns. All are caught now:

  | Planted fault | Caught |
  |---|---|
  | slot 1 behind a branch predicted taken in slot 0 | seed 1 clock 2787: instruction 298: pc 00015d56, should be 00015d46 |
  | refused slot 1: fetch goes on at slot 0 | seed 1 clock 3747: instruction 573: pc 00014004, should be 0001400a |
  | refused slot 1: slot 0 lost | seed 1 clock 3749: instruction 572: pc 0001400a, should be 00014004 |
  | refused slot 1 given out | seed 1 clock 3736: word at 00014010 is 319a, memory has 4c1d |
  | slot 1 over the block's edge, the next block not there | seed 1 clock 783: word at 00010850 is 9ca7, memory has d651 |
  | pc of a slot 1 in the next block | seed 1 clock 716: word at 000107f4 is 94c0, memory has f63d |
  | 7: bus error: slot 0 given out does not count as something in front | seed 6 clock 19544: bus error for 00020650, the next instruction is 0002064c, 1 wait in front |
  | bus error: nothing given out counts | seed 2 clock 4624: bus error for 00014a90, the next instruction is 00014a8e |
  | refused prediction: the wrong entry removed (set; way) | seed 2 clock 14110: nothing executed for 4000 clocks (both) |
  | slot 1 ends in the next block with a taken branch, row not used up | seed 1 clock 2932: pc 00010872, should be 00010048 |
  | 10: target of a branch over the edge | too many branches with another entry in the branch cache than D1 said |
  | 11: `known` of a branch over the edge | seed 1 clock 2734: taken, but not known |
  | `known` of slot 1 from its first word | seed 1 clock 2734: taken, but not known |
  | `way` of slot 1 | too many branches with another entry in the branch cache than D1 said |
  | pointer moves over a slot 1 of 5 words | seed 1 clock 2245: pc 0001566a, should be 00015660 |
  | queue written only when a row is free | seed 1 clock 727: pc 00010820, should be 00010830 |
  | the copy of `rp` does not move | seed 1 clock 665: word at 000107ea is 385a, memory has 3593 |
  | `fe_pc` is the block, not the instruction | seed 2 clock 8980: bus error for 00014aa0, the next instruction is 00014a9c |
  | length from a word with a bus error (what `main` does) | seed 10 clock 98097: pc 00018a6c (48f0): 3 words, should be 7 |
  | bus error reported at the first reading | seed 6 clock 10241: bus error at 00020370, the instruction at 0002033c has 3 words |
  | bad word in front of the branch target reported | seed 2 clock 12246: bus error at 00010040, the instruction at 0001004c has 1 words |
  | slot 1 beside the first part of a long instruction | seed 1 clock 2237: not an instruction for slot 1 |
  | slot 1 beside its last part | **not run**: no free slot after the VM had ended. The RTL before b226b3c did this 1,517 times in 26 seeds; the bench fails on the first |
  | slot 1 of unknown length given out | seed 1 clock 724: slot length (run before the last commit) |

## Result

Commits 50b38ed, b9fe069 and b226b3c on branch `t062f`; the main session runs the gate for b226b3c.

```
tb/run_unit.sh fetch PIPES=1 +seeds=200                     PASS (VM, as 2 x 100)
tb/run_unit.sh fetch PIPES=2 +seeds=200                     PASS (VM, as 2 x 100)
the same with IC_KB=16 BTC_N=64                             PASS, PASS
the same with IC_KB=8 BTC_N=64                              FAIL, with the RTL of main too: IC_KB=8 is not supported since T021
one pipe, whole trace, +seeds=40 +noerr, main against now   the same: 830,154 lines
tb/run_unit.sh snoop; snoop PIPES=2; fill                   PASS, PASS, PASS
tb/run_tests.sh (one pipe)                                  ALL PASSED: 652 runs, and 4 of t_fpmove_clk that wait for T068
tb/lint.sh                                                  LINT PASS
```

The directed set ran one commit before the last, which changes nothing with one pipe.

What the two-pipe cases came to in 26 seeds (88,698 pairs): 4,476 over the block's edge, 20,345 with slot 1 in the next block, 12,510 with a taken slot 1 (557 of them over
the edge), 102 refused in slot 1 (21 under a stall, 9 beside a branch that only D2 knows), 2,177 branches and returns in slot 1 that only D2 knows, 202 bus
errors for the instruction behind one that went out alone.

**Timing: not measured.** `syn/gate_t062f.sh` fits before, items 1 and 2 only, and now.
**Paths made longer:** with two pipes the lengths in rows a and b have more loads (the end of the group for eight places). `k0`, `k1` (is the next word known) come from registers now; `fill_bad` goes to one of them.

Not checked: two pipes inside a core (T060); that D2 takes slot 0 and leaves slot 1, which the port does not have; the planted fault marked above.

For T060: `syn/gate_t062f/*.patch` fit `ap68080_fetch.sv` of b226b3c only. The end of a group is written twice now, in `g_slot` (what goes out) and in the table `pe` (how far the pointer moves): a new
condition for slot 1 must go into both, or instructions are lost or come twice. `tb_fetch` finds that in the first seed.

**Gate on the VM** (26 December, `syn/gate_t062f.sh`, b226b3c): PASS, both logs clean. WNS at 8.815 ns: one pipe +1.522 (before +1.355); two pipes +0.468 (before +0.322,
items 1 and 2 only +0.202); two pipes at 85 % density +0.886 (before +0.086). LUTs 3,238 (before 3,184) and 3,844 (before 3,677).
