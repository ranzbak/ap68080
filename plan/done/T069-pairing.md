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

First part (branch `t069`): the rules that change neither the number of addresses per clock nor what slot 1 may read. "Main's" numbers are those of T062's end (165d7b3).

**1. Measure.** `+pairlog` (simulation only) prints every record that leaves the queue and what RR does in every clock; `tb/tools/pairs.py` sorts by rule and by form, and pairs the same
stream again without a rule: the most that rule can bring. `+pairs` counts from reset on, so T062's table of xSysInfo was mostly its start; the numbers here are of the measured passes only.
xSysInfo's loop, 20 passes, 11,613 clocks: 70.8 % groups of one, 10.7 % of two, 8.5 % wait for a result as an address, 5.9 % nothing in the queue, 3.4 % wait for a late result.

| Records of xSysInfo that left alone | |
|---|---|
| both need the address stage | 1,887: `MOVE.B (An)+,Dn`, `MOVE.B Dn,(An)+` 729; `MOVE.L An,An`, `MOVE.B (An)+,Dn` 482 |
| a store in slot 0 | 1,396: `MOVE.B Dn,(An)+`, `Bcc` 713 |
| a register slot 0 writes | 1,342 |
| a branch predicted taken in slot 0 | 1,037: `Bcc`, `MOVE.B` 709 |
| slot 0 goes alone | 1,030: MOVE from memory to memory 206, JSR, PEA, MOVEM |
| the next one only goes in slot 0, or alone; not there; not in lane 1 | 202, 162; 131; 100 |

A branch predicted **not** taken is no loss: it may be in slot 0 since T060. At most, in % of the clocks:

| Without the rule | xSysInfo | dhry.c | AIBB Dhrystone | Sieve | Matrix | others |
|---|---|---|---|---|---|---|
| `st`: store in slot 0 | 6.6 | 0.8 | 1.5 | 2.4 | 1.0 | IMath 0.3, FMatrix 0.4 |
| `ma`: MOVEA.L Rn,An beside an address | 4.5 | | 0.5 | | | |
| `lu`: last uop of MOVE mem,mem and PEA in slot 0 | 0.9 | 5.0 | 9.3 | | | |
| NEG, NOT, NEGX | | | | | | SPEED 5 |
| branch predicted taken in slot 0 | 6.3, but 0.2 beside `st` and `ma` | 0.5 | 0.8 | 0.8 | | SPEED 1.4, Whetstone 0.5 |
| MOVEQ's constant into slot 1 | 0.7 | | | | 1.0 | |
| two addresses / a register of slot 0 (another machine) | | | | - / 11.0 | 6.7 / 7.8 | |

**2. Why the rules exist**: `doc/ARCHITECTURE.md` section 4, "Why the rules are there".

**3. Order**: `PAIR_ST`, `PAIR_MA`, `PAIR_LU`, `PAIR_UN`, each a parameter of the core that only `PIPES=2` looks at. Not: a taken branch in slot 0, MOVEQ, more than one address.

**4. Tests**: `tb/asm/t_pairst.s` (new; what is in it: its header), two stores more as `t_fuse.s`'s flag setters, `tools/dualrand/gen.py`'s pair_op; planted faults for each.

## Progress

- 2026-12-26: measured (Plan). Each rule alone and all of them, clocks per pass, `PIPES=2 FUSE=1`, no wait states (`+wait=0`):

