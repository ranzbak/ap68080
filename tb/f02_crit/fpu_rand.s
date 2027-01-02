; SPDX-License-Identifier: GPL-2.0-or-later
; Critic's random FPU program for tb/f02_crit/fpu.sh (the core before and after the change, every output at every clock).  It judges nothing by itself.
; Each round: three registers with random images of every class, a random FPCR, a random operation (arithmetic, stores, unimplemented ones, every
; format), one or two instructions behind it, FNOP.  The handler stores the FSAVE frame, then often overwrites words of it with random ones, FRESTOREs
; it (also with CU_SAVEPC $FE: the frame's command runs on the frame's operands), sometimes runs an operation of its own before or between, and FSAVEs
; again.  Some of these FSAVEs and FRESTOREs meet an access error in the middle, and an interrupt comes at any clock: both handlers save the FPU,
; use it and restore it.  SEED is the first long word.
DONEREG	equ	$F102
frm	equ	$4000
src	equ	$4200
dst	equ	$4300
STK	equ	$B000
	org	0
	dc.l	STK,start,aerr
	rept	23
	dc.l	trap
	endr
	dc.l	irq2
	rept	229
	dc.l	trap
	endr
	org	$400
start:	move.l	(seed).l,d7
	move.l	#$CACHE,d0
	movec	d0,cacr
	move.w	#ROUNDS,(count).l
	frestore	(nul).l
	move.w	#$2000,sr
round:	lea	(STK).l,a7
	bsr	rnd				; an interrupt somewhere in this round, or in a later one
	and.w	#$7FF,d0
	addq.w	#1,d0
	move.w	d0,($F148).l
	clr.w	(depth).l
	lea	(src).l,a0			; three operands
	moveq	#2,d6
.o:	bsr	opnd
	dbra	d6,.o
	fmove.l	#0,fpcr
	fmovem.x	(src).l,fp0-fp2
	bsr	rnd				; FPCR: each enable one in two, precision, rounding
	and.l	#$FFF0,d0
	btst	#16,d7
	bne.s	.e
	and.l	#$00F0,d0
.e:	fmove.l	d0,fpcr
	bsr	rnd
	and.w	#3,d0
	beq.s	.g
	lea	(src).l,a0
	lea	(dst).l,a1
	bsr	one				; the operation, and up to two behind it
	btst	#20,d7
	beq.s	.g
	bsr	one
	btst	#21,d7
	beq.s	.g
	bsr	one
.g:	fnop
next:	lea	(STK).l,a7
	fmove.l	#0,fpcr
	fmove.l	fpsr,(dst+32).l
	fmove.l	fpiar,(dst+36).l
	fmovem.x	fp0-fp3,(dst+40).l
	fsave	(frm).l
	tst.b	(frm).l
	beq.s	.n
	frestore	(nul).l
.n:	subq.w	#1,(count).l
	bne	round
	tst.w	(nerr).l			; both must have come
	beq.s	.bad
	tst.w	(nirq).l
	beq.s	.bad
	moveq	#0,d0
	cpusha	bc
	movec	d0,cacr
	move.w	#$600D,(DONEREG).l
	bra.s	*
.bad:	move.w	#$0BAD,(DONEREG).l
	bra.s	*

rnd:	move.l	d7,d0				; xorshift
	lsl.l	#8,d0
	lsl.l	#5,d0
	eor.l	d0,d7
	move.l	d7,d0
	clr.w	d0
	swap	d0
	lsr.l	#1,d0
	eor.l	d0,d7
	move.l	d7,d0
	lsl.l	#5,d0
	eor.l	d0,d7
	move.l	d7,d0
	rts
; an extended image at a0+
opnd:	bsr	rnd
	move.l	d0,d1
	and.w	#15,d1
	move.w	exps(pc,d1.w*2),d1
	btst	#8,d0
	beq.s	.a
	swap	d0
	and.w	#63,d0
	add.w	d0,d1
.a:	btst	#9,d7
	beq.s	.p
	bset	#15,d1
.p:	swap	d1
	clr.w	d1
	move.l	d1,(a0)+
	bsr	rnd
	move.l	d0,d2
	and.w	#15,d2
	cmp.w	#3,d2
	bls.s	.z				; short mantissas
	bset	#31,d0
	cmp.w	#5,d2
	bhi.s	.m
	bclr	#31,d0				; unnormal, denormal
.m:	move.l	d0,(a0)+
	bsr	rnd
	cmp.w	#12,d2
	bls.s	.q
	and.l	#$FFFFF800,d0			; fits a double
.q:	move.l	d0,(a0)+
	rts
.z:	and.l	#$C0000000,d0
	move.l	d0,(a0)+
	clr.l	(a0)+
	rts
exps:	dc.w	$3FFF,$3FFF,$4001,$3FF8,$400F,$0000,$0001,$7FFF,$7FFE,$7FFF,$3C01,$3F81,$43FE,$407E,$6000,$1FFF

; one instruction out of the table, 16 bytes each (the instruction, rts)
one:	bsr	rnd
	lsr.l	#8,d0
	and.l	#63,d0
	lsl.l	#4,d0
	jmp	ops(pc,d0.l)
op	macro
	cnop	0,16
	\1
	rts
	endm
	cnop	0,16
ops:	op	<fadd.x fp0,fp1>
	op	<fsub.x fp1,fp0>
	op	<fmul.x fp0,fp1>
	op	<fmul.x fp2,fp2>
	op	<fdiv.x fp1,fp0>
	op	<fdiv.x fp2,fp1>
	op	<fsqrt.x fp0,fp2>
	op	<fcmp.x fp0,fp1>
	op	<ftst.x fp1>
	op	<fabs.x fp1,fp2>
	op	<fneg.x fp2,fp2>
	op	<fmove.x fp0,fp1>
	op	<fsadd.x fp0,fp1>
	op	<fdmul.x fp0,fp1>
	op	<fsdiv.x fp0,fp1>
	op	<fdsqrt.x fp1,fp2>
	op	<fadd.x (a0),fp1>
	op	<fmul.x (a0),fp0>
	op	<fdiv.x (a0),fp0>
	op	<fcmp.x (a0),fp0>
	op	<fadd.d 4(a0),fp1>
	op	<fmul.d 4(a0),fp1>
	op	<fdiv.s (a0),fp1>
	op	<fadd.s (a0),fp1>
	op	<fsub.l 4(a0),fp1>
	op	<fmul.w (a0),fp1>
	op	<fadd.b 5(a0),fp1>
	op	<fmove.p (a0),fp1>
	op	<fadd.p (a0),fp1>
	op	<fsqrt.d 4(a0),fp1>
	op	<fmove.x (a0),fp2>
	op	<fmove.d 4(a0),fp2>
	op	<fmove.x fp0,(a1)>
	op	<fmove.d fp0,(a1)>
	op	<fmove.s fp1,(a1)>
	op	<fmove.l fp1,(a1)>
	op	<fmove.w fp0,(a1)>
	op	<fmove.b fp0,(a1)>
	op	<fmove.p fp0,(a1){#17}>
	op	<fmove.d fp2,(a1)>
	op	<fmove.s fp2,(a1)>
	op	<fmove.l fp2,d3>
	op	<fsin.x fp0,fp1>
	op	<frem.x fp1,fp0>
	op	<fmod.x fp1,fp2>
	op	<fint.x fp0,fp1>
	op	<fintrz.x (a0),fp1>
	op	<fscale.x fp0,fp1>
	op	<fgetexp.x fp0,fp1>
	op	<fetox.x fp1,fp1>
	op	<flogn.x (a0),fp1>
	op	<fatan.d 4(a0),fp1>
	op	<fmovecr.x #0,fp2>
	op	<fmovem.x fp0-fp2,12(a1)>
	op	<fmovem.x (a0),fp1>
	op	<fmove.l fpsr,d3>
	op	<fmove.l #$0F00,fpsr>
	op	nop
	op	<fsgldiv.x fp0,fp1>
	op	<fsglmul.x fp0,fp1>
	op	<fsmove.x fp1,fp1>
	op	<fdadd.x fp1,fp2>
	op	<fscale.w (a0),fp1>
	op	<fst (a1)>
	cnop	0,16

; an access error in the middle of FSAVE or FRESTORE: as a system that switches tasks there
irq2:	addq.w	#1,(nirq).l			; the same at any clock: a task switch on an interrupt
	clr.w	($F110).l
	move.l	d0,-(a7)
	bra.s	swtch
aerr:	addq.w	#1,(nerr).l
	move.l	d0,-(a7)
	clr.l	($F2E0).l
swtch:	fsave	-(a7)
	move.l	(a7),(dst+132).l
	btst	#3,d7
	beq.s	.a
	fmovem.x	fp0,-(a7)
	fmove.l	fpcr,-(a7)
	fmove.l	#0,fpcr
	fmul.x	(one_).l,fp0
	fdiv.x	(one_).l,fp0
	fmove.l	(a7)+,fpcr
	fmovem.x	(a7)+,fp0
.a:	frestore	(a7)+
	move.l	(a7)+,d0
	rte
; one access in three to the frame fails from now on, once
arm:	bsr	rnd
	move.l	d0,d1
	and.l	#$7C,d1
	cmp.w	#100,d1
	bhi.s	.x
	btst	#15,d0
	beq.s	.x
	add.l	#frm,d1
	move.l	d1,($F2E0).l
.x:	rts
; any exception
trap:	addq.w	#1,(depth).l
	cmp.w	#4,(depth).l
	bhi	giveup
	bsr	rnd
	btst	#24,d0
	beq.s	.f
	btst	#25,d0
	beq.s	.f
	fmovem.x	fp0-fp1,(dst+96).l	; this leaves the frame alone
.f:	bsr	arm
	fsave	(frm).l
	clr.l	($F2E0).l
	move.w	(frm).l,(dst+128).l
	bsr	rnd
	move.l	d0,d5
	and.w	#7,d0
	beq	giveup				; the frame is not wanted any more
	cmp.w	#1,d0
	bne.s	.a
	frestore	(frm).l			; as it is, and out again
	fsave	(frm+104).l
	bra	giveup
.a:	tst.b	(frm).l				; no frame: make one
	beq.s	.mk
	cmp.b	#$60,(frm+1).l
	beq.s	.bz
	cmp.b	#$30,(frm+1).l
	beq.s	.un
.mk:	move.l	#$41600000,(frm).l
	lea	(frm+4).l,a2
	moveq	#23,d4
.k:	bsr	rnd
	move.l	d0,(a2)+
	dbra	d4,.k
.bz:	lea	(frm+4).l,a2
	moveq	#24,d3
	bra.s	.c
.un:	lea	(frm+4).l,a2
	moveq	#12,d3
.c:	btst	#8,d5				; some of its words changed
	beq.s	.r
	moveq	#2,d4
.w:	bsr	rnd
	move.l	d0,d1
	swap	d1
	and.l	#31,d1
	cmp.w	d3,d1
	bcc.s	.w1
	move.l	d0,(a2,d1.l*4)
.w1:	dbra	d4,.w
	cmp.w	#24,d3
	bne.s	.r
	lea	(frm+76).l,a0			; operands of the usual kinds
	bsr	opnd
	bsr	opnd
.r:	cmp.w	#24,d3
	bne.s	.i
	clr.b	(frm+8).l
	btst	#9,d5				; CU_SAVEPC $FE and a command that the hardware has
	beq.s	.i
	move.b	#$FE,(frm+8).l
	moveq	#0,d1
	move.w	d5,d1
	rol.w	#4,d1
	and.w	#15,d1
	move.w	cmds(pc,d1.w*2),(frm+64).l
	bsr	rnd				; the tags' bit 28: extended exponent
	and.l	#$F3FFFFFF,(frm+60).l
.i:	btst	#10,d5
	beq.s	.v
	fsqrt.x	fp2,fp2				; an operation before FRESTORE
.v:	bsr	arm
	frestore	(frm).l
	clr.l	($F2E0).l
	btst	#14,d5
	beq.s	.v2
	bsr	arm				; again, over the frame that is in the FPU or while its command runs
	frestore	(frm).l
	clr.l	($F2E0).l
.v2:	btst	#11,d5
	beq.s	.s
	fmovem.x	fp0-fp2,(dst+96).l
.s:	btst	#12,d5
	beq.s	.t
	fsave	(frm).l				; what became of it
	bra.s	giveup
.t:	btst	#13,d5
	beq.s	giveup
	bsr	one
	fnop					; (may come back here)
	fsave	(frm).l
giveup:	frestore	(nul).l
	bra	next
cmds:	dc.w	$0022,$0523,$0420,$0004,$0128,$00A3,$0522,$0060,$0467,$0041,$0538,$003A,$0418,$001A,$04A0,$0000
	cnop	0,4
nul:	dc.l	0
one_:	dc.l	$3FFF0000,$C0000000,0
count:	dc.w	0
nerr:	dc.w	0
nirq:	dc.w	0
depth:	dc.w	0
seed:	dc.l	SEED
