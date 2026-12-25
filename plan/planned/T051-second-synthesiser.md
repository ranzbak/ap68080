# T051 Vendor neutrality: a second synthesiser

## Goal

The core builds for an Intel device with all vendor switches off.

## Needs

T019

## Reads

- `doc/VERIFICATION.md` section 6
- project rule: vendor neutral, Artix-7 optimisations behind `XC7` (default 0)

## Files to create or change

- `syn/quartus/` or `syn/yosys_intel.sh`

## Tests to write first

- none

## Acceptance

Quartus out-of-context fit for a Cyclone V if Quartus is on the VM (LUT/ALM count and Fmax in Result), else `yosys -p "synth_intel_alm"` elaborates every module without error. `XC7=0` in both.

## If the gate fails

A construct only Vivado accepts is rewritten; no vendor `ifdef` outside the `XC7` switch.

## Plan

1. Quartus Prime Lite 20.1.1 is on the PC (not on the VM), with Cyclone V: `syn/quartus/run.sh`, one command, makes the project
   in `build/quartus/`, runs `quartus_map` (and with `fit` also `quartus_fit` and `quartus_sta`, ports as virtual pins), one processor, no network.
2. `syn/quartus/check.py` reads the reports: a table per module (ALUTs, registers, memory bits, DSP blocks) and one of every
   memory of the RTL with what it became. Exit 1 on an error, on a memory that is not RAM, on latches or a combinational loop.
3. A construct Quartus refuses is first looked at in the script; a change in `rtl/` only if there is no other way.
4. Planted fault: a memory wrapper with an asynchronous read of a block RAM and one with a reset, in a copy; the check must fail.

## Progress

- 2026-12-25: plan. yosys 0.52 (no slang front end) cannot read the packages (`parameter` with a type, `import`), and nothing
  installed converts them; `syn/yosys_intel.sh` dropped because Quartus is here.

## Result

(test command, result, commit hash)