| | one pipe | rules off | ST | MA | LU | UN | all |
|---|---|---|---|---|---|---|---|
| xSysInfo | 616.3 | 580.6 | 565.4 (-2.6 %) | 560.6 (-3.4 %) | 575.6 (-0.9 %) | 580.6 | **540.4 (-6.9 %)** |
| dhry.c (vbcc) | 944.5 | 785.6 | 779.6 (-0.8 %) | 785.6 | 749.6 (-4.6 %) | 785.6 | 743.6 (-5.4 %) |
| SysInfo SPEED | 1,011.4 | 716.3 | 716.3 | 716.3 | 716.3 | 671.3 (-6.3 %) | 671.3 (-6.3 %) |
| Whetstone | 522,166 | 518,745.5 | 0 | 0 | 515,049.5 (-0.7 %) | 0 | 515,049.5 (-0.7 %) |
| AIBB Dhrystone | 611.4 | 536.4 | 529.4 (-1.3 %) | 535.4 (-0.2 %) | 495.4 (-7.6 %) | 536.4 | 487.4 (-9.1 %) |
| AIBB Sieve | 378,134.5 | 337,475 | 329,284 (-2.4 %) | 0 | 0 | 0 | 329,284 (-2.4 %) |
| AIBB Matrix | 294,971.5 | 255,415 | 253,015 (-0.9 %) | 0 | 0 | 0 | 253,015 (-0.9 %) |
| AIBB CplxTest | 13,289.9 | 13,185.2 | 0 | 13,178 (-0.1 %) | 12,154.1 (-7.8 %) | 0 | 12,147.1 (-7.9 %) |
| AIBB FMatrix | 531,230 | 500,473.5 | 498,846.5 (-0.3 %) | 0 | 0 | 0 | 498,846.5 (-0.3 %) |
| AIBB IMath | 408 | 385 | 384 (-0.3 %) | 0 | 0 | 0 | 384 (-0.3 %) |
| MFLOPS, Savage, FMath, TranTest | 402.4, 2,057.4, 1,314, 13,731 | 401.4, 2,048.4, 1,313, 13,645 | 0 | 0 | 0 | 0 | 0 |

  Each brings 1 % somewhere, none makes a test slower. Not measured: AIBB Sort (11 million clocks a round), mpega and Ink (only traces of them exist).
- 2026-12-26: MOVEA.L in slot 1 beside an address was in the first version: dhry.c 0.6 % slower (the group behind waits for the bank). Now only in slot 0, and xSysInfo gains more, too.
- 2026-12-26: `tb/asm/t_pairst.s`, two stores as flag setters in `t_fuse.s`, `pair_op` in `tools/dualrand/gen.py`, MOVEA.L Rn,An in `backend_model.py`. Faults planted in copies; "caught" is without
  the messages of `ap68080_agen.sv`'s own checks unless it says so:

| Planted | t_pairst | t_pair, t_fuse | dualrand, 12 seeds |
|---|---|---|---|
| a store of slot 0 into code does not cut | 101 | - , message | |
| slot 0's access error: slot 1's PC; slot 1 commits; a cut goes on behind slot 1 | 1; 1; 2 | 1; 1; 2 | |
| slot 1 leaves with the first uop of the first instruction | message | message | 12 (message) |
| MOVEA's value into the source's bank; its bank not marked | 301; 41 | - | 9; 9 (tb_backend: 42 errors for the first) |
| MOVEA.L An,Am takes Dn | 17 | - | 12 |
| MOVEA to A7 as supervisor; beside an index | message | - | |
| NEGX with the X of the group in front | message | - | |
| rule 4 without f0; f1 | message | message | |
| T1 does not cut | **not caught** | - | |
| a late branch is not cut with `x_any` set | **not caught** | - | |

  The last two: no pair is made under trace (the queue is empty behind each exception), so a program cannot see that cut; `tb_backend +events=-1`, which plays the front end, has 10 errors with it.
  The cut of the late branch: `tb/run_rand.sh +irq=rand PIPES=2` fails with 8 of 14 seeds (message).
- 2026-12-26: main with T065 merged; `rtl/gen` made again with `tools/ucode.py`.

## Result

