# T071 FixFPSP: the FPSP's constants for a 53-bit FPU, changed in memory

## Goal

A small Amiga program, run once after SetPatch, that makes FSIN, FCOS, FTAN, FSINCOS, FTENTOX and packed output of 68040.library right on this core. No RTL, no change to the library's file.

## Needs

T027 (measurements, causes, `patch()` in `tools/fpacc_ref.py`)

## Reads

- `plan/done/T027`, `doc/ISA.md` 4.3
- superproject `amiga_sw/Set68080` (style of such a tool, README)

## Files to create or change

- `sw/fixfpsp/`: the program, its Makefile, a README with copy-and-paste build steps
- `tools/fpacc_ref.py`, `sw/fpacc/`: run the tool's own code on the library in the model

## Tests to write first

- `sw/fpacc/run.sh` at 53 bits after the tool ran: fails before, passes after
- the tool changes nothing and says so: on an FPU with 64 mantissa bits, with a library it does not know, without a library, and when run a second time

## Acceptance

Every group of T027 at most 8 units at 53 bits with 46.3 (packed output with 17 digits: as T027 found it, stated in the README). The logarithms too if a few instructions do it; if not, listed with their error.
37.30 and 40.2 (both on this PC): works, or refuses cleanly. Every place is checked against its old content before the first byte is written: all or nothing.
On the board, by Paul: FSIN(100) before and after.

## If the gate fails

Report which constant cannot be found safely. Then I201 (functions in the core) or an FPSP of our own goes to Paul.

## Plan

## Progress

## Result
