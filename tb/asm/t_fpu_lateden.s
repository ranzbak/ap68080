; AP68080 (T085): an operation that must take vector 55, close behind the one that has just made its operand denormal.  An operation leaves EX at once if it
; cannot trap; so EX must know that the operand is not there yet, whatever the FPU did before.
; Every program is <pre> <maker> <gap> <reader>: the makers write FP5, the readers read it.  It is put together in `buf` and runs twice, for the first run waits
; for the instruction cache.  It must take the same exceptions, and leave the same FP5, FP1, D0 and memory, as the one with a read of FPSR between all parts.
; In lock step (tb/run_lock.sh) FPSR, FPIAR and the exceptions' frames are compared too.
; STEP: one of so many combinations of <pre> and <gap> runs for each maker and reader, another one for each; 1: all of them (30 million clocks).
; Failure: 1 other exceptions, 2 FP5 or FP1, 3 D0 or memory.  The number printed is the case: maker, reader, pre, gap, a byte each, from 0.
; assembled with vasmm68k_mot -Fbin -m68040

FAILREG	equ	$F100
DONEREG	equ	$F102
	ifnd	STEP
STEP	equ	17
	endc
buf	equ	$8000
res	equ	$9000			; what the reference leaves
out	equ	$9100			; what a reader stores
cold	equ	$40000			; read by a gap: seldom in the data cache


	org	0
	dc.l	$7000,start
	rept	254
	dc.l	exc
	endr

	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	($F2E8).l,d0
	moveq	#13,d1
	lsr.l	d1,d0
	and.w	#3,d0
	cmp.w	#2,d0
	beq.s	.bank
	clr.l	bankm			; no BANK prefix with three operands: the lists end before it
	clr.l	bankr
.bank:	moveq	#0,d7			; counts the combinations
	lea	cold,a3
	lea	makers(pc),a4
.m:	lea	readers(pc),a5
.r:	lea	pres(pc),a6
.p:	lea	gaps(pc),a2
.g:	addq.l	#1,d7
	cmp.w	#STEP,d7
	blo.s	.next
	moveq	#0,d7
	bsr	reference
	bsr	tight
	bsr	tight
.next:	addq.l	#4,a2
	tst.l	(a2)
	bne.s	.g
	addq.l	#4,a6
	tst.l	(a6)
	bne.s	.p
	addq.l	#1,d7			; (so that the next reader meets others)
	addq.l	#4,a5
	tst.l	(a5)
	bne.s	.r
	addq.l	#4,a4
	tst.l	(a4)
	bne.s	.m
	move.w	#$600D,(DONEREG).l
.w:	bra.s	.w

; put a fragment behind A0
copy:	move.w	(a1)+,d0
	bra.s	.t
.c:	move.w	(a1)+,(a0)+
.t:	subq.w	#2,d0
	bpl.s	.c
	rts

reference:
	lea	buf,a0
	move.l	(a6),a1
	bsr	copy
	move.l	#$F200A800+(6<<16),(a0)+	; fmove.l fpsr,d6: waits until all is done (an FNOP does not)
	move.l	(a4),a1
	bsr	copy
	move.l	#$F200A800+(6<<16),(a0)+
	move.l	(a5),a1
	bsr	copy
	bsr	run
	lea	res,a0
	move.l	d5,(a0)+
	move.l	d0,(a0)+
	fmovem.x fp1/fp5,(a0)
	lea	24(a0),a0
	move.l	out,(a0)+
	move.l	out+4,(a0)+
	move.l	out+8,(a0)+
	rts

tight:	lea	buf,a0
	move.l	(a6),a1
	bsr	copy
	move.l	(a4),a1
	bsr	copy
	move.l	(a2),a1
	bsr	copy
	move.l	(a5),a1
	bsr	copy
	bsr	run
	lea	res,a0
	cmp.l	(a0)+,d5
	bne	fail1
	cmp.l	(a0)+,d0
	bne	fail3
	fmovem.x fp1/fp5,-(sp)
	moveq	#5,d1
.f:	move.l	(sp)+,d2
	cmp.l	(a0)+,d2
	bne	fail2
	dbra	d1,.f
	move.l	out,d1
	cmp.l	(a0)+,d1
	bne	fail3
	move.l	out+4,d1
	cmp.l	(a0)+,d1
	bne	fail3
	move.l	out+8,d1
	cmp.l	(a0)+,d1
	bne	fail3
	rts

; run what is in buf up to A0
run:	move.l	#$F2804E75,d0		; fnop, rts
	move.w	d0,d1
	swap	d0
	move.w	d0,(a0)+
	clr.w	(a0)+
	move.w	d1,(a0)+
	lea	buf,a0
	cpushl	bc,(a0)
	lea	64(a0),a0
	cpushl	bc,(a0)
	fmove.l	#0,fpcr
	fmove.l	#0,fpsr
	fmovem.x values(pc),fp0-fp7
	clr.l	out
	clr.l	out+4
	clr.l	out+8
	lea	out,a1
	lea	64(a3),a3
	cmp.l	#cold+$E000,a3
	blo.s	.a
	lea	cold,a3
