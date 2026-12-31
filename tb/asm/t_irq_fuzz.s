; AP68080 (T017): interrupts at random clocks.  With +irq=rand the bench raises random levels, each until its handler has
; answered it; the bench counts what it raised and fails when an answered level was not waiting (an interrupt taken twice).
; Every pass of the body must give the checksum of the first one, which runs without interrupts, and at the end every
; interrupt must have been taken.  +v20 adds a level 4 of vector 20 (ipl_v20).  Without +irq=rand it is a test of the body only.
; The body, by the bits of a random word: (An)+ and -(An), MOVEM, branches both ways with memory operands behind them,
; calls, multiply, divide (also by zero), CHK, TRAP, TRAPV, ILLEGAL, user mode, the master stack, trace, every mask, STOP, FPU.
;   1  a pass gave another checksum       2  an interrupt was lost (or is still waiting)
;   3  the exceptions of a pass were not those of the first one    99  an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
IRQON	equ	$F170		; (read) bit 0: the bench raises random interrupts
IRQANS	equ	$F172		; level: answered; 8: start, 0: stop raising
IRQN	equ	$F174		; (read) long: raised so far

cnt	equ	$3600		; by level, 0: vector 20
ncount	equ	$3620		; exceptions of the program's own
ntrace	equ	$3624
sum1	equ	$3628
nc1	equ	$362C
nt1	equ	$3630
usestop	equ	$3634
buf	equ	$4000

ITER	equ	24

	org	0
	dc.l	$3400,start
	dc.l	unexp,unexp
	dc.l	h_skip2,h_cnt,h_cnt,h_cnt	; 4 illegal, 5 divide, 6 CHK, 7 TRAPV
	dc.l	unexp
	dc.l	h_trace
	rept	10
	dc.l	unexp
	endr
	dc.l	h_20
	rept	4
	dc.l	unexp
	endr
	dc.l	h_1,h_2,h_3,h_4,h_5,h_6,h_7
	dc.l	h_super				; TRAP #0
	dc.l	h_cnt				; TRAP #1
	rept	222
	dc.l	unexp
	endr

	org	$400
start:
	moveq	#0,d0
	movec	d0,cacr
	cinva	bc
	lea	(cnt).l,a0
	moveq	#15,d1
.c:	clr.l	(a0)+
	dbra	d1,.c
	bsr	pass			; no interrupts
	move.l	d0,(sum1).l
	move.l	(ncount).l,(nc1).l
	move.l	(ntrace).l,(nt1).l
	move.w	(IRQON).l,d1
	move.w	d1,(usestop).l
	move.w	#8,(IRQANS).l
	move.l	#$00008000,d0		; the instruction cache
	movec	d0,cacr
	bsr	pass
	bsr	check
	move.l	#$80008000,d0		; both
	movec	d0,cacr
	bsr	pass
	bsr	check
	move.l	#$00008000,d0
	movec	d0,cacr
	bsr	pass
	bsr	check
	move.w	#0,(IRQANS).l
	move.w	#$2000,sr
	nop
	move.w	#1000,d2
.w:	lea	(cnt).l,a0
	moveq	#7,d1
	moveq	#0,d0
.s:	add.l	(a0)+,d0
	dbra	d1,.s
	cmp.l	(IRQN).l,d0
	dbeq	d2,.w
	beq.s	good
	move.w	#2,(FAILREG).l
	bra.s	bad
good:	move.w	#$600D,(DONEREG).l
	bra	*
bad:	move.w	#$BAD0,(DONEREG).l
	bra	*

check:	cmp.l	(sum1).l,d0
	beq.s	.a
	move.w	#1,(FAILREG).l
	bra.s	bad
.a:	move.l	(ncount).l,d0
	cmp.l	(nc1).l,d0
	bne.s	.b
	move.l	(ntrace).l,d0
	cmp.l	(nt1).l,d0
	beq.s	.c
.b:	move.w	#3,(FAILREG).l
	bra.s	bad
.c:	rts

;---------------------------------------------------------------- a pass: checksum in d0
pass:	clr.l	(ncount).l
	clr.l	(ntrace).l
	move.l	#$3C00,a0
	move.l	a0,usp
	lea	($3A00).l,a0
	movec	a0,msp
	lea	(buf).l,a0
	move.w	#127,d0
	move.l	#$1234567,d1
.f:	move.l	d1,(a0)+
	rol.l	#5,d1
	addq.l	#7,d1
	dbra	d0,.f
	move.l	#$2F6E2B1,d7		; the random word
	moveq	#0,d6			; the checksum
	fmove.l	d6,fp1
	move.w	#ITER-1,d5
	move.w	#$2000,sr
loop:	add.l	d7,d7			; a shift register of 32 bits
	bcc.s	.n
	eor.l	#$04C11DB7,d7
