#!/usr/bin/env python3
"""Which rule keeps instructions apart (PIPES=2): pairs.py <log of a run with +pairlog> [n]

Between the n-th STAMP (1) and the next one: what RR did in each clock; the reason for every instruction that went alone, by form; and an upper bound for each
rule that could be relaxed: the records that left the queue are paired once more, in their order, without the rule.  A group less is at most a clock less.
"""
import collections, re, sys
C = collections.Counter
RR = {'1': 'group of one', '2': 'group of two', 'K': 'kill, replay, data cache', 'E': 'nothing came', 'U': 'a unit', 'Q': 'sum of an ADDQ', 'L': 'late result', 'A': 'result as address'}

def form(op):
    """The operation word without its registers."""
    m = 'Dn An (An) (An)+ -(An) d16(An) d8(An,Xn) abs.w abs.l d16(PC) d8(PC,Xn) #'.split()
    ea = lambda x, r: m[x if x < 7 else min(7 + r, 11)]
    t, e = op >> 12, ea(op >> 3 & 7, op & 7)
    if 1 <= t <= 3: return 'MOVE.%s %s,%s' % (' BLW'[t], e, ea(op >> 6 & 7, op >> 9 & 7))
    if t == 5: return 'DBcc' if op >> 3 & 31 == 25 else 'Scc ' + e if op >> 6 & 3 == 3 else 'ADDQ/SUBQ ' + e
    if t == 6: return {0: 'BRA', 1: 'BSR'}.get(op >> 8 & 15, 'Bcc')
    if t == 7: return 'MOVEQ'
    if t == 4:
        for k, v, n in ((0xFFFF, 0x4E75, 'RTS'), (0xFFC0, 0x4E80, 'JSR ' + e), (0xFFC0, 0x4EC0, 'JMP ' + e), (0xF1C0, 0x41C0, 'LEA ' + e), (0xFF00, 0x4A00, 'TST ' + e), (0xFF00, 0x4200, 'CLR ' + e),
                        (0xFFF8, 0x4840, 'SWAP'), (0xFFC0, 0x4840, 'PEA ' + e), (0xFEB8, 0x4880, 'EXT'), (0xFB80, 0x4880, 'MOVEM ' + e), (0xFFF8, 0x49C0, 'EXTB'), (0xFF00, 0x4400, 'NEG ' + e), (0xFF00, 0x4600, 'NOT ' + e)):
            if op & k == v: return n
        return '%04x' % op
    if t in (8, 9, 11, 12, 13):
        n = {8: 'OR', 9: 'SUB', 11: 'CMP', 12: 'AND', 13: 'ADD'}[t]; o = op >> 6 & 7
        if o & 3 == 3: return ('DIV ' if t == 8 else 'MUL ' if t == 12 else n + 'A ') + e
        return n + (' %s,Dn' % e if o < 4 else ' Dn,' + e if t != 11 else ' Dn,%s (EOR)' % e)
    if t == 14: return 'shift'
    return {0: 'immediate/bit ' + e, 15: 'FPU/AMMX', 10: 'line A'}[t]

class Rec:
    def __init__(s, l):
        k, s.pc, s.op, st, f, r, f0, f1, fx, s.why = l[1:]
        s.second = k == '1'; s.pc = int(s.pc, 16); s.op = int(s.op, 16)
        s.st, s.br, s.pred = (c == '1' for c in st)
        f = f[-8:]
        s.ok, s.s0, s.s1, s.ad, s.ix, s.aq, s.frd, s.fwr = (c == '1' for c in f)
        s.u = [x for x, c in zip((f0, f1, fx), r) if c == '1']; s.w = [x for x, c in zip((f0, f1), r[3:]) if c == '1']

def movea(a): return a.op & 0xF1F0 == 0x2040 and a.op >> 9 & 7 != 7                   # MOVEA.L Rn,An
def base(b, r):
    """b has the address register r as the base of an operand (An) or d16(An), and nowhere else"""
    s, d = (b.op >> 3 & 7, b.op & 7), (b.op >> 6 & 7, b.op >> 9 & 7)
    us = [s] + ([d] if 1 <= b.op >> 12 <= 3 else [(0, d[1])])
    return b.ad and b.op >> 12 in (1, 2, 3, 4, 8, 9, 11, 12, 13) and any(m in (2, 5) and n == r for m, n in us) and not any(m in (1, 3, 4, 6) and n == r for m, n in us)
def const(a, b):
    """a is a MOVEQ whose register is b's operand that may be a constant, and nothing else of b"""
    r, s = a.op >> 9 & 7, (b.op >> 3 & 7, b.op & 7); t = b.op >> 12
    if a.op >> 12 != 7 or s != (0, r): 
        return a.op >> 12 == 7 and t in (8, 9, 12, 13) and b.op >> 8 & 1 and b.op >> 6 & 3 != 3 and s[0] > 1 and b.op >> 9 & 7 == r and s[0] != 6
    return t in (1, 2, 3) and (b.op >> 6 & 7) < 6 or t in (8, 9, 11, 12, 13) and b.op >> 9 & 7 != r

