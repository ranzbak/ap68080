# T022 Memory port in the wrapper bench, snoop queue

## Goal

The core works behind the superproject's wrapper port in the superproject's own benches, and chipset writes to chip RAM remove stale instruction lines without the stop-the-CPU behaviour of today.

## Needs

T021

## Reads

- `doc/MEMORY.md` sections 4, 5
- `doc/INTERFACES.md` section 1
- Superproject worktree `/home/paul/work/fpga/Xilinx/artix7/MinimigAGA_TC64-080` (branch `openaars-080-114MHz`; work in your own worktree of that branch): `rtl/soc/ap68040_minimig.sv`, `sim/ap040_bridge/` (bench `SNGAP`), `doc/backlog.md` ("CPU stop during chipset writes")
- `doc/TRAPS.md` B8

## Files to create or change

- `rtl/ap68080_snoop.sv` (16-entry queue, overflow clears the I-cache once)
- Superproject: `rtl/soc/ap68080_minimig.sv` (from T025; the snoop input connected), `sim/ap080_bridge/` (copy of `sim/ap040_bridge` for the new wrapper)

## Tests to write first

- `sim/ap080_bridge` with `SNGAP`: a steady stream of chipset writes; first with the queue disabled (must show stale code executed or the CPU stopped), then enabled
- Unit: `tb/unit/tb_snoop.sv`: bursts longer than the queue; after the overflow clear, no stale line

## Acceptance

```
tb/run_unit.sh snoop
cd <superproject worktree>/sim/ap080_bridge && make SNGAP=1     # PASS; the log's "cpu stalled clocks" below 1 % of the run
```

## If the gate fails

If the wrapper needs a signal the core does not have, add it to `doc/INTERFACES.md` section 1 first.

## Notes from other tasks

From T021:
- The core has two new pins, `rst_req` (in) and `rst_ack` (out): `ap68080_minimig.sv` needs them, `rst_req` tied low and `rst_ack` left open for now (T040 uses them).
- The chipset's queue comes second at the invalidation port, behind the lines of the core's own stores (`xh_*` in `ap68080.sv`).
- `+snoop=1`, a chipset write at every clock, stops the core for good: nearly each one is an overflow, and each overflow empties the instruction cache. T020's core does the same.
  `+snoop=2` runs, slowly. With `+snoop=2` or 3 `t_reset` 3 and `t_xinv` 1 fail and must: they count on a line that stays in the cache.
- After a sweep (CINVA, an overflow) every store counts as one into code until the next redirect (`gn_all` in fetch): right, but a stream of overflows makes stores slow too.

From T017:
- The core takes interrupts now: the comment in `rtl/soc/ap68080_minimig.sv` that says it does not is out of date. IPL needs two equal samples at the core's clock; level 7 works by edge and by level. Always autovector: no acknowledge cycle on the bus.
- `nresetout` is low for 2,048 clocks at RESET (18 us at 113 MHz; the 68040: 512 bus clocks), after the bus is quiet. Interrupts wait during it.
- Lock step finds a wrong moment of an interrupt; give the wrapper bench `+irq=rand` like `tb_ap68080.sv`.

From T016:
- `mlock`, `mlocke` and `mwi` of TAS, CAS and CAS2 are still ignored by the back end; the values are right, the bus lock is not there.

## Plan

1. `rtl/ap68080_snoop.sv` in place of the queue in `ap68080.sv`: a third copy of the instruction cache's tags is read with every chipset write, and only writes into lines that are
   in the cache or being filled go into the queue. So a stream of writes elsewhere costs nothing, and the queue fills only as fast as lines come in.
2. Fetch: the 16 bytes that the program waits for are used although their line was written during the fill (else a stream to one line stops the core). The line is not kept.
3. Tests first: `tb/unit/tb_snoop.sv` with the real fetch unit; `sim/ap080_bridge` in the superproject with the real wrapper, a write at every clock, also into the program's own lines.
4. Superproject: `ap68080_minimig.sv` gets the snoop input, `rst_req` low, `rst_ack` open; TG68K.vhd connects `sdram_ctrl`'s snoop to it.

## Progress

