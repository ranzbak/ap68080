; AP68080 (T080): FMOVE.L to and from FPCR and FPSR beside operations that are still under way.
; 1  the same instructions run twice, with no exception enabled and with BSUN enabled, which nothing here raises, but then every instruction of
;    the FPU waits for the one before.  Every operation behind another rounding mode and precision; FPSR read 0 to 15 clocks behind an operation
; 2  known results of three additions in a row, each with its own mode
; 3  an exception that is switched on or off between two operations: only the operation between traps, at the next instruction of the FPU, of
;    every kind; that has done nothing yet and is executed then
; 4  FSAVE behind one of them alone gives no NULL frame, and FRESTORE of a NULL frame clears both registers
; 5  every address mode; 6 those that are none
;   10 memory (the value, the one it must be in $F104)  20 a known result  30 how many exceptions  31 the stacked PC  32 FPCR in the handler
;   33 the instruction had done something  34 ... and what it did later  40 a NULL frame  41 not cleared  50 + n an address mode
;   60 + n no F-line exception  99 an exception
FAILREG	equ	$F100
DONEREG	equ	$F102
PRINT	equ	$F104
OPTS	equ	$F2E8			; bit 3: 68080
bufa	equ	$6000
bufb	equ	$6400
ctab	equ	$6800
scr	equ	$6900
NBUF	equ	72			; long words of a run

	org	0
	dc.l	$8000,start
	rept	9
	dc.l	unexp
	endr
	dc.l	fline
	rept	37
	dc.l	unexp
	endr
	dc.l	inex			; 49
	rept	206
	dc.l	unexp
	endr
	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr

; ------------------------------------------------------------- 1
	move.l	#$1F123BB5,d7
	moveq	#39,d6
one:	moveq	#0,d4
	lea	(bufa).l,a2
	bsr	run
	move.w	#$8000,d4
	lea	(bufb).l,a2
	bsr	run
	moveq	#10,d5
	lea	(bufa).l,a0
	lea	(bufb).l,a1
	moveq	#NBUF-1,d0
.c:	move.l	(a0)+,d1
	move.l	(a1)+,d2
	cmp.l	d1,d2
	bne	bad2
	dbra	d0,.c
	move.w	#32,d0			; other modes
.r:	add.l	d7,d7
	bcc.s	.r1
	eor.l	#$04C11DB7,d7
.r1:	dbra	d0,.r
	dbra	d6,one
	bra	two

; one run: d4 is ored into every FPCR, d7 has the modes, a2 the results
run:	fmove.l	#0,fpcr
	fmove.l	#0,fpsr
	fmovem.x (regs).l,fp0-fp7
	lea	(ctab).l,a3
	move.l	d7,d0
	moveq	#23,d1
.t:	move.l	d0,d2
	and.w	#$F0,d2
	or.w	d4,d2
	and.l	#$FFFF,d2
	move.l	d2,(a3)+
	ror.l	#5,d0
	dbra	d1,.t
	lea	(ctab).l,a3
	movem.l	(a3)+,d0-d3
	lea	(wide).l,a1
	fmove.l	(a3)+,fpcr		; each with a mode of its own
	fadd.x	fp0,fp1
	fmove.l	(a3)+,fpcr
	fmul.x	fp0,fp2
	fmove.l	d0,fpcr
	fmove.x	(a1),fp3		; rounded before the pipeline
	fmove.l	d1,fpcr
	fsub.x	fp4,fp4			; a zero, its sign
	fmove.l	d2,fpcr
	fsub.x	fp6,fp5			; ... of a difference
	fmove.l	d3,fpcr
	fmove.s	fp0,(a2)+
	fmove.l	(a3)+,fpcr
	fmove.l	d6,fp6
	fmove.l	(a3)+,fpcr
	fadd.l	d7,fp6			; two passes
	fmove.l	(a3)+,fpcr
	fdiv.x	fp0,fp7			; the state machine
	fmove.l	(a3)+,fpcr
	fadd.x	fp0,fp7
	fmove.l	d0,fpcr
	fsqrt.x	fp0,fp5
	fmove.l	d1,fpcr
	fmove.s	fp7,(a2)+
	fmovem.x fp0-fp7,(a2)
	lea	96(a2),a2
	fmove.l	fpcr,d2
	eor.w	d4,d2
	move.l	d2,(a2)+
	fmove.l	(a3)+,fpcr		; written and read
	fmove.l	fpcr,(a2)+
	eor.w	d4,-2(a2)
	fmove.l	(a3)+,fpcr
	fmove.l	(a3)+,fpcr
	fmove.l	fpcr,d2
	fmul.x	fp0,fp1
	fmul.x	fp0,fp2
	eor.w	d4,d2
	move.l	d2,(a2)+
	fmovem.x fp1-fp2,(a2)
	lea	24(a2),a2
	btst	#3,(OPTS+3).l		; FINT of a 68080, its rounding is in the middle of the pipeline
	beq.s	.nf
	fmove.l	(a3)+,fpcr
	fint.x	fp0,fp1
	fmove.l	(a3)+,fpcr
	fint.x	fp0,fp2
	fmove.l	d3,fpcr
	fadd.x	fp0,fp3
	fmove.l	d0,fpcr
	fint.s	(half).l,fp4
