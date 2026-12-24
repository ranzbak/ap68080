# T041 On the board: Kickstart, 68040.library, SetPatch

## Goal

The first board image: Kickstart 3.1 and 3.2 boot to Workbench with the Commodore 68040.library, on a copy of the hard disk file.

## Needs

T040

## Reads

- `doc/VERIFICATION.md` section 7
- `doc/ISA.md` section 4 (software table)
- `doc/TRAPS.md` B7 and the project rules: test images run on a copy of the HDF; the board is left on the shipping image; no write to the SD card or the flash by an agent

## Files to create or change

- none in the core unless a defect is found

## Tests to write first

- The ILA or the debug port is armed before the action, not after (project note `vivado-lab-gotchas`)

## Acceptance

Checked by Paul or by the main session over JTAG, recorded in Result with the image name:
boot to Workbench (3.1 and 3.2); `cpu` and `ShowConfig` report 68040 with FPU; 68040.library loaded by SetPatch; ten cold starts and ten keyboard resets without a failure; `amiga_sw/Set68080` sets AttnFlags bit 10.

## If the gate fails

A boot failure: capture the last 1,000 commits through the debug port and replay the same code in `tb/run_lock.sh` before any theory.

## Notes from other tasks

From T003:
- exec 47.115 takes the FPU as present only if FSAVE after reset stores exactly 4 bytes (NULL frame).
- With the Commodore 68040.library and no MMU, data in the first 16 MB (Zorro II and slow RAM included) stays uncached: compare the speed there with today's core.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
