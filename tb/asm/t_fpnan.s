; AP68080 (T079): infinities and quiet NaNs go through the FPU's pipeline and give what its state machine gives.  Every operation runs twice on every
; pair of a table's values: with no exception enabled, and with BSUN enabled, which none of them raises, but then the state machine does each of them.
; Registers, FPSR after each operation, and the accrued bits must be the same.  In the table are signalling NaNs, a zero with an odd exponent and a number far from 1,
; too, which the pipeline does not take; the pairs give OPERR as well.  Source: a register, extended, double and single in memory; ordinary operations in
; front of it and behind, one of them wants its result.  The registers as they are after a reset come first.
;   1 a result or FPSR differs  2 registers after a reset  99 an exception
FAILREG	equ	$F100
DONEREG	equ	$F102
bufa	equ	$6000
bufb	equ	$6100

; \1 the operation; a0, a1 the operands, a3 double, a4 single, a2 the buffer
one	macro
	fmovem.x (a1),fp2
	fmovem.x (a1),fp4
	fmove.l	#0,fpsr
	\1.x	fp1,fp2
	fmove.l	fpsr,(a2)+
	fmove.x	fp3,fp6
	\1.x	fp1,fp4
	fadd.x	fp3,fp6
	fadd.x	fp4,fp6
	fmove.l	fpsr,(a2)+
	fmovem.x fp2/fp4/fp6,(a2)
	fmovem.x (a1),fp2
	fmovem.x (a1),fp4
	fmovem.x (a1),fp5
	fmove.l	#0,fpsr
	\1.d	(a3),fp4
	\1.x	(a0),fp2
	fmul.x	fp3,fp2
	fmove.l	fpsr,36(a2)
	\1.s	(a4),fp5
	fmove.x	fp5,fp6
	fmove.l	fpsr,40(a2)
	fmovem.x fp2/fp4-fp6,44(a2)
	rts
	endm

	org	0
	dc.l	$8000,start
	rept	254
	dc.l	unexp
	endr
	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	moveq	#2,d7
	fmove.l	#0,fpcr
	lea	(bufa).l,a2
	fmove.w	#3,fp1
	fadd.x	fp0,fp1			; the default NaN
	fmul.x	fp3,fp1
	fmovem.x fp1/fp4,(a2)
	fmove.l	fpsr,d0
	cmp.l	#$01000000,d0
	bne	bad
	moveq	#1,d1
.r:	cmp.l	#$7FFF0000,(a2)+
	bne	bad
	cmp.l	#$FFFFFFFF,(a2)+
	bne	bad
	cmp.l	#$FFFFF800,(a2)+
	bne	bad
	dbra	d1,.r
	moveq	#1,d7
	moveq	#0,d5			; the operation
nextop:	moveq	#0,d6			; the pair
next:	move.l	d6,d0
	divu.w	#NTAB,d0
	move.l	d0,d1
	swap	d1			; the source
	ext.l	d0
	ext.l	d1
	lea	(tabd).l,a3
	lea	(a3,d1.l*8),a3
	lea	(tabs).l,a4
	lea	(a4,d1.l*4),a4
	mulu.w	#12,d0
	mulu.w	#12,d1
	lea	(tab).l,a0
	lea	(a0,d0.l),a1
	lea	(a0,d1.l),a0
	move.l	d6,d4			; rounding mode and precision
	add.l	d5,d4
	and.l	#$F,d4
	lsl.l	#4,d4
	lea	(bufa).l,a2
	bsr	run
	or.w	#$8000,d4
	lea	(bufb).l,a2
	bsr	run
	lea	(bufa).l,a2
	moveq	#24,d0
.c:	move.l	(a2),d1
	cmp.l	bufb-bufa(a2),d1
	bne	bad
	clr.l	(a2)
	addq.l	#4,a2
	dbra	d0,.c
	addq.l	#1,d6
	cmp.l	#NTAB*NTAB,d6
	blo	next
	addq.l	#1,d5
	cmp.l	#(opend-ops)/4,d5
	blo	nextop
	move.w	#$600D,(DONEREG).l
	bra	*
unexp:	moveq	#99,d7
bad:	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*

run:	fmove.l	d4,fpcr
	fmovem.x (a0),fp1
	fmove.w	#-3,fp3
	lea	(ops).l,a5
	move.l	(a5,d5.l*4),a5
	jmp	(a5)

o0:	one	fmove
o1:	one	fabs
o2:	one	fneg
o3:	one	fadd
o4:	one	fsub
o5:	one	fmul
o6:	one	fcmp
o7:	one	fsadd
o8:	one	fdsub
o9:	one	fsmul
	cnop	0,4
ops:	dc.l	o0,o1,o2,o3,o4,o5,o6,o7,o8,o9
opend:
	cnop	0,4
tab:	dc.l	$3FFF0000,$C0000000,0		; 1.5
	dc.l	$C0000000,$C90FDAA2,$2168C000	; -pi
	dc.l	$80000000,0,0
	dc.l	$70000000,0,0			; a zero, too
	dc.l	$43E60000,$87654321,$0FEDC800	; 2^999: the state machine's
	dc.l	$7FFF0000,0,0			; infinite
	dc.l	$FFFF0000,0,0
	dc.l	$7FFF0000,$80000000,0
	dc.l	$FFFF0000,$FFFFFFFF,$FFFFF800	; quiet NaNs
	dc.l	$7FFF0000,$40000000,$12345800
	dc.l	$FFFF0000,$81234567,$89ABC800	; a signalling one
NTAB	equ	(*-tab)/12
tabd:	dc.l	$3FF80000,0,$C00921FB,$54442D18,$80000000,0,0,0,$7E500000,$12345678,$7FF00000,0,$FFF00000,0,$7FF00000,0
	dc.l	$FFFFFFFF,$FFFFFFFF,$7FF80000,$12345678,$FFF00000,1
tabs:	dc.l	$3FC00000,$C0490FDB,$80000000,0,$7E123456,$7F800000,$FF800000,$7F800000,$FFFFFFFF,$7FC01234,$FF812345