.nf:	fmovem.x fp1-fp4,(a2)
	lea	48(a2),a2
	fmove.l	#0,fpsr
	moveq	#0,d5
nn	set	0
	rept	16
	fmove.x	fp6,fp6			; inexact or not, positive or negative, by turns
	ifne	nn&1
	fcmp.x	fp0,fp6
	else
	fcmp.x	fp6,fp0
	endc
	ifne	nn&2
	fmul.x	fp0,fp6
	endc
	rept	nn
	nop
	endr
	fmove.l	fpsr,d3
	add.l	d3,d5
	rol.l	#5,d5
nn	set	nn+1
	endr
	move.l	d5,(a2)+
	fadd.x	fp0,fp6
	fmove.l	#$0ABCDEF8,fpsr		; behind an operation, and in front of one
	fmove.l	fpsr,(a2)+
	fdiv.x	fp0,fp6
	fmove.l	#$00FF00F8,fpsr
	fcmp.x	fp6,fp0
	fmove.l	fpsr,(a2)+
	fdiv.x	fp0,fp6
	fmove.l	fpsr,d3
	move.l	d3,(a2)+
	fcmp.x	fp0,fp6
	fmove.l	d7,fpsr
	fbogt	.g
	move.l	#$12345678,(a2)
.g:	fmove.l	fpsr,d3
	add.l	d3,(a2)+
	fmovem.x fp5-fp6,(a2)
	fmove.l	#0,fpcr
	rts

; ------------------------------------------------------------- 2
two:	moveq	#20,d5
	fmove.x	(one_).l,fp0
	fmove.x	(small).l,fp1
	moveq	#0,d6
.l:	fmove.x	fp0,fp2
	fmove.x	fp0,fp3
	fmove.x	fp0,fp4
	moveq	#$30,d0
	moveq	#$20,d1
	moveq	#$70,d2			; up, single
	btst	#0,d6
	beq.s	.e
	fmove.x	fp1,fp5
.e:	fmove.l	d0,fpcr
	fadd.x	fp1,fp2
	fmove.l	d1,fpcr
	fadd.x	fp1,fp3
	fmove.l	d2,fpcr
	fadd.x	fp1,fp4
	fmove.l	#0,fpcr
	fmovem.x fp2-fp4,(scr).l
	lea	(scr).l,a0
	lea	(known).l,a1
	moveq	#8,d0
.c:	move.l	(a0)+,d1
	move.l	(a1)+,d2
	cmp.l	d1,d2
	bne	bad2
	dbra	d0,.c
	addq.w	#1,d6
	cmp.w	#4,d6
	bne	.l

; ------------------------------------------------------------- 3
; \1: the instruction that traps; what the code in front has in d0, a0 and (a0) it must not have changed
trap3	macro
	moveq	#30,d5
	moveq	#0,d3
	move.l	#$5A5A0000,d0
	lea	(scr+16).l,a0
	move.l	#$A5A50000,(a0)
	move.l	#$A5A50000,-4(a0)
	lea	(.t\@).l,a5
	fmove.l	#$200,fpcr
	fadd.x	fp1,fp0			; inexact
.t\@:	\1
	fmove.l	#0,fpcr
	fadd.x	fp1,fp0
	fnop
	cmp.w	#1,d3
	bne	bad
	moveq	#34,d5
	cmp.\2	\3,\4
	bne	bad
	cmp.l	#scr+16+(\5),a0
	bne	bad
	endm
	moveq	#3,d6
