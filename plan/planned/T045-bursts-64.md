# T045 64-byte bursts from the memory controllers

## Goal

Measure, then if worth it build: one request for a whole 64-byte line from SDRAM and DDR3.

**2026-12-30, Paul: into the plan.** Rules, steps and the measurements to make are in the superproject, `plan/complete/planned/H02-long-bursts.md`; after S04 and T086, before T087.
Board, 2026-12-28 (p8a): 139 clocks a line, four requests of about 35.

## Needs

T042

## Reads

- `doc/MEMORY.md` sections 2, 5
- superproject `rtl/` SDRAM and DDR3 controllers and their benches (`sim/ddr3_cpu`)
- `study/model/sweep.py` (miss time is a parameter)

## Files to create or change

- first only a measurement in Result; RTL in the superproject after the main session agrees

## Tests to write first

- the controllers' own benches, unchanged, must pass before and after

## Acceptance

Step 1 (no RTL): miss time today in ns for both memories from simulation, and the model's gain for a 64-byte burst on mpega and Ink. Gate to go on: >= 5 % on one of them.

## If the gate fails

Under 5 %: the task moves to `plan/wont-fix/` with the numbers.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

- 2026-12-31: step 1 (measuring) done as H02 step 1 of the superproject; figures, what is modelled and the proposed port: `plan/complete/in-progress/H02-long-bursts.md` there (branch `cc-h02`).
  Read and write side together, simulated: MP3 decoder +4.5 %, Gravity +5 to +15, Masagin +10 to +16, Garden +1 to +16, Ink +20 to +21, Beta +1; with a gather register for the card Gravity +18 to +56, Ink +28.  The gate (5 % on mpega or Ink) is met by Ink.
  The simulator side is here: an experiment behind `H02_EXP` in `ap68080_dcache/biu/backend.sv` (not for an image), the models in `tb/mem_port_model.sv`, `tb/h02.sh` (legs), `tb/h02func.sh` (directed programs).

## Result

(test command, result, commit hash)
