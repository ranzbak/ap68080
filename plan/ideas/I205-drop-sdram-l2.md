# I205 Remove the SDRAM controller's second-level CPU cache

## Goal

Save 1,048 LUTs in the superproject once the 64 KB data cache makes it redundant.

## Needs

see Result

## Reads

- `doc/MEMORY.md` section 5

## Files to create or change

- not decided

## Tests to write first

- not decided

## Acceptance

not decided

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

It also does write combining and chip RAM coherency (project note `lutsave-branch`). Measure after T042.

26 December 2026: `SDRAM_L2=0` (superproject) drops only the storage. The memory test of the whole machine passes, 4 legs of 4, but reads of Turbo chip RAM that is read again cost 25 to 61 % more clocks (table in I223).
So the storage stays until the data cache holds chip RAM (I223).

`sim/sdram_coherency/ways.sh` (20 rounds), errors today and without the storage: a chipset read right behind a CPU write gets the old value 2 and 20 times of 20 with nothing else going on, 0 and 6 with other traffic
(always late, never lost). Fast RAM, blitter lines, Kickstart reads: none in either. So it is not only slower: a second reason to keep it until chip RAM writes are waited for.