- 2026-12-25: `sim/ap080_bridge` on the core of T021 (5c0eca1): without the stream `t_ichip` 3 fails, once in ten rounds, with it the core stops for good.
- 2026-12-25: the cause of `t_ichip` 3 is no lost invalidation. The program waits for the DMA in a loop and calls the new code. The branch predictor learns after a few rounds when the loop ends, so the
  old code was fetched while the loop still ran, before the write, and was used. Added to the plan: a write that matches a line makes WB fetch again behind the next instruction, by the way
  that stores into code take (`refetch`), and `sn_gone` for lines the tags have lost. Tests 12 and 13 of `t_ichip` (the new code lies right behind the loop) also fail on 5c0eca1.
- 2026-12-25: `refetch` needs one exception: not at the uop that jumps after it (RESUME), or a stream into the running line lets no instruction through.
- 2026-12-25: with a write at every clock the loops in noncachable memory ran at half speed: `gn_ep` counted on in every clock of a wait and ran through all its 256 numbers, so old entries counted as new. It counts
  once in a wait now (`gn_dn`); stores had the same false hits.
- 2026-12-25: `t_overlap` counts clocks; it runs without chipset writes now (`tb/run_tests.sh`): a write into its loop costs a fill and a fetch, about 50 clocks.

## Result

2026-12-25, `PIPES=1` where nothing else is said, on the VM. The timing gate `syn/gate_t022.sh` has not run yet. The bench has no Makefile (its model `sim/ap040_bridge` has none): `SNGAP=1 ./run.sh`.
Until the superproject's `lib/AP68080` points to a core with T022, it needs `CORE=<core checkout>`.

