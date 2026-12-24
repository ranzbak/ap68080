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

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
