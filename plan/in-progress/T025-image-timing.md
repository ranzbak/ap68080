# T025 The skeleton in the real image (timing only)

## Goal

The first full image with the new core in the CPU slot, to see the real timing at the real density. It need not boot.

## Needs

T012

## Reads

- `doc/BUDGET.md` sections 1, 4, 5
- `doc/INTERFACES.md` section 1
- superproject `rtl/soc/ap68040_minimig.sv` (the wrapper to copy)
- Superproject worktree on `openaars-080-114MHz`: `fpga/openaars`, `rtl/soc/`, `doc/` build instructions (`tools/vivado/viv`)
- project rules in `plan/README.md` (one Vivado at a time, on the VM, started by the main session)

## Files to create or change

- Superproject: `rtl/soc/ap68080_minimig.sv` (new, minimal: the core's memory port to the design's port, regions, interrupts; snoop input tied off until T022)
- Superproject: wrapper generic to choose it, CPU clock from `clk_114` (or the T012 clock)
- `syn/check_util.py` and `syn/budget.json` (LUT and block RAM ceilings of `doc/BUDGET.md`)

## Tests to write first

- `syn/check_util.py` must fail on a utilisation report with a merged cache RAM (trap V4): feed it the report of a known bad build if one exists in `~/build_vm`, else a hand-edited copy

## Acceptance

The main session runs the build on the VM. From its reports:
```
syn/check_log.sh <build>/vivado.log
syn/check_util.py <build>/util_hier.rpt syn/budget.json
```
Gate: the image routes; WNS >= 0 on `clk_114` and on every other clock; the ten worst paths are in Result by module. Total LUTs and slices recorded in `doc/BUDGET.md` section 1.

## If the gate fails

WNS between -0.3 and 0: one retry with the three worst CPU paths fixed in RTL. Worse: the 94.53 MHz row of T012 applies (T046). A failure of a non-CPU clock that passes today is reported, not fixed here.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