.a:	moveq	#0,d0
	moveq	#0,d2
	moveq	#3,d1
	moveq	#0,d5
	moveq	#0,d3
	jsr	buf
	fmove.l	fpsr,out+12		; (for the lock step)
	rts

exc:	swap	d5
	add.w	6(sp),d5
	swap	d5
	addq.w	#1,d5
	frestore null(pc)
	rte
	cnop	0,4
null:	dc.l	0

fail1:	moveq	#1,d3
	bra.s	bad
fail2:	moveq	#2,d3
	bra.s	bad
fail3:	moveq	#3,d3
bad:	sub.l	#makers,a4		; the four offsets are multiples of 4
	sub.l	#readers,a5
	sub.l	#pres,a6
	sub.l	#gaps,a2
	move.l	a4,d4
	lsl.l	#8,d4
	add.l	a5,d4
	lsl.l	#8,d4
	add.l	a6,d4
	lsl.l	#8,d4
	add.l	a2,d4
	lsr.l	#2,d4
	move.l	d4,($F104).l
	move.l	d5,($F104).l
	move.l	res,($F104).l
	move.w	d3,(FAILREG).l
	move.w	#$bad0,(DONEREG).l
	stop	#$2700

; FP0 1.5, FP1 3.25, FP2 1.1 * 2^-141, FP3 2^-45, FP4 1.1 * 2^-1030, FP5 1.1 * 2^-140, FP6 1.1 * 2^-16250, FP7 7
	cnop	0,4
values:	dc.l	$3FFF0000,$C0000000,0
	dc.l	$40000000,$D0000000,0
	dc.l	$3F720000,$8CCCCCCC,$CCCCC800
	dc.l	$3FD20000,$80000000,0
	dc.l	$3BF90000,$8CCCCCCC,$CCCCC800
	dc.l	$3F730000,$8CCCCCCC,$CCCCC800
	dc.l	$00850000,$8CCCCCCC,$CCCCC800
	dc.l	$40010000,$E0000000,0
raw:	dc.l	$3F810000,$00012345,$67800000	; a denormal single as a register has it
dbl:	dc.l	$37300000,$00000000		; 2^-140
two:	dc.l	2
sng:	dc.l	$3FC00000

makers:	dc.l	m1,m2,m3,m4,m5,m6,m7,m8,m9,m10,m11,m12,m13
bankm:	dc.l	m14,0
readers:
	dc.l	r1,r2,r3,r4,r5,r6,r7,r8,r9,r10,r11,r12,r13,r14,r15,r16,r17,r18,r19,r20,r21,r22,r23,r24,r25,r26
bankr:	dc.l	r27,r28,r29,0
pres:	dc.l	p1,p2,p3,p4,p5,p6,p7,p8,p9,p10,p11,0
gaps:	dc.l	g1,g2,g3,g4,g5,g6,g7,g8,0

; a fragment: its length, its words
m1:	dc.w	m1e-m1-2
	fsadd.x	fp2,fp5
m1e:
m2:	dc.w	m2e-m2-2
	fsmul.x	fp1,fp5
m2e:
m3:	dc.w	m3e-m3-2
	fsmove.x	fp2,fp5
m3e:
m4:	dc.w	m4e-m4-2
	fsmove.d	(dbl).l,fp5
m4e:
m5:	dc.w	m5e-m5-2
	fsneg.x	fp5
m5e:
m6:	dc.w	m6e-m6-2
	fsdiv.x	fp0,fp5
m6e:
m7:	dc.w	m7e-m7-2
	fsmul.l	#3,fp5
m7e:
m8:	dc.w	m8e-m8-2
	fsadd.w	d2,fp5
m8e:
m9:	dc.w	m9e-m9-2
	fdmove.x	fp4,fp5
m9e:
m10:	dc.w	m10e-m10-2
	fmul.x	fp6,fp5
m10e:
m11:	dc.w	m11e-m11-2
	fmovem.x (raw).l,fp5
