; AP68080 (T018): a late result of the shifter or the multiplier (T028) and the FPU instruction right behind it: as its operand, its index,
; the register list of an FMOVEM, the register it writes too, and in front of an FPU trap.  The first round runs from memory, the others from
; the caches.
; assembled with vasmm68k_mot -Fbin -m68040
; Failure code: the row, 1 = the first; 98 = an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102

chkl	macro			; chkl <register>,<value>,<row>
	cmp.l	#\2,\1
	beq.s	.ok\@
	moveq	#\3,d7
	bra	fail_all
.ok\@:
	endm

	org	0
	dc.l	$3400
	dc.l	start
	rept	5
	dc.l	unexp
	endr
	dc.l	h_trap			; 7: FTRAPcc
	rept	3
	dc.l	unexp
	endr
	dc.l	h_trap			; 11: unimplemented
	rept	244
	dc.l	unexp
	endr

	org	$400
start:
	move.l	#$80008000,d0
	movec	d0,cacr
	moveq	#0,d0
	fmove.l	d0,fpcr
	fmove.l	d0,fpsr
	lea	($2000).l,a2
	moveq	#5,d6
loop:
	moveq	#5,d1
	lsl.l	#2,d1
	fmove.l	d1,fp1			; 1 operand from the shifter
	fmove.l	fp1,d0
	chkl	d0,20,1
	moveq	#-7,d1
	muls.w	#9,d1
	fmove.l	d1,fp1			; 2 operand from the multiplier
	fmove.l	fp1,d0
	chkl	d0,-63,2
	fmove.l	#77,fp2
	moveq	#4,d1
	lsl.l	#2,d1
	fmove.l	fp2,(a2,d1.l)		; 3 index
	move.l	16(a2),d0
	chkl	d0,77,3
	moveq	#3,d2
	muls.w	#5,d2
	fmove.l	fp2,d2			; 4 both write d2: the FPU's counts
	chkl	d2,77,4
	fmove.l	fp2,d2
	lsl.l	#1,d2			; 5 the other way round
	chkl	d2,154,5
	fmove.l	#1,fp3
	fmove.l	#2,fp4
	move.l	a2,a3
	moveq	#3,d3
	lsl.l	#3,d3			; 24: FP3 and FP4
	fmovem.x d3,(a3)		; 6 the list of a dynamic FMOVEM
	move.l	(a3),d0
	chkl	d0,$3FFF0000,6
	move.l	12(a3),d0
	chkl	d0,$40000000,6
	lea	24(a2),a3
	moveq	#3,d3
	muls.w	#8,d3
	fmovem.x d3,-(a3)		; 7 the same list, FP4 and FP3 turned round by the mode: 3 and 4
	cmp.l	a2,a3
	beq.s	.r7
	moveq	#7,d7
	bra	fail_all
.r7:	moveq	#11,d4
	muls.w	#13,d4
	ftrapt				; 8 trap behind a multiply: d4 is there in the handler
	chkl	d5,143,8
	moveq	#11,d4
	lsl.l	#4,d4
	fatan.x	fp1,fp5			; 9 unimplemented, behind a shift
	chkl	d5,176,9
	fcmp.x	fp2,fp2
	moveq	#0,d2
	muls.w	d4,d4			; late N Z V C and
	fseq	d2			; 10 a condition of the FPU
	chkl	d2,$FF,10
	chkl	d4,30976,10
	dbra	d6,loop
	move.w	#$600D,(DONEREG).l
	stop	#$2700

h_trap:	move.l	d4,d5
	rte

unexp:	moveq	#98,d7
fail_all:
	move.w	d7,(FAILREG).l
	move.w	#$bad0,(DONEREG).l
	stop	#$2700