def last(a):
    """a is MOVE from memory to memory or PEA: two uops, whose last one is a store like any other.  The address registers it writes, or None"""
    ms, rs, md, rd = a.op >> 3 & 7, a.op & 7, a.op >> 6 & 7, a.op >> 9 & 7
    if 1 <= a.op >> 12 <= 3 and md > 1 and ms > 1 and (ms, rs) != (7, 4): return {'%x' % (8 + r) for m, r in ((ms, rs), (md, rd)) if m in (3, 4)}
    if a.op & 0xFFC0 == 0x4840 and ms > 1: return {'f'}

def why(a, b, relax):
    """The rule that keeps a and b apart, '' if none does; relax: names of rules that do not count"""
    lu = last(a) if 'lu' in relax and not a.ok else None
    if not a.ok and lu is None: return 'alone0'
    if lu is not None:
        if not b.s1: return 'alone1'
        if b.ad and not b.aq: return 'ad'
        return 'reg' if lu & set(b.u) else ''
    if a.st and not a.s0 and 'st' not in relax: return 'st'
    if a.br and not a.s0 and 'tk' not in relax: return 'tk'
    if not a.s0 and not a.st and not a.br: return 'alone0'
    if a.why in 'ql' and not a.second and a.why not in relax and not a.br: return a.why
    if not b.s1 and not (b.ok and 's1' in relax): return 's1' if b.ok else 'alone1'
    if a.ad and b.ad and not (a.aq and not b.ix) and not (b.aq and not a.ix) and \
       not ('ma' in relax and (movea(a) and not b.ix or movea(b) and not a.ix)) and 'ad' not in relax: return 'ad'
    if a.br and b.br: return 'br2'
    h = set(a.w) & set(b.u)
    if 'af' in relax and a.aq and not b.ix and base(b, a.op & 7): h = 0
    if 'mq' in relax and const(a, b): h = 0
    if h and 'reg' not in relax: return 'reg'
    if a.fwr and b.frd and not (b.br and not b.w): return 'flg'
    return ''

def groups(rs, relax):
    n = i = 0
    while i < len(rs):
        i += 2 if i + 1 < len(rs) and not why(rs[i], rs[i + 1], relax) else 1; n += 1
    return n

if __name__ == '__main__':
    k, want = 0, int(sys.argv[2]) if len(sys.argv) > 2 else 1
    rs, rr, cyc = [], C(), []
    for l in open(sys.argv[1], errors='replace'):
        w = l.split()
        if l.startswith('STAMP'): k += 1; cyc.append(int(re.search(r'cycles=(\d+)', l)[1]))
        elif k != want: pass
        elif l.startswith('R '): rr[w[1]] += 1
        elif l.startswith('Q '): rs.append(Rec(w))
        elif l.startswith('QF') and rs: pass
    tot = sum(rr.values())
    print('%d clocks, %d instructions left the queue' % (tot, len(rs)))
    print('RR: ' + ', '.join('%s %d (%.1f %%)' % (RR[c], n, 100 * n / tot) for c, n in rr.most_common()))
    N = {'q': 'the next one is not in the queue', 'l': 'nothing in lane 1', 'alone0': 'the first goes alone', 'st': 'a store in slot 0', 'tk': 'a branch predicted taken in slot 0',
         's1': 'the next one only in slot 0', 'alone1': 'the next one goes alone', 'ad': 'both need the address stage', 'br2': 'two branches', 'reg': 'a register', 'flg': 'a flag'}
    c, fm = C(), collections.defaultdict(C)
    for a, b in zip(rs, rs[1:]):
        if a.why == 'p': continue
        y = why(a, b, ())
        c[y] += 1; fm[y][form(a.op) + ' | ' + form(b.op)] += 1
    for y, n in c.most_common():
        print('%6d %5.1f %%  %s' % (n, 100 * n / tot, N.get(y, '? ' + y)))
        for f, m in fm[y].most_common(8): print('              %6d  %s' % (m, f))
    g = groups(rs, ())
    print('groups %d, by the model %d' % (rr['1'] + rr['2'], g))
    for x in ('st', 'ma', 'af', 'mq', 'tk', 's1', 'l', 'q', 'ad', 'reg', 'lu', 'st ma', 'st lu', 'st ma lu', 'st ma lu mq', 'st ma lu tk', 'st ma af', 'st ma mq', 'st ma tk', 'st ma af mq tk', 'st ma ad', 'st ma reg'):
        d = g - groups(rs, x.split()); print('without %-20s %6d groups less, %4.1f %% of the clocks' % (x, d, 100 * d / tot))
