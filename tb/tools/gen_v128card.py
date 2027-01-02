#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Stores into memory that is written through, as on the graphics card: with BLOCK_ST whole blocks of 16 bytes leave as one, with PAIR_V an integer instruction goes beside each of them (T087).
Model, checks and failure numbers: gen_v128.py.

  gen_v128card.py <seed> <cases> [<address, hex> [<dtt0, hex>]]   > asm/t_v128_card<N>.s

A case: 62 bytes of code, out of the instruction cache: rows of stores through (An)+ that fill blocks (16 bytes, 4 registers, two halves, 4 long words, a full mask), stores that fill a part, masked ones, those over the
end of a block or a line, loads of what has just been stored, integer instructions behind most of them, which may change the register the store has just used; in one of four, an interrupt somewhere.  In four of
five no line of the buffer is in the data cache before.  Seeds from 100 on: only rows of VSTOREM of one register, always with an integer instruction behind.  Then everything is compared, and the buffer a second time out of memory (CPUSHA).
"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_v128 as G
from gen_v128 import BUF, M32, M64, AM
from gen_v128two import R2, size


class C(G.P):
    def __init__(self, what, seed, dtt0):
        super().__init__(what, seed, dtt0); self.keep = None; self.start()
    def seta(self, n, v):
        if self.keep is None or self.A[n] != v: assert self.keep is None; super().seta(n, v)
    def ea(self, mode, n, an=None, **k):
        """with keep: the address registers as they are, and that displacement"""
        if self.keep is None: return super().ea(mode, n, an=an, **k)
        if mode == 'dis': return 0x28 | an, [self.keep & 0xFFFF], self.A[an] + self.keep, None
        return super().ea(mode, n, an=an, off=self.A[an] - G.CA - BUF, **k)

    def q(self, mode, an, b, load=False):
        """LOAD and STORE, 8 bytes"""
        e, ext, at, up = self.ea(mode, 8, an=an)
        self.dcw(list(AM.enc('load' if load else 'store', (e >> 3, e & 7, 0), 0 if load else b, b if load else 0)) + ext, 'load' if load else 'store')
        if load: self.D[b] = self.rd(at, 8)
        else: self.wr(at, self.D[b], 8)
        if up: self.A[up[0]] = up[1]
    def i(self, mode, an, x, n, load=False):
        """MOVE.B, .W, .L"""
        e, ext, at, up = self.ea(mode, n, an=an); w = {1: 0x1000, 2: 0x3000, 4: 0x2000}[n]
        if load: self.dcw([w | x << 9 | e] + ext, 'move.%d' % n); m = (1 << 8 * n) - 1; self.D[x] = self.D[x] & ~m | self.rd(at, n)
        else: self.dcw([w | (e & 7) << 9 | (e >> 3) << 6 | x] + ext, 'move.%d' % n); self.wr(at, self.D[x] & ((1 << 8 * n) - 1), n)
        if up: self.A[up[0]] = up[1]
    def vmove(self, mode, an, v, cnt=None):
        rr, self.r = self.r, R2(self.r, [0, an - 3]); self.move('VMOVE16C.BM' if cnt is not None else 'VMOVE16', 'reg', mode, v, cnt=cnt); self.r = rr

    def full(self, an):
        """blocks with every byte, if the address is a multiple of 16"""
        r = self.r; k = self.rows or r.randrange(8); v = r.randrange(32)
        if k < 3: return [lambda: self.list('VSTOREM', 'inc', v, 1, an=an)]
        if k == 3: c = r.randrange(2, 5); return [lambda: self.list('VSTOREM', 'inc', min(v, 32 - c), c, an=an)]
        if k == 4: return [lambda: self.store('PACKUSWB', 'inc', v, r.randrange(32), an=an)]
        if k == 5: return [lambda: self.vmove('inc', an, v)] if an > 2 else [lambda: self.store('STOREMASK', 'inc', v, 12, an=an)]      # (E4: all ones)
        if k == 6: return [lambda: self.q('inc', an, r.randrange(32))] * 2
        return [lambda: self.i('inc', an, r.randrange(8), 4)] * 4
    def part(self, an):
        r = self.r; k = r.randrange(6); v = r.randrange(32); m = r.choice(['inc', 'ind', 'dis'])
        self.keep = 16 * r.randrange(-3, 4) if k != 3 else 8 * r.randrange(-3, 4)
        if k < 2: return lambda: self.store('STOREMASK', m, v, r.choice([13, 14, 15, *range(8), *range(16, 32)]), an=an)
        if k == 2 and an > 2: self.keep = 0; return lambda: self.vmove('ind', an, v, r.choice([0, 1, 2, 13, 14]))
        if k == 3: return lambda: self.q(m, an, v)
        n = r.choice([1, 2, 4]); self.keep += n * r.randrange(16 // n); return lambda: self.i('dis', an, r.randrange(8), n)
    def over(self, an):
        """over the end of a block, and often of a line"""
        r = self.r; self.keep = r.choice([r.randrange(-60, 60), 8, -8, -4, 64 - (self.A[an] & 63) - r.randrange(1, 16)]); v = r.randrange(32)
        return r.choice([lambda: self.list('VSTOREM', 'dis', v, 1, an=an), lambda: self.store('STOREMASK', 'dis', v, r.randrange(32), an=an), lambda: self.q('dis', an, v)])
    def back(self, last):
        """a load of what was stored last, or of a part, or a bit more"""
        r = self.r; an = r.choice([a for a in (0, 1, 2, 3) if -200 < last - self.A[a] < 200] or [0]); self.keep = (last - self.A[an] if -200 < last - self.A[an] < 200 else -16) + r.choice([0, 0, 0, 4, 8, -8, 16])
        return r.choice([lambda: self.list('VLOADM', 'dis', r.randrange(28, 31), 1, an=an), lambda: self.q('dis', an, r.randrange(20, 24), True), lambda: self.i('dis', an, r.randrange(4), 4, True)])
    def partner(self):
        r = self.r; k = r.randrange(7); x, y = r.randrange(8), r.randrange(8); D = self.D
        put = lambda n, v: D.__setitem__(n, D[n] & ~M32 | v & M32)
        if k < 2: self.p('add.l\td%d,d%d' % (x, y)); put(y, D[x] + D[y])
        elif k == 2: n = r.randrange(-128, 128); self.p('moveq\t#%d,d%d' % (n, y)); put(y, n)
        elif k == 3: self.p('addq.l\t#1,d%d' % y); put(y, D[y] + 1)
        elif k == 4: self.p('swap\td%d' % y); v = D[y] & M32; put(y, v << 16 | v >> 16)
        elif k == 5: self.p('addq.l\t#1,a5'); self.A[5] += 1
        else: self.p('eor.l\td%d,d%d' % (x, y)); put(y, D[x] ^ D[y])

    def wr(self, a, v, n, mask=None): super().wr(a, v, n, mask); self.last = a

    rows = 0
    def case(self):
        r, at = self.r, G.CA + BUF
        for i in range(4):                                                   # (a3: the ones VMOVE16 can have)
            self.seta(i, at + r.choice([128 + 64 * r.randrange(4), 128 + 16 * r.randrange(16), 128 + 8 * r.randrange(32)][:3 if i == 2 else 2 if i else 1]))
        self.seta(4, 0); self.seta(5, 0); self.last = self.A[0]
        for n, v in ((12, M64), (13, r.getrandbits(64)), (14, r.choice([0, 8, 15, 16]))):
            self.p('move.l\t#$%08X,(RES).l' % (v >> 32)); self.p('move.l\t#$%08X,(RES+4).l' % (v & M32)); self.dcw([0xFE39, n << 8 | 1, 0x010D, 0], 'load'); self.D[n] = v
        if r.random() < .8 or self.rows: self.p('cpusha\tdc')
        if r.random() < .25: self.p('move.w\t#%d,(IRQIN).l' % r.randrange(1, 90))
        self.o += self.warm(); o, self.o = self.o, []; used = 0; main = 0 if self.rows else r.choice([0, 0, 1, 3]); room = lambda: all(64 + 48 < self.A[i] - at < G.BUFN - 64 - 144 for i in range(4))
        pend = []
        while used <= 46 and room():
            self.keep = 0
            if pend: f = pend.pop(0)
            else:
                k = r.random() * (not self.rows); an = main if self.rows or r.random() < .8 else r.choice([0, 1, 3])
                if k < .6: f, *pend = self.full(an)
                elif k < .72: f = self.part(r.choice([main, 1, 2, 3]))
                elif k < .8: f = self.over(r.choice([main, 1, 2, 3]))
                elif k < .92: f = self.back(self.last)
                else: d = r.randrange(32); f = lambda: self.op('VADD.B', 'reg', r.randrange(32), d, a=r.randrange(32))
            f()
            if r.random() < .75 or self.rows: self.partner()
            used = sum(map(size, self.o))
        assert used <= 62, used
        self.keep = None; self.o = o + self.o
        self.all(); self.p('cpusha\tdc'); self.all()


if __name__ == '__main__':
    a = sys.argv[1:]
    if len(a) > 2:
        x = '($%08X)' % (G.CA + BUF); G.CA = int(a[2], 16); assert x in G.SUBS
        G.SUBS = G.SUBS.replace(x, '($%08X)' % (G.CA + BUF))                 # (the digest reads at the same address, for the cache knows no other names)
    g = C('card ' + ' '.join(a), 40000 + int(a[0]), int(a[3], 16) if len(a) > 3 else G.CA >> 16 << 16 | 0xC000)
    g.rows = int(int(a[0]) >= 100)                                           # from 100 on: nothing but rows of 16 bytes, each with an integer instruction
    g.p('move.w\t#$2000,sr')
    for _ in range(int(a[1])): g.case()
    g.write()
