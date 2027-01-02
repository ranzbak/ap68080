#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""E13: the model with the clocks of the skeleton core that passed the clock gate (T012; doc/ARCHITECTURE.md sections 2, 3).
One pipe at 113.44 MHz, no fusing, 64 KB data cache.  Usage: skeleton.py <trace>   One line: speed against single issue at 56.7 MHz.
"overlapped" is the plan for T028, "T028" the core as it is then: the clocks that tb/asm/t_overlap.s measures, and AMMX uops
that wait for their registers (the rows before do not know them: too fast for AMMX code).
Not in it: replays (8 clocks) other than cache misses, extra clocks of microcode jumps and MOVEM."""
import sys, pipe, sweep
F = 113.44
D64 = dict(dc=(65536, 64, 4), fpu_native=True)
SH = {**{k: 2 for k in range(22, 28)}, 28: 3, 29: 3, 52: 2}              # shifts and rotates
built = dict(RX=2, mul=6, div=41, ammx=0, slow={**SH, 55: 5, 63: 4})      # 55 FPU, 63 AMMX
shifts = range(22, 28)
T028 = dict(RX=2, blocking=0, div=41, mul=3, ammx=3, wide=2, wide_st=5, slow={28: 1, 29: 1, 52: 4, 53: 2, 55: 5},
            lat={**{k: 1 for k in (17, 18, 19, 20, 21, *shifts)}, 28: 1, 29: 1}, cc_lat={**{k: 2 for k in (17, 18, 19, *shifts)}, 28: 2, 29: 2, 48: 4})
# T029: operations overlap (clocks to a reader of the result), the rest holds the CPU (clocks as measured, tb/asm/t_overlap.s)
FP = {"op": 5, "int": 19, "div": 71, "cond": 14, "store.s": 17, "store.d": 21, "store": 25, "crr": 18, "crw": 16, "load": lambda n: 17 + 3 * n, "save": lambda n: 16 + 7 * n}
T029 = {**T028, "slow": {**T028["slow"], 55: 0}, "fp": FP}
if __name__ == "__main__":
    n = sys.argv[1]; u = pipe.load(n, uop_mode=True); t = pipe.load(n)
    def ips(tr, P, f): return len(t) / pipe.run(tr, P, {}) * f
    ref = ips(u, sweep.base, sweep.F0)
    def one(L=5, DR=8, **kw): return f"{ips(t, sweep.cand(F, 1, 8, L, 1, DR, fuse=False, **{**D64, **kw}), F) / ref:.2f}"
    def but(**kw): return {**built, **kw}
    S = built["slow"]
    print(" | ".join([n.split("/")[-1][:-3], "planned " + one(DR=4), "built " + one(**built),
        "wrong prediction as planned " + one(**but(RX=0)), "decoder redirect 4 " + one(DR=4, **built),
        "shift +0 " + one(**but(slow={**S, **{k: 0 for k in range(22, 28)}})), "shift +1 " + one(**but(slow={**S, **{k: 1 for k in range(22, 28)}})),
        "mul 3 " + one(**but(mul=3)), "FPU +0 " + one(**but(slow={**S, 55: 0})), "AMMX +0 " + one(**but(slow={**S, 63: 0})),
        # units that work while others go on: only a reader of the result waits (blocking=0); shifts still hold one clock, FPU as planned
        "overlapped " + one(**but(blocking=0, ammx=4, slow={**{k: 1 for k in range(22, 28)}, 28: 2, 29: 2, 52: 2})),
        "T028 " + one(**T028), "T028 and FPU as planned " + one(**{**T028, "slow": {**T028["slow"], 55: 0}}),
        "T029 " + one(**T029), "T029, divide 38 clocks " + one(**{**T029, "fp": {**FP, "div": 38}}),
        "T029, stores 2 clocks " + one(**{**T029, "fp": {**FP, "store.s": 2, "store.d": 3, "store": 4}}),
        "T028 without waits for AMMX registers " + one(**{**T028, "wide": 0})]))
