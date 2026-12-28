; AP68080 (T081): FBcc takes the condition codes of a compare from where the compare has them first.  Every FBcc stands behind some instructions, and
; behind the same ones once more an FScc of the same condition, which waits in EX until FPSR has everything: both must decide alike and leave the same FPSR
; (BSUN, AIOP, the condition codes).
; one: all 32 conditions behind FCMP and FTST, whose registers are in the register file, just made, in memory or an integer, and behind FADD; eight of them
;    behind the others (macros c_*): what else sets the condition codes, two compares, a compare that a wrong prediction throws away, a TRAP, an access error,
;    a denormal operand, a store, FRESTORE; and with 0 to 12 clocks between an operand's making and the compare
; Each runs with 34 pairs of operands, so its branch is taken and not, predicted right and wrong.  With +irq=rand interrupts come in between; their handler, as
; those of TRAP and trace, uses the FPU itself.
; bsun: with BSUN enabled every condition behind an unordered compare: a trap in front of the branch or none.  trc: under the T1 trace
;   n  number of the instructions in front, below: another decision   100 + n  another FPSR   201 a trap or none  202 its PC  203 the branch then
; dz: a pending exception and FBcc
;   204 the trace  205 the pending one  299 an exception
FAILREG	equ	$F100
DONEREG	equ	$F102
IRQANS	equ	$F172
BERRA	equ	$F2E0
FAR	equ	$01000000		; the same memory, not cached
var	equ	$3400
xpc	equ	var			; the last trap's PC
cnt	equ	var+4			; how many
opd	equ	var+16			; the operands: a, b as doubles, a as a single
scr	equ	var+48

	org	0
	dc.l	$3400,start,h_berr
	rept	6
	dc.l	unexp
	endr
	dc.l	h_trace
	rept	15
	dc.l	unexp
	endr
	dc.l	h_1,h_2,h_3,h_4,h_5,h_6,h_7,h_trap
	rept	15
	dc.l	unexp
	endr
	dc.l	h_bsun,unexp,h_dz		; 48; 50: divide by zero
	rept	4
	dc.l	unexp
	endr
	dc.l	h_den				; 55
	rept	200
	dc.l	unexp
	endr

; what stands in front.  a0 opd, a1 scr, fp0 a, fp1 b, fp2 3.5, fp4 denormal, d4 an integer, d5 for FPSR, d7 random
c_1	macro
	fcmp.x	fp0,fp1
	endm
c_2	macro
	ftst.x	fp0
	endm
c_3	macro
	fmove.x	fp0,fp3
	fcmp.x	fp3,fp1
	endm
c_4	macro
	fcmp.d	(a0),fp1
	endm
c_5	macro
	fmove.x	fp1,fp3
	fadd.x	fp0,fp3
	endm
c_6	macro
	fmove.x	fp1,fp3
	fcmp.x	fp0,fp3
	endm
c_7	macro
	ftst.s	16(a0)
	endm
c_8	macro
	fcmp.l	d4,fp1
	endm
c_9	macro
	ftst.l	d4
	endm
c_10	macro
	fmove.x	fp1,fp3
	fmul.x	fp0,fp3
	endm
c_11	macro
	fcmp.x	fp1,fp0
	fmove.x	fp0,fp3
	endm
c_12	macro
	fmove.x	fp1,fp3
	fdiv.x	fp0,fp3
	endm
c_13	macro
	fcmp.x	fp0,fp1
	fmove.l	d5,fpsr
	endm
c_14	macro
	fcmp.x	fp0,fp2
	fcmp.x	fp0,fp1
	endm
c_15	macro
	fmove.x	fp1,fp3
	fcmp.x	fp0,fp1
	fadd.x	fp0,fp3
	endm
c_16	macro				; on the way that is not taken
	fcmp.x	fp0,fp1
	btst	#0,d7
	beq.s	.b\@
	fcmp.x	fp1,fp0
.b\@:
	endm
c_17	macro
	fcmp.x	fp0,fp1
	fmove.s	fp2,(a1)
	endm
c_18	macro
	fcmp.x	fp0,fp1
	fmove.l	fpcr,d2
	endm
c_19	macro
	fmovem.x 32(a5),fp3
	fcmp.x	fp3,fp1
	endm
c_20	macro
	fcmp.x	fp0,fp1
	trap	#0
	endm
