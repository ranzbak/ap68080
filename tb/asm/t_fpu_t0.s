; AP68080 (T018): which FPU instructions are T0 trace points.  On the 68040 a store of the control registers is one when
; it goes to memory, not when it goes to Dn or An (cputest corpus, intFPU FMOVEM.X); the AP68040 traced both.
; Every row runs one instruction with SR = $6000.  The handler keeps the first traced PC and clears T0; the MOVE to SR
; that ends the row is a trace point itself, so the first PC is behind the instruction or behind that MOVE.
; assembled with vasmm68k_mot -Fbin -m68040
; Failure code: the row, 1 = the first; 98 = an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102

row	macro			; row <traced: 1, 0> <instruction words>
	addq.w	#1,d7
	lea	$2000.w,a2
	moveq	#0,d6
	move.w	#$6000,sr
	dc.w	\2
.a\@:	move.w	#$2700,sr
.b\@:
	ifne	\1
	cmp.l	#.a\@,d6
	else
	cmp.l	#.b\@,d6
	endc
	bne	fail_all
	endm

	org	0
	dc.l	$3400
	dc.l	start
	rept	7
	dc.l	unexp
	endr
	dc.l	h_trace			; 9
	rept	246
	dc.l	unexp
	endr

	org	$400
start:
	moveq	#0,d7
	fmove.l	d7,fpcr
	fmove.l	d7,fpsr
	fmove.l	d7,fp0
	row	0,$2202			; 1  MOVE.L D2,D1: the method
	row	0,<$F203,$A000>		; 2  no register named (FPIAR), to D3
	row	0,<$F203,$A400>		; 3  FPIAR,D3
	row	0,<$F203,$A800>		; 4  FPSR,D3
	row	0,<$F203,$B000>		; 5  FPCR,D3
	row	0,<$F20B,$A000>		; 6  no register named, to A3
	row	0,<$F20B,$A400>		; 7  FPIAR,A3
	row	1,<$F212,$A000>		; 8  no register named, to (A2)
	row	1,<$F212,$A400>		; 9  FPIAR,(A2)
	row	1,<$F212,$B000>		; 10 FPCR,(A2)
	row	1,<$F212,$BC00>		; 11 all three to (A2)
	row	1,<$F238,$A800,$2000>	; 12 FPSR,$2000.W
	row	1,<$F222,$BC00>		; 13 all three to -(A2)
	row	1,<$F212,$F001>		; 14 FMOVEM FP7,(A2)
	row	1,<$F212,$F000>		; 15 FMOVEM, no register, (A2)
	moveq	#0,d3
	row	0,<$F203,$9000>		; 16 D3,FPCR
	row	0,<$F212,$D001>		; 17 FMOVEM (A2),FP7
	row	0,<$F203,$6000>		; 18 FMOVE.L FP0,D3
	row	0,<$F200,$0000>		; 19 FMOVE.X FP0,FP0
	move.w	#$600D,(DONEREG).l
	stop	#$2700

h_trace:
	tst.l	d6
	bne.s	.no
	move.l	2(sp),d6
.no:	and.w	#$3FFF,(sp)
	rte

unexp:	moveq	#98,d7
fail_all:
	move.w	#$2700,sr
	move.w	d7,(FAILREG).l
	move.w	#$bad0,(DONEREG).l
	stop	#$2700
