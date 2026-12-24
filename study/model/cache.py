#!/usr/bin/env python3
"""E3: data and instruction cache misses per 1000 instructions on the traces, by size and line length (4 ways, LRU).
Usage: cache.py <trace>...   Stores count as accesses that allocate (worst case)."""
import sys, pipe
trs = {n: pipe.load(n) for n in sys.argv[1:]}
print("| cache | " + " | ".join(n.split("/")[-1][:-3] for n in trs) + " |"); print("|---|" + "---:|" * len(trs))
for kind in "DI":
    for size in (16, 32, 64, 128):
        for line in (16, 64):
            if kind == "I" and size > 32: continue
            row = []
            for n, tr in trs.items():
                c = pipe.Cache(size * 1024, line, 4); m = 0
                for i in tr:
                    if kind == "D":
                        for a, w in i.addrs: m += not c.hit(a)
                    else: m += not c.hit(i.pc)
                row.append(f"{1000*m/len(tr):.2f}")
            print(f"| {kind} {size} KB, {line}-byte lines | " + " | ".join(row) + " |")
