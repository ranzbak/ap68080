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

- One module, `rtl/ap68080_fetch.sv`, with the predecoder in `ap68080_predec.sv` and the RAM wrappers of trap V4 in
  `ap68080_ram.sv` (new; T011 needs them too).
- Next-address loop as in `x_btc.sv` with `LOOP=2`: the RAM output is compared and registered, the target is chosen
  in the next clock. Only the branch cache and the direction table hang on the late address; tags and data are
  read one register later.
- Window: not the shifter of `x_ifq.sv`. Blocks stay aligned, a read pointer moves, two rows of registers with a queue
  of 8 rows in distributed RAM behind them. The only feedback is pointer, length multiplexer, add, row enable.
- Lengths over 5 words, and those that need a word of another line, are marked 0; D1 works them out in 9 clocks with
  the same predecoder.
- Fits through a wrapper with a register at every port (`syn/fetch_fit.sv`), or the stall and redirect paths would
  not be timed.

## Progress

- 2026-12-24: RTL, bench, lint, documents. Faults the bench found in the RTL: the block after a miss was fetched even
  with the queue full (overflow); an instruction D1 had given out before it refused a prediction was lost under a stall
  (found by reading).
- 2026-12-24: planted faults, each in a copy of the tree, 20 seeds of 5000 instructions. All caught:

  | Planted fault | Caught |
  |---|---|
  | predecode bits kept on refill (written only the first time) | PIPES=1 seed 1 clock 1587: pc 00016fcc (f248): 1 words, should be 3 |
  | window moves 4 words for a 10-byte instruction | PIPES=1 seed 1 clock 639: instruction 4: pc 00010ff4, should be 00010ff6 |
  | return stack not repaired after a flush | PIPES=1 seed 21 clock 42539: too many returns mispredicted |
  | invalidation does not clear the tag | PIPES=1 seed 8 clock 5950: pc 00017172: word at 00017172 is 4ef8, memory has 2f6c |
  | a line invalidated during its fill is kept | PIPES=1 seed 5 clock 15746: pc 00015d7c: word at 00015d80 is d141, memory has 81b4 |
  | after a miss fetch goes on behind the block, not at its predicted target | PIPES=1 seed 1 clock 6305: instruction 1109: pc 04014010, should be 0001006e |
  | impossible predictions not refused in D1 | PIPES=1 seed 1 clock 15236: instruction 3447: pc 000134b6, should be 00012fb0 |
  | index extension in the next line taken as known | PIPES=1 seed 2 clock 7580: pc 00018c9e (21b0): 5 words, should be 3 |
  | one block more in flight than the queue holds | PIPES=1 seed 3 clock 9747: instruction 829: pc 00017d50, should be 00017cd0 |
  | second slot issued behind a taken branch | PIPES=2 seed 1 clock 2181: instruction 261: pc 04016b74, should be 04016b5e |
  | stale entry not removed from the branch cache (refused again and again) | PIPES=1 seed 1 clock 19235: nothing executed for 4000 clocks |

  The first two forms of the bench missed two of them: the plant for the predecode bits left zeros (length unknown,
  which D1 repairs) and was replaced by one that keeps old bits; a line invalidated during its own fill
  never happened until the bench sent a wrong path into the function it is about to change.
- 2026-12-24: `syn/gate_t010.sh` written.
- 2026-12-24: gate run on the VM at 2c17536 (numbers under Result). 25 messages in each log: 24 waived in
  `syn/log_waivers.txt`, one register removed from the RTL (`f1_is`, a copy of `f1_v`).
- 2026-12-24: `main` merged (T001, T002). Bench: inputs change away from the clock edge (trap B11).
- 2026-12-24: all 11 planted faults repeated on the changed bench (2b9370f, new copies of the tree, 20 seeds each): all
  caught, each at the same seed and clock and with the same message as in the table above. The bench needed no change;
  without a plant it passes the same seeds.

## Result

Commits 4813d85 (RTL, bench), 332eced (fit wrapper, gate, documents), 2c17536 (faults), and the merge of `main` with
the clean-up after the gate. The fits are of 2c17536; since then only `f1_is` left the RTL, which Vivado had removed
itself.

```
tb/run_unit.sh fetch +seeds=20                              PASS (after the merge)
tb/run_unit.sh fetch PIPES=2 +seeds=20                      PASS (after the merge)
tb/run_unit.sh fetch PIPES=2 IC_KB=8 BTC_N=64 +seeds=20     PASS (after the merge)
the same three and PIPES=1 IC_KB=8 BTC_N=64, VM, 402 seeds each (1-2, 1000-1399)    PASS (2c17536)
tb/lint.sh                                                  LINT PASS
```

Fits on the VM (`syn/gate_t010.sh`, top `fetch_fit`: a register at every port), 15 block RAM tiles each:

| Fit | Period | WNS | Reaches | LUTs | Levels |
|---|---:|---:|---:|---:|---:|
| `fetch_p1` | 8.815 | +1.394 | 7.42 | 2,731 | 7 |
| `fetch_p1_73` | 7.315 | +0.794 | 6.52 | 2,738 | 7 |
| `fetch_p1_d85` | 8.815 | +1.729 | 7.09 | 2,731 | 7 |
| `fetch_p2` | 8.815 | +0.200 | 8.62 | 3,103 | 9 |
| `fetch_p2_d85` | 8.815 | +0.095 | 8.72 | 3,102 | 10 |

- One pipe: the fit at 8.815 is 0.1 ns under the +1.5 written above. Fitted for 7.315 ns the same RTL reaches 6.52 ns,
  +2.29 ns against 8.815, and "it meets 7.3 ns" is what the mark means (`doc/BUDGET.md` section 4). The main session
  passed the gate on that. The worst path at 8.815 is in the predecoder at line fill, not a loop.
- Two pipes: +0.200, under +0.3: recorded for T062, with what would shorten it. Worst path: read pointer to the write
  enable of the window queue, 8.1 ns, 78 % of it routing. `fetch_p2_d85` has 10 levels, one over the rule of 9.
- `syn/check_log.sh` on the logs of 2c17536: one message left, `f1_is_reg`, whose register is gone from the RTL now.

Not checked: the log of a fit without `f1_is`; the unit inside a core (T012).
