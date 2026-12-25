; AP68080 (T018): t_irq_fuzz.s for the FPU.  With +irq=rand the bench raises random interrupts; the handlers of levels 2, 3 and 5
; switch tasks as exec does: FSAVE, FMOVEM of all registers out, another task's NULL state with values of its own, all back,
; FRESTORE.  Every pass of the body must give the checksum of the first one, which runs without interrupts.
; The body: arithmetic whose exceptions are pending or not (IDLE, UNIMP and BUSY frames), unimplemented instructions, FSAVE and
; FRESTORE of the program's own, FMOVEM with static and dynamic lists in every direction, conditionals, FPU in user mode.
;   1  a pass gave another checksum       2  an interrupt was lost (or is still waiting)
;   3  the exceptions of a pass were not those of the first one    4  the task switches did not see every kind of frame
;   99  an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
IRQANS	equ	$F172		; level: answered; 8: start, 0: stop raising
IRQN	equ	$F174		; (read) long: raised so far

cnt	equ	$3600		; by level
ncount	equ	$3620		; exceptions of the program's own
sum1	equ	$3628
nc1	equ	$362C
kinds	equ	$3640		; frames the task switches saw: NULL, IDLE, UNIMP, BUSY
buf	equ	$4000
buf2	equ	$4200

ITER	equ	24

	org	0
	dc.l	$3400,start
	rept	9
	dc.l	unexp
	endr
	dc.l	h_fline				; 11
	rept	13
	dc.l	unexp
	endr
	dc.l	h_1,h_2,h_3,h_4,h_5,h_6,h_7
	dc.l	h_super				; TRAP #0
	rept	15
	dc.l	unexp
	endr
	dc.l	h_fp,h_fp,h_fp,h_fp,h_fp,h_fp,h_fp,h_fp	; 48 to 55
	rept	200
	dc.l	unexp
	endr

	org	$400
start:	moveq	#0,d0
	movec	d0,cacr
	cinva	bc
	lea	(cnt).l,a0
	moveq	#31,d1
.c:	clr.l	(a0)+
	dbra	d1,.c
	bsr	pass			; no interrupts
	move.l	d0,(sum1).l
	move.l	(ncount).l,(nc1).l
	move.w	#8,(IRQANS).l
	move.l	#$00008000,d0		; the instruction cache
	movec	d0,cacr
	bsr	pass
	bsr	check
	move.l	#$80008000,d0		; both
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
	beq.s	.k
	move.w	#2,(FAILREG).l
	bra.s	bad
.k:	cmp.l	#2000,d0		; the bench raised interrupts: every kind of frame was there
	bcs.s	good
	lea	(kinds).l,a0
	moveq	#3,d1
.t:	tst.l	(a0)+
	dbeq	d1,.t
	bne.s	good
	move.w	#4,(FAILREG).l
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
	beq.s	.c
	move.w	#3,(FAILREG).l
	bra.s	bad
.c:	rts

;---------------------------------------------------------------- a pass: checksum in d0
pass:	clr.l	(ncount).l
	move.l	#$3C00,a0
	move.l	a0,usp
	clr.l	-(sp)
	frestore (sp)+
	moveq	#0,d6
	move.l	#$2F6E2B1,d7		; the random word
	fmovem.x (regs).l,fp0-fp7
	move.w	#ITER-1,d5
loop:	add.l	d7,d7			; a shift register of 32 bits
	bcc.s	.n
	eor.l	#$04C11DB7,d7
.n:	move.w	#$2000,sr
	; which exceptions are enabled: any of SNAN to INEX2, half of the rounds none
	move.l	d7,d0
	and.l	#$7EF0,d0
	btst	#3,d7
	beq.s	.n1
	and.w	#$F0,d0
.n1:	fmove.l	d0,fpcr
	moveq	#0,d1
	move.w	d7,d1
	fmove.l	d1,fp0
	fadd.d	(third).l,fp1
	fmul.x	fp0,fp1
	addq.l	#1,d6			; an integer instruction between it and its exception
	fdiv.x	fp0,fp2			; (by zero now and then)
	add.l	d7,d6
	fsub.x	fp1,fp2
	fnop
	fsqrt.x	fp1,fp3			; an invalid one of a negative number
	add.l	d6,d6
	fmove.s	fp2,(buf).l
	fsmove.x fp1,fp4
	fmove.x	fp4,(buf+16).l
	fmove.l	fp0,(buf+32).l
	fdadd.x	(tiny).l,fp5
	move.l	(buf).l,d1
	add.l	d1,d6
	; an unimplemented instruction, an unsupported data type
	btst	#5,d7
	beq.s	.b1
	fsin.x	fp0,fp6
	fetox.d	(third).l,fp6
.b1:	btst	#7,d7
	beq.s	.b2
	fadd.x	(denorm).l,fp6
	fmove.l	d6,fp6
.b2:	; FMOVEM: lists in Dn and in the instruction, one to eight registers, every direction
	move.b	d7,d3
	lea	(buf2+96).l,a0
	fmovem.x d3,-(a0)
	move.b	d7,d2			; the list the other way round
	moveq	#7,d1
