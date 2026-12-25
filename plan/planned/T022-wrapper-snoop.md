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

RESULT
