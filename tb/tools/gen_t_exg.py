#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Generate tb/asm/t_exg.s: tb/tools/gen_t_exg.py > tb/asm/t_exg.s   (the same text every time)

One straight line of instructions, more than half of them EXG: all 192 operation words, and what stands next to one uses the registers
that it has just written, as data, as base, as index, as the value or the address of a store, as the operand of a late unit.  All registers
hold addresses in a pool of memory, so any of them may be A7 and any may be a base or an index; a few hold products.

A table has a sum over all registers and flags for each address in the line.  Every exception handler makes the same sum of what it finds
and compares it with the entry of the PC in its frame."""
import random

M = 0xFFFFFFFF
POOL, OUT, ISPTOP = 0x8000, 0xC000, 0xE000
N = 900
rnd = random.Random(66)
r = [0] * 16                    # D0-D7, A0-A7
ccr = 0
mem = {}                        # what the line has stored
code, sums, loads = [], {}, []  # words; offset -> sum; (offset, address) of each load


def adr(k, e):                  # 16 parts of 1 KB: constants from $280 on, stores from $2C0 on, a frame below $200
    return POOL + 0x400 * k + 0x200 + 4 * e


def const(a):                   # the long word at a constant's place: an address again
    x = (a * 0x9E3779B1) & M
    return adr(x >> 28, x >> 24 & 15)


def ptr(v):
    return POOL <= v < POOL + 0x4000 and v & 0x3FF in range(0x200, 0x240, 4)


def rol(x, n):
    return (x << n | x >> (32 - n)) & M


def total():
    h = 0
    for x in r + [ccr]:
        h = (rol(h, 5) + x) & M
    return h


def nz(v, keep=16):
    global ccr
    ccr = ccr & keep | (v >> 31) << 3 | (v == 0) << 2


def emit(*w):
    sums[2 * len(code)] = before
    code.extend(x & 0xFFFF for x in w)


def ea_disp(s, off):            # d16 from register s to `off` of its part
    return off - (r[s] & 0x3FF)


def step(todo, hot):
    """one instruction; returns the registers it wrote"""
    global ccr
    junk = [i for i in range(16) if not ptr(r[i])]
    pick = lambda c, p=0.75: rnd.choice([i for i in hot if i in c] or c) if rnd.random() < p else rnd.choice(c)
    al = list(range(16))
    adrs = [i for i in al if i not in junk]
    here = 2 * len(code)
    out = OUT + 4 * len([a for a in mem if a >= OUT])
    x = rnd.random()
    if x < 0.55:
        for _ in range(300):
            a = pick(al)
            b = pick(al, 0.4)
            if a < 8 <= b or a // 8 == b // 8:
                pass
            else:
                a, b = b, a
            w = 0xC140 | a << 9 | b if b < 8 else 0xC148 | (a - 8) << 9 | b - 8 if a >= 8 else 0xC188 | a << 9 | b - 8
            if 15 in (a, b) and not (ptr(r[a]) and ptr(r[b])):
                continue
            if w in todo or rnd.random() < 0.03 or not todo:
                break
        else:
            return hot
        emit(w)
        todo.discard(w)
        r[a], r[b] = r[b], r[a]
        return [a, b]
    if x < 0.64:                                            # move.l Rn,(out).l
        s = pick(al)
        emit(0x23C0 | s, 0, out)
        mem[out] = r[s]
        nz(r[s])
    elif x < 0.76:                                          # move.l (d16,An),(out).l / (d16,An),Rn / (bd,Rn.l),Rn
        k = 4 * rnd.randrange(16)
        idx = rnd.random() < 0.4
        s = pick(adrs if idx else [i for i in adrs if i > 7])
        a = (r[s] & ~0x3FF) + 0x280 + k
        if any(a == l[1] for l in loads[-6:]):              # (the next few are at other places: the test of bus errors needs it)
            return hot
        ea = 0x30 if idx else 0x28 | s - 8
        ext = (s << 12 | 0x09A0, a - r[s]) if idx else (a - r[s],)
        loads.append((here, a))
        v = const(a)
        if rnd.random() < 0.4:
            emit(0x23C0 | ea, *ext, 0, out)
            mem[out] = v
            nz(v)
        else:
            d = rnd.choice(junk) if junk and rnd.random() < 0.6 else rnd.randrange(16)
            emit(0x2000 | (d & 7) << 9 | (d >> 3) << 6 | ea, *ext)
            r[d] = v
            if d < 8:
                nz(v)
            return [d]
    elif x < 0.81:                                          # move.l Rn,(d16,An)
        s, d = pick(al), pick([i for i in adrs if i > 7])
        a = (r[d] & ~0x3FF) + 0x2C0 + 4 * rnd.randrange(16)
        emit(0x2140 | (d - 8) << 9 | s, a - r[d])
        mem[a] = r[s]
        nz(r[s])
    elif x < 0.85:                                          # lea (d16,An),An
        s, d = pick([i for i in adrs if i > 7]), pick(range(8, 16))
        v = (r[s] & ~0x3FF) + 0x200 + 4 * rnd.randrange(16)
        emit(0x41E8 | (d - 8) << 9 | s - 8, v - r[s])
        r[d] = v
        return [d]
    elif x < 0.92:                                          # addq.l #4, subq.l #4
        s = pick(adrs)
        up = r[s] & 0x3F == 0 or r[s] & 0x3F != 0x3C and rnd.random() < 0.5
        emit((0x5880 if up else 0x5980) | s)
        r[s] += 4 if up else -4
        if s < 8:
            ccr = 0
        return [s]
    elif x < 0.95:                                          # move.l Rn,Rn
        s, d = pick(adrs), pick(al)
        emit(0x2000 | (d & 7) << 9 | (d >> 3) << 6 | s)
        r[d] = r[s]
        if d < 8:
            nz(r[d])
        return [d]
    elif len(junk) < 5:                                     # rol.l #3,Dn ; mulu.w Dn,Dn: late results
        d = pick(range(8))
        if x < 0.975:
            emit(0xE798 | d)
            r[d] = rol(r[d], 3)
            nz(r[d])
            ccr |= r[d] & 1
        else:
            s = pick(range(8))
            emit(0xC0C0 | d << 9 | s)
            r[d] = (r[s] & 0xFFFF) * (r[d] & 0xFFFF)
            nz(r[d])
        return [d]
    return hot


for i in range(16):
    r[i] = adr(rnd.randrange(16), rnd.randrange(16))
init = list(r)
todo = {0xC140 | a << 9 | b for a in range(8) for b in range(8)} | {0xC148 | a << 9 | b for a in range(8) for b in range(8)} | \
       {0xC188 | a << 9 | b for a in range(8) for b in range(8)}
assert len(todo) == 192
hot, n = [], 0
while n < N or todo:
    before, was = total(), len(code)
    hot = step(todo, hot)
    n += len(code) != was
    assert n < 3 * N
end = 2 * len(code)
sums[end] = sums[end + 2] = total()                         # the TRAP, and the PC in its frame


def table(name, v):
    print(name + ":")
    for i in range(0, len(v), 8):
        print("\tdc.l\t" + ",".join("$%X" % x for x in v[i:i + 8]))


print(r"""; Generated by tb/tools/gen_t_exg.py: do not edit.
; EXG (AP68080, T066: one uop, whose second result goes the way of an address-register update).
; assembled with vasmm68k_mot -Fbin -m68040
;
; A straight line of instructions, more than half of them EXG, all 192 operation words; what stands next to one uses its registers at once:
; as data, base, index, for a store, an update, a late unit.  `sums` has a sum over the registers and flags for each address in the line,
; and every handler compares it with the registers it finds.  The line runs, each time in user mode, with ISP and with MSP
; (A7 is one of the registers):
;   0    as it is, twice: only the end and what it has stored are checked
;   1    traced: every instruction alone
;   2    a level 2 interrupt some clocks after each RTE of the one before, so that one comes at every place of the pipeline
;   3    data cache off, a bus error on each load, half of them in one run and half in the next: the PC, all registers, once more from there
; A failure prints kind * 16 + stack, the PC in the frame, the sum and the one that it should be.