three:	fmove.l	#0,fpcr			; switched on behind it, switched off in front
	moveq	#30,d5
	moveq	#0,d3
nn	set	0
	rept	8
	fadd.x	fp1,fp0
	rept	nn
	nop
	endr
	fmove.l	#$200,fpcr
	fmove.x	fp0,fp2			; exact
	rept	nn
	nop
	endr
	fmove.l	#0,fpcr
	fadd.x	fp1,fp0
	fmove.x	fp0,fp2
nn	set	nn+1
	endr
	fnop
	tst.w	d3
	bne	bad
	trap3	<fmove.l #0,fpcr>,l,#$5A5A0000,d0,0
	trap3	<fmove.l fpcr,d0>,l,#$200,d0,0
	trap3	<fmove.l fpcr,(a0)+>,l,#$200,(scr+16).l,4
	trap3	<fmove.l fpcr,-(a0)>,l,#$200,(scr+12).l,-4
	trap3	<fmove.l (a0)+,fpsr>,l,#$5A5A0000,d0,4
	trap3	<fmove.l fpsr,d0>,w,#$208,d0,0
	trap3	<fmove.l fpsr,-(a0)>,w,#$208,(scr+14).l,-4
	trap3	<fmovem.l fpcr/fpsr,(a0)>,l,#$200,(scr+16).l,0
	trap3	<fmove.x fp0,fp0>,l,#$5A5A0000,d0,0
	dbra	d6,three

; ------------------------------------------------------------- 4
nullf	macro
	moveq	#40,d5
	clr.l	-(sp)
	frestore (sp)+
	\1
	fsave	-(sp)
	tst.b	(sp)
	beq	bad
	frestore (sp)+
	fmove.x	fp0,fp1
	fmove.l	#$30,fpcr
	fmove.l	d0,fpsr
	clr.l	-(sp)
	frestore (sp)+
	fmove.l	fpcr,d1
	fmove.l	fpsr,d2
	moveq	#41,d5
	or.l	d1,d2
	bne	bad
	endm
	moveq	#1,d6
	move.l	#$0F000000,d0
four:	nullf	<fmove.l fpcr,d1>
	nullf	<fmove.l fpsr,(scr).l>
	nullf	<fmove.l d1,fpcr>
	nullf	<fmove.l d1,fpsr>
	dbra	d6,four

; ------------------------------------------------------------- 5
	lea	(scr).l,a0
	moveq	#15,d0			; (a0): $10 ... $100
	moveq	#$10,d1
.f:	move.l	d1,(a0)+
	add.w	#$10,d1
	dbra	d0,.f
	bra	five
mode	macro				; number, source, the value, a0 behind it as an offset
	moveq	#50+\1,d5
	fmove.l	\2,fpcr
	fmove.l	fpcr,d1
	cmp.l	#(\3),d1
	bne	bad
	cmp.l	#scr+(\4),a0
	bne	bad
	endm
dest	macro				; number, destination, where that is, a0 behind it
	moveq	#50+\1,d5
	fmove.l	#$10*(\1),fpcr
	fmove.l	fpcr,\2
	cmp.l	#$10*(\1),(scr+(\3)).l
	bne	bad
	cmp.l	#scr+(\4),a0
	bne	bad
	fmove.l	#$1000*(\1),fpsr	; (the exception byte)
	fmove.l	fpsr,(scr+(\3)).l
	cmp.l	#$1000*(\1),(scr+(\3)).l
	bne	bad
	endm
	cnop	0,4
