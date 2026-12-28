; AP68080 (T080): FMOVE.L, .W and .B of an FP register to Dn and to memory, against a table that was made by exact fractions (tb/tools/gen_fpint.py):
; the limits of every size and their neighbours, ties, numbers of every magnitude, infinities, NaNs; four rounding modes; with no exception enabled, and with BSUN
; enabled, which nothing here raises, but then the FPU's state machine does it.
;   n: 1 to 8, + 10 with BSUN enabled:  1, 2, 3 .L, .W, .B to Dn, the upper bits must stay   4 FPSR behind one of them   5 memory, at every place of a line, and what is around it
;   6 the accrued exceptions of several in a row   7 a store right behind the operation that makes the number   8 numbers converted there and back with FPCR written around them
;   30 a denormal number: not one exception, 31 its address, 32 something was written   99 an exception
; $F104 gets the operand's number, the mode, what came and what should have.
FAILREG	equ	$F100
DONEREG	equ	$F102
PRINT	equ	$F104
buf	equ	$1F000
ROW	equ	19*4

	org	0
	dc.l	$1E000,start
	rept	53
	dc.l	unexp
	endr
	dc.l	unsup			; 55
	rept	200
	dc.l	unexp
	endr
	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	moveq	#0,d6			; the operand's number and the place in a line
	lea	(tab).l,a0
next:	moveq	#0,d7			; the mode, bit 2: BSUN enabled
mode:	move.w	d7,d0
	and.w	#3,d0
	lsl.w	#4,d0
	move.w	d0,d4
	lea	12(a0,d0.w),a1		; what must come
	btst	#2,d7
	beq.s	.f
	or.w	#$8000,d4
.f:	and.l	#$FFFF,d4
	fmove.l	d4,fpcr
	fmove.l	#0,fpsr
	fmovem.x (a0),fp0
	move.l	#$A5A5A5A5,d1
	move.l	d1,d2
	move.l	d1,d3

	fmove.l	fp0,d1			; 1 to 4: one by one
	fmove.l	fpsr,d0
	moveq	#1,d5
	cmp.l	(a1),d1
	bne	badl
	moveq	#0,d1
	move.w	8(a1),d1
	bsr	stat
	fmove.w	fp0,d2
	fmove.l	fpsr,d0
	moveq	#2,d5
	move.w	#$A5A5,d1
	swap	d1
	move.w	4(a1),d1
	cmp.l	d1,d2
	bne	bad2
	moveq	#0,d1
	move.w	10(a1),d1
	bsr	stat
	fmove.b	fp0,d3
	fmove.l	fpsr,d0
	moveq	#3,d5
	move.l	#$A5A5A5A5,d1
	move.b	6(a1),d1
	cmp.l	d1,d3
	bne	bad3
	moveq	#0,d1
	move.w	12(a1),d1
	bsr	stat

	lea	(buf).l,a2		; 5: memory
	move.w	d6,d0
	and.w	#15,d0
	add.w	d0,a2
	move.l	#$5A5A5A5A,d0
	move.l	d0,(a2)
	move.l	d0,4(a2)
	move.l	d0,8(a2)
	move.l	d0,12(a2)
	addq.l	#1,a2
	fmove.l	fp0,(a2)+
	fmove.b	fp0,(a2)+
	fmove.w	fp0,(a2)+
	fmove.b	fp0,1(a2)
	fmove.w	fp0,-(a2)
	fmove.l	fp0,(5,a2)
	fmove.l	fpsr,d0
	moveq	#5,d5
	lea	-6(a2),a2		; 5A, L, B, W, 5A, B/L
	move.b	#$5A,d1
	cmp.b	(a2),d1
	bne	bad
	move.l	1(a2),d1
	cmp.l	(a1),d1
	bne	badl
	move.b	5(a2),d1
	cmp.b	6(a1),d1
	bne	bad
	move.w	6(a2),d1
	cmp.w	4(a1),d1
	bne	bad
	cmp.w	#$5A5A,8(a2)
	beq.s	.m1
	move.b	#$5A,d1			; (the byte's place is the word's low one)
	cmp.b	8(a2),d1
	bne	bad
