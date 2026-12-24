#!/usr/bin/env python3
"""E1..E4: candidate pipelines on the traces.  Usage: sweep.py <trace>...   (see study/README.md)
Speed = instructions per second relative to the model of today's core (single issue, 56.7 MHz).
Memory times are constant in ns (a cold line: 458 ns measured on the board bench for 16 bytes; 64-byte lines 700 ns, estimated)."""
import sys, pipe
F0 = 56.72
def cand(f, W, FE, L, TB, DR, big=True, fuse=True, M=1, ras=16, btb=1024, ways=4, ind=1, dirp="gshare", bht=4096, brf=1, ccs=0, fpu_native=False, **kw):
    k = f / F0
    P = dict(W=W, L=L, FE=FE, FB=16, M=M, TB=TB, DR=DR, RX=0,
             dc=(131072, 64, 4) if big else (16384, 16, 4), ic=(32768, 64, 4) if big else (16384, 16, 4),
             imiss=round((700 if big else 458) * f / 1000), dmiss=round((700 if big else 458) * f / 1000), st_alloc=0 if big else 1,
             bht=bht, dir=dirp, btb=btb, btb_ways=ways, ras=ras, indirect=ind,
             fuse=("mov+alu", "moveq+alu", "load+ext", "moveq+load(movz)", "ext+ext", "quad move/clr", "subq+bcc") if fuse else (),
             br_first=brf, mul=round(2 * k), div=round(20 * k), fpu=1.0 if fpu_native else k, ammx=1,
             slow={24: 1, 25: 1, 22: 1, 23: 1, 26: 1, 27: 1, 52: 2} if f < 60 else {52: 2}, blocking=1, LU=0, LUA=0, cc_same=ccs, tk_ends=1)
    P.update(kw); return P
base = pipe.ap040(); base.update(dmiss=round(458 * F0 / 1000), imiss=round(458 * F0 / 1000))
C = [
 ("today's core, single issue, 56.7 MHz (reference)",        F0, base),
 ("A  56.7 MHz, today's depth, 2 pipes + fusing",            F0, cand(F0, 2, 6, 3, 1, 3, big=False)),
 ("A' same with 128/32 KB caches",                           F0, cand(F0, 2, 6, 3, 1, 3)),
 ("B1 85 MHz, 1 pipe, no fusing",                            85.1, cand(85.1, 1, 6, 3, 1, 3, fuse=False)),
 ("B2 85 MHz, 1 pipe + fusing",                              85.1, cand(85.1, 1, 6, 3, 1, 3)),
 ("B3 85 MHz, 2 pipes + fusing",                             85.1, cand(85.1, 2, 6, 3, 1, 3)),
 ("B4 85 MHz, 3 pipes + fusing",                             85.1, cand(85.1, 3, 6, 3, 1, 3)),
 ("C1 113.5 MHz, 1 pipe, no fusing",                         113.5, cand(113.5, 1, 8, 4, 1, 4, fuse=False)),
 ("C2 113.5 MHz, 1 pipe + fusing",                           113.5, cand(113.5, 1, 8, 4, 1, 4)),
 ("C3 113.5 MHz, 2 pipes + fusing",                          113.5, cand(113.5, 2, 8, 4, 1, 4)),
 ("C4 113.5 MHz, 3 pipes + fusing (the request)",            113.5, cand(113.5, 3, 8, 4, 1, 4)),
 ("C5 as C4, two memory addresses per clock",                113.5, cand(113.5, 3, 8, 4, 1, 4, M=2)),
 ("C6 as C4, 32 instruction bytes per clock",                113.5, cand(113.5, 3, 8, 4, 1, 4, FB=32)),
 ("C7 as C3, branch resolved with its compare (same clock)", 113.5, cand(113.5, 2, 8, 4, 1, 4, ccs=1, brf=0)),
 ("C8 as C3, load data one clock later (3-clock cache)",     113.5, cand(113.5, 2, 8, 5, 1, 4)),
 ("C9 as C3, 16 KB caches with 16-byte lines",               113.5, cand(113.5, 2, 8, 4, 1, 4, big=False)),
 ("C10 as C3, FPU at full clock (re-pipelined FPU)",         113.5, cand(113.5, 2, 8, 4, 1, 4, fpu_native=True)),
]
if __name__ == "__main__":
    names = sys.argv[1:]; trs = {}
    for n in names: trs[n] = (pipe.load(n, uop_mode=True), pipe.load(n))
    print("| candidate | " + " | ".join(n.split("/")[-1].replace(".tr", "") for n in names) + " |"); print("|---|" + "---:|" * len(names))
    ref = {}
    for (title, f, P) in C:
        row = []
        for n in names:
            u, ins = trs[n]; st = {}
            cl = pipe.run(u if P is base else ins, P, st)
            ips = len(ins) / cl * f
            if P is base: ref[n] = ips
            row.append(f"{ips/ref[n]:.2f} (IPC {len(ins)/cl:.2f})")
            if "--detail" in sys.argv: pass
        print(f"| {title} | " + " | ".join(row) + " |")
    # fusing and group statistics on the request's shape
    for n in names:
        u, ins = trs[n]; st = {}
        pipe.run(ins, C[10][2], st); g = st["groups"]; tot = sum(g.values())
        fz = sum(st["fused"].values())
        print(f"{n.split('/')[-1]}: groups of 1/2/3 slots: " + "/".join(f"{100*g[k]/tot:.0f} %" for k in (1, 2, 3)) +
              f"; fused pairs {100*2*fz/len(ins):.1f} % of instructions ({dict(st['fused'])}); clocks with 6 instructions: {100*st['six']/tot:.3f} %; lost: {dict(st['lost'].most_common(5))}")