pct:	dc.l	$A0,$B0,$C0
five:	lea	(scr).l,a0
	moveq	#2,d0
	mode	0,(a0),$10,0
	mode	1,(a0)+,$10,4
	mode	2,(a0)+,$20,8
	mode	3,-(a0),$20,4
	mode	4,(12,a0),$50,4
	mode	5,(4,a0,d0.w*4),$50,4
	mode	6,(scr+8).w,$30,4
	mode	7,(scr+8).l,$30,4
	mode	8,(pct,pc),$A0,4
	mode	9,(pct,pc,d0.l*4),$C0,4
	mode	10,#$FF0000D0,$D0,4	; (the upper half is not kept)
	move.l	#scr+20,(scr+4).l
	mode	11,([a0]),$60,4
	move.w	#$E0,d1
	and.l	#$FFFF,d1
	mode	12,d1,$E0,4
	dest	1,(a0),4,4
	dest	2,(a0)+,4,8
	dest	3,-(a0),4,4
	dest	4,(12,a0),16,4
	dest	5,(4,a0,d0.w*4),16,4
	dest	6,(scr+8).w,8,4
	dest	7,(scr+8).l,8,4
	move.l	#scr+32,(scr+4).l
	dest	8,([a0]),32,4
	fmove.l	#0,fpcr
	moveq	#70,d5			; FPIAR, An, both
	move.l	#$12345678,a1
	fmove.l	a1,fpiar
	fmove.l	fpiar,a2
	cmp.l	a1,a2
	bne	bad
	fmove.l	#-1,fpsr
	fmove.l	fpsr,d0
	cmp.l	#$0FFFFFF8,d0
	bne	bad
	fmove.l	#0,fpsr

; ------------------------------------------------------------- 6
bad_ea	macro				; number, the two words
	moveq	#1,d6
.a\@:	lea	(.b\@,pc),a5
	moveq	#0,d3
	moveq	#60+\1,d5
	fmove.x	fp0,fp1
	dc.w	\2,\3
	bra	bad
.b\@:	tst.w	d3
	beq	bad
	dbra	d6,.a\@
	endm
	bad_ea	1,$F208,$9000		; FMOVE.L A0,FPCR
	bad_ea	2,$F208,$B000		; FMOVE.L FPCR,A0
	bad_ea	3,$F208,$8800		; A0,FPSR
	bad_ea	4,$F23C,$B000		; FPCR,#
	bad_ea	5,$F23A,$A800		; FPSR,(d16,PC)
	bad_ea	6,$F23B,$B000		; FPCR,(d8,PC,D0)
	fmove.l	fpcr,d0
	tst.l	d0
	bne	bad
	move.w	#$600D,(DONEREG).l
	bra	*

; ------------------------------------------------------------- exceptions
fline:	moveq	#1,d3			; go on at a5
	move.l	a5,2(sp)
	rte
inex:	addq.w	#1,d3
	fsave	-(sp)
	moveq	#0,d1
	move.b	1(sp),d1
	lea	4(sp,d1.w),sp
	move.l	#$41000000,-(sp)
	frestore (sp)+
	moveq	#31,d5
	cmp.l	2(sp),a5
	bne.s	bad
	moveq	#32,d5
	fmove.l	fpcr,d1
	cmp.w	#$200,d1
	bne.s	bad
	moveq	#33,d5
	cmp.l	#$5A5A0000,d0
	bne.s	bad
	cmp.l	#scr+16,a0
	bne.s	bad
	move.l	#$A5A50000,d1
	cmp.l	(a0),d1
	bne.s	bad
	cmp.l	-4(a0),d1
	bne.s	bad
	moveq	#30,d5
	rte
unexp:	moveq	#99,d5
	move.l	2(sp),d1		; PC, vector
	moveq	#0,d2
	move.w	6(sp),d2
bad2:	move.l	d1,(PRINT).l
	move.l	d2,(PRINT).l
	move.l	a0,(PRINT).l
bad:	move.w	d5,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*

	cnop	0,4
half:	dc.l	$C0200000		; -2.5
one_:	dc.l	$3FFF0000,$80000000,0
small:	dc.l	$3FC30000,$80000000,0	; 2^-60
known:	dc.l	$3FFF0000,$80000000,$00000800	; 1 + 2^-60 up, down, up to single
	dc.l	$3FFF0000,$80000000,0
	dc.l	$3FFF0000,$80000100,0
wide:	dc.l	$C0010000,$ABCDEF12,$34567C01
regs:	dc.l	$40000000,$C90FDAA2,$2168C000	; pi
	dc.l	$BFFD0000,$AAAAAAAA,$AAAAA800	; -1/3
	dc.l	$3FFE0000,$EE3E1234,$56789800
	dc.l	0,0,0
	dc.l	$40000000,$ADF85458,$A2BB4800
	dc.l	$C0020000,$87654321,$0FEDC800
	dc.l	$C0020000,$87654321,$0FEDC800
	dc.l	$3FFF0000,$FFFFFFFF,$FFFFF800
