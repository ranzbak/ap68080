; SPDX-License-Identifier: GPL-2.0-or-later
; T087: an interrupt at every clock of a sequence of loads and stores of W bytes: over line ends, misses, stores behind the step that makes their data, loads of
; what has just been stored.  Registers, An and memory as without an interrupt.  The handler uses the same path, by turns with nothing else, CPUSHL of the lines in
; use, CPUSHA, and loads that take all four ways of a set in use.
; Failure: 1 a register, 2 an An, 3 memory, 4 interrupts not one, 5 the clocks met less than half of the instructions.  Logged: offset, clock, PC of the interrupt.
VEC_AE	equ	unexp
VEC_IRQ	equ	h_irq
	include	"t_path.i"
REG	equ	CA+$20000		; a0 from here, a1 from + 256, a2 from + 512
LONGS	equ	192
INIT	equ	CW+$8000
GOOD	equ	CW+$8400
MET	equ	CW+$8800
	ifeq	W-8
NINS	equ	23
	else
NINS	equ	19
	endc

	begin	CB
	lea	(INIT).l,a0
	move.l	#LONGS+8,d2
	bsr	fillm
	lea	(MET).l,a0
	moveq	#63,d1
.m:	clr.l	(a0)+
	dbra	d1,.m
	lea	offs(pc),a3
	moveq	#0,d5			; the offset
.o:	move.b	(a3)+,d5
	bmi	done
	moveq	#0,d6			; the clock; 0: none
	bsr	run
	lea	(REG).l,a0
	lea	(GOOD).l,a1
	move.w	#LONGS-1,d1
.g:	move.l	(a0)+,(a1)+
	dbra	d1,.g
	lea	(RES).l,a0
	lea	(EXP).l,a1
	moveq	#(4*W+8+12)/4-1,d1
.h:	move.l	(a0)+,(a1)+
	dbra	d1,.h
	moveq	#4,d4			; turns behind the end
.k:	addq.w	#1,d6
	bsr	run
	moveq	#4,d7
	cmp.l	#1,(nirq).l
	bne	bad
	bsr	check
	cmp.l	#seqe,(ipc).l
	bls.s	.k
	dbra	d4,.k
	bra.s	.o
done:	lea	(MET).l,a0
	moveq	#0,d0
	move.w	#255,d1
.c:	tst.b	(a0)+
	beq.s	.n
	addq.l	#1,d0
.n:	dbra	d1,.c
	move.l	d0,(LOGREG).l
	moveq	#5,d7
	cmp.w	#NINS/2,d0
	bcs	bad
	bra	pass
bad:	move.l	d5,(LOGREG).l
	move.l	d6,(LOGREG).l
	move.l	(ipc).l,(LOGREG).l
	bra	fail

check:	lea	(RES).l,a0
	lea	(EXP).l,a1
	moveq	#1,d7
	moveq	#(4*W+8)/4-1,d1
.r:	cmpm.l	(a0)+,(a1)+
	bne	bad
	dbra	d1,.r
	moveq	#2,d7
	moveq	#2,d1
.a:	cmpm.l	(a0)+,(a1)+
	bne	bad
	dbra	d1,.a
	moveq	#3,d7
	lea	(REG).l,a0
	lea	(GOOD).l,a1
	move.w	#LONGS-1,d1
.m:	cmpm.l	(a0)+,(a1)+
	bne	bad
	dbra	d1,.m
	rts

; one run: interrupt d6 clocks from here
run:	lea	(INIT).l,a0
	lea	(REG).l,a1
	move.w	#LONGS-1,d1
.i:	move.l	(a0)+,(a1)+
	dbra	d1,.i
	btst	#2,d6			; by turns changed and here, or not here
	bne.s	.in
	cpusha	dc
	cinva	dc
.in:	lea	(INIT).l,a0
	loadq	8,inc+0
	loadq	9,inc+0
	loadq	10,inc+0
	loadq	11,inc+0
	fmove.d	(a0),fp1
	lea	(REG).l,a0
	add.l	d5,a0
	lea	256-9(a0),a1
	lea	512(a0),a2
	clr.l	(nirq).l
	move.l	#0,(ipc).l
	move.w	#$2000,sr
	moveq	#-1,d7
	tst.w	d6
	beq.s	.no
	move.w	d6,(IRQIN).l
.no:	add.l	d0,d0			; the store leaves
	cnop	0,16
seq:	op3	$11,vaddw,inc+0,9,12
	storeq	12,inc+1
	op3	$18,vmul88,inc+0,12,13
	storeq	13,inc+1
	op3	$09,veor,dis+1,8,14,-W-3
	storeq	14,inc+2
	storeq	13,inc+2
	storeq	12,inc+2
	loadq	15,dis+2,-W-5
	op3	$11,vaddw,inc+0,15,10
	storeq	10,dec+1
	ifeq	W-8
	fmove.d	fp1,(a2)+
	fmove.d	(a0)+,fp2
	w64	$05,inc+2,9,10		; STOREM
	w64	$06,inc+2,9,10		; PACKUSWB
	else
	storemask 9,7,inc+2
	endc
	move.l	d5,(a2)+
	loadq	11,dis+2,-W-2
	op3	$13,vsubw,dis+0,11,11,64
	storeq	11,inc+2
	loadq	14,inc+0
	op3	$18,vmul88,dec+1,14,13
	storeq	13,inc+2
	storeq	15,inc+2
seqe:	nop
	tst.w	d6
	beq.s	.nw
.w:	tst.l	(nirq).l
	beq.s	.w
.nw:	move.w	#$2700,sr
	move.l	a2,d0
	lea	(RES).l,a2
	storeq	12,inc+2
	storeq	13,inc+2
	storeq	10,inc+2
	storeq	11,inc+2
	fmove.d	fp2,(a2)+
	move.l	a0,(a2)+
	move.l	a1,(a2)+
	move.l	d0,(a2)+
	rts
	cnop	0,16
h_irq:	move.w	#0,(IPLREG).l
	storeq	12,dec+7
	storeq	13,dec+7
	movem.l	d0/a0-a2,-(sp)
	addq.l	#1,(nirq).l
	move.l	16+2*W+2(sp),d0
	move.l	d0,(ipc).l
	sub.l	#seq,d0
	lsr.l	#1,d0
	cmp.l	#(seqe-seq)/2,d0
	bcc.s	.nm
	lea	(MET).l,a0
	st	(a0,d0.l)
	moveq	#0,d0
.nm:	move.l	4(sp),a0
	move.w	d6,d0
	and.w	#3,d0
	beq.s	.e
	subq.w	#1,d0
	beq.s	.pl
	subq.w	#1,d0
	beq.s	.pa
	lea	$4000(a1),a0		; the four ways of the set of (a1), and of the next
	moveq	#3,d0
.l:	loadq	12,ind+0
	loadq	13,dis+0,64-W/2
	lea	$4000(a0),a0
	dbra	d0,.l
	bra.s	.e
.pl:	cpushl	dc,(a0)
	lea	-16(a1),a1
	cpushl	dc,(a1)
	lea	16(a1),a1
	cpushl	dc,(a1)
	cpushl	dc,(a2)
	bra.s	.e
.pa:	cpusha	dc
.e:	movem.l	(sp)+,d0/a0-a2
	loadq	13,inc+7
	loadq	12,inc+7
	nop
	rte
offs:	dc.b	61-W,64-2*W,-1
	cnop	0,4
nirq:	dc.l	0
ipc:	dc.l	0
