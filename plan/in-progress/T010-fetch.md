# T010 Fetch unit: I-cache, predecode, window, branch cache

## Goal

Stages F1 to F4 and the window of D1 as one module that delivers instructions with their PC and prediction, for one or two slots, at 8.815 ns.

## Needs

T002

## Reads

- `doc/ARCHITECTURE.md` sections 2, 3 (flushes), 7
- `doc/INTERFACES.md` section 2 (`fq_t`, `dslot_t`)
- `doc/MEMORY.md` sections 2 and 4
- `doc/BUDGET.md` section 4
- `study/rtl/x_ifq.sv`, `study/rtl/x_btc.sv` (the trials that met timing: keep their register placement)
- `study/README.md` E2b, E6, E7
- `doc/TRAPS.md` T1-T5, V4
- AP68040 `rtl/ap68040_fetch.sv` for the prediction rules that were found on real code (register-call prediction, return stack repair)

## Files to create or change

- `rtl/ap68080_fetch.sv`: parameters `PIPES`, `IC_KB`, `BTC_N`, `BTC_WAYS`, `BHT_N`, `RAS_N`
- `rtl/ap68080_predec.sv` from `ap68040_predec.sv`: 4 bits per word, computed when a line is filled
- `tb/unit/tb_fetch.sv`, `tb/unit/fetch_model.py` (golden stream)

## Tests to write first

- `tb/unit/tb_fetch.sv`: a memory with a random but valid instruction stream (lengths from `tools/isa.py`), random taken branches, random redirects from a fake execute stage, random stalls, random line invalidations. Checker: the sequence of (pc, words) delivered equals the golden stream; no instruction is delivered twice or skipped; after an invalidation the old words never appear.
- Planted faults that the checker must catch before it counts (run each once, list in Result): predecode bits not cleared on line refill; window shift by the wrong length for a 10-byte instruction; return stack not repaired after a flush

## Acceptance

```
tb/run_unit.sh fetch +seeds=200                # PASS, both with PIPES=1 and PIPES=2 (two builds)
tb/lint.sh
```
On the VM (ask the main session to start the run):
```
syn/ooc.sh fetch_p1 ap68080_fetch 8.815 PIPES=1     # WNS >= +1.5 ns, <= 2,900 LUTs, 15 block RAM tiles at most
syn/ooc.sh fetch_p2 ap68080_fetch 8.815 PIPES=2     # WNS recorded; >= +0.3 ns
syn/check_log.sh build/syn/fetch_p1/vivado.log
```

## If the gate fails

`PIPES=1` under +1.5 ns: move the window shift amount into a register one stage earlier (the trial's worst path is the shift enable, 76 % routing) and report the cost in bubbles. `PIPES=2` under +0.3 ns: record it; it is evidence for T062, not a failure of this task.

## Plan

(the implementer writes the plan here before starting)

## Progress

(dated lines, only added to)

## Result

(test command, result, commit hash)