FAILREG	equ	$F100
DONEREG	equ	$F102
PRINT	equ	$F104
IPLREG	equ	$F110
IPLDLY	equ	$F148
BERRA	equ	$F2E0""")
print("POOL\tequ\t$%X\nISPTOP\tequ\t$%X" % (POOL, ISPTOP))
print(r"""
	org	0
	dc.l	ISPTOP,start,h_berr
	rept	6
	dc.l	unexp
	endr
	dc.l	h_trace
	rept	16
	dc.l	unexp
	endr
	dc.l	h_irq			; 26
	rept	5
	dc.l	unexp
	endr
	dc.l	h_trap			; 32
	rept	223
	dc.l	unexp
	endr
	org	$400
start:	lea	(POOL).l,a0		; constants: addresses in the pool
	move.w	#$FFF,d1
.c:	move.l	a0,d0
	mulu.l	#$9E3779B1,d0
	rol.l	#8,d0
	move.l	d0,d2
	and.l	#$F0,d0
	lsl.l	#6,d0
	and.l	#15,d2
	lsl.l	#2,d2
	lea	(POOL+$200,d0.l),a1
	add.l	d2,a1
	move.l	a1,(a0)+
	dbra	d1,.c
	clr.l	(kind).l
next:	clr.l	(turn).l
nturn:	clr.l	(stack).l
nstack:	bra	run
done:	addq.l	#1,(stack).l
	cmp.l	#3,(stack).l
	bne.s	nstack
	addq.l	#1,(turn).l
	move.l	(kind).l,d0
	move.l	(turns,pc,d0.l*4),d1
	cmp.l	(turn).l,d1
	bne.s	nturn
	addq.l	#1,(kind).l
	cmp.l	#4,(kind).l
	bne	next
	move.w	#$600D,DONEREG
	bra	*
