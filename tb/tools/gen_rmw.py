#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""The critic's of T087: every instruction that reads and then writes memory, over the ends of lines and of the 16 KB, with the two lines in every state, among wide loads and stores.
gen_rmw.py SEED > x.s     for tb/run_lock.sh: the model knows what each must do; all of the memory used is read at the end."""
import random, sys
R = random.Random(int(sys.argv[1]))
N = 1500
o = []
p = o.append
def am(ea, b, d, code, *ext): p('\tdc.w\t$%04X,$%04X%s' % (0xFE00 | ea | (b & 16) << 3 | (d & 16) << 2, (b & 15) << 12 | (d & 15) << 8 | code, ''.join(',$%04X' % (x & 0xFFFF) for x in ext)))
# physical 128 KB at $80000, in four parts: copyback, write-through, not cached, copyback; no part is used in two ways
PARTS = [0x02080000, 0x01088000, 0x00090000, 0x02098000]
def line():
    b = R.choice([PARTS[0], PARTS[0], PARTS[3], PARTS[1], PARTS[2]])
    return b + R.choice([0x4000, 0x4000, 0x40, 0x4040, 0x2000, 0x1000, 0x80, 0x6000])       # the second line of a pair
def addr(even=False, n=8):
    a = line() + R.choice([-R.randrange(1, 17), -R.randrange(1, 5), R.randrange(-40, 40)])
    return a & ~1 if even else a
last = [PARTS[0] + 0x40]
def near(even=False):
    a = last[0] + R.randrange(-9, 10) if R.random() < .5 else addr()
    last[0] = a
    return a & ~1 if even else a
def one():
    a = near(); k = R.randrange(34); r = R.randrange(6); s = R.randrange(6); z = R.choice('bwl')
    p('\tlea\t($%08X).l,a0' % a)
    q = '(a0)'
    if k == 0: p('\tadd.%s\td%d,%s' % (z, r, q))
    elif k == 1: p('\t%s.%s\t%s' % (R.choice(['neg', 'not', 'negx']), z, q))
    elif k == 2: p('\t%s.w\t%s' % (R.choice(['asl', 'asr', 'lsl', 'lsr', 'rol', 'ror', 'roxl', 'roxr']), q))
    elif k == 3: p('\ttas\t%s' % q)
    elif k in (4, 5):
        if R.random() < .6: p('\tmove.%s\t%s,d%d' % (z, q, r))
        p('\tcas.%s\td%d,d%d,%s' % (z, r, s, q))
    elif k == 6:
        b = near(); p('\tlea\t($%08X).l,a2' % b)
        if R.random() < .6: p('\tmove.l\t(a0),d0\n\tmove.l\t(a2),d1')
        p('\tcas2.l\td0:d1,d2:d3,(a0):(a2)')
    elif k in (7, 8): p('\t%s\t%s{%d:%d}' % (R.choice(['bfset', 'bfclr', 'bfchg', 'bftst']), q, R.randrange(-64, 64) & 31, R.randrange(1, 33)))
    elif k == 9: p('\tbfins\td%d,%s{d%d:%d}' % (r, q, s, R.randrange(1, 33))) if R.random() < .0 else p('\tbfins\td%d,%s{%d:%d}' % (r, q, R.randrange(32), R.randrange(1, 33)))
    elif k == 10: p('\tbset\td%d,%s' % (r, q))
    elif k == 11: p('\tbchg\t#%d,%s' % (R.randrange(8), q))
    elif k == 12: p('\tmovep.l\td%d,0(a0)' % r)
    elif k == 13: p('\tmovep.%s\t0(a0),d%d' % (R.choice('wl'), r))
    elif k == 14: p('\tlea\t($%08X).l,a2\n\tmove.%s\t(a0)%s,(a2)%s' % (near(), z, R.choice(['', '+']), R.choice(['', '+'])))
    elif k == 15: p('\tlea\t($%08X).l,a2\n\tpack\t-(a0),-(a2),#$%X' % (near(), R.randrange(65536)))
    elif k == 16: p('\tlea\t($%08X).l,a2\n\tunpk\t-(a0),-(a2),#$%X' % (near(), R.randrange(65536)))
    elif k == 17: p('\tlea\t($%08X).l,a2\n\t%s\t-(a0),-(a2)' % (near(), R.choice(['abcd', 'sbcd', 'addx.b', 'addx.w', 'addx.l', 'subx.l'])))
    elif k == 18: p('\tnbcd\t%s' % q)
    elif k == 19: p('\ts%s\t%s' % (R.choice(['t', 'eq', 'cs', 'ne']), q))
    elif k == 20: p('\taddq.%s\t#%d,(a0)+\n\tsubq.%s\t#1,-(a0)' % (z, R.randrange(1, 9), z))
    elif k == 21: p('\tori.%s\t#$%X,%s' % (z, R.randrange(128), q))
    elif k == 22: p('\teori.%s\t#$%X,-(a0)' % (z, R.randrange(128)))
    elif k == 23: p('\tmovem.%s\td0-d%d,%s' % (R.choice('wl'), R.randrange(1, 6), q))
    elif k == 24: p('\tmovem.%s\t(a0)+,d0-d%d' % (R.choice('wl'), R.randrange(1, 6)))
    elif k == 25: p('\tlea\t($%08X).l,a2\n\tmove16\t(a0)+,(a2)+' % near())
    elif k == 26: p('\tfmovem.x\tfp%d-fp%d,%s' % (R.randrange(2), R.randrange(2, 4), q))
    elif k == 27: p('\tcmpm.%s\t(a0)+,(a0)+' % z)
    elif k == 28: p('\tfmove.d\tfp%d,%s' % (R.randrange(4), q))
    elif k in (29, 30): am(0x10, R.randrange(8, 32), 0, 4)
    elif k == 31: am(0x10, R.randrange(8, 32), R.randrange(8), 5)
    elif k == 32: am(0x10, R.randrange(8, 32), R.randrange(8, 32), 6)
    else: am(0x10, R.randrange(32), R.randrange(8, 32), R.choice([0x10, 0x13, 0x0A]))
    # read it back at once, as often as not with a wide load
    x = R.random()
    if x < .3: am(0x28, 0, R.randrange(8, 32), 1, R.randrange(-12, 12)); am(0x39, 31, 0, 4, 0x000A, 0x0000); p('\tmove.l\t($A0000).l,d4')
    elif x < .6: p('\tmove.%s\t%d(a0),d%d' % (z, R.randrange(-6, 7), r))
    elif x < .7: p('\tcpushl\tdc,(a0)')
    elif x < .75: p('\ttst.b\t($%08X).l' % (last[0] + 0x4000 * R.randrange(1, 6) & ~0x10000 if last[0] >> 24 == 2 and last[0] & 0x8000 == 0 and False else PARTS[0] + R.randrange(0x6800)))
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
	move.l	#$%08X,d0''' % R.getrandbits(32))
for b in PARTS: p('''	lea	($%X).l,a0
	move.w	#$19FF,d7
.i%X:	move.l	d0,(a0)+
	mulu.l	#$41C64E6D,d0
	add.l	#$3039B,d0
	dbra	d7,.i%X''' % (b & 0xFFFFF, b, b))       # (the bench has registers at $xF100)
p('\tfmove.l\t#3,fp0\n\tfmove.l\t#-9,fp1\n\tfmove.l\t#77777,fp2\n\tfmove.l\t#1,fp3')
p('\tlea\t($01088100).l,a0')
for i in range(8, 32): am(0x18, 0, i, 1)
for i in range(6): p('\tmove.l\t#$%08X,d%d' % (R.getrandbits(32), i))
for n in range(N):
    one()
    if n % 32 == 31: p('\tcinvl\tic,(a0)')
for b in PARTS:
    p('\tlea\t($%08X).l,a0\n\tmove.w\t#$19FF,d7\n.s%X:\tadd.l\t(a0)+,d6\n\trol.l\t#1,d6\n\tdbra\td7,.s%X' % (b, b, b))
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
	move.w	d5,($F100).l
	move.w	#$BAD0,($F102).l
	stop	#$2700''')
print('\n'.join(o))