c_21	macro
	move.l	#opd,(BERRA).l
	fcmp.d	(FAR+opd).l,fp1
	endm
c_22	macro
	move.l	#scr+4,(BERRA).l
	fcmp.x	fp0,fp1
	move.l	(FAR+scr+4).l,d2
	endm
c_23	macro
	fcmp.x	fp4,fp1
	endm
c_24	macro
	fcmp.x	fp0,fp1
	dc.w	$F281,2			; FBEQ to the next instruction
	endm
c_25	macro
	fcmp.x	fp0,fp1
	fsave	-(sp)
	frestore (sp)+
	endm
c_26	macro
	fcmp.x	fp0,fp1
	addq.l	#1,d2
	endm
c_27	macro
	fcmp.x	fp0,fp1
	add.l	d4,d2
	add.l	d2,d2
	add.l	d2,d2
	endm
c_28	macro
	fsqrt.x	fp0,fp3
	endm
c_29	macro
	fmove.l	#0,fpcr
	ftst.x	fp1
	endm
c_30	macro				; the state machine compares a large one, and is done before the FBcc is in EX
	fcmp.d	(a0),fp1
	add.l	d4,d2
	add.l	d2,d2
	add.l	d2,d2
	endm
c_31	macro				; overflow and underflow take the state machine longer than it says
	fmove.x	fp1,fp3
	fsdiv.x	fp0,fp3
	endm
; ... with \1 clocks in between; k_a the source, k_b the destination, k_t of FTST
k_a	macro
	fmove.x	fp0,fp3
	rept	n
	add.l	d2,d2
	endr
	fcmp.x	fp3,fp1
	endm
k_b	macro
	fmove.x	fp1,fp3
	rept	n
	add.l	d2,d2
	endr
	fcmp.x	fp0,fp3
	endm
k_t	macro
	fmove.x	fp0,fp3
	rept	n
	add.l	d2,d2
	endr
	ftst.x	fp3
	endm

pair	macro				; condition, macro, number
	ror.l	#1,d7
	move.w	#\3,d6
	ftst.x	fp2			; an older compare with another answer, and it was an ordinary one (fp_odd)
	fmove.l	#0,fpsr
	\2
	dc.w	$F280|(\1)
	dc.w	.t\@-*
	moveq	#0,d0
	bra.s	.e\@
.t\@:	moveq	#-1,d0
.e\@:	fmove.l	fpsr,d1
	fmove.l	#0,fpsr
	\2
	dc.w	$F242,\1		; FScc D2
	fmove.l	fpsr,d3
	cmp.b	d0,d2
	bne.l	bad
	cmp.l	d1,d3
	bne.l	bad1
	endm
all	macro				; macro, number
c	set	0
	rept	32
	pair	c,\1,\2
c	set	c+1
	endr
	endm
some	macro
	pair	$01,\1,\2
	pair	$12,\1,\2
	pair	$04,\1,\2
	pair	$08,\1,\2
	pair	$0E,\1,\2
	pair	$1D,\1,\2
	pair	$0B,\1,\2
	pair	$13,\1,\2
	endm

	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	#$0100A040,d0
	movec	d0,dtt1
	lea	(opd).l,a0
	lea	(scr).l,a1
	lea	(tab).l,a5
	move.l	#$9E3779B1,d7
	clr.l	(cnt).l
	fmovem.x (den).l,fp4
	fmove.s	#3.5,fp2
	move.w	#8,(IRQANS).l
	move.w	#$2000,sr
.p:	fmovem.x (a5),fp0/fp1
	fmove.d	fp0,(a0)
	fmove.d	fp1,8(a0)
	fmove.s	fp0,16(a0)
	move.l	d7,d4
	and.l	#$80000003,d4
	bpl.s	.i
	neg.b	d4
	extb.l	d4
.i:	move.l	d7,d5
	and.l	#$0F000000,d5
	moveq	#0,d2
	bsr.l	one
	add.w	#24,a5
	cmp.l	#tabe,a5
	bne.s	.p
	bsr	bsun
	bsr	trc
	move.w	#0,(IRQANS).l
	move.w	#$2700,sr
	move.w	#$600D,(DONEREG).l
	bra	*
bad1:	add.w	#100,d6
	bra.s	bad
