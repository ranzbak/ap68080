# W308 Start from TG68K, WF68K30L, or from nothing

## Goal

Paul's question: can we start from the open-source core the 68080 is based on?

## Needs

none

## Reads

- `doc/ORIGIN.md`

## Files to create or change

- none

## Tests to write first

- none

## Acceptance

n/a

## If the gate fails

n/a

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

The 68080 is closed and descends from the Natami project's core; only the first Vampire board used TG68 (`doc/ORIGIN.md`, with sources). TG68K and WF68K30L execute each instruction over several clocks by design; nothing of their structure survives in a pipeline. From nothing would throw away the 68040 behaviour that the AP68040's tests pin down. The base is the AP68040's units and tests under a new pipeline.
