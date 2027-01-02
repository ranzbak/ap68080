#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""The critic's of T087 C: random code with register lists, STOREMask, the moves, PACK and plain 128-bit steps among integer, FPU and 64-bit AMMX code.
Each case runs once undisturbed, then again and again with a bus error in one of its long words (loads and stores), an interrupt at some clock, traced, or several of these:
all registers and the memory must end as without.   gen_vflt.py SEED, run by GEN=vflt tb/run_v128.sh     +cap=1: no bus errors (for the lock step, where the model differs).
Failure number: 1 registers or memory (logged: case, turn, place, want, have), 999 another exception."""
import random, sys
R = random.Random(int(sys.argv[1]))
CASES, TURNS = 10, 36
o = []
p = o.append
PAGE = {'ser': (0x00030000, 0x0200C020), 'wt': (0x01030000, 0x0200C020), 'cb': (0x02030000, 0x0200C020), 'nc': (0x02030000, 0x0200C060), 'wt0': (0x02030000, 0x0200C000)}
SIZE = 1024
V = lambda: R.randrange(32)
def body(base):
    """one case; returns the addresses it may touch"""
    #                                          # (an error of a store comes late: if a younger one has written there, the handler must not write the old long word.  So none there)
    a = [None] * 16; touched = []; masked = set()                # (a frame names a long word, not a mask: no bus error in a masked store)
    def at(n, room):                                         # An (n > 7: Bn) -> somewhere with that much room on both sides
        if a[n] is not None and base + room <= a[n] <= base + SIZE - room and R.random() < .6: return
        v = base + R.randrange(room, SIZE - room); v = v & ~15 if R.random() < .4 else v & ~3 if R.random() < .6 else v
        if n > 7: p('\taddrldm\tabsl,%d,1,cst+%d' % (n, 4 * len(consts))); consts.append(v)
        elif R.random() < .5: p('\tlea\t($%08X).l,a%d' % (v, n))
        else: p('\tmove.l\t#$%08X,a%d' % (v, n))
        a[n] = v
    def ea(n, w=True, hi=False, modes='ind inc dec dis idx absl'):
        """a mode for n bytes: text, extension, register that moves and its change"""
        m = R.choice(modes.split()); r = R.randrange(7); b = r + 8 * hi; x = 'ahi+' * hi
        if m == 'absl' and not hi:
            v = base + R.randrange(0, SIZE - n); touch(v, n); return 'absl', ',$%08X' % v, None
        if m == 'absl': m = 'ind'
        at(b, n + 64)
        if m == 'ind': touch(a[b], n); return x + 'ind+%d' % r, '', None
        if m == 'inc': touch(a[b], n); return x + 'inc+%d' % r, '', (b, n)
        if m == 'dec': touch(a[b] - n, n); return x + 'dec+%d' % r, '', (b, -n)
        d = R.randrange(-15, 16) * 4 + R.choice([0, 0, 1, 2])
        if m == 'dis': touch(a[b] + d, n); return x + 'dis+%d' % r, ',%d' % d, None
        i = R.randrange(16)
        if i == 8 + r or i == 15: i = R.randrange(8)
        k = R.choice([0, 4, 16, -16, 33]); s = R.randrange(3)
        p('\tmove.l\t#%d,%s' % (k, 'da'[i >> 3] + str(i & 7)))
        if i > 7: a[i - 8] = None
        touch(a[b] + (d >> 2) + (k << s), n)
        return x + 'idx+%d' % r, ',$%04X' % (i << 12 | 0x800 | s << 9 | (d >> 2) & 255), None
    def touch(v, n): touched.extend(range(v & ~3, v + n, 4))
    def moved(m):
        if m: a[m[0]] += m[1]
    def one():
        k = R.randrange(26)
        if k < 4:
            n = R.choice([1, 1, 2, 3, 4, 8]); f = R.randrange(33 - n); ld = R.random() < .5
            e, x, m = ea(16 * n)
            p('\t%s\t%s%s' % ('vloadm' if ld else 'vstorem', '%s,%d,%d' % (e, f, n) if ld else '%d,%d,%s' % (f, n, e), x)); moved(m)
        elif k < 8:
            n = R.choice([1, 2, 3, 5, 8, 12]); f = R.choice([R.randrange(33 - n), max(0, 8 - n // 2 - 1), 0]); ld = R.random() < .6
            e, x, m = ea(4 * n)
            p('\t%s\t%s%s' % ('dataldm' if ld else 'datastm', '%s,%d,%d' % (e, f, n) if ld else '%d,%d,%s' % (f, n, e), x)); moved(m)
        elif k < 12:
            n = R.choice([1, 2, 3, 5, 8, 9]); f = R.randrange(17 - n); ld = R.random() < .6; hi = R.random() < .3
            e, x, m = ea(4 * n, hi=hi)
            if ld and f <= 7 < f + n:                         # A7: out of the table of stacks
                r = R.randrange(7); b = r + 8 * hi; v = 0x01031000 + 4 * R.randrange(9, 40)
                if hi: p('\taddrldm\tabsl,%d,1,cst+%d' % (b, 4 * len(consts))); consts.append(v)
                else: p('\tlea\t($%08X).l,a%d' % (v, r))
                e = ('ahi+' if hi else '') + R.choice(['ind', 'inc', 'dec']) + '+%d' % r; x = ''; m = (b, 0)
                touch(v - (4 * n if 'dec' in e else 0), 4 * n); a[b] = None; m = None
            p('\t%s\t%s%s' % ('addrldm' if ld else 'addrstm', '%s,%d,%d' % (e, f, n) if ld else '%d,%d,%s' % (f, n, e), x))
            moved(m)
            if ld:
                for i in range(f, f + n): a[i] = None
        elif k < 14: q = len(touched); e, x, m = ea(16); masked.update(touched[q:]); p('\tstoremask\t%d,%d,%s%s' % (V(), V(), e, x)); moved(m)
        elif k < 17:
            n = R.choice(['vmove8', 'vmove16', 'vmove16', 'vmove16bm', 'vmove16wm', 'vmove16c', 'vmove16cbm', 'vmove16cwm']); c = n.startswith('vmove16c'); w = 8 if n == 'vmove8' else 16
            old = list(a)
            sm = R.choice(['ind', 'dis'] + [] if c else ['ind', 'inc', 'dec', 'dis', 'reg']); dm = R.choice(['ind'] if c else ['ind', 'inc', 'dec', 'reg'])
            if sm == 'reg' and n == 'vmove8': sm = 'inc'
            if dm == 'reg' and n == 'vmove8': dm = 'dec'
            r1, r2 = R.randrange(7), R.randrange(7); x = ''
            if R.random() < .15: r2 = r1
            if sm != 'reg': at(r1, 96)
            if dm != 'reg': at(r2, 96)
            if sm != 'reg' and dm != 'reg' and not (base + 64 <= a[r1] <= base + SIZE - 64): at(r1, 96)
            s = '%d' % V(); d = '%d' % V()
            if sm != 'reg':
                q = a[r1] - (w if sm == 'dec' else 0)
                if sm == 'dis': k2 = R.randrange(-40, 40); x = ',%d' % k2; q += k2
                touch(q, w); s = '%s+%d' % (sm, r1)
            if dm != 'reg' and n not in ('vmove8', 'vmove16'): masked.update(range((a[r2] - w) & ~3, a[r2] + w, 4))
            if dm != 'reg': touch(a[r2] - (w if dm == 'dec' else 0), w); d = '%s+%d' % (dm, r2)
            st = {'inc': w, 'dec': -w}
            if sm in st and not (dm in st and r1 == r2): a[r1] += st[sm]
            if dm in st: a[r2] += st[dm]
            p('\t%s\t%s%s,%s%s' % (n, '%d,' % V() if c else '', s, d, x))
        elif k < 18: e, x, m = ea(16); p('\t%s\t%d,%d,%s%s' % (R.choice(['packuswb', 'packpix']), V(), V(), e, x)); moved(m)
        elif k < 20: e, x, m = ea(16); p('\tunpackbusw\t%s,%d%s' % (e, R.randrange(31), x) if R.random() < .2 else '\t%s\t%s,%d,%d%s' % (R.choice(['vaddw', 'veor', 'vmul88', 'bsel', 'mergew', 'vavgb']), e, V(), R.randrange(31), x)); moved(m)
        elif k < 21:
            at(r := R.randrange(7), 64); touch(a[r], 8); n = V()
            if R.random() < .5: p('\tw64\t$01,inc+%d,0,%d' % (r, n))
            else: p('\tw64\t$04,inc+%d,%d,0' % (r, n))
            a[r] += 8
        elif k < 22:
            at(r := R.randrange(7), 64); touch(a[r], 24); q = R.choice(['d0-d3/a%d' % ((r + 1) % 7), 'd2/d5-d7']); 
            if R.random() < .5:
                p('\tmovem.l\t(a%d),%s' % (r, q))
                if 'a' in q: a[(r + 1) % 7] = None
            else: p('\tmovem.l\t%s,(a%d)' % (q, r))
        elif k < 23: at(r := R.randrange(7), 64); touch(a[r], 8); p('\tmove.l\t(a%d)+,d%d' % (r, R.randrange(8)) if R.random() < .5 else '\tmove.l\td%d,(a%d)+' % (R.randrange(8), r)); a[r] += 4
        elif k < 24: p('\tadd.l\td%d,d%d' % (R.randrange(8), R.randrange(8))) ; p('\tveor\t%d,%d,%d' % (V(), V(), V()))
        elif k < 25: lb = 'l%d_%d' % (len(tab), len(o)); p('\ttst.b\td%d\n\tb%s.s\t%s\n\tadd.l\td%d,d%d\n\tvaddb\t%d,%d,%d\n%s:' % (R.randrange(8), R.choice(['eq', 'mi', 'pl', 'vs']), lb, R.randrange(8), R.randrange(8), V(), V(), V(), lb))
        else: p('\tsplat%s\t%d,%d' % (R.choice('bwl'), V(), V())); p('\tmulu.l\td%d,d%d' % (R.randrange(8), R.randrange(8)))
    def multi(v):
        """two stores within a long word of it"""
        return sum(any(v + k in w for k in (-4, 0, 4)) for w in wr) > 1
    wr = []
    for i in range(R.randrange(3, 12)):
        q, n = len(touched), len(o); one()
        if any(l.startswith(('\tvstorem', '\tdatastm', '\taddrstm', '\tstoremask', '\tvmove', '\tpack', '\tw64\t$04', '\tmovem.l\td', '\tmove.l\td')) for l in o[n:]):
            wr.append(set(touched[q:]))
    return sorted(v for v in set(touched) - masked if not multi(v))
consts = []
code = []
tab = []
for c in range(CASES):
    o.clear(); page = R.choice(['ser', 'wt', 'cb', 'nc', 'wt0', 'cb', 'ser']); base, dtt = PAGE[page]
    t = body(base)
    code.append('c%d:\t; %s' % (c, page)); code += o + ['\tjmp\t(done).l']
    turns = [(0, 0, 0)]
    for i in range(1, TURNS):
        k = i % 6                                            # bit 0: a bus error, 1: an interrupt, 2: traced
        bits = [1, 2, 1, 3, 4, R.choice([5, 6, 7, 1, 2])][k]
        turns.append((bits, R.choice(t) if t and bits & 1 else 0, R.choice([R.randrange(1, 60), R.randrange(1, 400)]) if bits & 2 else 0))
    tab.append((c, dtt, turns))
print('''W	equ	16
VEC_AE	equ	h_ae
VEC_IRQ	equ	h_irq
	include	"t_path.i"
MEMB	equ	$01030000
INI	equ	CW+$32000
SAVM	equ	CW+$33000
OUT	equ	CW+$34000
REF	equ	CW+$36000
NR	equ	176
	begin	CB
	move.l	#h_tr,($24).l
	lea	(INI).l,a0
	move.l	#NR,d2
	bsr	fillm
	lea	(SAVM).l,a0
	move.l	#320,d2
	bsr	fillm
	lea	(CW+$31000).l,a0
	move.l	#CW+$5000,d0
	moveq	#63,d1
.m:	move.l	d0,(a0)+
	add.l	#32,d0
	dbra	d1,.m
	lea	(tab).l,a0
cases:	move.l	a0,(cas).l
	clr.l	(turn).l
	move.l	(a0)+,(go).l
	move.l	(a0)+,d0
	cpusha	dc
	movec	d0,dtt0
turns:	move.l	a0,(tp).l
	cpusha	dc
	cinva	dc
	lea	(SAVM).l,a1
	lea	(MEMB-128).l,a2
	moveq	#4,d0
.f:	vloadm	inc+1,0,16
	vstorem	0,16,inc+2
	dbra	d0,.f
	lea	(INI+64).l,a1
	addrldm	inc+1,8,8
	dataldm	inc+1,8,24
	vloadm	inc+1,0,32
	lea	(SAVM+600).l,a1		; (all 64 bits)
	w64	$01,inc+1,0,0
	w64	$01,inc+1,0,1
	w64	$01,inc+1,0,2
	w64	$01,inc+1,0,3
	w64	$01,inc+1,0,4
	w64	$01,inc+1,0,5
	w64	$01,inc+1,0,6
	w64	$01,inc+1,0,7
	w64	$01,inc+1,0,8
	w64	$01,inc+1,0,9
	w64	$01,inc+1,0,10
	w64	$01,inc+1,0,11
	w64	$01,inc+1,0,12
	w64	$01,inc+1,0,13
	w64	$01,inc+1,0,14
	w64	$01,inc+1,0,15
	w64	$01,inc+1,0,16
	w64	$01,inc+1,0,17
	w64	$01,inc+1,0,18
	w64	$01,inc+1,0,19
	w64	$01,inc+1,0,20
	w64	$01,inc+1,0,21
	w64	$01,inc+1,0,22
	w64	$01,inc+1,0,23
	w64	$01,inc+1,0,24
	w64	$01,inc+1,0,25
	w64	$01,inc+1,0,26
	w64	$01,inc+1,0,27
	w64	$01,inc+1,0,28
	w64	$01,inc+1,0,29
	w64	$01,inc+1,0,30
	w64	$01,inc+1,0,31
	fmove.l	#3,fp0
	clr.l	(nev).l
	move.l	(a0)+,d0
	btst	#0,d0
	beq.s	.nb
	cmp.w	#1,(CAP).l
	beq.s	.nb
	move.l	(a0),($F2E0).l
.nb:	nop
	addq.l	#4,a0
	move.w	#$2000,d1
	btst	#2,d0
	beq.s	.nt
	move.w	#$A000,d1
.nt:	move.w	d1,(srv).l
	btst	#1,d0
	beq.s	.ni
	move.w	2(a0),(IRQIN).l
.ni:	move.l	(go).l,-(sp)
	movem.l	(INI).l,d0-d7/a0-a6
	move.w	(srv).l,sr
	rts
done:	move.w	#$2700,sr
	move.w	#0,(IRQIN).l
	move.l	d0,(OUT).l
	nop
	move.w	#0,(IPLREG).l
	movem.l	d1-d7/a0-a7,(OUT+4).l
	lea	(STK).l,sp
	move.l	#0,($F2E0).l
	nop
	lea	(OUT+64).l,a0
	addrstm	8,8,inc+0
	datastm	8,24,inc+0
	vstorem	0,32,inc+0
	cpusha	dc
	cinva	dc
	lea	(MEMB-128).l,a1
	moveq	#4,d0
.g:	vloadm	inc+1,0,16
	vstorem	0,16,inc+0
	dbra	d0,.g
	w64	$04,inc+0,1,0
	w64	$04,inc+0,2,0
	w64	$04,inc+0,3,0
	w64	$04,inc+0,4,0
	w64	$04,inc+0,5,0
	w64	$04,inc+0,6,0
	w64	$04,inc+0,7,0
	w64	$04,inc+0,8,0
	w64	$04,inc+0,9,0
	w64	$04,inc+0,10,0
	w64	$04,inc+0,11,0
	w64	$04,inc+0,12,0
	w64	$04,inc+0,13,0
	w64	$04,inc+0,14,0
	w64	$04,inc+0,15,0
	w64	$04,inc+0,16,0
	w64	$04,inc+0,17,0
	w64	$04,inc+0,18,0
	w64	$04,inc+0,19,0
	w64	$04,inc+0,20,0
	w64	$04,inc+0,21,0
	w64	$04,inc+0,22,0
	w64	$04,inc+0,23,0
	w64	$04,inc+0,24,0
	w64	$04,inc+0,25,0
	w64	$04,inc+0,26,0
	w64	$04,inc+0,27,0
	w64	$04,inc+0,28,0
	w64	$04,inc+0,29,0
	w64	$04,inc+0,30,0
	w64	$04,inc+0,31,0
	lea	(OUT).l,a0
	lea	(REF).l,a1
	move.w	#NR+381,d1
	tst.l	(turn).l
	bne.s	.cmp
.cp:	move.l	(a0)+,(a1)+
	dbra	d1,.cp
	bra.s	.next
.cmp:	move.l	(a1)+,d2
	move.l	(a0)+,d3
	cmp.l	d2,d3
	dbne	d1,.cmp
	beq.s	.next
	move.l	(go).l,(LOGREG).l
	move.l	(turn).l,(LOGREG).l
	move.l	(nev).l,(LOGREG).l
	sub.l	#NR+381,d1
	neg.l	d1
	move.l	d1,(LOGREG).l
	move.l	d2,(LOGREG).l
	move.l	d3,(LOGREG).l
	moveq	#1,d7
	bra	fail
.next:	move.l	(tp).l,a0
	lea	12(a0),a0
	addq.l	#1,(turn).l
	cmp.l	#%d,(turn).l
	bne	turns
	cmp.l	#tab_e,a0
	bne	cases
	move.l	(total).l,(LOGREG).l
	bra	pass
clob	macro				; what an interrupt may do
	vstorem	3,2,dec+7
	w64	$04,dec+7,13,0
	vmullw	4,4,3
	veor	3,3,4
	w64	$01,inc+7,0,13
	vloadm	inc+7,3,2
	endm
h_irq:	move.w	#0,(IPLREG).l
	addq.l	#1,(nev).l
	clob
	rte
h_tr:	addq.l	#1,(nev).l
	clob
	rte
h_ae:	movem.l	d0-d1/a0,-(sp)
	move.l	#0,($F2E0).l
	nop
	addq.l	#1,(nev).l
	addq.l	#1,(total).l
	tst.b	19+12(sp)
	bpl.s	.r
	add.l	#$10000,(total).l
	move.l	$28+12(sp),a0		; a store: WB1 (MC68040UM 8.4.6), its data as on the bus
	move.l	a0,d1
	and.w	#3,d1
	lsl.w	#3,d1
	move.l	$2C+12(sp),d0
	rol.l	d1,d0
	move.w	$12+12(sp),d1
	and.w	#$60,d1
	beq.s	.wl
	swap	d0
	cmp.w	#$40,d1
	beq.s	.ww
	lsr.w	#8,d0
	move.b	d0,(a0)
	bra.s	.r
.ww:	move.w	d0,(a0)
	bra.s	.r
.wl:	move.l	d0,(a0)
.r:	nop
	movem.l	(sp)+,d0-d1/a0
	rte
	cnop	0,4
cas:	dc.l	0
turn:	dc.l	0
go:	dc.l	0
tp:	dc.l	0
nev:	dc.l	0
total:	dc.l	0
srv:	dc.l	0
	org	$40000''' % TURNS)
print('\n'.join(code)); print('\tcnop\t0,4\ntab:')
for c, d, t in tab:
    print('\tdc.l\tc%d,$%08X' % (c, d))
    for x in t: print('\tdc.l\t%d,$%08X,%d' % x)
print('tab_e:\ncst:\tdc.l\t' + ','.join('$%08X' % x for x in consts or [0]))
