#!/usr/bin/env python3
"""Writes tb/asm/t_m16u.s: random runs of MOVE16 at any address (the 68040's
five forms and the 68080's), stores and loads between them, against a model
in memory.  The page is copyback, writethrough or inhibited; before the run
the lines are dirty, clean or not in the data cache; an interrupt comes in the
middle of some.  usage: gen_m16u.py [OUT.s [SEED [TESTS]]]"""
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
W, N = 0xC000, 192                                       # the memory the runs work on

HEAD = '''; AP68040-60: MOVE16 at any address (68080): written by tb/tools/gen_m16u.py
; assembled with vasmm68k_mot -Fbin -m68040
; Failure number = the run (code r<n>, its record in tests).  The bench logs
; what (0: memory as the CPU sees it, 1: after a push of the cache, 2: a
; register), where, expected, got.
; Without the unit: passes at once.
W	equ	$%X
N	equ	%d
REGS	equ	$0100F000		; the bench's registers, not cached (DTT1)
	org	0
	dc.l	$B800,start
	rept	24
	dc.l	unexp
	endr
	dc.l	irq2
	rept	229
	dc.l	unexp
	endr
start:	move.l	#$0100C040,d0
	movec	d0,dtt1
	move.l	#$0000C020,d0
	movec	d0,dtt0
	move.l	#$80008000,d0
	movec	d0,cacr
	moveq	#1,d7
	btst	#3,(REGS+$2E8+3).l
	beq	pass
	lea	tests,a5
run:	move.l	#$0000C020,d0		; copyback: every line dirty
	movec	d0,dtt0
	lea	base,a0
	lea	(W).l,a1
	moveq	#N/4-1,d1
.c:	move.l	(a0)+,(a1)+
	dbra	d1,.c
	move.w	(a5)+,d2		; lines to push out
	lea	(W).l,a1
	moveq	#N/16-1,d1
.p:	lsr.w	#1,d2
	bcc.s	.np
	cpushl	dc,(a1)
.np:	lea	16(a1),a1
	dbra	d1,.p
	move.w	(a5)+,d2		; and of those, to read again
	lea	(W).l,a1
	moveq	#N/16-1,d1
.r:	lsr.w	#1,d2
	bcc.s	.nr
	tst.l	(a1)
.nr:	lea	16(a1),a1
	dbra	d1,.r
	moveq	#0,d0
	move.w	(a5)+,d0		; the page's cache mode
	nop
	movec	d0,dtt0
	clr.w	irqs
	move.w	(a5)+,d6		; the interrupt's delay, 0: none
	move.l	(a5)+,a4
	movem.l	(a5)+,d0-d1/a0-a2
	moveq	#0,d2
	move.w	#$2000,sr
	tst.w	d6
	beq.s	.go
	move.w	d6,(REGS+$148).l
.go:	jsr	(a4)
	tst.w	d6
	beq.s	.ni
	move.w	#400,d5
.w:	tst.w	irqs
	dbne	d5,.w
	beq	unexp
.ni:	move.w	#$2700,sr
	move.l	d2,-(sp)
	movem.l	a0-a2,-(sp)
	move.l	#$0000C020,d0
	nop
	movec	d0,dtt0
	moveq	#2,d4
	moveq	#3,d1
	move.l	sp,a1
	bsr	comp
	lea	16(sp),sp
	move.l	a5,a4
	moveq	#0,d4
	lea	(W).l,a1
	moveq	#N/4-1,d1
	bsr	comp
	cpusha	dc
	move.l	a4,a5
	moveq	#1,d4
	lea	(W).l,a1
	moveq	#N/4-1,d1
	bsr	comp
	addq.w	#1,d7
	cmp.w	#NTEST,d7
	bls	run
pass:	move.w	#$600D,(REGS+$102).l
	stop	#$2700
comp:	move.l	(a5)+,d2
	move.l	(a1)+,d3
	cmp.l	d2,d3
	bne.s	bad
	dbra	d1,comp
	rts
bad:	subq.l	#4,a1
	move.l	d4,(REGS+$104).l
	move.l	a1,(REGS+$104).l
	move.l	d2,(REGS+$104).l
	move.l	d3,(REGS+$104).l
fail:	move.w	d7,(REGS+$100).l
	move.w	#$BAD0,(REGS+$102).l
	stop	#$2700
unexp:	add.w	#5000,d7
	bra.s	fail
; the interrupt: MOVE16s of its own, aligned and not in turn
irq2:	move.w	#0,(REGS+$110).l
	movem.l	d0/a0-a1,-(sp)
	addq.w	#1,irqs
	lea	($C200).l,a0
	lea	($C240).l,a1
	move.w	d7,d0
	and.w	#7,d0
	add.w	d0,a1
	dc.w	$F620,$9000		; move16 (a0)+,(a1)+
	btst	#3,d7
	beq.s	.x
	lea	($C240).l,a1
	dc.w	$F620,$9000
.x:	movem.l	(sp)+,d0/a0-a1
	rte
irqs:	dc.w	0
'''


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', 'asm', 't_m16u.s')
    seed = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    tests = int(sys.argv[3]) if len(sys.argv) > 3 else 250
    R = random.Random(seed)
    base = bytes(R.randrange(256) for _ in range(N))
    hexw = lambda d, b: '\tdc.%s\t' % d + ','.join('$%X' % x for x in b) + '\n'
    code, recs = '', ''

    def place():
        a = R.randrange(1, (N - 64) // 16) * 16
        return W + a + (0 if R.random() < .45 else R.randrange(16))
    for t in range(tests):
        m = bytearray(base)
        an = [place() for _ in range(3)]
        d = [R.getrandbits(32), R.getrandbits(32), 0]
        first = an[:], d[:]
        c = []

        def cp(s, to):
            m[to - W:to - W + 16] = m[s - W:s - W + 16]
        for _ in range(R.randrange(2, 9)):
            for r in range(3):                           # back into the window
                if an[r] > W + N - 32 or R.random() < .1:
                    an[r] = place()
                    c += [0x207C | r << 9, 0, an[r]]     # movea.l #,an
            k, y, x, a = R.randrange(12), R.randrange(3), R.randrange(3), place()
            if k < 4:
                c += [0xF620 | y, 0x8000 | x << 12]
            elif k == 4:
                c += [0x0ED8 | y, 0x5418 | x]
            elif k < 9:
                c += [(0xF600, 0xF608, 0xF610, 0xF618)[k - 5] | y, 0, a]
            if k < 5:
                cp(an[y], an[x])
                an[x] += 16
                an[y] += 16 * (x != y)                   # Ay = Ax: up once
            elif k < 9:
                cp(*((a, an[y]) if k in (6, 8) else (an[y], a)))
                an[y] += 16 * (k < 7)
            elif k == 9:                                 # move.l d0,a
                c += [0x23C0, 0, a]
                m[a - W:a - W + 4] = d[0].to_bytes(4, 'big')
            elif k == 10:                                # move.b d1,a
                c += [0x13C1, 0, a]
                m[a - W] = d[1] & 255
            else:                                        # move.l a,d2
                c += [0x2439, 0, a]
                d[2] = int.from_bytes(m[a - W:a - W + 4], 'big')
        code += 'r%d:' % (t + 1) + hexw('w', c + [0x4E75])
        push = R.choice((0, 0, 0xFFF, R.getrandbits(12)))
        mode = R.choice((0xC020, 0xC020, 0xC000, 0xC040, 0xC060))
        recs += hexw('w', [push, push & R.choice((0, 0xFFF, R.getrandbits(12))), mode, R.choice((0, R.randrange(1, 90)))])
        recs += '\tdc.l\tr%d\n' % (t + 1) + hexw('l', first[1][:2] + first[0])
        recs += hexw('l', an + [d[2]]) + hexw('l', [int.from_bytes(m[k:k + 4], 'big') for k in range(0, N, 4)])
    s = HEAD % (W, N) + 'NTEST\tequ\t%d\n' % tests + code
    s += '\tds.b\t$10000-*\nbase:' + hexw('b', base) + '\tcnop\t0,4\ntests:\n' + recs
    size = tests * (28 + 16 + N + 4)
    assert size < 0xEF00, 'the bench\'s registers answer at $1F000'
    open(out, 'w').write(s)


if __name__ == '__main__':
    main()
