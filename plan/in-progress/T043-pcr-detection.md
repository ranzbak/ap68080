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

1. `tb/asm/t_pcr.s` first: the same rows for a hidden and for a visible PCR, `PCR_MODE` from the bench ($F2E8 bits 5 and 6). It must fail on the core
   as it is (modes 1 and 2) and pass on the model in three modes; the model has PCR since T033, new there: the RESET instruction hides it too.
   A software reboot (exec's ColdReboot) is a RESET instruction and a jump into the ROM, no reset of the CPU: with PCR still readable
   68040.library would refuse to start after it (T027).
2. RTL. The key is data, so the write can only be refused in the unit that does it; the read goes the same way, and decode lets $808 through
   when X080 is on. `ap68080_units.sv`: two bits (open, ESS), one register that says "refused", vector 4, or 8 for a read in user mode. Not in
   `ap68080_commit.sv` as the file list says: the control registers are in the units since T014.
3. `tb_useq`, lock step, netlist pair, documents. Planted faults.
4. `Set68080`: the key behind the flag, under its own vector 4 in supervisor mode, for exec stops the machine at an exception there.
5. AttnFlags with the bench that exists, `sim/kick/run.sh +stop=4` of the superproject, instead of a new `tb/run_kick.sh`.

## Progress

- 2026-12-25: plan written. Read: the PRM's MOVEC page, C11, D4, T027.
- 2026-12-25: `t_pcr` passes on the model in three modes and without X080. On the RTL without the decoder's part it fails in modes 1 and 2, as it should.
- 2026-12-25: RTL. Decode lets $808 through, the unit refuses. `tb_useq` had "vector 4" for both PCR rows, now "it runs" with X080.
- 2026-12-25: planted faults, each in a copy, `+wait=0`, all found by `t_pcr` (mode, number of the check): the key compared without bit 0 (1, 57); the
  RESET instruction does not hide (1, 106); reset does not (1, 1001); a user mode read takes vector 4 (0, 3); the refused read still writes its register (0, 2);
  the frame has the next PC (0, 1); ESS always 1 (2, 60); ESS not set by reset (2, 2); decode refuses the read (2, 1); mode 0 takes the key (0, 77);
  mode 1 open from reset (1, 1); the key taken from a uop in EX that does not commit (1, 10).
- 2026-12-25: `Set68080` 1.1 and `make test`. Planted there: vector 4 not taken, not put back, a wrong key, the flag not looked at, the stack not put back:
  each fails in at least one of the four settings.

## Result

(test command, result, commit hash)