unexp:	move.w	#299,d6
bad:	move.w	#$2700,sr
	move.w	d6,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*

; BSUN enabled behind the compare or in front of it; the handler makes FPSR "less"
bsun1	macro				; condition, 1: enabled in front
	move.w	#201,d6
	clr.l	(cnt).l
	ifne	\2
	fmove.l	#$8000,fpcr
	endc
	fcmp.x	fp5,fp1
	ifeq	\2
	fmove.l	#$8000,fpcr
	endc
.b\@:	dc.w	$F280|(\1)
	dc.w	.t\@-*
	moveq	#0,d0
	bra.s	.e\@
.t\@:	moveq	#1,d0
.e\@:	fmove.l	#0,fpcr
	moveq	#((\1)>>4)&1,d1
	cmp.l	(cnt).l,d1
	bne.l	bad
	addq.w	#1,d6
	tst.l	d1
	beq.s	.n\@
	cmp.l	#.b\@,(xpc).l
	bne.l	bad
.n\@:	addq.w	#1,d6
	ifeq	(\1)&16
	moveq	#((\1)>>3)&1,d1		; unordered
	else
	moveq	#((\1)>>2)&1,d1		; less
	endc
	cmp.l	d1,d0
	bne.l	bad
	endm
bsun:	fmove.s	#$7FC00000,fp5
	fmovem.x (den).l,fp0		; (EX looks at a register for a store, too: this one may trap)
	fmove.l	#1,fp1
	moveq	#1,d3
.l:	
c	set	0
	rept	32
	bsun1	c,0
	bsun1	c,1
c	set	c+1
	endr
	dbra	d3,.l
; an enabled exception of the operation in front, which is still at it or done: the FBcc takes it, then looks at the FPSR that the handler left
dz	macro
	move.w	#205,d6
	clr.l	(cnt).l
	fmove.l	#$0400,fpcr
	fmove.l	#0,fp3
	fmove.x	fp1,fp4
	fdiv.x	fp3,fp4
	rept	\1
	nop
	endr
.b\@:	dc.w	$F284			; FBOLT
	dc.w	.t\@-*
	bra.l	bad
.t\@:	fmove.l	#0,fpcr
	cmp.l	#1,(cnt).l
	bne.l	bad
	cmp.l	#.b\@,(xpc).l
	bne.l	bad
	endm
	move.w	#$2700,sr		; (an interrupt's handler would take it)
	dz	0
	dz	50
	rts

; under the trace, twice: the same number of instructions as without
trc:	move.w	#$2700,sr
	fmove.l	#1,fp0
	fmove.l	#2,fp1
	moveq	#1,d3
.l:	clr.l	(cnt).l
	moveq	#0,d0
	move.w	#$A700,sr
c	set	0
	rept	32
	fcmp.x	fp0,fp1
	dc.w	$F280|c,8
	addq.l	#1,d0			; (not taken: one more)
	addq.l	#1,d0
	addq.l	#1,d0
c	set	c+1
	endr
	move.w	#$2700,sr
	move.w	#204,d6
	; 32 compares, 32 branches, 32 times one instruction and two more if the branch is not taken; and MOVE to SR
	add.l	#32*2+1,d0
	cmp.l	(cnt).l,d0
	bne.l	bad
	dbra	d3,.l
	rts

usefpu	macro
	fmove.l	fpsr,-(sp)
	fcmp.x	fp2,fp2
	fbne.l	bad
	fmove.l	(sp)+,fpsr
	endm
h_trap:	usefpu
	rte
h_trace:
	addq.l	#1,(cnt).l
	usefpu
	rte
h_berr:	clr.l	(BERRA).l
	usefpu
	rte
h_dz:	move.l	d0,a3
	fsave	-(sp)			; and throw it away, or the exception waits again
	moveq	#0,d0
	move.b	1(sp),d0
	lea	4(sp,d0.w),sp
	move.l	a3,d0
	fmove.l	#$08000000,fpsr
	addq.l	#1,(cnt).l
	move.l	2(sp),(xpc).l
	rte
h_bsun:	fsave	-(sp)
	frestore (sp)+
	fmove.l	#$08000000,fpsr
	addq.l	#1,(cnt).l
	move.l	2(sp),(xpc).l
	rte