.m1:	move.l	11(a2),d1
	cmp.l	(a1),d1
	bne	badl
	cmp.b	#$5A,15(a2)
	bne	bad

	moveq	#6,d5			; 6: the last one's exceptions, and all that there were
	move.b	9(a1),d1
	or.b	11(a1),d1
	or.b	13(a1),d1
	cmp.b	d1,d0
	bne	bad
	lsr.w	#8,d0
	cmp.b	8(a1),d0
	bne	bad

	moveq	#7,d5			; 7: the number comes from the pipeline, or the state machine
	fmove.x	fp0,fp1
	fmove.l	fp1,d1
	fmove.x	fp0,fp2
	fmove.x	fp2,fp3
	fmove.w	fp3,d2
	fmove.b	fp3,d3
	cmp.l	(a1),d1
	bne	badl
	cmp.w	4(a1),d2
	bne	bad2
	cmp.b	6(a1),d3
	bne	bad3
	moveq	#8,d5			; 8: as a C compiler does it: toward zero, then the old mode
	lea	12+16(a0),a2
	fmove.l	fpcr,d1
	moveq	#$10,d0
	or.l	d1,d0
	and.w	#-33,d0
	fmove.l	d0,fpcr
	fmove.l	fp1,d2
	fmove.l	d1,fpcr
	fmove.l	fp1,d3
	fmove.l	d0,fpcr
	fmove.w	fp1,d0
	fmove.l	d1,fpcr
	fmove.l	d2,fp4
	cmp.l	(a2),d2
	bne	bad2
	cmp.l	(a1),d3
	bne	bad3
	cmp.w	4(a2),d0
	bne	bad
	fmove.l	#$10,fpcr
	fmove.l	fp4,d3
	cmp.l	d2,d3
	bne	bad3

	addq.w	#1,d7
	cmp.w	#8,d7
	bne	mode
	addq.l	#1,d6
	lea	ROW(a0),a0
	cmp.l	#tabe,a0
	bne	next

; a denormal number is an unsupported data type, whatever the format; nothing is written.  Behind an ordinary one, and as the first
	fmove.l	#0,fpcr
	fmove.w	#1,fp3
	moveq	#30,d5
	lea	(buf).l,a0
	lea	(buf+32).l,a3
.d:	fmovem.x (denorm).l,fp0
	moveq	#0,d3
	move.l	#$A5A5A5A5,d1
	move.l	d1,(a0)
	fadd.x	fp3,fp3
	fmove.l	fp3,d2
	sub.l	a4,a4			; (Dn has no address)
	fmove.l	fp0,d1
	fmove.w	fp0,d1
	fmove.b	fp0,d1
	move.l	a0,a4
	fmove.l	fp0,(a0)
	fmove.x	fp0,fp1			; (this one, too: four stores and a move)
	fmove.w	fp0,(a0)
	fnop
	moveq	#30,d5
	cmp.w	#6,d3
	bne	bad
	moveq	#32,d5
	cmp.l	#$A5A5A5A5,d1
	bne	bad
	cmp.l	(a0),d1
	bne	bad
	addq.l	#1,a0
	cmp.l	a3,a0
	bne	.d
	move.w	#$600D,(DONEREG).l
	bra	*

; the exceptions of one store: d0 FPSR, d1 what must be there
stat:	and.l	#$FFFF,d0
	cmp.l	d1,d0
	bne.s	.b
	fmove.l	#0,fpsr
	rts
.b:	addq.l	#4,sp
	move.l	d5,(PRINT).l
	moveq	#4,d5
	move.l	d0,(PRINT).l
	bra	bad

unsup:	addq.w	#1,d3
	move.l	d0,-(sp)
	moveq	#31,d5
	cmp.w	#5,d3
	beq.s	.x			; (FMOVE.X: its operand is no address)
	cmp.l	12(sp),a4
	bne	bad
.x:	fsave	-(sp)
	move.b	1(sp),d0
	and.w	#$FF,d0
	lea	4(sp,d0.w),sp
	move.l	#$41000000,-(sp)
	frestore (sp)+
	move.l	(sp)+,d0
	rte
unexp:	moveq	#99,d5
	bra.s	bad
bad3:	move.l	d3,d2
bad2:	move.l	d2,(PRINT).l
	bra.s	bad
badl:	move.l	d1,(PRINT).l
	move.l	(a1),(PRINT).l
bad:	move.l	d6,(PRINT).l
	move.l	d7,(PRINT).l
	btst	#2,d7
	beq.s	.n
	add.w	#10,d5
.n:	move.w	d5,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*

	cnop	0,4
denorm:	dc.l	0,1,0
tab:	include	"asm/t_fpint.i"
tabe:
