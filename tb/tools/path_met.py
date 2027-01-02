#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Did the directed cases of t_path_*.s (T087) really come?  Counts them in what the bench prints with +commits +trace.

  tb/tools/path_met.py build/<program>.hex < log          log: $(tb/build_sim.sh) +prog=build/<program>.hex +commits +trace ...

Printed: for the stores of AMMX registers, how many clocks they leave behind the last step that writes their data, by width;
and for the instructions behind the marker MOVEA.L A5,A5 (t_path_fill.i), how many clocks they leave after the last long word of a data line has come
(below 0: in front of it), by what they do.  The times are those of the commits: the same for both, so the differences are those of issue.
"""
import collections
import re
import sys

words = [int(x, 16) for x in open(sys.argv[1])]
w = lambda a: words[(a & 0xFFFFF) >> 1]
STORE = {0x04, 0x05, 0x24, 0x25, 0x26, 0x45, 0x44}
PACK = {0x06, 0x07, 0x46, 0x47}
PAIR = {0x02, 0x03, 0x1C, 0x1D, 0x1E, 0x60, 0x61, 0x62, 0x63, 0x64}
last, dist = {}, {64: collections.Counter(), 128: collections.Counter()}
beats, ends, acc = [], [], []
mark = False
prev = None
for l in sys.stdin:
    m = re.match(r' *(\d+) BUS RD a=(\w+) d=\w+ be=\d+ fc=([15])', l)
    if m:
        c, a = int(m[1]), int(m[2], 16)
        if beats and beats[-1][1] >> 6 != a >> 6: beats = []
        beats.append((c, a))
        if len(beats) == 16: ends.append((c, a >> 6)); beats = []
        continue
    m = re.match(r' *(\d+) C\d (\w{8}) (\w{4})(.*)', l)
    if not m: continue
    c, pc, op = int(m[1]), int(m[2], 16), int(m[3], 16)
    if op == 0x2A4D: mark = True; prev = pc; continue
    if mark and pc != prev:
        acc.append((c, op, w(pc + 2))); mark = False
    first = pc != prev
    prev = pc
    if op >> 9 != 0x7F: continue
    x = w(pc + 2)
    code, b, d = x & 0xFF, x >> 12 | (op >> 7 & 1) << 4, x >> 8 & 15 | (op >> 6 & 1) << 4
    v = 128 if code & 0x40 else 64
    if (code in STORE or code in PACK) and op >> 3 & 7 > 1:
        regs = [b] + ([d] if code in PACK else [])
        t = max((last.get((v, r), -99) for r in regs))
        if first and c - t < 12: dist[v][c - t] += 1
    elif code in STORE: last[v, op & 7 | (op >> 3 & 1) << 3 | (op >> 8 & 1) << 4] = c
    else:
        last[v, d] = c
        if code in PAIR: last[v, d | 1] = c
for v in (64, 128):
    if dist[v]: print('store of a %d-bit register, clocks behind the step that wrote it: ' % v + ', '.join('%d: %d' % k for k in sorted(dist[v].items())))
kinds = collections.defaultdict(collections.Counter)
i = 0
for c, op, x in acc:
    while i < len(ends) and ends[i][0] < c - 40: i += 1
    n = [c - e for e, _ in ends[i:i + 3] if -60 < c - e < 40]
    k = ('AMMX %02x' % (x & 0xFF) if op >> 9 == 0x7F else 'FPU %04x' % x if op >> 9 == 0x79 else 'integer') + (' (a%d)' % (op & 7))
    kinds[k][min(n, key=abs) if n else None] += 1
for k in sorted(kinds):
    near = {d: n for d, n in kinds[k].items() if d is not None and -8 <= d <= 8}
    print('%-16s around the end of a fill, clocks: %s; farther away %d' % (k, ', '.join('%d: %d' % q for q in sorted(near.items())), sum(kinds[k].values()) - sum(near.values())))
