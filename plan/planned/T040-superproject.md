# T040 Integration in the Minimig design

## Goal

The new core is a build option of the superproject on branch `openaars-080-114MHz`, and the superproject's own CPU benches pass with it.

## Needs

T019, T022, T025

## Reads

- `doc/MEMORY.md` sections 4, 5
- Superproject: `rtl/soc/`, `sim/ap040_bridge`, `sim/ddr3_cpu`, `doc/` build and bench instructions; project notes on the benches' traps (`doc/TRAPS.md` B1-B9)

## Files to create or change

- Superproject: `rtl/soc/ap68080_minimig.sv`, the CPU select generic, constraint files (the ratio constraints `cpu_r2.xdc` are not loaded for this CPU on `clk_114`)
- `amiga_sw/Set68080` unchanged

## Tests to write first

- The superproject benches run first with the old core (they must pass: baseline), then with the new one

## Acceptance

```
cd <superproject worktree>/sim/ap080_bridge && make          # PASS
cd <superproject worktree>/sim/ddr3_cpu && make CPU=080      # PASS (serial legs, one at a time)
```
One image built by the main session; `syn/check_log.sh`, `syn/check_util.py` pass; WNS >= 0.

## If the gate fails

No Agnus change (rule). If the chipset side needs a change, it is a new task with Paul's agreement.

## Notes from other tasks

From T021:
- A keyboard reset loses no dirty line only if the wrapper raises `rst_req`, waits for `rst_ack` (with a limit, 1 ms is plenty) and then pulls `rst_n` and resets the autoconfig chain.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
