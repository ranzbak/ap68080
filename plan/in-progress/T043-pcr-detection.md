# T043 PCR: what Kickstart does, and the key

## Goal

Measure what exec's CPU detection does when MOVEC PCR works, then build the default of decision D4: PCR readable only after `Set68080` wrote the key.

## Needs

T019

## Reads

- `doc/ISA.md` C11
- `doc/FEASIBILITY.md` D4
- superproject `amiga_sw/Set68080`

## Files to create or change

- `rtl/ap68080_commit.sv` (parameter `PCR_MODE`: 0 never, 1 after key, 2 always)
- `amiga_sw/Set68080` (writes the key)
- `tb/asm/t_pcr.s`

## Tests to write first

- `tb/run_kick.sh` (new): loads a Kickstart 3.1 ROM image at $F80000 in `tb_ap68080`, runs until the first write to ExecBase+$128 (AttnFlags) and prints the value. Run with `PCR_MODE=2` and `PCR_MODE=0`. The ROM image is not committed; its path is an argument.

## Acceptance

```
tb/run_tests.sh t_pcr                         # all three modes
tb/run_kick.sh <rom> PCR_MODE=2 ; tb/run_kick.sh <rom> PCR_MODE=0   # AttnFlags of both in Result
```

## If the gate fails

If Kickstart ignores PCR on a CPU whose other tests say 68040, `PCR_MODE=2` is safe and simpler: report to Paul, D4 changes.

## Notes from other tasks

From T027: 68040.library 46.3 (Paul's) refuses to install its FPSP when PCR can be read while it starts. PCR must stay hidden until SetPatch is done (`PCR_MODE=0` at boot, the key later); 40.2 looks the same.

From T003:
- Read from disassembly in T003, not run: the A1200 ROMs with exec 40.68 and 47.115 have no MOVEC of PCR; SetPatch 45.15 and 47.10 find a 68060 through CACR bit 14; MMULib's 68040.library 40.2 does test PCR. `t_ec040` expects vector 4 for a PCR write that is not the key.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
