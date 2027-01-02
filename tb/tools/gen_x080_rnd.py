#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Random program of the 68080's integer additions between ordinary and AMMX instructions, for tb/run_lock.sh (it checks
nothing itself): dependencies through D, A, E and B registers, flags and accumulators, all addressing modes, some encodings
that trap; caches on, a stretch with trace (T1, T0), the second half in user mode.  Every register of the wide file is
stored now and then, because the commit
port does not show it.

usage: tb/tools/gen_x080_rnd.py [seed] [instructions] > tb/asm/t_x080_rnd.s
"""
import random
import sys

R = random.Random(int(sys.argv[1]) if __name__ == '__main__' and len(sys.argv) > 1 else 1)      # (tools/rand/gen.py imports this)
N = int(sys.argv[2]) if __name__ == '__main__' and len(sys.argv) > 2 else 1000
W, P = 0x4000, 0x3E00                    # data; pointers into it, never written
pick = R.choice
rnd = R.randrange
ADDR = '(a) (a)+ -(a) d(a) x(a) abs.w abs.l'.split()       # what may be a destination in memory
out, traps = [], 0


def ea(modes, sz):
    """(six bits, words)"""
    m = pick(modes)
    a = rnd(4)
    d = rnd(-64, 64) if sz == 1 or rnd(8) == 0 else 2 * rnd(-32, 32)
    x = 0x7800 | rnd(4) << 9 | (d & 0xFF)                  # D7.L * scale
    return {'dn': lambda: (rnd(7), []), 'an': lambda: (8 | rnd(7), []),
            '(a)': lambda: (0x10 | a, []), '(a)+': lambda: (0x18 | a, []), '-(a)': lambda: (0x20 | a, []),
            'd(a)': lambda: (0x28 | a, [d & 0xFFFF]), 'x(a)': lambda: (0x30 | a, [x]),
            'abs.w': lambda: (0x38, [W + 256 + d]), 'abs.l': lambda: (0x39, [0, W + 256 + d]),
            'd(pc)': lambda: (0x3A, [d & 0xFFFE]), 'x(pc)': lambda: (0x3B, [x & 0xFFFE]),
            '#': lambda: (0x3C, [rnd(65536), rnd(65536)] if sz == 4 else [rnd(65536)]),
            'ind': lambda: (0x30 | a, [0x01E2, P + 4 * rnd(16), 2 * rnd(16)])}[m]()   # ([bd],od.w), base and index suppressed


SRC = ADDR + ['d(pc)', 'x(pc)', '#']


def emit(w, may_trap=False):
    global traps
    if may_trap:
        traps += 1
        out.append('\tmove.l\t#t%d,resume' % traps)
    out.append('\tdc.w\t' + ','.join('$%04X' % (v & 0xFFFF) for v in w))
    if may_trap:
        out.append('t%d:' % traps)


def bank():
    aa, bb = rnd(4), rnd(4)
    pre = 0x7100 | aa << 2 | bb
    d, s, c = rnd(7), rnd(7), rnd(8)
    k = rnd(16)
    if k < 5:                                              # MOVE
        sz, code = pick([(1, 1), (2, 3), (4, 2)])
        kind = rnd(4)
        if kind == 0:                                      # <ea>,En
            e, w = ea(SRC + ['ind'], sz)
            w = [0x7100 | bb, code << 12 | d << 9 | e] + w
        elif kind == 1:                                    # En,<ea>
            e, w = ea(ADDR, sz)
            w = [0x7100 | aa << 2, code << 12 | (e & 7) << 9 | (e >> 3) << 6 | s] + w
        elif kind == 2:                                    # En,An; En,Bn; Bn,En
            w = [0x7100 | aa << 2, pick([0x2040 | pick([5, 6]) << 9, 0x1040 | d << 9]) | s] if rnd(3) else [0x7100 | bb, 0x1008 | d << 9 | s]
        else:
            w = [pre, code << 12 | d << 9 | s]
    elif k == 5:
        w = [pre, 0x7000 | d << 9 | rnd(256)]
    elif k < 8:                                            # #,En
        sz = rnd(3)
        w = [pre, pick([0x0000, 0x0200, 0x0400, 0x0600, 0x0A00, 0x0C00]) | sz << 6 | s] + [rnd(65536) for _ in range(2 if sz == 2 else 1)]
    elif k == 8:
        w = [pre, pick([0x4000, 0x4200, 0x4400, 0x4600, 0x4A00]) | rnd(3) << 6 | s]
    elif k == 9:
        w = [pre, pick([0x4840, 0x4880, 0x48C0, 0x49C0, 0x4BC0, 0x4DC0, 0x50C0 | rnd(16) << 8]) | s]
    elif k == 10:
        w = [pre, pick([0x0100, 0x0180, 0x01C0]) | d << 9 | s] if rnd(2) else [pre, pick([0x0800, 0x0880, 0x08C0]) | s, rnd(256)]
    elif k == 11:
        w = [pre, 0xB100 | rnd(3) << 6 | d << 9 | s]
    elif k < 14:
        w = [pre, 0xE000 | c << 9 | rnd(2) << 8 | rnd(3) << 6 | rnd(8) << 3 | s]
        if w[1] & 0x20:
            w[1] = w[1] & ~0xE00 | d << 9
    elif k == 14:
        w = [pre, pick([0xE8C0, 0xEAC0, 0xECC0, 0xEEC0]) | s, rnd(32) << 6 | rnd(32)]
    else:
        w = [pre, 0x4CC0 | s, d << 12 | rnd(4096)]
    emit(w)


def bregs():
    n, d, k = rnd(8), rnd(7), rnd(8)
    if k < 2:
        e, w = ea(SRC + ['dn', 'ind'], 4)
        emit([0x1040 | n << 9 | e] + w)
    elif k < 4:
        e, w = ea(ADDR + ['dn'], 4)
        emit([0x1008 | (e & 7) << 9 | (e >> 3) << 6 | n] + w)
    elif k == 4:
        e, w = ea(['(a)', 'd(a)', 'x(a)', 'abs.w', 'abs.l', 'd(pc)', 'x(pc)', 'ind'], 1)
        emit([0x4140 | n << 9 | e] + w)
    elif k == 5:
        emit([0x41C8 | pick([5, 6]) << 9 | n])
    elif k == 6:
        emit([0x5008 | rnd(16) << 8 | n])
    else:
        emit([0xC180 | d << 9 | n])


def dreg(sz, banks=True):
    """register with its bank: (four bits, two bits)"""
    if sz > 1 and rnd(4) == 0:
        return 8 | pick([5, 6]), 0
    return rnd(7), rnd(4) if banks else 0


def e00():
    k = rnd(12)
    if k < 5:                                              # MOVEX, MOVEH
        sz, x = pick([(2, 0x10), (4, 0x10), (2, 0x13)])
        r, b = dreg(sz)
        if rnd(2):
            e, w = ea(ADDR + ['dn', 'dn'], sz)
            x |= 0x800
        else:
            e, w = ea(SRC + ['dn', 'dn', 'an'], sz)
        x |= (rnd(4) << 8 if e < 8 else 0) | b << 6 | r << 12
    elif k < 10:                                           # MOVE2
        sz = pick([1, 2, 4])
        (r1, b1), (r2, b2) = dreg(sz), dreg(sz)
        o = rnd(2)
        while not o and (r1, b1) == (r2, b2):              # (loaded twice)
            r2, b2 = dreg(sz)
        e, w = ea(ADDR + ([] if o else ['d(pc)', 'x(pc)']), sz)
        x = r1 << 12 | o << 11 | 0x400 | b1 << 6 | b2 << 4 | r2 if rnd(3) or b1 or b2 else r1 << 12 | o << 11 | r2 << 6 | 0x11
    else:
        sz = pick([1, 2])
        e, w = ea(ADDR, sz)
        x = 0x081E
    emit([0x0E00 | {1: 0, 2: 0x40, 4: 0x80}[sz] | e, x] + w)


def misc():
    k, d, s = rnd(6), rnd(7), rnd(7)
    if k == 0:
        w = [pick([0x303D | d << 9, 0x3F3D, 0x313D | rnd(4) << 9, 0x31FD]), rnd(65536)]           # MOVIW
        if w[0] == 0x3F3D:
            emit([0x4FEF, 4])                              # LEA (4,SP),SP
            w[0] = 0x3F3D
        if w[0] == 0x31FD:
            w.append(W + 2 * rnd(64))
    elif k == 1:
        w = [0x4CC0 | rnd(15) if rnd(2) else 0x4CC0 | s, d << 12 | rnd(4096)]                      # PERM
        if w[0] & 15 == 15:
            w[0] -= 1
    elif k == 2:
        w = [0xF630 | rnd(4), rnd(65536) & 0xFEFF]                                                # TOUCH
    else:                                                                                        # MAC
        e, w = ea(ADDR + ['dn', 'dn', 'an', '#', 'ind'], 4)
        a0, t = rnd(2), pick([0, 1, 3])
        x = d << 12 | t << 10 | (rnd(4) << 8 if e < 8 else 0) | rnd(4) << 6 | 0x20 | pick([0, 4, 12]) | (a0 << 4 | (a0 ^ 1) if t == 1 else rnd(4) & 1 | rnd(2) << 4)
        w = [0x4C00 | e, x] + w
    emit(w)


def acc():
    if rnd(4):
        emit([0x4E7A, pick([rnd(7), 13, 14]) << 12 | 0x81C | rnd(2)])
    else:
        emit([0x4E7B, rnd(15) << 12 | 0x81C | rnd(2)], True)


def plain():
    d, s, k = rnd(7), rnd(7), rnd(9)
    if k < 2:
        emit([pick([0xD080, 0x9080, 0xC080, 0x8080, 0xB080, 0x2000]) | d << 9 | s])
    elif k == 2:
        e, w = ea(ADDR, 4)
        emit([0x2000 | (e & 7) << 9 | (e >> 3) << 6 | s] + w)
    elif k == 3:
        e, w = ea(SRC, 4)
        emit([0x2000 | d << 9 | e] + w)
    elif k == 4:
        emit([0x4C00 | s, d << 12])
    elif k == 5:
        emit([0xE098 | rnd(8) << 9 | rnd(2) << 8 | s])
    elif k == 6:
        emit([0x50C0 | rnd(16) << 8 | s])
    elif k == 7:                                           # over one instruction, on flags that may be late
        emit([0x6002 | pick([2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]) << 8, 0x5280 | s])
    else:                                                  # DBcc with E registers
        bb = rnd(4)
        emit([0x7100 | bb, 0x50C8 | rnd(16) << 8 | s, pick([4, 5]), 0x5280 | d] if bb else [0x50C8 | rnd(16) << 8 | s, 4, 0x5280 | d])


def ammx():
    b, d, v = rnd(32), rnd(32), rnd(32)
    if b == 7 or d == 7:
        return
    w = 0xFE00 | (b >> 4) << 7 | (d >> 4) << 6
    k = rnd(3)
    if k == 0:
        e, x = ea(ADDR, 4)
        emit([w & 0xFE40 | e, (d & 15) << 8 | 1] + x)
    elif k == 1:
        e, x = ea(ADDR, 4)
        emit([w & 0xFE80 | e, (b & 15) << 12 | 4] + x)
    elif v != 7:
        emit([w | (v >> 4) << 8 | (v & 15), (b & 15) << 12 | (d & 15) << 8 | pick([0x08, 0x0A, 0x10, 0x13, 0x18])])


ILLEGAL = [[0x7105, 0xD081], [0x7104, 0x4E71], [0x7101, 0x2041], [0x7110, 0x2001], [0x7105, 0x5281], [0x7104, 0x2010], [0x7100, 0x7001 | 0x100],
           [0x0E88, 0x1110], [0x0E80, 0x2403], [0x0E10, 0xA403], [0x0E00, 0x081E], [0x4C01, 0x2022], [0x4C01, 0x2420], [0x1249], [0x4341],
           [0x4349], [0x7101, 0xFE00, 0x0108], [0x0EB0, 0x0010, 0x01E2, P, 0], [0xF631, 0x1120, 0]]


def dump():
    out.append('\tbsr.l\tdump')


KINDS = [bank] * 7 + [bregs] * 3 + [e00] * 4 + [misc] * 3 + [acc] + [plain] * 5 + [ammx] * 2


def store(a):
    s = ['\tdc.w\t$%04X,$%04X\t\t; STORE %s%d,(a%d)+' % (0xFE18 | (n >> 4) << 7 | a, (n & 15) << 12 | 4, 'DE'[n > 7], n - 8 * (n > 7), a) for n in range(32)]
    return '\n'.join(s + ['\tdc.w\t$%04X\t\t\t; MOVE.L B%d,(a%d)+' % (0x10C8 | a << 9 | n, n, a) for n in range(8)])


def main():
    for i in range(N):
        if i % 25 == 0:
            dump()
        if i - N // 4 in (0, 100, 200):                        # T1: a trace behind each of these; then T0: behind none but a branch
            out.append({0: '\tori.w\t#$8000,sr', 100: '\teori.w\t#$C000,sr', 200: '\tandi.w\t#$3FFF,sr'}[i - N // 4])
        if i == N // 2:
            out.append('\tandi.w\t#$DFFF,sr')
        if rnd(40) == 0:
            emit(pick(ILLEGAL), True)
        pick(KINDS)()
    dump()

    print('''; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080, 68080 integer additions, random: written by tb/tools/gen_x080_rnd.py, whose header is the description.
; Only of use in lock step (tb/run_lock.sh).  Without the 68080 part: passes at once.
	org	0
	dc.l	$B800,start
	dc.l	bad,bad,trap,bad,bad,bad,trap,trace,bad,trap
	rept	13
	dc.l	bad
	endr
	dc.l	irq1,irq2,irq3,irq4,irq5,irq6,irq7
	rept	224
	dc.l	bad
	endr
start:	move.l	($F2E8).l,d0
	btst	#3,d0
	beq	pass0
	move.l	#$0100C040,d0		; the bench's registers, not cached
	movec	d0,dtt1
	move.l	#$0000C020,d0		; all else: copyback
	movec	d0,dtt0
	move.l	#$80008000,d0
	movec	d0,cacr
	lea	($3E00).w,a0
	move.w	#$4000,d0
	moveq	#15,d1
.p:	clr.w	(a0)+
	move.w	d0,(a0)+
	add.w	#38,d0
	dbra	d1,.p
	lea	($3F00).w,a0
	move.l	#$12345678,d0
	move.w	#$1BF,d1
.m:	move.l	d0,(a0)+
	rol.l	#5,d0
	add.l	#$9E3779B9,d0
	dbra	d1,.m
	lea	($B000).l,a0
	move.l	a0,usp
	lea	($4100).w,a0''')
    for n in range(32):
        print('\tdc.w\t$%04X,$%04X\t\t; LOAD (a0)+,%d' % (0xFE18 | (n >> 4) << 6, (n & 15) << 8 | 1, n))
    for n in range(8):
        print('\tdc.w\t$%04X\t\t\t; MOVEA.L (a0)+,B%d' % (0x1058 | n << 9, n))
    print('''	move.l	a0,a5
	move.l	a0,a6
	move.w	#8,($0100F172).l	; +irq=rand
	move.w	#$2000,sr
	jmp	code

irq1:	move.w	#1,($0100F172).l
	bra.s	irq
irq2:	move.w	#2,($0100F172).l
	bra.s	irq
irq3:	move.w	#3,($0100F172).l
	bra.s	irq
irq4:	move.w	#4,($0100F172).l
	bra.s	irq
irq5:	move.w	#5,($0100F172).l
	bra.s	irq
irq6:	move.w	#6,($0100F172).l
	bra.s	irq
irq7:	move.w	#7,($0100F172).l
irq:	dc.w	$7105,$4681		; NOT.L E1, twice: the temporaries the interrupted program uses as well
	dc.w	$7105,$4681
	rte
trap:	move.l	resume,2(sp)
trace:	rte
dump:	lea	($7000).w,a0
%s
	lea	($4080).w,a0
	lea	($4120).w,a1
	lea	($41C1).w,a2
	lea	($4202).w,a3
	moveq	#20,d7
	rts
resume:	dc.l	0
pass:	move.w	#0,($0100F172).l
	move.w	#$600D,($0100F102).l
s:	bra.s	s
pass0:	move.w	#$600D,($F102).l
	bra.s	s
bad:	move.w	#1,($0100F100).l
	move.w	#$BAD0,($0100F102).l
	bra.s	s
	org	$10000
code:''' % store(0))
    print('\n'.join(out))
    print('\tbra.l\tpass')


if __name__ == '__main__':
    main()
