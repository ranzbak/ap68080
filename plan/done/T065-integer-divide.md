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

1. A divider without iteration, `rtl/ap68080_div.sv`: the divisor is normalised, a reciprocal from a table of 512 straight lines (one block RAM of 18 Kbit) gives two estimates of 16 bits,
   each followed by its exact remainder. Everything that is wide goes through DSP blocks, also the two shifts and the change of sign (a product with +-2^s), so nothing needs a
   multiplexer in LUTs. Expected: about 300 LUTs instead of 832. The bound of the estimate is proven over every divisor (`tools/divrom.py check`): one correction at most.
2. 12 clocks from start to done, the same for every operand, so RR can go on 4 clocks before the end like for a unit with a known `n`. A quotient that overflows then needs care: the address
   stage must forget that EX writes the register.
3. DIVx.L: the DIV uop writes Dq itself, the remainder comes as a late result, and not at all if Dr is Dq. One uop less.
4. Tests first: loops 25 to 31 in `t_overlap` (clocks of every form, with a reader as operand and as address); `tb_div`, the unit against the simulator's division; long divides
   with and without overflow in `tb_backend`, in front of every kind of reader and writer.

## Progress

(dated lines, only added to)

- 26 Dec: loops 25 to 31 of `t_overlap` fail on main (31f9f2e): 41 clocks for DIVx.W, 56 for DIVx.L. IMath there 408.0 clocks a round with one pipe, 385.0 with two; Dhrystone 944.5 and
  785.6, Whetstone 522,166 and 518,746.
- 26 Dec: `ap68080_div` passes `tb_div`; in the core IMath takes 223.0 and 200.0 clocks a round with DIV writing no register; now it writes Dq.
- 26 Dec: 214.0 and 191.0 clocks a round. Loops 25 to 31 are 61, 65, 69, 72, 77, 81, 85 clocks a round (one pipe). `tb_div` over all dividends of 17 bits by all divisors of 9 (an earlier,
  longer version of the bench): 136,955,584 divisions, 528,063 overflows, no difference.
- 26 Dec: planted faults, each in a copy of the tree: 15 in the divider (table, last interval, 2^32, the + 1, the correction, every part of ovf, sign, hold, estimate's top bits, -2^s), all
  caught by `tb_div`; 7 in the core (overflow not told to RR; wake a clock early, a clock late; the remainder written after an overflow; Dr = Dq; the wrong unit's result; the end told to RR
  twice), each with one and two pipes, all caught by `tb_backend`, `t_overlap` or `t_muldiv_div` in lock step.
- 26 Dec: commit 30c6644 holds half of `rtl/gen/ap68080_pd_rom.svh`: it was taken while `tools/ucode.py` wrote it (trap S2). c14495c has all of it, the same as on main.

## Result

RTL: 1163a2b, 30c6644 and c14495c (the table that 30c6644 has only half of). DIVx.W takes 15 clocks, DIVx.L 17, or 18 if the next instruction reads the remainder; 41 and 56 before.
Runs on the VM (`-p1`, `-p2`: PIPES=1, PIPES=2), after the merge of main:

| Command | Result |
|---|---|
| `tb/run_tests.sh`, p1 and p2 | ALL PASSED, both: 672 runs each; `t_fpmove_clk` WAITS for T068 as on main. The limits of the divide are loops 25 to 31 of `t_overlap` |
| `tb/run_rand.sh 1 1000 PIPES=2` | RAND PASS: 1000 seeds, 4,238,644 instructions |
| `SETS=/root/tools/data040 ONLY="--instruction DIVU.W ..." tb/vm_corpus.sh`, p1 and p2 | CORPUS PASS, both: 27 slices, 30,155 rounds (SAMPLE=300:24, not full); 19 PASS, 8 XFAIL (ODD_EXC, listed before) |
| `tb/run_lock.sh t_muldiv_div +irq=rand`, with +wait=rand and with +snoop=40, 3 seeds, p1 and p2 | LOCK PASS, 1,134,753 to 1,134,792 instructions each |
| `tb/run_unit.sh backend`, p1 and p2: 60 seeds, and 20 with +events=-1 | PASS |
| `tb/run_dualrand.sh 1 100` with UNITS=1 and p2; `1 60` two pipes against one | ALL IN STEP, 5,963,336 instructions; ALL SAME |
| `tb/run_unit.sh div`, `tools/divrom.py check`, `tb/build_decode.sh`, `tb/lint.sh` | PASS |
| `tb/run_unit.sh useq`, X080=1 and 0 | first FAIL, 36 mismatches: DIVx.L with Dr = Dq has no remainder now, the AP68040 writes one. The bench knows it (c. "differs"), then PASS; planted (the remainder not dropped): caught |

| Clocks | one pipe, before | after | two pipes, before | after |
|---|---|---|---|---|
| IMath, a round (limit 300) | 408.0 | 214.0 | 385.0 | 191.0 |
| Dhrystone, an iteration | 944.5 | 905.5 | 785.6 | 746.6 |
| Whetstone, a loop | 522,166 | 522,166 | 518,746 | 518,746 |

`syn/gate_t065.sh` on the VM, 26 Dec:

| Fit at 8.815 ns | WNS | LUTs | divider |
|---|---:|---:|---|
| two pipes, FUSE=1 | +0.394 ns (`fpsr` to `f_din`, 12 levels, as before) | 28,332 | 272 LUTs (limit 450), 203 FF, 1 RAMB18, 22 DSP |
| one pipe | +0.621 ns | 24,072 | 273 LUTs, the same |
| divider alone | +2.035 ns, 1 level | 167 | 22 DSP |

The gate's first run said FAIL for 15 messages in the one-pipe log. All are T061's late branch, which one pipe does not have; `syn/log_waivers_1pipe.txt` waives them for a log with
PIPES=1 only (`syn/test/check_log_test.sh`, planted: the list used for every log, caught). Both logs are clean with it. Not done: the netlist run of a core with this divider (with the next image).
