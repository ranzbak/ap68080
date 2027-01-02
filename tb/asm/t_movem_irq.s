; SPDX-License-Identifier: GPL-2.0-or-later
; T016: a level 2 interrupt 1 to 64 clocks after the instruction before, so in and behind a MOVEM.  The 68040 takes it at a MOVEM's start or
; end, never in its middle: when the frame's PC is that of the MOVEM, no register may have changed, and after RTE it runs from its start;
; behind it every register is there.  Four forms, caches off and on.  What must be there comes from the same MOVEM without interrupt.
; $F104 logs how many interrupts found the MOVEM not begun, in the upper word, and over, in the lower one.
; Failure: 10 n + 1 registers at the interrupt, + 2 registers after RTE, + 3 memory, + 4 PC, + 5 not one interrupt (n: the form); 6 no interrupt before
; a MOVEM, 7 none behind it
IPL	equ	$F110
IPLDLY	equ	$F148
buf	equ	$2FD8			; it crosses a line and a 4 KB boundary
init	equ	$1800			; registers before,
snap	equ	$1840			; in the interrupt routine,
after	equ	$1880			; after the MOVEM,
want	equ	$18C0			; after it without interrupt,
wantm	equ	$1900			; and the memory
spc	equ	$1A00
nirq	equ	$1A04
nold	equ	$1A08
cnt	equ	$1A0C

form	macro				; number, instruction and its two operands
f\1:	bsr	fill
	movem.l	init.w,d0-a7
	\2	\3,\4
	movem.l	d0-a7,want.w
	lea	$1700.w,sp
	bsr	keep
	moveq	#1,d7
.n:	bsr	fill
	move.l	d7,-(sp)
	clr.w	nirq.w
	move.w	d7,cnt.w
	movem.l	init.w,d0-a7
	move.w	cnt.w,IPLDLY
	nop
	nop				; (so that some come exactly before the MOVEM)
.m:	\2	\3,\4
.e:	movem.l	d0-a7,after.w
	lea	$16FC.w,sp
.f:	moveq	#\1*10+5,d0
	move.l	#1000,d1
.w:	subq.l	#1,d1
	bmi	bad
	tst.w	nirq.w
	beq.s	.w
	cmp.w	#1,nirq.w
	bne	bad
	lea	want.w,a1		; what the interrupt saw: by the PC, all of before or all of after
	move.l	spc.w,d1
	cmp.l	#.e,d1
	bhs.s	.a
	lea	init.w,a1
	cmp.l	#.m,d1
	bhs.s	.b
	bra.s	.s			; the instruction that loads the registers, or before
.b:	moveq	#\1*10+4,d0
	cmp.l	#.m,d1
	bne	bad
	addq.w	#1,nold.w
	bra.s	.c
.a:	cmp.l	#.f,d1
	bhi.s	.s			; the registers are in use again
	addq.w	#1,nold+2.w
.c:	moveq	#\1*10+1,d0
	lea	snap.w,a0
	bsr	cmpr
.s:	moveq	#\1*10+2,d0
	lea	want.w,a1
	lea	after.w,a0
	bsr	cmpr
	moveq	#\1*10+3,d0
	bsr	cmpm
	move.l	(sp)+,d7
	addq.l	#1,d7
	cmp.w	#65,d7
	bne	.n
	endm

	org	0
	dc.l	$1700
	dc.l	start
	rept	24
	dc.l	unexp
	endr
	dc.l	irq
	rept	229
	dc.l	unexp
	endr

	org	$400
start:	lea	init.w,a0
	moveq	#14,d1
	move.l	#$81234567,d0
i1:	move.l	d0,(a0)+
	rol.l	#7,d0
	addq.l	#5,d0
	dbf	d1,i1
	move.l	#$1600,(a0)		; a7, below what the test keeps on its stack
	move.l	#buf+36,init+40.w	; a2
	clr.l	nold.w
	move.w	#$2000,sr
all:	form	1,movem.l,d0-d6/a0-a1,-(a2)
	form	2,movem.l,(a2)+,d0-d6/a0-a1
	form	3,movem.l,(a2),d0-d6/a0-a5
	form	4,movem.w,d0-d6/a0-a2/a4,2(a2)
	move.l	nold.w,$F104
	movec	cacr,d0
	tst.l	d0
	bne.s	good
	move.l	#$80008000,d0
	movec	d0,cacr
	bra	all
good:	moveq	#6,d0			; (over both passes: with slow memory and no cache 64 clocks end inside the MOVEM)
	tst.w	nold.w
	beq	bad
	moveq	#7,d0
	tst.w	nold+2.w
	beq	bad
	move.w	#$600D,$F102
stop:	bra.s	stop

fill:	lea	buf.w,a0
	moveq	#23,d1
	move.l	#$13572468,d0
fl1:	move.l	d0,(a0)+
	rol.l	#3,d0
	addq.l	#7,d0
	dbf	d1,fl1
	rts
keep:	lea	buf.w,a0
	lea	wantm.w,a1
	moveq	#23,d1
k1:	move.l	(a0)+,(a1)+
	dbf	d1,k1
	rts
cmpm:	lea	buf.w,a0
	lea	wantm.w,a1
	moveq	#23,d1
	bra.s	c1
cmpr:	moveq	#14,d1			; (not a7: the frame is on it)
c1:	cmpm.l	(a0)+,(a1)+
	bne	bad
	dbf	d1,c1
	rts

irq:	movem.l	d0-a7,snap.w
	move.l	2(sp),spc.w
	addq.w	#1,nirq.w
	clr.w	IPL
	tst.w	IPL
	rte

unexp:	moveq	#99,d0
bad:	move.w	d0,$F100
fail:	move.w	#$BAD0,$F102
	bra.s	fail