h_den:	fsave	-(sp)			; FCMP.X FP4,FP1, done by hand
	move.l	d0,(xpc).l
	moveq	#0,d0
	move.b	1(sp),d0
	lea	4(sp,d0.l),sp
	move.l	(xpc).l,d0
	fcmp.s	#0,fp1
	rte
h_irq	macro
h_\1:	move.w	#\1,(IRQANS).l
	usefpu
	rte
	endm
	h_irq	1
	h_irq	2
	h_irq	3
	h_irq	4
	h_irq	5
	h_irq	6
h_7:	move.w	#7,(IRQANS).l		; (without the FPU, for nothing masks it: see dz)
	rte

	cnop	0,16
den:	dc.l	$00000000,$12345678,$9ABCD800
x_1	macro
	dc.l	$3FFF0000,$80000000,0
	endm
x_m1	macro
	dc.l	$BFFF0000,$80000000,0
	endm
x_2	macro
	dc.l	$40000000,$80000000,0
	endm
x_m2	macro
	dc.l	$C0000000,$80000000,0
	endm
x_0	macro
	dc.l	0,0,0
	endm
x_m0	macro
	dc.l	$80000000,0,0
	endm
x_i	macro
	dc.l	$7FFF0000,0,0
	endm
x_mi	macro
	dc.l	$FFFF0000,0,0
	endm
x_n	macro
	dc.l	$7FFF0000,$C0000000,0
	endm
x_mn	macro
	dc.l	$FFFF0000,$E0000000,$800
	endm
x_sn	macro
	dc.l	$7FFF0000,$A0000000,0
	endm
x_u	macro				; 1 and a bit
	dc.l	$3FFF0000,$80000000,$00000800
	endm
x_mu	macro
	dc.l	$BFFF0000,$80000000,$00000800
	endm
x_f	macro				; just below 1
	dc.l	$3FFE0000,$FFFFFFFF,$FFFFF800
	endm
x_b	macro				; 2^59
	dc.l	$403A0000,$80000000,0
	endm
x_s	macro				; 2^-59
	dc.l	$3FC40000,$C0000000,0
	endm
x_g	macro				; large: no ordinary number
	dc.l	$41000000,$80000000,0
	endm
x_mg	macro
	dc.l	$C1000000,$80000000,0
	endm
tab:	x_1
	x_2
	x_2
	x_1
	x_1
	x_1
	x_m1
	x_m2
	x_m2
	x_m1
	x_m1
	x_1
	x_1
	x_m1
	x_0
	x_m0
	x_m0
	x_0
	x_0
	x_m1
	x_1
	x_0
	x_m2
	x_m0
	x_0
	x_1
	x_i
	x_1
	x_2
	x_mi
	x_i
	x_i
	x_mi
	x_i
	x_mi
	x_mi
	x_n
	x_1
	x_m1
	x_n
	x_mn
	x_n
	x_i
	x_n
	x_n
	x_n
	x_1
	x_u
	x_u
	x_1
	x_mu
	x_m1
	x_f
	x_2
	x_1
	x_f
	x_b
	x_s
	x_s
	x_b
	x_sn
	x_1
	x_g
	x_1
	x_1
	x_g
	x_1
	x_mg
tabe:	x_1				; (c_19 reads behind the last pair)
	x_1
	x_1
	x_1

	org	$10000				; (above the bench's registers)
one:	all	c_1,1
	all	c_2,2
	all	c_3,3
	all	c_4,4
	all	c_5,5
	some	c_6,6
	some	c_7,7
	some	c_8,8
	some	c_9,9
	some	c_10,10
	some	c_11,11
	some	c_12,12
	some	c_13,13
	some	c_14,14
	some	c_15,15
	some	c_16,16
	some	c_17,17
	some	c_18,18
	some	c_19,19
	some	c_20,20
	some	c_21,21
	some	c_22,22
	some	c_23,23
	some	c_24,24
	some	c_25,25
	some	c_26,26
	some	c_27,27
	some	c_28,28
	some	c_29,29
	some	c_30,90
	some	c_31,91
n	set	0
	rept	13
	pair	$12,k_a,30+n
	pair	$0E,k_a,30+n
	pair	$14,k_b,50+n
	pair	$01,k_b,50+n
	pair	$14,k_t,70+n
	pair	$01,k_t,70+n
n	set	n+1
	endr
	rts