.r:	add.b	d2,d2
	roxr.b	#1,d4
	dbra	d1,.r
	lea	(a0),a1
	fmovem.x (a1)+,d4
	sub.l	a0,a1
	add.l	a1,d6
	fmovem.x d4,(buf2+8).l
	lea	(buf2+8).l,a0
	fmovem.x (a0),d4
	fmovem.x fp1/fp3/fp6,-(sp)
	fmovem.x fp0-fp7,(buf+64).l
	fmovem.x (buf+64).l,fp0-fp7
	fmovem.x (sp)+,fp1/fp3/fp6
	; the control registers
	fmovem.l fpcr/fpsr/fpiar,-(sp)
	add.l	4(sp),d6
	fmovem.l (sp)+,fpcr/fpsr/fpiar
	; the program's own FSAVE and FRESTORE, with what is pending
	fadd.d	(third).l,fp7
	fsave	-(sp)
	move.l	(sp),d1
	add.l	d1,d6
	frestore (sp)+
	btst	#9,d7
	beq.s	.b3
	fnop
	; the user's FPU
	andi.w	#$DFFF,sr
	fadd.x	fp7,fp1
	fmovem.x fp1,-(sp)
	fbgt	.b4
	fmul.s	#2.5,fp1
.b4:	fmovem.x (sp)+,fp1
	trap	#0			; and back
.b3:	fcmp.x	fp1,fp7
	fst	d1
	fslt	d1
	add.b	d1,d6
	moveq	#3,d2
.b5:	fsub.l	d2,fp7
	fdbgt	d2,.b5
	add.l	d2,d6
	; NULL once in a while: the registers are NANs, the control registers 0
	move.w	d7,d0
	and.w	#$700,d0
	bne.s	.b6
	clr.l	-(sp)
	frestore (sp)
	fsave	(sp)
	add.l	(sp)+,d6
	nop
	nop
	fmovem.x (regs).l,fp0-fp7
.b6:	; the registers may not run away
	fmove.l	#0,fpcr
	lea	(buf+64).l,a0
	fmovem.x fp0-fp7,(a0)
	moveq	#23,d1
.g:	add.l	(a0)+,d6
	rol.l	#1,d6
	dbra	d1,.g
	btst	#8,d7
	beq.s	.b7
	fmovem.x (regs).l,fp0-fp7
.b7:	dbra	d5,loop
	move.l	d6,d0
	rts

	cnop	0,4
third:	dc.l	$3FD55555,$55555555
tiny:	dc.l	$3C000000,$87654321,$12345000
denorm:	dc.l	$00000000,$12345678,$9ABCD800
regs:	dc.l	$3FFF0000,$80000000,0
	dc.l	$C0010000,$C90FDAA2,$2168C000
	dc.l	$40100000,$ABCDEF01,$23456800
	dc.l	$BFF00000,$F0000000,0
	dc.l	$3FFD0000,$AAAAAAAA,$AAAAA800
	dc.l	$40050000,$81234567,$89ABC800
	dc.l	0,0,0
	dc.l	$C0000000,$ADF85458,$A2BB4800

;---------------------------------------------------------------- the program's exceptions: the frame goes into the checksum
h_fline:
h_fp:	addq.l	#1,(ncount).l
	movem.l	d0/a0,-(sp)
	fsave	-(sp)
	move.w	(sp),d0
	move.l	sp,a0
	and.w	#$FF,d0
	lsr.w	#2,d0
.l:	add.l	(a0)+,d6
	rol.l	#1,d6
	dbra	d0,.l
	move.l	a0,sp
	movem.l	(sp)+,d0/a0
	add.l	2(sp),d6
	rte
h_super:
	or.w	#$2000,(sp)
	rte

;---------------------------------------------------------------- interrupts
h_irq	macro
h_\1:	addq.l	#1,(cnt+4*\1).l
	move.w	#\1,(IRQANS).l
	rte
	endm
	h_irq	1
	h_irq	4
	h_irq	6
	h_irq	7
h_task	macro				; level
h_\1:	addq.l	#1,(cnt+4*\1).l
	move.w	#\1,(IRQANS).l
	movem.l	d0-d2/a0,-(sp)
	fsave	-(sp)
	move.l	(sp),d2
	moveq	#0,d0
	tst.b	(sp)
	beq.s	.k\@
	fmovem.x fp0-fp7,-(sp)
	fmovem.l fpcr/fpsr/fpiar,-(sp)
	swap	d2
	moveq	#1,d0
	tst.b	d2
	beq.s	.k\@
	moveq	#2,d0
	cmp.b	#$30,d2
	beq.s	.k\@
	moveq	#3,d0
.k\@:	addq.l	#1,(kinds,d0.l*4)
	clr.l	-(sp)			; another task
	frestore (sp)+
	fmove.l	#$F400,fpcr
	fmove.l	d0,fp0
	fmove.x	fp0,fp1
	fmove.x	fp0,fp2
	fmove.x	fp0,fp3
	fmovem.x fp0-fp3,-(sp)
	fmovem.x (sp)+,fp4-fp7
	fdiv.x	fp1,fp4
	fsave	-(sp)			; ... with a pending exception, perhaps
	moveq	#0,d1
	move.b	1(sp),d1
	lea	4(sp,d1.w),sp
	clr.l	-(sp)
	frestore (sp)+
	tst.l	d0
	beq.s	.n\@
	fmovem.l (sp)+,fpcr/fpsr/fpiar
	fmovem.x (sp)+,fp0-fp7
.n\@:	frestore (sp)+
	movem.l	(sp)+,d0-d2/a0
	rte
	endm
	h_task	2
	h_task	3
	h_task	5

unexp:	move.w	#99,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*
