# T050 Netlist regression and build checks

## Goal

What synthesis changes is caught before the board: the synthesised netlist runs the tests.

## Needs

T019

## Reads

- `doc/VERIFICATION.md` section 6
- `doc/TRAPS.md` V1-V7

## Files to create or change

- `syn/netlist_regress.sh`, `syn/check_util.py`, `syn/budget.json`

## Tests to write first

- A known trap put back on purpose (an implicit net in a generate block, V1): the netlist run must fail while the RTL run passes

## Acceptance

On the VM:
```
syn/netlist_regress.sh          # directed set and 200 random seeds on the post-synthesis functional netlist: all pass
```

## If the gate fails

If the netlist simulation is too slow for the whole set, run the directed set on the netlist and state the reduced random count.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