m11e:
m12:	dc.w	m12e-m12-2
	fadd.x	fp2,fp5			; (denormal only with p7's FPCR)
m12e:
m13:	dc.w	m13e-m13-2
	fmove.x	fp3,fp5			; two results on their way
	fmul.x	fp3,fp5
	fsmul.x	fp3,fp5
m13e:
m14:	dc.w	m14e-m14-2
	dc.w	$7F00,$F200,$0163		; bank: fsmul.x fp0,fp2,fp5
m14e:
r1:	dc.w	r1e-r1-2
	fmul.b	#3,fp5			; an integer: FP5 is read in the second pass only
r1e:
r2:	dc.w	r2e-r2-2
	fadd.l	(two).l,fp5
r2e:
r3:	dc.w	r3e-r3-2
	fsub.w	d1,fp5
r3e:
r4:	dc.w	r4e-r4-2
	fmul.l	d1,fp5
r4e:
r5:	dc.w	r5e-r5-2
	fsadd.w	#1,fp5
r5e:
r6:	dc.w	r6e-r6-2
	fcmp.l	#1,fp5
r6e:
r7:	dc.w	r7e-r7-2
	fcmp.w	d1,fp5
	fbgt	.x
	addq.l	#1,d0
.x:
r7e:
r8:	dc.w	r8e-r8-2
	fdiv.l	#3,fp5
r8e:
r9:	dc.w	r9e-r9-2
	fsgldiv.w	d1,fp5
r9e:
r10:	dc.w	r10e-r10-2
	fadd.x	fp1,fp5
r10e:
r11:	dc.w	r11e-r11-2
	fadd.s	(sng).l,fp5
r11e:
r12:	dc.w	r12e-r12-2
	fcmp.x	fp1,fp5
r12e:
r13:	dc.w	r13e-r13-2
	fadd.x	fp5,fp1
r13e:
r14:	dc.w	r14e-r14-2
	fmove.x	fp5,fp1
r14e:
r15:	dc.w	r15e-r15-2
	fabs.x	fp5,fp1
r15e:
r16:	dc.w	r16e-r16-2
	fcmp.x	fp5,fp1
r16e:
r17:	dc.w	r17e-r17-2
	ftst.x	fp5
	fbeq	.x
	addq.l	#1,d0
.x:
r17e:
r18:	dc.w	r18e-r18-2
	fint.x	fp5,fp1
r18e:
r19:	dc.w	r19e-r19-2
	fintrz.x fp5,fp1
r19e:
r20:	dc.w	r20e-r20-2
	fsqrt.x	fp5,fp1
r20e:
r21:	dc.w	r21e-r21-2
	fsin.x	fp5,fp1
r21e:
r22:	dc.w	r22e-r22-2
	fmove.l	fp5,d0
r22e:
r23:	dc.w	r23e-r23-2
	fmove.b	fp5,(a1)
r23e:
r24:	dc.w	r24e-r24-2
	fmove.s	fp5,(a1)
r24e:
r25:	dc.w	r25e-r25-2
	fmove.d	fp5,(a1)
r25e:
r26:	dc.w	r26e-r26-2
	fmove.x	fp5,(a1)
r26e:
r27:	dc.w	r27e-r27-2
	dc.w	$7910,$F23C,$42A3,0,3		; bank: fmul.l #3,fp5,fp9
r27e:
r28:	dc.w	r28e-r28-2
	dc.w	$7910,$F201,$52A3		; bank: fmul.w d1,fp5,fp9
r28e:
r29:	dc.w	r29e-r29-2
	dc.w	$7110,$F200,$14A2		; bank: fadd.x fp5,fp1,fp9: a denormal source does not trap
r29e:
p1:	dc.w	p1e-p1-2
	move	#$2400,sr			; the FPU is idle
p1e:
p2:	dc.w	p2e-p2-2
p2e:
p3:	dc.w	p3e-p3-2
	fadd.x	fp0,fp7
p3e:
p4:	dc.w	p4e-p4-2
	fadd.x	fp0,fp7
	fmul.x	fp0,fp7
p4e:
p5:	dc.w	p5e-p5-2
	fadd.l	#1,fp7
p5e:
p6:	dc.w	p6e-p6-2
	fdiv.x	fp0,fp7
p6e:
p7:	dc.w	p7e-p7-2
	fmove.l	#$40,fpcr		; round to single
p7e:
p8:	dc.w	p8e-p8-2
	fmove.x	fp3,16(a1)
p8e:
p9:	dc.w	p9e-p9-2
	fdmove.x	fp2,fp7			; not marked as one for the state machine
p9e:
p10:	dc.w	p10e-p10-2
	fadd.x	fp0,fp7
	moveq	#1,d6
p10e:
p11:	dc.w	p11e-p11-2
	fmove.x	fp3,fp7
	fadd.w	d2,fp7
	fmove.x	fp3,fp7
p11e:
g1:	dc.w	g1e-g1-2
g1e:
g2:	dc.w	g2e-g2-2
	moveq	#1,d6
g2e:
g3:	dc.w	g3e-g3-2
	moveq	#1,d6
	addq.l	#1,d6
g3e:
g4:	dc.w	g4e-g4-2
	moveq	#1,d6
	addq.l	#1,d6
	swap	d6
g4e:
g5:	dc.w	g5e-g5-2
	fadd.x	fp0,fp7
g5e:
g6:	dc.w	g6e-g6-2
	fadd.x	fp0,fp7
	moveq	#1,d6
g6e:
g7:	dc.w	g7e-g7-2
	fadd.l	#1,fp7
g7e:
g8:	dc.w	g8e-g8-2
	move.l	(a3),d6			; seldom in the cache
g8e:
