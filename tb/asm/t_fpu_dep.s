; AP68080 (T029): FPU operations leave EX before they are done.  Every producer of an FP register, FPSR, FPCR or FPIAR in front of every
; reader, 0 to 8 instructions in between: integer ones, or a mix with other FPU operations, loads and stores.  Random operands, one in three
; of them no ordinary number: zero, denormal, infinite, NAN, far exponents; random rounding, and exceptions enabled in one test of eight.
; Every group runs twice from the same random number, the second time from the caches, and must give the same checksum; what is
; right says the lock step.  With +irq=rand interrupts switch tasks in between.  The first group runs once more with the T1 trace.
; build writes a group's code.  The first groups (n above NPROD) are chains of 24 instructions, drawn from producers, readers and those in between.
;   n  group n (1 = the first producer) gave another checksum      98  the trace took another number of instructions
;   99  an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
IRQANS	equ	$F172

ntr	equ	$3600
sum1	equ	$3604
seed1	equ	$3608
tr1	equ	$360C
op	equ	$3800			; this test's operands: double, single, extended
res	equ	$3840

	org	0
	dc.l	$3400,start
	rept	7
	dc.l	unexp
	endr
	dc.l	h_trace				; 9
	dc.l	unexp
	dc.l	h_fp				; 11
	rept	13
	dc.l	unexp
	endr
	dc.l	h_1,h_2,h_3,h_4,h_5,h_6,h_7
	rept	16
	dc.l	unexp
	endr
	dc.l	h_fp,h_fp,h_fp,h_fp,h_fp,h_fp,h_fp,h_fp	; 48 to 55
	rept	200
	dc.l	unexp
	endr

; a0 op, a1 op + 8 (single), a2 res, a3 res + 32 (scratch), a4 op + 16 (extended); d6 checksum, d7 random
produce	macro				; number; it writes fp1, or a control register
	ifeq	\1-1
	fadd.x	fp0,fp1
	endc
	ifeq	\1-2
	fmul.x	fp0,fp1
	endc
	ifeq	\1-3
	fmove.x	fp0,fp1
	endc
	ifeq	\1-4
	fdiv.x	fp0,fp1
	endc
	ifeq	\1-5
	fmove.w	d0,fp1
	endc
	ifeq	\1-6
	fsub.l	d0,fp1
	endc
	ifeq	\1-7
	fsub.d	(a0),fp1
	endc
	ifeq	\1-8
	fmove.x	(a4),fp1
	endc
	ifeq	\1-9
	fmovem.x (a4),fp1
	endc
	ifeq	\1-10
	fssqrt.s (a1),fp1
	endc
	ifeq	\1-11
	fcmp.x	fp0,fp1
	endc
	ifeq	\1-12
	fmove.l	d1,fpcr
	endc
	ifeq	\1-13
	fmove.l	d0,fpsr
	endc
	ifeq	\1-14
	fsglmul.x fp0,fp1
	endc
	ifeq	\1-15
	dc.w	$F200,$0081		; FINT.X FP0,FP1 (without it in the core: vector 11)
	endc
	ifeq	\1-16
	dc.w	$F210,$5483		; FINTRZ.D (A0),FP1
	endc
	ifeq	\1-17
	fsin.x	fp0,fp1			; (without them in the core: vector 11)
	endc
	ifeq	\1-18
	fcos.d	(a0),fp1
	endc
	ifeq	\1-19
	fsincos.x fp0,fp2:fp1
	endc
	ifeq	\1-20
	ftan.x	fp1,fp1
	endc
	ifeq	\1-21
	fsincos.s (a1),fp1:fp1
	endc
	ifeq	\1-22
	fcos.x	(a4),fp1
	endc
	endm

reader	macro				; number
	ifeq	\1-1
	fadd.x	fp1,fp2
	endc
	ifeq	\1-2
	fmul.x	fp2,fp1
	endc
	ifeq	\1-3
	fmove.d	fp1,(a2)
	endc
	ifeq	\1-4
	fmove.s	fp1,(a2)
	endc
	ifeq	\1-5
	fmove.w	fp1,d2
	endc
	ifeq	\1-6
	fmovem.x fp1/fp2,(a2)
	endc
	ifeq	\1-7
	fmovem.x (a4),fp1
	endc
	ifeq	\1-8
	fmove.x	fp3,fp1
	endc
	ifeq	\1-9
	fbgt	.r\@
	addq.l	#3,d6
.r\@:
	endc
	ifeq	\1-10
	fsle	d2
	endc
	ifeq	\1-11
	fmove.l	fpsr,d2
	endc
	ifeq	\1-12
	fmove.l	fpcr,d2
	endc
	ifeq	\1-13
	fmove.l	fpiar,d2
	endc
	ifeq	\1-14
	fcmp.x	fp2,fp1
	endc
	ifeq	\1-15
	fdiv.x	fp1,fp2
	endc
	ifeq	\1-16
	fmove.x	fp1,(a2)
	endc
	ifeq	\1-17
	fsave	-(sp)
	frestore (sp)+
	endc
	endm
NREAD	equ	17
	ifd	FTRANS			; t_ftrans_dep.s: the functions of T072 as producers, the others only in the chains
NPROD	equ	6
	else
NPROD	equ	16
	endc
NCHAIN	equ	8
code	equ	$10000

	org	$400
start:	lea	(op).l,a0
	lea	8(a0),a1
	lea	(res).l,a2
	lea	32(a2),a3
	lea	16(a0),a4
	clr.l	(a3)
	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	#$2F6E2B1,d7
	move.w	#8,(IRQANS).l
	moveq	#NPROD+NCHAIN,d5
.g:	bsr	build
	move.l	d7,(seed1).l
	bsr	clear
	jsr	(code).l
	move.l	d6,(sum1).l
	move.l	(seed1).l,d7
	bsr	clear
	jsr	(code).l
	cmp.l	(sum1).l,d6
	bne	bad
	subq.l	#1,d5
	bne.s	.g
	move.w	#0,(IRQANS).l
	move.w	#$2700,sr
	; traced: twice, the same number of instructions
	moveq	#1,d5
.t:	move.l	(ntr).l,(tr1).l
	clr.l	(ntr).l
	move.l	(seed1).l,d7
	move.w	#$A700,sr
	bsr	short
	move.w	#$2700,sr
	dbra	d5,.t
	moveq	#98,d5
	move.l	(ntr).l,d0
	beq	bad
	cmp.l	(tr1).l,d0
	bne	bad
	move.w	#$600D,(DONEREG).l
	bra	*
unexp:	moveq	#99,d5
bad:	move.w	#$2700,sr
	move.w	d5,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*

rnd	macro
	add.l	d7,d7			; a shift register of 32 bits
	bcc.s	.n\@
	eor.l	#$04C11DB7,d7
.n\@:
	endm

; a group starts with this
clear:	move.w	#$2000,sr
	moveq	#0,d6
	moveq	#0,d3
	moveq	#0,d4
	clr.l	(a3)
	clr.l	-(sp)
	frestore (sp)+
	fmove.l	#0,fpcr
	rts

; the registers and operands of a test
setup:	fmove.l	#0,fpcr
	rnd
	lea	(tab).l,a5
	move.l	d7,d0
	moveq	#$1F,d1
	and.l	d0,d1
	mulu.w	#12,d1
	fmovem.x (a5,d1.l),fp0
	ror.l	#5,d0
	moveq	#$1F,d1
	and.l	d0,d1
	mulu.w	#12,d1
	fmovem.x (a5,d1.l),fp1
	ror.l	#5,d0
	moveq	#$1F,d1
	and.l	d0,d1
	mulu.w	#12,d1
	fmovem.x (a5,d1.l),fp2
	ror.l	#5,d0
	moveq	#$1F,d1
	and.l	d0,d1
	mulu.w	#12,d1
	move.l	(a5,d1.l),(a4)
	move.l	4(a5,d1.l),4(a4)
	move.l	8(a5,d1.l),8(a4)
	fmovem.x (tab).l,fp3-fp7
	rnd
	lea	(tabd).l,a5
	moveq	#$F,d1
	and.l	d7,d1
	move.l	(a5,d1.l*8),(a0)
	move.l	4(a5,d1.l*8),4(a0)
	lea	(tabs).l,a5
	move.l	d7,d0
	ror.l	#4,d0
	moveq	#$F,d1
	and.l	d0,d1
	move.l	(a5,d1.l*4),(a1)
	clr.l	(a2)
	clr.l	4(a2)
	moveq	#0,d2
	; FPCR: rounding and precision, exceptions one time in eight; not the precision that is none
	rnd
	move.l	d7,d1
	and.l	#$F0,d1
	btst	#14,d7
	beq.s	.p
	moveq	#0,d1
.p:	moveq	#7,d0
	and.w	d7,d0
	bne.s	.e
	move.l	d7,d0
	and.l	#$7E00,d0
	or.l	d0,d1
.e:	fmove.l	d1,fpcr
	move.l	d7,d0
	and.l	#$0F00FFF8,d0
	fmove.l	d0,fpsr
	move.l	d7,d0
	move.l	d7,d1
	rol.l	#7,d1
	and.l	#$70F0,d1		; what a producer writes to FPCR
	rts

; what the test left
fold:	add.l	(a2),d6
	add.l	4(a2),d6
	add.l	d2,d6
	rol.l	#3,d6
	fmove.l	fpsr,d2
	add.l	d2,d6
	fmove.l	#0,fpcr
	fmovem.x fp1/fp2,(a2)
	add.l	(a2),d6
	add.l	4(a2),d6
	add.l	8(a2),d6
	rol.l	#3,d6
	add.l	12(a2),d6
	add.l	16(a2),d6
	add.l	20(a2),d6
	add.l	d3,d6
	rts

test	macro				; producer, reader
	bsr	setup
	produce	\1
	reader	\2
	bsr	fold
	endm

h_trace:
	addq.l	#1,(ntr).l
	rte
h_fp:	movem.l	d0/a0,-(sp)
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
h_irq	macro
h_\1:	move.w	#\1,(IRQANS).l
	rte
	endm
	h_irq	1
	h_irq	3
	h_irq	4
	h_irq	6
	h_irq	7
h_task	macro
h_\1:	move.w	#\1,(IRQANS).l
	fsave	-(sp)
	fmovem.x fp0-fp7,-(sp)
	fmovem.l fpcr/fpsr/fpiar,-(sp)
	clr.l	-(sp)
	frestore (sp)+
	fmove.l	#3,fp0
	fdiv.l	#7,fp0
	fmove.x	fp0,fp1
	fmovem.l (sp)+,fpcr/fpsr/fpiar
	fmovem.x (sp)+,fp0-fp7
	frestore (sp)+
	rte
	endm
	h_task	2
	h_task	5

	cnop	0,16
tab:	dc.l	$3FFF0000,$80000000,0			; 32 extended ones
	dc.l	$C0010000,$C90FDAA2,$2168C000
	dc.l	$40100000,$ABCDEF01,$23456800
	dc.l	$BFF00000,$F0000000,0
	dc.l	$3FFD0000,$AAAAAAAA,$AAAAA800
	dc.l	$40050000,$81234567,$89ABC800
	dc.l	0,0,0
	dc.l	$C0000000,$ADF85458,$A2BB4800
	dc.l	$3FFF0000,$FFFFFFFF,$FFFFF800
	dc.l	$80050000,$80000000,0
	dc.l	$3FC50000,$80000000,$00000800
	dc.l	$40380000,$C0000000,0
	dc.l	$00020000,$FFFFFFFF,$FFFFF800
	dc.l	$3FFF0000,$80000000,$00000800
	dc.l	$BFFF0000,$80000000,$00000800
	dc.l	$40000000,$C90FDAA2,$2168C000
	dc.l	$3FFB0000,$CCCCCCCC,$CCCCD000
	dc.l	$00000000,$81234567,$89ABC800
	dc.l	$40020000,$A0000000,0
	dc.l	$BFFD0000,$AAAAAAAA,$AAAAA800
	dc.l	$3FFE0000,$B504F333,$F9DE6800
	dc.l	$80030000,$ABCDEF01,$23456800
	dc.l	$80000000,0,0				; no ordinary number from here
	dc.l	$00000000,$12345678,$9ABCD800		; denormal
	dc.l	$7FFF0000,0,0
	dc.l	$FFFF0000,0,0
	dc.l	$7FFF0000,$C0000001,$23456800		; NAN
	dc.l	$7FFF0000,$80000001,$23456800		; signalling
	dc.l	$7FFE0000,$FFFFFFFF,$FFFFF800		; the largest
	dc.l	$00010000,$80000000,0
	dc.l	$40FF0000,$F0000000,0
	dc.l	$BF100000,$F0000000,0
tabd:	dc.l	$3FF00000,0,$C0091EB8,$51EB851F,$3FD55555,$55555555,$40F86A00,0
	dc.l	$BFE00000,1,$40590000,0,$3FF00000,1,$C1300000,0
	dc.l	0,0,$3F1A36E2,$EB1C432D,$BFF00000,0,$402E0000,0
	dc.l	$00000000,$00012345,$7FF00000,0,$7FF80000,1,$7FEFFFFF,$FFFFFFFF
tabs:	dc.l	$3F800000,$40490FDB,$3EAAAAAB,$47C35000,$BF000001,$42C80000,$3F800001,$C9800000
	dc.l	0,$38D1B717,$BF800000,$41700000,$00012345,$7F800000,$7FC00001,$7F7FFFFF

short:	test	1,1
	test	1,3
	test	4,1
	test	2,2
	test	3,9
	test	6,15
	test	13,11
	test	12,1
	rts

; code for group d5: for every reader, 0 to 8 instructions of one of the two kinds: jsr setup, producer, instructions, reader, jsr fold
build:	lea	(code).l,a5
	cmp.w	#NPROD,d5
	bhi	chains
	moveq	#1,d3			; reader
.r:	moveq	#0,d4			; number of instructions, and 16 for the mix
.k:	rnd
	and.w	#15,d4
	cmp.w	#4,d4			; below 4 both kinds, one after the other
	bcs.s	.w
	btst	#9,d7
	beq.s	.w
	add.w	#16,d4
.w:	move.w	#$4EB9,(a5)+
	move.l	#setup,(a5)+
	lea	(ptab).l,a6
	move.l	d5,d0
	bsr	copy
	moveq	#1,d1
	lea	(itab).l,a6
	btst	#4,d4
	beq.s	.i
	lea	(mtab).l,a6
.i:	moveq	#15,d0
	and.l	d4,d0
	cmp.l	d1,d0
	bcs.s	.e
	move.l	d1,d0
	bsr	copy
	addq.l	#1,d1
	bra.s	.i
.e:	lea	(rtab).l,a6
	move.l	d3,d0
	bsr	copy
	move.w	#$4EB9,(a5)+
	move.l	#fold,(a5)+
	cmp.w	#4,d4
	bcc.s	.o
	add.w	#16,d4
	bra	.w
.o:	addq.l	#1,d4
	moveq	#15,d0
	and.l	d4,d0
	cmp.w	#9,d0
	bne	.k
	addq.l	#1,d3
	cmp.w	#NREAD+1,d3
	bne	.r
	move.w	#$4E75,(a5)
	nop
	cpusha	bc
	rts
; 80 tests of 24 instructions, each from any of the four tables
chains:	moveq	#79,d4
.t:	move.w	#$4EB9,(a5)+
	move.l	#setup,(a5)+
	moveq	#23,d3
.i:	rnd
	moveq	#3,d0
	and.l	d7,d0
	move.l	(tables,d0.l*4),a6
	move.w	(a6),d1			; the number of items: the first one follows its table
	lsr.w	#1,d1
	subq.w	#1,d1
	move.l	d7,d0
	lsr.l	#8,d0
	and.l	#$FFF,d0
	divu.w	d1,d0
	swap	d0
	ext.l	d0
	addq.l	#1,d0
	bsr	copy
	dbra	d3,.i
	move.w	#$4EB9,(a5)+
	move.l	#fold,(a5)+
	dbra	d4,.t
	move.w	#$4E75,(a5)
	nop
	cpusha	bc
	rts
tables:	dc.l	ptab,rtab,itab,mtab
; item d0 (from 1) of table a6 to a5
copy:	movem.l	d1/a0,-(sp)
	move.w	-2(a6,d0.l*2),d1
	lea	(a6,d1.w),a0
	move.w	(a6,d0.l*2),d0
	sub.w	d1,d0
	lsr.w	#1,d0
	subq.w	#1,d0
.c:	move.w	(a0)+,(a5)+
	dbra	d0,.c
	movem.l	(sp)+,d1/a0
	rts

	ifd	FTRANS
ptab:	dc.w	p1-ptab,p2-ptab,p3-ptab,p4-ptab,p5-ptab,p6-ptab,p7-ptab,p8-ptab,p9-ptab,p10-ptab,p11-ptab,p12-ptab,p13-ptab,p14-ptab,p15-ptab
p1:	produce	17
p2:	produce	18
p3:	produce	19
p4:	produce	20
p5:	produce	21
p6:	produce	22
p7:	produce	1
p8:	produce	2
p9:	produce	4
p10:	produce	8
p11:	produce	9
p12:	produce	12
p13:	produce	13
p14:	produce	15
p15:
	else
ptab:	dc.w	p1-ptab,p2-ptab,p3-ptab,p4-ptab,p5-ptab,p6-ptab,p7-ptab,p8-ptab,p9-ptab,p10-ptab,p11-ptab,p12-ptab,p13-ptab,p14-ptab,p15-ptab,p16-ptab,p17-ptab
p1:	produce	1
p2:	produce	2
p3:	produce	3
p4:	produce	4
p5:	produce	5
p6:	produce	6
p7:	produce	7
p8:	produce	8
p9:	produce	9
p10:	produce	10
p11:	produce	11
p12:	produce	12
p13:	produce	13
p14:	produce	14
p15:	produce	15
p16:	produce	16
p17:
	endc
rtab:	dc.w	r1-rtab,r2-rtab,r3-rtab,r4-rtab,r5-rtab,r6-rtab,r7-rtab,r8-rtab,r9-rtab,r10-rtab,r11-rtab,r12-rtab,r13-rtab,r14-rtab,r15-rtab,r16-rtab,r17-rtab,r18-rtab
r1:	reader	1
r2:	reader	2
r3:	reader	3
r4:	reader	4
r5:	reader	5
r6:	reader	6
r7:	reader	7
r8:	reader	8
r9:	reader	9
r10:	reader	10
r11:	reader	11
r12:	reader	12
r13:	reader	13
r14:	reader	14
r15:	reader	15
r16:	reader	16
r17:	reader	17
r18:
itab:	dc.w	i1-itab,i2-itab,i3-itab,i4-itab,i5-itab,i6-itab,i7-itab,i8-itab,i9-itab
i1:	add.l	d3,d4
i2:	add.l	d4,d3
i3:	lsl.l	#1,d4
i4:	eor.l	d4,d3
i5:	muls.w	d3,d4
i6:	add.l	d3,d4
i7:	addq.l	#1,d3
i8:	add.l	d3,d4
i9:
mtab:	dc.w	m1-mtab,m2-mtab,m3-mtab,m4-mtab,m5-mtab,m6-mtab,m7-mtab,m8-mtab,m9-mtab
m1:	fadd.x	fp4,fp5
m2:	move.l	(a3),d3
m3:	fmul.x	fp3,fp6
m4:	fadd.x	fp5,fp4
m5:	move.l	d4,(a3)
m6:	fmove.d	(a0),fp7
m7:	fsub.x	fp7,fp6
m8:	add.l	d3,d4
m9:
