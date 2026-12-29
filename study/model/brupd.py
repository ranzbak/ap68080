#!/usr/bin/env python3
"""T084: which branches may write the direction table, on the traces.  The table and the history of rtl/ap68080_fetch.sv, updated at once.
Two conditional branches are taken as resolved in clocks one behind the other if at most one instruction, a one-clock one, lies between them
(pipe.py's CMP_FUSE; the second is a late branch then).  Usage: brupd.py <trace>...  Prints wrong conditional branches per 1000 instructions.
This takes too many for neighbours (no stalls), so the first column is an upper bound: in simulation Dhrystone does not change."""
import sys, collections, pipe
HW = 9; M = (1 << HW) - 1
def run(tr, rule):
    ctr = {}; gh = ghp = 0; btc = collections.defaultdict(lambda: [None] * 4); rr = 0; wrong = 0; before = -9; pend = None; lost = 0
    for i in range(len(tr) - 1):
        c = tr[i]
        if not c.br: continue
        last = c.pc + c.ln - 2; taken = tr[i + 1].pc != c.pc + c.ln; s = btc[last >> 4 & 255]; known = last in s
        if c.br == 1:
            k = ((last >> 4 & M) ^ ghp, last >> 1 & 7); v = ctr.get(k, 1); bad = (known and v >= 2) != taken
            wrong += bad
            if known or taken:
                gap = i - before; late = i > 0 and tr[i - 1].op in pipe.CMP_FUSE and tr[i - 1].ccw and not tr[i - 1].br
                behind = gap == 1 or (gap == 2 and late)
                train = lambda k, t: ctr.__setitem__(k, min(3, ctr.get(k, 1) + 1) if t else max(0, ctr.get(k, 1) - 1))
                if not behind or rule == 'all': train(k, taken); before = i
                elif bad and (rule == 'wrong' or not late): train(k, taken); before = i      # ('today', not late: the one in front loses its turn; not modelled)
                else: lost += 1
        if taken:
            if not known: s[rr] = last; rr = (rr + 1) & 3
            ghp = gh; gh = ((gh << 2) ^ (last >> 1)) & M
    return 1000 * wrong / len(tr), 1000 * lost / len(tr)
print("| trace | before T084 | only the wrong ones | every one (T084) | not trained before |"); print("|---|---:|---:|---:|---:|")
for n in sys.argv[1:]:
    tr = pipe.load(n); r = {k: run(tr, k) for k in ('today', 'wrong', 'all')}
    print(f"| {n.split('/')[-1][:-3]} | {r['today'][0]:.2f} | {r['wrong'][0]:.2f} | {r['all'][0]:.2f} | {r['today'][1]:.1f} |", flush=True)