.n:	move.w	d7,d0			; half of the rounds on the master stack
	and.w	#$1000,d0
	or.w	#$2000,d0
	move.w	d0,sr
	lea	(buf).l,a0
	move.l	d7,d0
	and.w	#$1FC,d0
	lea	(a0,d0.w),a1
	; address updates
	move.l	(a0)+,d0
	add.l	d0,d6
	move.l	d7,(a1)+
	move.l	d6,-(a1)
	add.l	(a1)+,d6
	move.w	-(a1),d1
	eor.w	d1,d6
	movem.l	d0-d3/a0-a1,-(sp)
	add.l	(sp)+,d6
	lea	-4(sp),sp
	movem.l	(sp)+,d0-d3/a0-a1
	; branches on random bits, memory operands behind them
	btst	#3,d7
	beq.s	.b1
	add.l	(a0)+,d6
	addq.l	#1,(a0)+
.b1:	btst	#7,d7
	bne.s	.b2
	move.l	d6,-(a1)
	sub.l	(a0)+,d6
.b2:	tst.w	d7
	bmi.s	.b3
	bsr	sub1
	add.w	(a0)+,d6
.b3:	btst	#11,d7
	beq.s	.b4
	lea	sub2(pc),a2
	jsr	(a2)
.b4:	; slow units
	move.l	d7,d2
	mulu.l	d6,d2
	add.l	d2,d6
	move.l	(a0)+,d2
	divu.l	#1001,d2
	add.l	d2,d6
	move.l	d6,d3
	lsr.l	#8,d3
	and.w	#7,d3			; one in eight is zero
	move.l	#$12345,d2
	divu.w	d3,d2
	add.l	d2,d6
	moveq	#5,d2
	chk.w	d2,d3			; 6 and 7 trap
	btst	#5,d7
	beq.s	.b5
	trap	#1
	add.l	(a0)+,d6
.b5:	move.w	d7,ccr
	trapv
	bcc.s	.b6
	dc.w	$4AFC
.b6:	fmove.l	d7,fp0
	fadd.x	fp0,fp1
	fmove.l	d6,fp0
	fcmp.x	fp0,fp1
	fblt	.b7
	addq.l	#3,d6
.b7:	; every mask, both stacks
	move.w	d7,d0
	and.w	#$1700,d0
	or.w	#$2000,d0
	move.w	d0,sr
	add.l	(a0)+,d6
	move.l	d6,-(sp)
	bsr	sub1
	add.l	(sp)+,d6
	link	a5,#-8
	move.l	d6,-(a5)
	move.l	(a5)+,d1
	unlk	a5
	; user mode
	move.w	#$2000,sr
	btst	#9,d7
	beq.s	.b8
	andi.w	#$DFFF,sr
	move.l	d6,-(sp)
	bsr	sub1
	add.l	(sp)+,d6
	trap	#0			; and back
	; trace
.b8:	btst	#13,d7
	beq.s	.b9
	move.w	#$A000,sr
	add.l	(a0)+,d6
	bsr	sub1
	trap	#1
	move.l	d6,-(sp)
	add.l	(sp)+,d6
	move.w	#$2000,sr
.b9:	btst	#14,d7
	beq.s	.b10
	move.w	#$6000,sr		; changes of flow only
	add.l	d7,d6
	bsr	sub1
	move.w	#$2000,sr
.b10:	; STOP needs an interrupt
	btst	#4,d7
	beq.s	.b11
	tst.w	(usestop).l
	beq.s	.b11
	stop	#$2000
.b11:	move.w	#$2000,sr
	dbra	d5,loop
	move.l	d6,d0
	fmove.l	fp1,d1
	add.l	d1,d0
	lea	(buf).l,a0
	move.w	#127,d1
.g:	add.l	(a0)+,d0
	rol.l	#1,d0
	dbra	d1,.g
	rts

sub1:	addq.l	#5,d6
	rol.l	#3,d6
	rts
sub2:	move.l	(a0)+,d1
	bsr.s	sub1
	add.l	d1,d6
	rts

;---------------------------------------------------------------- handlers
h_irq	macro
h_\1:	addq.l	#1,(cnt+4*\1).l
	move.w	#\1,(IRQANS).l
	rte
	endm
	h_irq	1
	h_irq	2
	h_irq	4
	h_irq	6
h_20:	addq.l	#1,(cnt).l
	move.w	#9,(IRQANS).l
	rte
h_3:	movem.l	d0-d1/a0,-(sp)		; a longer one, open to higher levels
	lea	(cnt+12).l,a0
	addq.l	#1,(a0)+
	move.w	#3,(IRQANS).l
	moveq	#3,d0
.l:	move.l	-(a0),d1
	addq.l	#4,a0
	dbra	d0,.l
	movem.l	(sp)+,d0-d1/a0
	rte
h_5:	move.l	d0,-(sp)		; answers first
	move.w	#5,(IRQANS).l
	addq.l	#1,(cnt+20).l
	move.l	(sp)+,d0
	rte
h_7:	addq.l	#1,(cnt+28).l
	move.w	#7,(IRQANS).l
	rte

h_skip2:
	addq.l	#2,2(sp)
h_cnt:	addq.l	#1,(ncount).l
	rte
h_super:
	addq.l	#1,(ncount).l
	or.w	#$2000,(sp)
	rte
h_trace:
	addq.l	#1,(ntrace).l
	rte
unexp:	move.w	#99,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*