turns:	dc.l	2,1,2,2

; one run
run:	lea	(outs).l,a0
.clr:	move.l	(a0)+,d0
	beq.s	.go
	move.l	d0,a1
	clr.l	(a1)
	addq.l	#4,a0
	bra.s	.clr
.go:	cpusha	dc
	move.l	#$80008000,d0
	moveq	#0,d1			; SR
	clr.l	(nsum).l
	clr.l	(nexc).l
	move.l	(kind).l,d2
	subq.l	#1,d2
	bne.s	.k2
	move.w	#$8000,d1
.k2:	subq.l	#1,d2
	bne.s	.k3
	move.l	(turn).l,d3
	lsl.w	#3,d3
	addq.w	#8,d3
	move.w	d3,(gap).l
	move.w	#40,(IPLDLY).l
.k3:	subq.l	#1,d2
	bne.s	.k4
	move.l	#$00008000,d0
	move.l	(turn).l,d3
	lea	(loads,d3.l*8),a0
	move.l	a0,(load).l
	move.l	4(a0),(BERRA).l
.k4:	movec	d0,cacr
	move.l	(i7).l,a0
	lea	-8(a0),a1
	move.l	(stack).l,d2
	bne.s	.isp
	move.l	a0,usp
	lea	(ISPTOP-8).l,a1
	bra.s	.set
.isp:	or.w	#$2000,d1
	subq.l	#1,d2
	beq.s	.set
	or.w	#$1000,d1
	movec	a1,msp
	move.w	#$3700,sr
.set:	move.l	a1,sp
	move.w	d1,(sp)
	move.l	#line,2(sp)
	clr.w	6(sp)
	movem.l	(init).l,d0-d7/a0-a6
	rte

; the registers and flags that the exception has found, against the sum of the PC: movem.l d0-d7/a0-a6,-(sp) ; bsr state.  a1: the frame;
; d5: 0 if the PC is not in the line
state:	lea	4(sp),a0
	lea	64(sp),a1
	bsr	.fmt
	subq.w	#1,d2
	bne.s	.sr
	movec	msp,a1			; the throwaway frame of an interrupt
	bsr	.fmt
	subq.w	#1,d2
.sr:	move.w	(a1),d3
	btst	#13,d3
	bne.s	.sup
	move.l	usp,a2
	bra.s	.sum
.sup:	lea	8(a1),a2		; format 0
	addq.w	#1,d2
	beq.s	.sum
	addq.l	#4,a2			; format 2
	subq.w	#2,d2
	beq.s	.sum
	lea	60(a1),a2
	subq.w	#5,d2
	beq.s	.sum
	move.w	6(a1),d5
	bra	bad
.sum:	moveq	#0,d0
	moveq	#14,d1
.add:	rol.l	#5,d0
	add.l	(a0)+,d0
	dbra	d1,.add
	rol.l	#5,d0
	add.l	a2,d0
	rol.l	#5,d0
	moveq	#31,d1
	and.l	d3,d1
	add.l	d1,d0
	moveq	#0,d5
	move.l	2(a1),d4
	sub.l	#line,d4
	cmp.l	#lend-line+2,d4
	bhi.s	.out
	moveq	#1,d5
	addq.l	#1,(nsum).l
	lea	(sums).l,a0
	add.l	d4,d4
	cmp.l	(a0,d4.l),d0
	beq.s	.out
	move.l	(a0,d4.l),d5
	bra	bad
