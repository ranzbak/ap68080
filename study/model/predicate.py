#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""E14: wrong predictions by kind of branch: Bcc.S over one instruction (the 68080 executes that one conditionally) against the rest.
Usage: predicate.py <trace>   The predictor is the gshare of E2b, 4096 counters; per 1000 instructions."""
import sys, collections, pipe, sweep
t = pipe.load(sys.argv[1]); P = sweep.cand(113.44, 1, 8, 5, 1, 8, fuse=False); pr = pipe.Pred(P)
ln = {c.pc: c.ln for c in t}                                  # instructions seen anywhere in the trace
simple = {c.pc for c in t if c.n == 1 and not c.br}           # one uop, no branch
memst = {c.pc for c in t if c.st}
tot = collections.Counter(); bad = collections.Counter(); where = collections.Counter()
for c, d in zip(t, t[1:]):
    if not c.br: continue
    r = pr.step(c, d.pc) == 2; seq = c.pc + c.ln; w = c.w0
    k = "other"
    if c.br == 1:
        k = "Bcc"
        if (w >> 12) == 6 and c.ln == 2 and (w & 0xFF) not in (0, 0xFF):
            tg = c.pc + 2 + ((w & 0xFF) ^ 0x80) - 0x80
            if seq in ln and tg == seq + ln[seq] and seq in simple: k = "Bcc.S over one" + (" store" if seq in memst else "")
            elif tg > seq and seq not in ln and tg - seq <= 6: k = "Bcc.S over 2-6 bytes never executed"
    tot[k] += 1; bad[k] += r
    if r: where[c.pc] += 1
n = len(t) / 1000
print(sys.argv[1].split("/")[-1], "; ".join(f"{k}: {tot[k]/n:.1f} branches, {bad[k]/n:.2f} wrong" for k in sorted(tot)),
      "; the 10 worst branches hold", f"{100*sum(v for _, v in where.most_common(10))/max(1,sum(where.values())):.0f} % of the wrong ones")
