# T044 Kickstart boots in simulation up to the first disk access

## Goal

The real chipset, the real `TG68K.vhd` with the core and a memory model run an unmodified Kickstart 3.1 (40.68, A1200) from reset to the first disk access.
Paul, 2026-12-25: this replaces T041 as the way into stage 4 while the board cannot be used; T041 itself stays open.

## Needs

The bench: nothing (built and proven with the AP68040). The run with this core: T019, T040.

## Reads

- `doc/VERIFICATION.md` section 7, `doc/TRAPS.md`
- superproject: `sim/ap080_port/`, `sim/minimig_cpu/`, `sim/l3/README.md`, `doc/simulation.md`

## Files to create or change

- superproject `sim/kick/` (branch `kicksim`); nothing in the core unless a defect is found

## Tests to write first

- The bench with today's AP68040 (`AP080=0`) reaches the first disk access. Its list of milestones is the reference.
- Planted faults: a wrong vector, a lost interrupt, a wrong word in the ROM. Each must end the run with FAIL and the place, never with a silent stop.

## Acceptance

```
sim/kick/run.sh AP080=0        # KICK PASS: every milestone, the last one the first disk access
sim/kick/run.sh AP080=1        # the same milestones in the same order
```
"First disk access": trackdisk.device selects DF0 with the motor on and steps the head (CIA-B PRB), or the IDE driver reads Gayle's task file; the run records which came first.
Milestones on the way: ROM overlay off, exec's AttnFlags, the memory list, the resident modules' initialisation, the copper list of the boot screen, the first vertical
blank interrupt served. No milestone may be reached by a patch of the ROM; shortcuts of the bench (less memory, a faster clock ratio) are listed in Result.

## If the gate fails

The first milestone that differs gives the window; compare the two cores' commits there and replay that code in `tb/run_lock.sh`.

## Notes from other tasks

From the main session, 2026-12-25:
- IDE comes before the boot screen (scsi.device runs before strap), so the picture is not on the way to the first disk access; it is milestone 9 of the bench (`+stop=9`).
- A head step of DF0 counts with the motor off too: without a disk the ROM steps with the motor off only.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

- 2026-12-25: the bench is done, superproject branch `kicksim` 2751c080, `sim/kick/`. AP080=0: KICK PASS, unmodified 40.68, first disk access (Gayle's IDE task file) at 1,551.71 ms;
  without IDE DF0's head step at 1,653.91 ms and the boot screen at 2,571.98 ms; with DDR3 and Fast RAM at 1,357.36 ms. Four planted faults end in KICK FAIL at the right place.
  AP080=1 with T014's core: milestones 1 and 2, then it halts at `FSAVE -(A7)` in the ROM's CPU detection (T018).
- 2026-12-25 04:39: **AP080=1: KICK PASS** with T018's boot part (2e7d4ba) and a trial of the NMI fix: the same milestones in the same order as AP080=0, first disk access
  (Gayle's IDE task file) at 1,793.48 ms. The 242 ms more are one loop: Kickstart's checksum of its ROM (caches off) ends at 979.7 instead of 711.8 ms; from there to exec both need the same time.
  Why the AP68080 fetches 38 % slower with the instruction cache off is not known yet (T024). First run (without the NMI trial): a false level 7 interrupt after reset, see T017.
  This opens stage 4. The bench counted an exception once for each store of its frame; fixed on `kicksim`. Still to do: the run of the merged main with T020's cache rules.
- 2026-12-25 04:46: AP080=1 with T018's and T020's boot parts merged and the NMI trial (branch `boot`, 3e2ab95): **KICK PASS**, the same milestones in the same order, first disk
  access at 1,793.53 ms. Next: on to the boot screen (`+stop=9`).
- 2026-12-25 05:15: the same core with `+stop=9 +ide=0`: **KICK PASS** to the boot screen: DF0's head step at 1,894.54 ms, boot screen at 2,792.41 ms (AP080=0: 1,653.91 and 2,571.98), copper list
  001a88, BPLCON0 b200, 3,503,463 instructions. The first three exceptions 8 now come at three moments, as with AP080=0. Left for Result: one run of main once T018 and T020 are merged.
- 2026-12-25 07:27: T018 and T020 complete (t020 at 11841db): **KICK PASS** to the boot screen, 2,792.42 ms, 3,503,046 instructions. With T020 in main this closes the task; main with
  T030 and T021 gets a run of its own before T040.

## Result

Bench: superproject branch `kicksim`, `sim/kick/` (its README has the options). Unmodified Kickstart 3.1 (40.68, A1200), 113.44 MHz, 2 MB chip RAM.

| Core | Command | Result |
|---|---|---|
| AP68040 (reference) | `sim/kick/run.sh AP080=0` | KICK PASS, first disk access (IDE) at 1,551.71 ms; boot screen (`+stop=9 +ide=0`) at 2,571.98 ms |
| AP68080, `boot` 3e2ab95 | `sim/kick/run.sh AP080=1` | KICK PASS, the same milestones in the same order, 1,793.53 ms |
| AP68080, main 1069a41 (T017, T018, T020, T028, T030) | `sim/kick/run.sh AP080=1 +stop=9 +ide=0` | KICK PASS, boot screen at 2,792.42 ms, 3,503,046 instructions |

The AP68080 is 9 % later at the boot screen; almost all of it is the ROM checksum with the caches off (T024). Not covered: a disk with data, IDE commands, DOS, Fast RAM with this core, the board.

## Kickstart 3.2 (2026-12-25)

The A1200 ROMs 47.111 (3.2.2) and 47.115 (3.2.3) with the core of T022 (31305a3), `+stop=9 +ide=0 +w_ms=6000`; both KICK PASS up to the boot screen. Milliseconds of Amiga time:

| ROM | First disk access, AP68080 | AP68040 | Boot screen, AP68080 | AP68040 |
|---|---|---|---|---|
| 3.2.2 | 1,934.95 | 1,674.80 | 2,812.43 | 2,571.95 |
| 3.2.3 | 1,935.06 | 1,674.77 | 2,812.43 | 2,571.94 |

The AP68080 was slower here for the ROM's checksum loop without the instruction cache, which T024 shortens. With T023, T024 and T036 (5e2e655) 3.2.3 is at its first disk access after 1113.34 ms
and at the boot screen after 1990.66 ms, KICK PASS.

