#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""E16 (T061): what each kind of fused pair brings to this core (the clocks of T029, skeleton.py), alone and all together, with one pipe
and with two, and with as many instructions a clock from the decoders as there are pipes, or without that limit.
Usage: fuse.py <trace>...    Percent fewer clocks than without fusing; behind it pairs per 1000 instructions."""
import sys, pipe, sweep, skeleton as S
PRM = ("mov+alu", "moveq+alu", "load+ext", "moveq+load(movz)", "ext+ext", "quad move/clr", "subq+bcc")
NEW = ("mov+alu mem", "load+alu", "cmp+bcc")
REG = ("mov+alu", "moveq+alu", "load+ext", "moveq+load(movz)", "ext+ext", "mov+alu mem", "load+alu")          # no new data path
ROWS = [(k, (k,)) for k in PRM + NEW] + [("all of the PRM", PRM), ("those without a new data path", REG), ("all", PRM + NEW)]
def par(W, FI, fuse): return {**sweep.cand(S.F, W, 8, 5, 1, 8, **{**S.D64, **S.T029, "FI": FI}), "fuse": fuse}     # (cand takes yes or no)
if __name__ == "__main__":
    for n in sys.argv[1:]:
        t = pipe.load(n); cols = [(1, 1), (1, 99), (2, 2), (2, 99)]
        base = [pipe.run(t, par(W, FI, ())) for W, FI in cols]
        print(f"\n{n.split('/')[-1][:-3]}: {len(t)} instructions; clocks without fusing, PIPES/decoders " + ", ".join(f"{W}/{'-' if FI > 9 else FI}: {b}" for (W, FI), b in zip(cols, base)))
        for name, f in ROWS:
            st = {}; r = [pipe.run(t, par(W, FI, f), st) for W, FI in cols]
            print(f"  {name:32s}" + "".join(f"{100 * (b - c) / b:7.2f}" for b, c in zip(base, r)) + f"   {1000 * sum(st['fused'].values()) / len(t):6.1f}")
