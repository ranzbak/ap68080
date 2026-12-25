# T046 The clock in the whole image

## Goal

The core's part of the failed timing of the first whole image: no path of the core below +0.2 ns at 8.815 ns there.

## Needs

T022, T036

## Why

The gates (core in a device filled with 13 blocks) say 1.1 to 1.3 ns are left. The whole image with T022 (superproject ded6dfab, 2026-12-25)
says otherwise: 42,373 LUTs (66.8 %), 14,330 slices (90.4 %), 115 BRAM, 66 DSP, hold met, **setup -0.569 ns, 17 end points**:

| Slack | Levels | Path | Where |
|---|---|---|---|
| -0.569 | 12 | Agnus's address logic to `core/snoop/s0` | superproject: `sdram_ctrl` gives the address from a register (done there) |
| -0.410 | 13 | `exec/sel_q` to `wb/x_any`, `wb/cs`, `wb/c_odd`, `bf/r40` | **here** |
| -0.150 | 11 | `biu/mem_addr` through TG68K.vhd's decode to the 16-bit adapter, `tg68k/addr` | superproject: the decode gets a register, no clock more (done there) |

Behind the four that fail stand some 20 more groups from `exec/sel_q` with +0.02 to +0.45 ns (`units/lc`, `lv`, `bf/n`, `ub`, `ls`, `slow/ra`, `wb/st_code`, `wb/kill`, `fpif/cq`, ...).
They all go the same way: forwarding multiplexer, `ub`, the test for a denormal FPU operand in `ap68080_units.sv` (`den`, `bz`, `fz`: seven levels one behind the other),
`rej`, `again`, and from there to every flip-flop that must know whether the group in EX leaves it. The next group of the core is `issue/uw_raw` with +0.25.

Second, from T036's gate: `fpif/f_din` to `fpu/p1_ae`, 23 levels with the carry cells, the worst path of the full device there (+0.10 at 7.815).

## Reads

- `rtl/ap68080_units.sv` (`den` to `rej`), `rtl/ap68080_backend.sv` (`u_rej`, `again`, `frej`), `rtl/ap68080_agen.sv` (`frq`), `rtl/ap68040_fpif.sv` (`f_din`, `jam`), `rtl/ap68080_fpu.sv` (P1)
- `doc/ARCHITECTURE.md` sections 5 and 9, `plan/done/T018*.md` (why the group is issued again)

## Files to create or change

- those above, `syn/gate_t046.sh`; the tests that cover a change of behaviour

## Tests to write first

- a program with FPU operands from memory and Dn (zero, denormal, normal, unnormal; .S .D .X; forwarded from the instruction in front, from a load, from the register file), directly followed by integer
  instructions, branches and stores, in lock step with `+wait=rand` and `+irq=rand`: whatever way the late answer takes, nothing behind the operand may commit early or twice

## Acceptance

- `ub` no longer reaches `again` through the operand test; the test for a zero or denormal operand may use any clock it likes, but an ordinary operand (zero too) costs no clock more: `tb/run_bench.sh` and SysInfo's MFLOPS loop as before
- the FPU, `mem`, `int_all`, `sup` and `ammx` sets, the FPU set in lock step, `t_irq_fpu`, `t_fpu_dep` with `+irq=rand +wait=rand`; the FPU slices of the corpus (905 and 48) with `X080=0 FINT_HW=0`
- `syn/gate_t046.sh` (as `gate_t036.sh`): full device WNS at least +0.3 at 7.815 ns, no path through the operand test among the 400
- then the whole image (main session)

## If the gate fails

Report the path; do not add a pipeline stage without the main session.

## Plan

2026-12-25.

