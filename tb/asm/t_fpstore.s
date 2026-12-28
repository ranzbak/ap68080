; AP68080 (T068): a store of an FP register that needs no unit gives what the FPU's state machine gives.  The same stores run twice: with no
; exception enabled, and with BSUN enabled, which no store raises, but then every store waits in EX.  Memory, FPSR and FPIAR must be
; the same.  Two registers with every pair of a table's values, ordinary and not, so that a store that needs the unit follows one that does not and
; the other way round; every rounding mode; addresses at every place of a line, so that a long word that crosses it is issued again.
; First FMOVEM to addresses that it may not write: an F-line exception each time, and nothing is written.  Then FMOVE.X of a denormal number to
; every place of a line: unsupported data type (vector 55) with the operand's address in the frame; the check that is rejected has an address that
; crosses the line like an access, and is none.
;   1 memory  2 FPSR  3 FPIAR  4 no F-line exception for an address  5 not one vector 55 for a store  6 its address  99 an exception
FAILREG	equ	$F100
DONEREG	equ	$F102
bufa	equ	$6000
bufb	equ	$6100
; \1 the operation word; twice, for the second time fetch and decode have it already
bad_ea	macro
	moveq	#1,d6
.a\@:	lea	(.b\@,pc),a5
	moveq	#0,d5
	fmove.x	fp0,fp1
	dc.w	\1,$F0C0,0
	bra	bad
.b\@:	tst.l	d5
	beq	bad
	dbra	d6,.a\@
	endm

	org	0
	dc.l	$8000,start
	rept	9
	dc.l	unexp
	endr
	dc.l	fline
	rept	43
	dc.l	unexp
	endr
	dc.l	unsup
	rept	200
	dc.l	unexp
	endr
	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	lea	(bufa).l,a0
	moveq	#4,d7
	bad_ea	$F200			; D0
	bad_ea	$F208			; A0
	bad_ea	$F218			; (A0)+
	bad_ea	$F23A			; (d16,PC)
	bad_ea	$F23B			; (d8,PC,D0)
	bad_ea	$F23C			; #
	cmp.l	#bufa,a0
	bne	bad
	fmovem.x (denorm).l,fp0
	fmove.w	#1,fp3
	moveq	#63,d6
.u:	moveq	#0,d5
	fadd.x	fp3,fp3			; ordinary: the next store is tried the short way
	fmove.x	fp0,(a0)
	fnop
	moveq	#5,d7
	subq.l	#1,d5
	bne	bad
	addq.l	#1,a0
	dbra	d6,.u
	moveq	#0,d6			; the test's number
	moveq	#0,d5			; how many are done
next:	move.l	d6,d0			; two operands
	divu.w	#NTAB,d0
	move.l	d0,d1
	swap	d1
	mulu.w	#12,d1
	divu.w	#NTAB,d0		; (its quotient is below 65536 / NTAB)
	swap	d0
	mulu.w	#12,d0
	lea	(tab).l,a0
	lea	(a0,d1.l),a1
	lea	(a0,d0.l),a0
	move.l	d5,d4			; the rounding mode
	and.l	#$30,d4
	move.l	d6,d3			; the place in the line
	mulu.w	#5,d3
	add.l	d5,d3
	and.l	#$F,d3
	lea	(bufa).l,a2
	bsr	run
	move.l	d1,a5
	move.l	d2,a6
	or.w	#$8000,d4
	lea	(bufb).l,a2
	bsr	run
	moveq	#2,d7
	cmp.l	a5,d1
	bne	bad
	moveq	#3,d7
	cmp.l	a6,d2
	bne	bad
	moveq	#1,d7
	lea	(bufa).l,a2
	moveq	#31,d0
.c:	move.l	(a2),d1
	cmp.l	bufb-bufa(a2),d1
	bne	bad
	clr.l	(a2)
	clr.l	bufb-bufa(a2)
	addq.l	#4,a2
	dbra	d0,.c
	addq.l	#1,d6
	cmp.l	#NTAB*NTAB,d6
	blo	next
	moveq	#0,d6
	add.l	#$11,d5
	cmp.l	#$44,d5
	blo	next
	move.w	#$600D,(DONEREG).l
	bra	*
fline:	moveq	#1,d5			; to a5
	move.l	a5,2(sp)
	rte
unsup:	addq.l	#1,d5
	moveq	#6,d7
	cmp.l	8(sp),a0
	bne	bad
	fsave	-(sp)
	move.b	1(sp),d0		; (drop the frame, leave the FPU idle)
	and.w	#$FF,d0
	lea	4(sp,d0.w),sp
	move.l	#$41000000,-(sp)
	frestore (sp)+
	rte
unexp:	moveq	#99,d7
bad:	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*

; d1 FPSR, d2 FPIAR; a2 the buffer, d3 the offset in it
run:	fmove.l	d4,fpcr
	fmovem.x (a0),fp1
	fmovem.x (a1),fp2
	fmove.l	#0,fpsr
	fmove.w	#-3,fp3
	add.l	d3,a2
	fadd.x	fp3,fp3
	fmove.x	fp1,fp4
	fmove.x	fp2,fp5
	fmove.d	fp1,(a2)+
	fmove.s	fp2,(a2)+
	fmove.s	fp1,(a2)+
	fmove.x	fp2,(a2)+
	fmovem.x fp3/fp5,(a2)
	lea	48(a2),a2
	fmove.d	fp3,-(a2)
	fmovem.x fp1-fp2,-(a2)
	fmove.d	fp2,24(a2)
	fmove.s	fp4,40(a2)
	fmove.l	fpsr,d1
	fmove.s	fp1,44(a2)
	fmove.l	fpiar,d2
	fmove.l	fpsr,d0
	rol.l	#3,d1
	add.l	d0,d1
	fmove.l	#0,fpcr
	rts

	cnop	0,4
denorm:	dc.l	0,1,0
tab:	dc.l	$3FFF0000,$80000000,0		; 1
	dc.l	$C0000000,$C90FDAA2,$2168C000	; -pi: 53 bits, single is inexact
	dc.l	$40100000,$FFFFFF80,$00000000	; half way to the next power of two
	dc.l	$BFF00000,$80000180,$00000000	; a tie to even, up
	dc.l	$3FF00000,$80000080,$00000000	; ... down
	dc.l	0,0,0
	dc.l	$80000000,0,0
	dc.l	$403C0000,$FFFFFFFF,$FFFFF800	; the last number that is ordinary, or near it
	dc.l	$40700000,$ABCDEF12,$34567800	; far: too large for the short way
	dc.l	$BF800000,$87654321,$0FEDC800	; too small for it
	dc.l	$43100000,$FFFFFFFF,$FFFFF800	; no single
	dc.l	$7FFF0000,0,0			; infinite
	dc.l	$FFFF0000,$C0000000,$12345800	; NAN
	dc.l	$FFFF0000,$80000000,0		; infinite
	dc.l	$7FFF0000,$FFFFFFFF,$FFFFF800	; NAN: not rounded to single
	dc.l	$FFFF0000,$A0000080,$00000800	; a signalling one
	dc.l	$B0120000,0,0			; a zero with an exponent
NTAB	equ	(*-tab)/12
