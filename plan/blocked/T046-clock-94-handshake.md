# T046 CPU on 94.53 MHz: bus port handshake

## Goal

If T012 chooses 94.53 MHz: the memory port crosses from the CPU clock to `clk_114` with a request/acknowledge handshake.

## Needs

T012 (result: 94.53 MHz), decision D1 in `doc/FEASIBILITY.md`

## Reads

- `doc/BUDGET.md` section 5
- `doc/MEMORY.md` section 5
- superproject `rtl/soc/ap68040_minimig.sv` (today's ratio logic, for contrast)

## Files to create or change

- superproject `rtl/soc/ap68080_minimig.sv` (toggle-request, two-flop synchronisers, data held stable), MMCM output `VCO/12`, constraints (`set_clock_groups -asynchronous` between the two)

## Tests to write first

- A bench that sweeps the phase between the two clocks in 100 ps steps over one beat period; no beat lost or doubled

## Acceptance

`sim/ap080_bridge` passes at every phase; cost per miss in clocks recorded.

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

**Waits for:** T012's result. Not needed if the gate passes at 113.44 MHz.
