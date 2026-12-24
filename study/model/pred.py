#!/usr/bin/env python3
"""E2: branch predictors on the traces: events per 1000 instructions that cost a refetch from execute (X),
a redirect at decode (D), and the share of branches.  Usage: pred.py <trace>..."""
import sys, pipe
V = [("today: gshare 1024, target cache 256 x 1, return stack 8", dict(bht=1024, dir="gshare", btb=256, btb_ways=1, ras=8, indirect=1)),
     ("bimodal 1024, 256 x 1, return stack 8",                    dict(bht=1024, dir="bimodal", btb=256, btb_ways=1, ras=8, indirect=1)),
     ("request: gshare 1024, 1024 in 4 ways, return stack 16",    dict(bht=1024, dir="gshare", btb=1024, btb_ways=4, ras=16, indirect=1)),
     ("gshare 4096, 1024 in 4 ways, return stack 16",             dict(bht=4096, dir="gshare", btb=1024, btb_ways=4, ras=16, indirect=1)),
     ("gshare 4096, 1024 direct mapped, return stack 16",         dict(bht=4096, dir="gshare", btb=1024, btb_ways=1, ras=16, indirect=1)),
     ("gshare 4096, 4096 in 4 ways, return stack 32",             dict(bht=4096, dir="gshare", btb=4096, btb_ways=4, ras=32, indirect=1)),
     ("as the request, register jumps not predicted",             dict(bht=1024, dir="gshare", btb=1024, btb_ways=4, ras=16, indirect=0)),
     ("as the request, no return stack",                          dict(bht=1024, dir="gshare", btb=1024, btb_ways=4, ras=0, indirect=1))]
trs = {n: pipe.load(n) for n in sys.argv[1:]}
print("| predictor | " + " | ".join(n.split("/")[-1][:-3] for n in trs) + " |"); print("|---|" + "---:|" * len(trs))
for title, kw in V:
    row = []
    for n, tr in trs.items():
        p = pipe.Pred(kw); x = d = 0
        for i in range(len(tr) - 1):
            if tr[i].br:
                r = p.step(tr[i], tr[i + 1].pc); x += r == 2; d += r == 1
        row.append(f"X {1000*x/len(tr):.1f} D {1000*d/len(tr):.1f}")
    print(f"| {title} | " + " | ".join(row) + " |")
print("branches per 1000 instructions: " + ", ".join(f"{n.split('/')[-1][:-3]} {1000*sum(1 for c in t if c.br)/len(t):.0f}" for n, t in trs.items()))