.out:	rts
.fmt:	move.b	6(a1),d2
	and.w	#$F0,d2
	lsr.w	#4,d2
	rts

h_trace:
	movem.l	d0-d7/a0-a6,-(sp)
	bsr	state
	movem.l	(sp)+,d0-d7/a0-a6
	rte
h_irq:	movem.l	d0-d7/a0-a6,-(sp)
	clr.w	(IPLREG).l
	bsr	state
	tst.l	d5
	beq.s	.end
	addq.l	#1,(nexc).l
	move.l	(nexc).l,d0		; the next: gap + 0 to 63 clocks from now, in no order (RTE with two frames takes about 40)
	mulu.w	#13,d0
	and.w	#63,d0
	add.w	(gap).l,d0
	move.w	d0,(irqn).l
	movem.l	(sp)+,d0-d7/a0-a6
	move.w	(irqn).l,(IPLDLY).l
	rte
.end:	movem.l	(sp)+,d0-d7/a0-a6
	rte
h_berr:	movem.l	d0-d7/a0-a6,-(sp)
	move.l	(BERRA).l,d6
	clr.l	(BERRA).l
	bsr	state
	move.l	d6,d5
	move.l	20(a1),d0		; the address of the fault
	cmp.l	d6,d0
	bne	bad
	move.l	(load).l,a0
	move.l	(a0),d5			; the PC of this load
	move.l	2(a1),d0
	cmp.l	d5,d0
	bne	bad
	addq.l	#1,(nexc).l
	lea	16(a0),a0		; the load after the next one
	move.l	a0,(load).l
	move.l	4(a0),(BERRA).l
	movem.l	(sp)+,d0-d7/a0-a6
	rte
h_trap:	movem.l	d0-d7/a0-a6,-(sp)
	bsr	state
	move.w	#$2700,sr
	lea	(ISPTOP).l,sp
	clr.w	(IPLDLY).l
	clr.w	(IPLREG).l
	clr.l	(BERRA).l
	lea	(outs).l,a0		; what the line has stored
.o:	move.l	(a0)+,d4
	beq.s	.cnt
	move.l	d4,a1
	move.l	(a1),d0
	move.l	(a0)+,d5
	cmp.l	d5,d0
	beq.s	.o
	lea	(line-2,d4.l),a1	; (prints the address)
	bra	bad
.cnt:	move.l	(nsum).l,d0		; how many exceptions there have been
	move.l	(kind).l,d1
	move.l	(nsums,pc,d1.l*4),d5
	lea	(line).l,a1
	subq.l	#2,d1
	beq.s	.irq
	blt.s	.eq
	add.l	(turn).l,d0		; (an odd number of loads: one less in the second run)
	tst.l	(odd).l
	bne.s	.eq
	sub.l	(turn).l,d0
.eq:	cmp.l	d5,d0
	beq	done
	bra	bad
.irq:	cmp.l	d5,d0
	bhs	done
bad:	move.l	(kind).l,d1
	lsl.l	#4,d1
	add.l	(stack).l,d1
	move.l	d1,(PRINT).l
	move.l	2(a1),(PRINT).l
	move.l	d0,(PRINT).l
	move.l	d5,(PRINT).l
	move.w	(kind+2).l,FAILREG
	move.w	#$BAD0,DONEREG
	bra	*
unexp:	lea	(sp),a1
	bra.s	bad
""")
print("nsums:\tdc.l\t1,%d,40,%d\nodd:\tdc.l\t%d" % (n + 1, (len(loads) + 1) // 2 + 1, len(loads) & 1))
print("i7:\tdc.l\t$%X" % init[15])
table("init", init[:15])
print("loads:\t; PC, address of each load")
for o, a in loads:
    print("\tdc.l\tline+$%X,$%X" % (o, a))
print("\tdc.l\t0,0,0,0")
table("outs", [x for a in sorted(mem) for x in (a, mem[a])] + [0])
table("sums", [sums.get(o, 0) for o in range(0, end + 4, 2)])
print("\tcnop\t0,16\nline:\t; %d instructions" % n)
for i in range(0, len(code), 8):
    print("\tdc.w\t" + ",".join("$%04X" % x for x in code[i:i + 8]))
print("lend:\ttrap\t#0")
for v in "kind turn stack nsum nexc load gap irqn".split():
    print("%s:\tdc.l\t0" % v)
