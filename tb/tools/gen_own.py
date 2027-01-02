#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""The critic's: a store of 8 bytes right behind what makes its register, with every kind of instruction between that writes the same one.
gen_own.py SEED > x.s     each store is repeated when everything is long done; the two must be the same.  Failure number: the snippet."""
import random, sys
R = random.Random(int(sys.argv[1]))
N = 900
o = []
p = o.append
def am(ea, b, d, code, *ext):           # ea: 0-31 register, or ('m', field, ext words)
    if isinstance(ea, int): w = 0xFE00 | (ea & 16) << 4 | ea & 15; ext = ()
    else: w = 0xFE00 | ea[0]; ext = ea[1:]
    p('\tdc.w\t$%04X,$%04X%s' % (w | (b & 16) << 3 | (d & 16) << 2, (b & 15) << 12 | (d & 15) << 8 | code, ''.join(',$%04X' % (x & 0xFFFF) for x in ext)))
ALU = [0x10, 0x11, 0x12, 0x13, 0x08, 0x09, 0x0A, 0x1B, 0x18, 0x22, 0x23]
def src(): return R.choice([R.randrange(32)] * 3 + [(0x10,), (0x28, R.randrange(56))])
def maker(r):
    k = R.random()
    if k < .5: am(src(), R.randrange(32), r, R.choice(ALU))
    elif k < .65: am((0x28, R.randrange(56)), 0, r, 1)          # LOAD
    elif k < .7: am(R.randrange(32), 0, r, 1)
    elif r > 7: am(src(), R.randrange(32), r, R.choice(ALU))
    else:
        s = R.randrange(8)
        p('\t' + R.choice(['moveq\t#%d,d%d' % (R.randrange(-128, 128), r), 'add.l\td%d,d%d' % (s, r), 'lsl.l\t#%d,d%d' % (R.randrange(1, 9), r), 'mulu.l\td%d,d%d' % (s, r),
            'muls.w\td%d,d%d' % (s, r), 'swap\td%d' % r, 'move.l\t%d(a0),d%d' % (R.randrange(56), r), 'move.w\td%d,d%d' % (s, r), 'move.b\t%d(a0),d%d' % (R.randrange(56), r),
            'not.b\td%d' % r, 'exg\td%d,d%d' % (s, r), 'bfextu\td%d{3:9},d%d' % (s, r), 'ror.w\td%d,d%d' % (s, r), 'ext.l\td%d' % r, 'move.l\t(a1),d%d' % r, 'move.l\td%d,d%d' % (s, r),
            'movem.l\t(a0),d%d-d%d' % (r, r), 'bset\td%d,d%d' % (s, r), 'abcd\td%d,d%d' % (s, r), 'divu.w\t#$7FFF,d%d' % r, 'addx.l\td%d,d%d' % (s, r), 'seq\td%d' % r, 'bfins\td%d,d%d{5:20}' % (s, r)]))
def fp(r):
    a = R.randrange(8)
    p('\t' + R.choice(['fadd.d\t%d(a2),fp%d' % (8 * R.randrange(6), r), 'fmove.x\tfp%d,fp%d' % (a, r), 'fmul.x\tfp%d,fp%d' % (a, r), 'fmove.d\t%d(a2),fp%d' % (8 * R.randrange(6), r),
        'fmove.l\td%d,fp%d' % (a, r), 'fneg.x\tfp%d,fp%d' % (a, r), 'fdiv.d\t%d(a2),fp%d' % (8 * R.randrange(6), r), 'fsub.x\tfp%d,fp%d' % (a, r)]))
p('''	org	0
	dc.l	$1F000
	dc.l	start
	rept	23
	dc.l	unexp
	endr
	dc.l	i1,i2,i3,i4,i5,i6,i7
	rept	224
	dc.l	unexp
	endr
	org	$20000
start:	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	#$0200C020,d0
	movec	d0,dtt0
	move.l	#$0000C040,d0
	movec	d0,dtt1
	move.l	($F2E8).l,d0
	btst	#3,d0
	beq.l	pass
	move.w	#8,($F172).l
	move.w	#$2000,sr
	lea	($02080000).l,a0
	move.l	#$8123F567,d0
	move.w	#255,d7
.i:	move.l	d0,(a0)+
	mulu.l	#$41C64E6D,d0
	add.l	#$3039B,d0
	dbra	d7,.i
	lea	($02080000).l,a0
	lea	(dbl).l,a2
	lea	($02080200).l,a1''')
for i in range(32): am((0x28, 2 * i), 0, i, 1)
for i in range(8): p('\tfmove.d\t%d(a2),fp%d' % (8 * (i % 6), i))
p('\tbra\tgo\n\tcnop\t0,8\ndbl:\tdc.d\t1.5,-2.25,3.7e5,0.1,-7.3,1.0e-3\ngo:')
for n in range(1, N):
    off = R.choice([0, 0, 8, 57 + R.randrange(7), R.randrange(64)])
    p('\tlea\t($02080200+%d).l,a1' % off)
    k = R.random()
    r = R.randrange(8) if k < .6 else R.randrange(8, 32)
    f = k > .85
    if f: r = R.randrange(8)
    for _ in range(R.randrange(1, 5)):
        x = R.random()
        if f: fp(r if x < .6 else R.randrange(8))
        elif x < .7: maker(r)
        else: maker(R.randrange(32))
    pk = not f and R.random() < .2
    b2 = R.randrange(32)
    def st(ea):
        if f: p('\tfmove.d\tfp%d,%s' % (r, '(a1)' if len(ea) == 1 else '128(a1)'))
        elif pk: am(ea, r, b2, 6)
        else: am(ea, r, 0, 4)
    st((0x11,))
    if R.random() < .5 and not f and not pk:          # a second one of another register beside it
        am((0x29, 64), b2, 0, 4); two = True
    else: two = False
    # and something younger that changes it at once; then the old value cannot be asked any more: half of them
    p('\tnop\n\tnop')
    st((0x29, 128))
    if two: am((0x29, 192), b2, 0, 4)
    p('\tnop\n\tmove.l\td7,a3\n\tmove.l\td6,a4\n\tmove.l\t(a1),d7\n\tmove.l\t128(a1),d6\n\tcmp.l\td6,d7\n\tbne\tf%d\n\tmove.l\t4(a1),d7\n\tmove.l\t132(a1),d6\n\tcmp.l\td6,d7\n\tbne\tf%d' % (n, n))
    if two: p('\tmove.l\t64(a1),d7\n\tmove.l\t192(a1),d6\n\tcmp.l\td6,d7\n\tbne\tf%d\n\tmove.l\t68(a1),d7\n\tmove.l\t196(a1),d6\n\tcmp.l\td6,d7\n\tbne\tf%d' % (n, n))
    p('\tmove.l\ta3,d7\n\tmove.l\ta4,d6\n\tbra.s\tg%d\nf%d:\tmove.w\t#%d,d5\n\tjmp\tfail\ng%d:' % (n, n, n, n))
p('''pass:	move.w	#0,($F172).l
	nop
	nop
	move.w	#$2700,sr
	move.w	#$600D,($F102).l
	stop	#$2700
	cnop	0,4
i1:	move.w	#1,-(sp)
	bra.w	irq2
i2:	move.w	#2,-(sp)
	bra.w	irq2
i3:	move.w	#3,-(sp)
	bra.w	irq2
i4:	move.w	#4,-(sp)
	bra.w	irq2
i5:	move.w	#5,-(sp)
	bra.w	irq2
i6:	move.w	#6,-(sp)
	bra.w	irq2
i7:	move.w	#7,-(sp)
	bra.w	irq2
irq2:	dc.w	$FE27,$D004		; STORE e5,-(sp)
	dc.w	$FE38,$0D01,$0400	; LOAD ($400).w,e5
	dc.w	$FE1F,$0D01		; LOAD (sp)+,e5
	move.w	(sp)+,($F172).l
	rte
unexp:	move.w	#999,d5
fail:	move.w	d5,($F100).l
	move.w	#$BAD0,($F102).l
	stop	#$2700''')
print('\n'.join(o))