First part done; the acceptance of the whole task (T070's table) is open.

**xSysInfo's Dhrystone: 540.4 clocks a pass with two pipes, 616.3 with one: 1.140 (T062: 580.6, 1.062; the board measured 1.063).** The target was 1.08. With the board's one-pipe number that is about 2.55.

| Command | Result |
|---|---|
| `tb/run_tests.sh` with `PIPES=1`, and with `PIPES=2` and the four parameters 0, against main (7558935) | every line equal, clocks included: 681 lines each (every program, four modes of the port) |
| `tb/run_dualrand.sh 5001 100`, the same two pairs of builds | registers, memory and clocks equal |
| `tb/run_tests.sh`, `PIPES=1`; `PIPES=2` | ALL PASSED; `t_fpmove_clk` waits for T068 |
| `COV=1 tb/run_rand.sh 1 1000 PIPES=2`; `tb/cov_check.py` | RAND PASS, 1,000 seeds in step, 4,242,966 instructions; 593 of 593 points hit, five of them new |
| `tb/run_dualrand.sh 1 1000` (one pipe against two) | ALL SAME, 9.2 % fewer clocks |
| `UNITS=1 tb/run_dualrand.sh 1 300`, `UNITS=0 ... 1001 300`, two pipes | ALL IN STEP, 36 million instructions |
| every `t_*` in lock step, two pipes, `+wait=rand` | 142 in step; `t_ammxirq`, `t_ammxi`, `t_m16u`, `t_x080` ($0ED8) and `t_pins` leave the model, main's core does at the same commits (`t_ammxi` not compared) |
| `tb/run_unit.sh backend` (`PIPES=1`, `PIPES=2`, `+events=-1`), `fetch`, `useq` | PASS |
| `tb/lint.sh`, `tb/build_decode.sh` | PASS |
| on the state merged with T067, against its main (d20821c): `tb/run_tests.sh` with `MODE="+wait=rand"`, `tb/run_dualrand.sh 6001 100`; one pipe, and two with the four parameters 0 | every line and every clock equal |
| there, two pipes: `tb/run_tests.sh`; `tb/run_rand.sh 4001 200`; `backend` | ALL PASSED; RAND PASS; PASS |

Clocks on the state merged with T065 and T067 (4b8d277; each rule alone brings what it brings in the table above, FMatrix 1,601 clocks for 1,627):

| | one pipe | two, rules off | two, all four | two pipes bring |
|---|---|---|---|---|
| xSysInfo | 616.3 | 580.6 | 540.4 | 1.140 (1.062) |
| dhry.c (vbcc) | 905.5 | 746.6 | 704.6 | 1.285 (1.213) |
| SysInfo SPEED | 959.4 | 664.3 | 619.3 | 1.549 (1.444) |
| Whetstone | 470,484.5 | 467,063.5 | 463,367.5 | 1.015 (1.007) |
| AIBB Dhrystone | 585.4 | 510.4 | 461.4 | 1.269 (1.147) |
| AIBB Sieve | 378,134.5 | 337,475 | 329,284 | 1.148 (1.120) |
| AIBB Matrix | 294,971.5 | 255,415 | 253,015 | 1.166 (1.155) |
| AIBB IMath | 214 | 191 | 190 | 1.126 (1.120) |
| AIBB FMatrix | 516,301 | 484,883 | 483,282 | 1.068 (1.065) |
| AIBB CplxTest | 12,662.7 | 12,557.4 | 11,519.1 | 1.099 (1.008) |
| MFLOPS, Savage, FMath, TranTest | 402.4, 1,631.6, 1,014, 11,324 | 401.4, 1,622.6, 1,013, 11,238 | the same | 1.00 to 1.01 |

**Paths made longer** (by hand, not measured): record at the queue's entry to `pat_t` (one more term for `s0`, and the compare with UNARY); `issue/uw_raw` (`last`) to slot 1's valid bit in I1, one input more; slot 0's
operand selectors in I1: one more choice, from a register (`h_mv`), not from the microcode word. The pair decision itself has the same number of inputs (`ma` replaces `aq`), and AG's index register has no
multiplexer more. `bk[ar.d]` comes from a register of its own.

**Not checked** (`t_ammxi` apart): timing and LUTs (`syn/gate_t069.sh`), the corpus with two pipes, the netlist run, AIBB Sort, mpega, Ink.

**What is left:** two addresses a clock (a second port of the data cache) and the registers that slot 0 writes: another machine, not a rule. A PEA of a constant address could be one uop instead of two: about 7 to 12 clocks a pass (E),
and one pipe would have them too.

### The fits (`syn/gate_t069.sh` at 214c207)

| at 8.815 ns | WNS | LUTs |
|---|---|---|
| two pipes, the four rules on | +0.148 (in the FPU: `fstate_busy` to `f_din`) | 28,428 |
| two pipes, rules off | +0.260 (`u_reg[op]` to `g_aq.ao`) | 28,443 |
| one pipe | +0.678 | 24,169 |

The rules cost no LUTs. The script ends with FAIL for two reasons, neither from the rules:

- **More than 9 levels** (carry chains counted per CARRY4), `u_reg[op]` to `g_aq.ao`: 4 end points, worst +0.540 with 14 levels. With the rules off there are 7 of them, +0.260, and they are the worst path of that build: a unit's
  result forwarded to the adder of the ADDQs (T060). Accepted by the main session.
- **`syn/check_log.sh`**: three constants of lane 1 with names that no waiver had: `r_x[rd][1]`, `s[x][rd][1]`, `w[3][12]` (rules off: `w[3][15]`). No table and no microcode is in this: with `LONG=0` `ap68080_dlane.sv` writes
  `q_x = '0` into `r_x`, copies `r_x` into `s.x`, and `{32'd0, ext[1:0], opw}` into `w[4:0]`, whatever the instruction. Vivado merges equal registers into one and names only the one that is left. In the logs of T061, T065, T067 and T074
  `w[3][12]`, `[14]`, `[15]` go into `w[3][13]` and `r_x[rd][1]` into `r_x[rd][0]`; here `[13]`, `[14]`, `[15]` into `[12]`, and `[rd][0]` into `[rd][1]`. The same registers, the same 0, one message each; only the order changed.
  The waiver has these bits now; `syn/test/bad.txt` has their neighbours (`w[2]` of lane 1, `w[3]` of lane 0), which must still fail. The three logs and T074's are clean.
  In simulation: an assertion in a copy that lane 1's `r_x`, `s.x.rd`, `r_pre` and `w[10:3]` stay 0: it does not fire in `tb/run_tests.sh` with `MODE="+wait=rand"` (all pass)
  and in `tb/run_rand.sh 1 200`, two pipes (190,000 instructions of lane 1 in `t_pairst` alone). It fires at once when lane 1's `q_x.rd`, `w[3]` or `s.x.rd` gets bits of the operation word. With lane 0's own source for `w[3]` or `r_x` in
  lane 1 it still does not fire: `lane1()` lets nothing longer than three words and no 68080 extension in, and the fetch unit gives 0 there.

### With T074 merged (local, 26 Dec)

| Command | Result |
|---|---|
| `tb/run_tests.sh`, two pipes, four modes; one pipe, `MODE="+wait=rand"` | ALL PASSED; ALL PASSED (`t_fpmove_clk` waits for T068) |
| `tb/run_rand.sh 1 100 PIPES=2` | RAND PASS, 438,187 instructions |
| `tb/tools/xsysinfo.py`: one pipe, two with the rules off, two | 616.3, 580.6, 540.4 clocks: 1.140 |
| every `t_*` in lock step, two pipes, `+wait=rand`, stopped after 128 of 148 (the main session runs the whole set) | 123 in step; not: `t_ammxirq`, `t_ammxi`, `t_m16u`, `t_pins`, at the commits of the run above, and `t_cpushirq` (new with T074) at commit 3,602, pc 742. Not compared with main's core |

Gate, 2026-12-26 (main session), on commit b9eaefc (T069 and T075 together, main since then): `syn/gate_t075.sh`: two pipes WNS +0.351 ns, 28,543 LUTs, 52 BRAM; one pipe +0.501 ns, 24,228 LUTs; both logs clean.
`tb/run_tests.sh`, all modes: 688 passed with two pipes and 688 with one (`t_fpmove_clk` waits for T068). `tb/run_rand.sh 1 500 +irq=rand`: RAND PASS for both. Lock step of all `t_*`, two pipes, +wait=rand: 128 in step; `t_ammxirq`, `t_ammxi`,
`t_m16u`, `t_x080` stop at MOVE16 `$0ED8` (known), `t_cpushirq` is not made for lock step (VERIFICATION.md), 16 are dropped programs. Netlist: 200 random programs in step, the directed set still running at the time of writing.
Image p5a (`PIPES=2`): WNS +0.090 ns, 47,028 LUTs, 14,293 slices; it boots Kickstart in simulation. Not yet on the board.
`syn/gate_t069.sh` at 214c207 said FAIL for paths of more than 9 levels that the core has with the rules off too, and for constants of lane 1 that are proven above: accepted.
Open: xSysInfo on the board (2.55 expected, 2.37 without the rules); mpega and Ink were not measured.
