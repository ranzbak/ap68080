; AP68080 (C04): the store of an integer whose CHK has left EX (its status is in the FPU's pipeline already), while its access must be issued again: a line that
; is not in the data cache, or a long word that crosses a line.  A store of a single, double or extended stands right behind it, beside an unusual operand:
; its CHK has turned the way in RR by then, so the integer's store is done again by the unit.  The same pair runs twice: so, and with BSUN enabled,
; which no store raises, but then both stores take the unit from the start.  Memory, FPSR and FPIAR must be the same.
; Every integer format, every format behind it, every rounding mode; numbers that are inexact, far too small or too large, infinite, NaNs.
;   1 memory  2 FPSR  3 FPIAR  99 an exception
FAILREG	equ	$0100F100		; not in the data cache
DONEREG	equ	$0100F102
bufb	equ	$6000
cold	equ	$40000
; \1 the integer's format, \2 the other one's
pair	macro
	dc.w	.e\@-.b\@
.b\@:	fmove.l	d4,fpcr
	fmove.l	#0,fpsr
	fcmp.x	fp3,fp3			; the exponent is too large for the early answer: the FBcc is rejected, and then only an integer's store tries the short way,
	rept	8			; until the pipeline takes an operation: the FCMP must be through by then
	move.l	d3,d0
	endr
	fbne	unexp
	fmove.\1	fp1,(a2)
	fmove.\2	fp2,(4,a2)
	fmove.l	fpsr,d1
	fmove.l	fpiar,d2
	rts
.e\@:
	endm

	org	0
	dc.l	$8000,start
	rept	254
	dc.l	unexp
	endr
	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	#$0000C020,d0		; the first 16 MB copyback
	movec	d0,dtt0
	lea	(cold).l,a3
	moveq	#0,d6			; the rounding mode; $8000: all done
	moveq	#0,d3			; the place in the line
mode:	lea	(pairs).l,a4
.p:	move.w	(a4)+,d7
	beq.s	.nm
	lea	(tab).l,a0
.v:	lea	(tab).l,a1		; the other number: one that is exact, and one that is not
	bsr	both
	lea	(tab+12).l,a1
	bsr	both
	lea	12(a0),a0
	cmp.l	#tabe,a0
	blo.s	.v
	add.w	d7,a4
	bra.s	.p
.nm:	add.w	#$10,d6
	cmp.w	#$40,d6
	blo.s	mode
	move.w	#$600D,(DONEREG).l
	bra	*

both:	lea	(a3,d3.w),a2
	clr.l	(bufb).l		; (the second run's buffer is in the cache, aligned)
	fmovem.x (a0),fp1
	fmovem.x (a1),fp2
	fmovem.x (big).l,fp3
	move.l	d6,d4
	jsr	(a4)
	move.l	a2,a5
	move.l	d1,d5
	move.l	d2,a6
	lea	(bufb).l,a2
	move.w	d6,d4
	or.w	#$8000,d4
	fmovem.x (a0),fp1
	fmovem.x (big).l,fp3
	jsr	(a4)
	fmove.l	#0,fpcr
	moveq	#2,d0
	cmp.l	d1,d5
	bne	bad
	moveq	#3,d0
	cmp.l	d2,a6
	bne	bad
	moveq	#3,d2
.c:	move.l	(a5),d1
	clr.l	(a5)+
	cmp.l	(a2),d1
	bne.s	.mem
	clr.l	(a2)+
	dbra	d2,.c
	lea	128(a3),a3		; a cold line; for every other pair the integer crosses into it
	eor.w	#61,d3
	cmp.l	#cold+$80000,a3
	blo.s	.x
	lea	(cold).l,a3
.x:	rts
.mem:	moveq	#1,d0
	bra.s	bad
unexp:	moveq	#99,d0
bad:	move.w	d0,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*

pairs:	pair	l,s
	pair	l,d
	pair	l,x
	pair	w,s
	pair	w,d
	pair	w,x
	pair	b,s
	pair	b,d
	pair	b,x
	dc.w	0
	cnop	0,4
big:	dc.l	$43F00000,$80000000,$00000000
tab:	dc.l	$3FFF0000,$C0000000,$00000000	; 1.5: the integer is not exact, the single is
	dc.l	$3FFD0000,$AAAAAAAA,$AAAAA800	; 1/3
	dc.l	$3F000000,$80000000,$00000000	; the state machine takes it, and the next CHK finds the FPU's state unusual still: 2^-255, 0 or 1
	dc.l	$BF000000,$FFFFFFFF,$FFFFF800
	dc.l	$00100000,$80000000,$00000000	; still smaller
	dc.l	$80100000,$C0000000,$00000000
	dc.l	$40FF0000,$80000000,$00000000	; 2^256
	dc.l	$C0FF0000,$FFFFFFFF,$FFFFF800
	dc.l	$7FF00000,$80000000,$00000000
	dc.l	$FFF00000,$A0000000,$00000000
	dc.l	$7FFF0000,$92345678,$9ABCD000	; signalling NaNs
	dc.l	$FFFF0000,$8FEDCBA9,$87654000
	dc.l	$401D0000,$FFFFFFFF,$00000000	; the pipeline takes these: 2147483647.5
	dc.l	$FFFF0000,$00000000,$00000000
	dc.l	$7FFF0000,$D2345678,$9ABCD000	; a quiet NaN
tabe:
