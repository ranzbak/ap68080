#!/usr/bin/env python3
"""E2d: misses per 1000 instructions by the rule for the way of the next line (4 ways, 64-byte lines; data 64 KB, code 32 KB).
Usage: way.py <trace>...    all: one turn for all sets, moved by every fill; set: a turn for each set; LRU"""
import sys, pipe
def misses(acc, sets, rule, alloc):
    way = [[None] * 4 for _ in range(sets)]; turn = [0] * sets; age = [[0, 1, 2, 3] for _ in range(sets)]; m = 0
    for a, w in acc:
        l = a >> 6; k = l % sets; c = way[k]
        if l in c:
            if rule == "LRU": x = c.index(l); age[k].remove(x); age[k].append(x)
            continue
        if w and not alloc: continue                 # a store in write-through mode takes no line
        m += 1
        if rule == "LRU": x = age[k].pop(0); age[k].append(x)
        else: t = 0 if rule == "all" else k; x = turn[t]; turn[t] = (x + 1) & 3
        c[x] = l
    return m
print("| trace | | lines used | all | set | LRU |\n|---|---|---:|---:|---:|---:|")
for f in sys.argv[1:]:
    tr = pipe.load(f)
    data = [x for i in tr for x in i.addrs]; code = [(i.pc, 0) for i in tr]
    for name, acc, sets, alloc in (("data, copyback", data, 256, 1), ("data, write-through", data, 256, 0), ("code", code, 128, 1)):
        r = [misses(acc, sets, rule, alloc) for rule in ("all", "set", "LRU")]
        print(f"| {f.split('/')[-1][:-3]} | {name} | {len({a >> 6 for a, w in acc})} | " + " | ".join(f"{1000 * m / len(tr):.3f} ({m})" for m in r) + " |", flush=True)
