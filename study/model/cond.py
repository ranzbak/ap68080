#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""E14: what it brings to execute Bcc.S over one instruction as a conditional instruction, as the 68080 does.  Usage: cond.py <trace>
Speed against single issue at 56.7 MHz.  Such a branch costs its own clock, never a wrong prediction, and leaves the predictor alone.
Not in it: a clock lost for the instruction that is skipped, and any new wait for the flags."""
import sys, pipe, sweep
n = sys.argv[1]; u = pipe.load(n, uop_mode=True); t = pipe.load(n); F = 113.44
ln = {c.pc: c.ln for c in t}; simple = {c.pc for c in t if c.n == 1 and not c.br}; store = {c.pc for c in t if c.st}
def over(c, stores):
    d = c.w0 & 0xFF; q = c.pc + c.ln
    return c.br == 1 and c.w0 >> 12 == 6 and c.ln == 2 and 0 < d < 0x80 and q in simple and d == ln[q] and (stores or q not in store)
step = pipe.Pred.step
def ips(tr, P, f, stores=None):
    pipe.Pred.step = step if stores is None else lambda s, c, npc: 0 if over(c, stores) else step(s, c, npc)
    return len(t) / pipe.run(tr, P, {}) * f
ref = ips(u, sweep.base, sweep.F0)
SH = {**{k: 2 for k in range(22, 28)}, 28: 3, 29: 3, 52: 2}
D = dict(dc=(65536, 64, 4), fpu_native=True)
built = sweep.cand(F, 1, 8, 5, 1, 8, fuse=False, **D, RX=2, mul=6, div=41, ammx=0, slow={**SH, 55: 5, 63: 4})
lap = sweep.cand(F, 1, 8, 5, 1, 8, fuse=False, **D, RX=2, mul=6, div=41, blocking=0, ammx=4, slow={**{k: 1 for k in range(22, 28)}, 28: 2, 29: 2, 52: 2})
print(n.split("/")[-1][:-3], *(f"| {w}: {ips(t, P, F)/ref:.2f}, conditional without stores {ips(t, P, F, False)/ref:.2f}, with stores {ips(t, P, F, True)/ref:.2f}" for w, P in (("built", built), ("overlapped", lap))))
