# I226 MOVEM moves two registers a clock

## Goal

MOVEM of n registers in 1 + n/2 clocks as on the 68080 (`instruction-timing.md`), instead of n + 1.

## Needs

nothing

## Reads

- `plan/in-progress/T066-one-step-exg.md` (or `done/`), part B: how often it comes; `tools/ucode.py` (`MOVEM_RM`, `MOVEM_MR`), the register count in `rtl/ap68080_iuop.sv` (`mv`)
- `rtl/ap68080_dcache.sv`: the 64-bit read and write of MOVE16 and AMMX (`msz` Q)

## Files to create or change

- `rtl/ap68080_iuop.sv`, `ap68080_agen.sv`, `ap68080_exec.sv`, `ap68080_commit.sv`, the lock step's commit port

## Tests to write first

- MOVEM of every register count, word and long, odd addresses, over the end of a line and of a page, the base in the list; a bus error on each long word (`t_berr_sweep` has the frame); clocks in `t_overlap`

## Acceptance

not decided. AIBB InstTest (4,509 clocks a round) up to 11 % faster, EmuTest (3,848) up to 8 %, Dhrystone 0.9 %

## If the gate fails

n/a

## Plan

Not worked out. Loads: 64 bits from the cache, the two halves to slot 0's and slot 1's result port, so only with two pipes; `pv`, `pr` and the forwarding have both registers of a group already. Stores: two registers through a and b of one uop, the
store buffer takes 8 bytes. An address that is not a multiple of 4, and an odd last register, as today.

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