1. `den` (EX: the operand is denormal or unnormal) leaves `rej`, and with it `again`. A group whose operand traps is replayed as before, in the same clock as before; but `den` goes only
   where that needs it: `kill`, `redir`, `att`, `v`, `upd_v` in `ap68080_commit.sv` (one override behind the ordinary logic, so the late signal has the last LUT), `frej`, and `fp_v` in the units. Everything else that
   `again` reaches does not have to know: the units take the uop, but `fp_v` stays low, so the FPU never sees it; such a uop has no store, no trap, no branch. The data cache's `cw` no longer asks for the reason
   (a group that is killed for none of the cache's reasons is issued again at once).
   The test itself is flat: every group of bits against zero beside the others. No clock changes, not even for an operand that traps.
2. FPU P1: the exponent of an extended operand from memory goes up by one when its fraction overflows in rounding: both exponents are formed, the fraction's carry selects (no second carry chain behind the first).

Not chosen: a test in front of the multiplexer (load data are known at the end of DC3 only, the critical path there); a kill in WB from a register (one LUT more on `kill` and `commit`, which go everywhere, or
one clock later with every `!kill` of the commit stage changed).

Test: `t_fpu_opnd.s`. Proof that nothing else has changed: the number of clocks of every program is the same before and after.

## Progress

- 2026-12-25 13:30 started from ed6ea1d (T036). `t_fpu_opnd` passes on the old core: 1,149,092 clocks
- 13:40 RTL done: `t_fpu_opnd` in lock step, the same 1,149,092 clocks
- 13:55 thirteen planted faults, each in a copy: eleven found in lock step (`v`, `upd_v`, `att` (with `+irq=rand`), `redir`, `fp_v`, `frej`, `cw` left out; the test without b[31], a[22:20], the third long
  word; the exponent without the carry). A zero that counts as denormal costs clocks only (1,151,502): the comparison of clocks finds it. `latch` never looked at was **not** found: the case (an immediate .X
  operand, whose words come without a load) was missing, is in the test now, and the fault is found
- 14:05 main (T023, T024) merged; the port lists of `ap68080_backend.sv` were the only conflict. New in simulation: a uop with a store, an exception or a branch that is rejected late ends the run

## Result

Simulator Verilator, one pipe. "main" is dbe5b93 (T023, T024 merged), the core under this task behind that merge; "before" is ed6ea1d (T036).

| Command | Result |
|---|---|
| `tb/run_tests.sh`, every program in the four port modes, on ed6ea1d with and without the change | **the same results and the same number of clocks, line for line**: 511 runs PASS; the others are red on both |
| `tb/run_tests.sh` with the sets `fpu`, `mem`, `int_all`, `sup`, `ammx`, and `t_x080`, `bench_fpu`, `t_fpmove_clk`, on main with and without the change | the same results and clocks: 540 runs PASS, `t_exceptions` too (`t_fpmove_clk`, asked for by name, is red on both: I214) |
| `tb/run_bench.sh`, main with and without the change | the same: Dhrystone 944.5 clocks, 68.36 DMIPS; Whetstone 522,166 clocks a loop, 21.72 MWIPS |
| `tb/tools/sysinfo.py run`, main with and without the change | the same: SPEED 1011.4 clocks a pass; MFLOPS 402.4 clocks a pass, 14.1 MFLOPS |
| The FPU set with `FINT_HW=0`, and with `X080=0 FINT_HW=0` | ALL PASSED |
| The FPU set and `t_exceptions` in lock step, `+wait=0` and `+wait=rand` | LOCK PASS, 48 of 48 |
| `+irq=rand +wait=rand` in lock step: `t_irq_fpu` 12 seeds, `t_irq_fuzz` 6, `t_fpu_dep` 6, `t_fpu_opnd` 12 | LOCK PASS |
| `tb/run_cputest.py`, `X080=0 FINT_HW=0` | PASSED 905 / 905 slices (FBASIC, FILLG, FINT, FPACK), 223,620 FP rounds decided by the corpus, 81,892 by the model, 0 mismatches between the two; FBASIC2 48 / 48, 22,185 and 3,901: T036's numbers |
| `tb/build_decode.sh`, `tb/lint.sh`, `tb/run_unit.sh` `useq`, `backend` (PIPES 1 and 2), `snoop`, `fpu53 +seeds=5` | PASS |
| `tb/run_unit.sh useq X080=0`; `fetch` with its default seeds | **FAIL, on main with the same numbers**: 132 mismatches in 597,184 instructions; "only 299 device blocks" (known since T023; PASS with `+seeds=60`) |

**What the operand's test reaches now:** `kill`, `redir`, `att`, `v`, `upd_v` (`ap68080_commit.sv`), `frej`, `fp_v`. Before: `again`, and with it every flip-flop that must know whether the group in EX leaves it.
Nothing behind the operand can commit early or twice: the clock of the kill is the old one, and `v`, `upd_v`, `att` are taken back in that same clock; each of these left out is a planted fault that was found.
An operand that traps costs no clock more either.

**Second goal:** `f_din` to `p1_ae` had the exponent's adder behind the carry chain of the fraction's rounding. Now both exponents are formed and the carry selects: in the routed path of T036's gate that takes a LUT and a CARRY4
away behind the chain (about 0.9 of 7.7 ns (E)). The chain of 14 CARRY4 stays.

**Timing: not measured.** yosys has no use here: on a model of the cone it restructures the old and the new test alike (4 to 5 LUTs from the multiplexer on for both). The gain is that the test ends in seven flip-flops and
not in `again`: in the failed path of the image 3.4 of 8.9 ns lay behind `rej` (11.23 to 14.60 ns), and here one or two LUTs follow. `syn/gate_t046.sh` measures it.

**Paths made longer or new:** operand to `kill`, `redir`, `att`, `v`, `upd_v`: one LUT level at their end (before through `again`, so shorter in all). `cw` in the data cache has `me.part` instead of `rej`: shorter. `din[94:80]` + 1 (new, short, from flip-flops).

**For later tasks:**
- `ex_rejd` holds only for a uop without a store, a branch or an exception of its own; the simulation stops if one comes. T068 (FMOVE paired, or to memory without waiting) and a second pipe must look at `ap68080_commit.sv` there.
- The next groups in T036's gate are not this test: `fpu/qs_q` to `f_din`'s enable (9 levels, +0.22 at 7.815), `exec/sel_q` to `ccr` (compare, trap condition, 11 levels, +0.22). Vivado stops improving once the
  slack is positive, so the wanted +0.3 can fail on either of them by chance. For the first: FMOVEM's write enables `f_din` through `hold`; the word could be taken without it if the operand register is free.

**Defect in earlier work:** `useq X080=0` fails on main dbe5b93 and passes on ed6ea1d (T036), both run again. The one mismatch the bench prints is a MOVE16 (`F619`): its loads differ from the reference in one bit, probably T023's
new field `l16`, so probably the bench has to learn it and the core is right (E); the other 131 were not looked at. With `X080=1` the bench does not compare MOVE16. Not changed here.

**Not checked:** timing (gate), two pipes (no units there), hardware.

Behind the merge of T031 (no RTL in it, nor in T040's behind it): lint, `t_fpu_opnd` and `t_fpu` in lock step PASS.

## Gate on the VM

2026-12-25, `syn/gate_t046.sh` on ff9b0bc: **FAIL, by one rule of three**.

| Check | Wanted | Result |
|---|---|---|
| `skel_137`, core alone at 7.315 ns | reaches 8.315 ns | WNS +0.092, 24,508 LUTs (T024 with T023: 24,267), 46.5 BRAM, 21 DSP; 1.59 ns left at 8.815: OK |
| `full_128`, filled device at 7.815 ns | WNS at least +0.3 | WNS **+0.456**; 1.46 ns left at 8.815 (T036: 1.10): OK |
| No path through the operand's test among the 400 worst | none | **one group is there**: `dcache/ld_q` to `wb/v`, 9 levels, +0.834 (1.83 ns left at 8.815) |

`syn/check_log.sh`: clean. The rule stays as it is: the path is still among the 400, but it no longer sets the clock. `f_din` to `p1_ae` is no longer among the ten worst; the worst is now `issue/uw_raw` to `issue/m`.
The filled device did not predict the whole image before (see Why), so the image decides about the merge.

## The whole image

2026-12-25, superproject f6252a07 with core 72923ba (this task; the same RTL as main behind the merge), image `b2`; beside it `b1` with main 57b7e44, without this task. Both built the same way at the same time.

| Image | LUTs | Slices | WNS / WHS, all clocks | WNS of `clk_114` | Worst path of the core |
|---|---|---|---|---|---|
| b1 | 42,931 | 14,468 (91.3 %) | +0.042 / +0.055 | +0.247 | +0.247, `fetch/rp` to `fetch/b` |
| b2 | 42,949 | 14,416 (91.0 %) | +0.098 / +0.007 | **+0.591** | **+0.591**, `issue/h` to `issue/uw_raw` |

**Acceptance (no path of the core below +0.2 ns): met**, and `exec/sel_q` starts no path among those listed. b1 meets it too, so a part of the difference is placement, not this task.
Merged although the gate's third rule was missed (see there). The worst paths of b2 are outside the core: `clk7_en_reg` to `kbd_mouse_stb` (+0.098), the DDR3 scheduler (+0.140), the HDMI up-sampler (+0.146).
