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

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