| Check | Result |
|---|---|
| Before (core of T021, 5c0eca1): `sim/ap080_bridge/run.sh`; `SNGAP=1` | FAIL in tests 3, 10, 12, 13; stops for good, stalled 19,995,762 of 20,000,019 clocks |
| `SNGAP=1 sim/ap080_bridge/run.sh` (acceptance) | PASS; stalled 0 of 1,350,752 clocks. Without the stream 1,344,585, with a write every 16 clocks 1,351,609 |
| ... with the writes into the program's own lines (`SNBASE=600`), every clock; every 16 | PASS; stalled 0 of 10,270,843; 0 of 8,583,091. Slower 7.6 and 6.4 times, but it goes on |
| ... `IRQ=1 SNGAP=16`; `PROG=t_ddr3 Z3BLK=16 DDRLAT=20` | PASS, 1,158 interrupts, stalled 164 of 3,354,041; PASS |
| ... `MUTANT=nosnoop`; the core without `refetch`; with `refetch` at RESUME too | FAIL (3, 10, 12, 13); FAIL (3, 12, 13); stops: as wanted (the last two before the final edit of `gone`) |
| `tb/run_unit.sh snoop`, 3 seeds with `PIPES=1`, 2 with `PIPES=2`, 1 with `IC_KB=16` | PASS; e.g. 1.5 M clocks, 577,000 writes, 14 overflows, longest pause 599 clocks |
| `tb/run_unit.sh fetch`, 100 seeds, 50 with `PIPES=2`; `backend`, `PIPES=1` and `2`; `tb/lint.sh` | PASS |
| `mem`, `sup`, `int_all`, `fpu`, `ammx` | ALL PASSED |
| `mem`, `sup`, `fpu` with `+snoop=1` (a write at every clock into the program's lines) | nothing stops; FAIL as they must: `t_reset` (2 modes of 4), `t_xinv` (1), `t_overlap` (it counts clocks) |
| Lock step, 6 seeds: `t_smc_near` (`+snoop=5`, `20`, `20 +cb`), `t_integer +snoop=1`, `t_x080_rnd +snoop=9`, `t_irq_fuzz +irq=rand +snoop=9`, `t_exceptions +snoop=3`, `t_fpu_late +snoop=3`, `t_fpu_dep +snoop=5` | LOCK PASS |
| cputest corpus, Basic, slices 0001, `--sample 300:24` | no new mismatch. Two runs: the first (`X080=1`) hit its time limit behind MVPRM; the rest, and what differs with `X080=1` (ILLEGAL, MOVE16, MOVES, MOVE to SR), pass with `X080=0`; MOVEC2 fails as listed (16). MOVE to SR with `X080=1` has its 69 mismatches on main too |
| GHDL reads `TG68K.vhd` with the AP68080 and with the AP68040 | both build, the snoop ports are connected |

"Stalled" counts the clocks beyond 3,584 (four line fills from chip RAM) in one pause without an instruction.

**Planted faults** in `tb_snoop` (`tmp` script, each in a copy, 6 seeds): 15, 13 found: the line being filled not compared (`nofill`), or only in part of its time (`noflq`, `force_unseen`), or not noticed as killed (`notkill`); lines gone not compared
(`nogone`, `nofillgone`, `gns_late`); tags not compared, or three ways of the four; no emptying at an overflow; `refetch` not repeated after the invalidation, or before it only; the held block not used (`noforce`: it stops).
Not found, and they cost time only: the queue keeps its entries over an emptying; `own` stays set, so other invalidations ask for a fetch too.
They, `tb_fetch` and part of the lock step ran before the merge of T029; `snoop`, `backend`, lint, the bridge bench, all sets and four of the lock step runs were repeated after it.

**How it goes on under any stream**: writes that match no line cost nothing. A match ends one instruction early, and the next match can do that only after another one has committed (`refetch` is not looked at in the
jump's own RESUME). The 16 bytes the program waits for are used when their own fill ends, whatever was written meanwhile: one fill is enough. `tb_snoop` stops with an error after 2,000 clocks without an instruction.

**The notes from other tasks**
- T021: `rst_req` is tied low, `rst_ack` open (T040 uses them). The queue stays behind the core's own stores. `+snoop=1` runs. `t_reset` 3 and `t_xinv` 1 still fail with a dense stream and must: the bench's stream
  goes into their own lines, and they count on a line that stays. False hits after a sweep: fewer (`gn_dn`); the sweep itself is now rare.
- T017: the wrapper's comment is corrected; `IRQ=1` in the bench; `nresetout` needs nothing here.
- T016: the bus has no lock signal, so TAS and CAS stay unlocked against the chipset; the wrapper's header says so.

**Defects of earlier tasks**
- Stale code after a wait loop whose end was predicted: the old instructions came out of the cache before the write (T021 and before).
- `gn_ep` ran through its 256 numbers in one long wait, and lines gone long ago counted as fresh. Costs time only.
- The core stopped under a stream of writes (known; TRAPS B8).

**Paths made longer or new** (for the gate): the tags' write to a third block RAM; `u_tag` -> four compares -> `hit`; `fl_ln` = `s1` -> `hit`, `gone`; `s1` -> `u_gns` -> `gone`; `fl_kill`/`inv_same` -> `force_x`;
`refetch` and `rtn` -> `x_any` (two inputs more); `gn_ep`'s enable (one input more). 1.5 block RAM tiles more.

**Cost**: a write into a line that runs costs about 50 clocks and the fill.

**Not checked**: timing; Kickstart in simulation; `PIPES=2` beyond the unit benches (the core has one pipe).

**For later tasks**
- Superproject: move `lib/AP68080` to a core with T021 and T022 together with the merge of `t022-bridge`: the wrapper has the new ports. The copy of the wrapper in the Kickstart bench's branch needs them too.
- T019 and later: a test that counts clocks must run without chipset writes (`t_overlap`).

### Gate on the VM (main session, 2026-12-25)

`syn/gate_t022.sh` on 59d66e2: GATE T022 PASS. skel_137 WNS +0.104 at 7.315 ns, full_128 +0.327 at 7.815 ns with 13 filler blocks, 88 % of the LUTs: **+1.33 ns at 8.815 ns in a full device**
(T029 +1.09). Core 23,716 LUTs (T029 23,595), 46.5 BRAM (45), 21 DSP. Log clean.

Kickstart 3.1 in simulation with this core (25 December 2026, kick2, `AP080=1`): boot screen at 2,792.4 ms, KICK PASS; with Fast RAM in DDR3 (`DDR3=1 +fast=3`) first disk access at 1,661.6 ms, KICK PASS.
