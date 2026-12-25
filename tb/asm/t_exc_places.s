; AP68080 (T017): exceptions in bad places.  Every kind of exception behind every kind of instruction that makes the pipeline
; work: a unit that takes long, a store, address updates, wrongly predicted branches with an exception on the wrong path,
; another exception.  In six modes: supervisor and user, without trace, with T1, with T0.
; Every handler adds the frame, the registers and its own number to a checksum; the reference model's is the expected one, and
; tb/run_lock.sh t_exc_places compares every step.
;   1  the checksum differs (printed)      99  too many exceptions

FAILREG	equ	$F100
DONEREG	equ	$F102
LOGREG	equ	$F104

mode	equ	$9000		; the SR of this round
resume	equ	$9004		; the next case
sum	equ	$9008
count	equ	$900C
usp0	equ	$9C00
buf	equ	$A000
vtab	equ	$B000

	org	0
	dc.l	$9800,start
	dc.l	odd2
v	set	3
	rept	253
	dc.l	stubs+4*(v)
v	set	v+1
	endr

	org	$400
start:	moveq	#0,d0
	movec	d0,cacr
	cinva	bc
	clr.l	(sum).l
	clr.l	(count).l
	lea	(0).w,a0		; the vectors elsewhere; a fetch at 0 finds an odd address
	lea	(vtab).l,a1
	movec	a1,vbr
	move.w	#255,d0
.v:	move.l	(a0),(a1)+
	move.l	#1,(a0)+
	dbra	d0,.v
	moveq	#5,d7
rounds:	lea	modes(pc),a0
	move.w	(a0,d7.w*2),(mode).l
	move.l	d7,-(sp)
	bsr	cases
	move.l	#$80008000,d0		; both caches for the other rounds
	movec	d0,cacr
	move.l	(sp)+,d7
	dbra	d7,rounds
	moveq	#0,d0
	movec	d0,cacr
	move.l	(sum).l,d0
	move.l	d0,(LOGREG).l
	cmp.l	#EXPECTED,d0
	beq.s	.ok
	move.w	#1,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*
.ok:	move.w	#$600D,(DONEREG).l
	bra	*
modes:	dc.w	$2000,$A000,$6000,$0000,$8000,$4000

;---------------------------------------------------------------- what comes in front
p0	macro
	endm
p1	macro
	move.l	#1000,d2
	divu.l	#7,d2
	endm
p2	macro
	muls.l	d3,d2
	add.l	d2,d4
	endm
p3	macro
	fmove.l	d3,fp0
	fdiv.x	fp1,fp0
	endm
p4	macro
	move.l	d3,-(a1)
	move.w	(a1)+,d5
	endm
p5	macro
	movem.l	d2-d5,-(a1)
	addq.l	#4,a1
	endm
p6	macro				; a branch that is taken every second time, an exception behind it
	addq.l	#1,(a3)
	btst	#0,3(a3)
	beq.s	.w\@
	bra.s	.x\@
.w\@:	btst	#0,3(a3)
	beq.s	.x\@
	trap	#5
.x\@:
	endm
p7	macro				; the same with (An)+ on the wrong path
	addq.l	#1,(a3)
	move.l	(a3),d5
	lsr.l	#1,d5
	bcc.s	.y\@
	add.l	(a1)+,d4
	subq.l	#4,a1
.y\@:
	endm
p8	macro
	move.w	#$1F,ccr
	bsr.s	.s\@
	bra.s	.t\@
.s\@:	rts
.t\@:
	endm
p9	macro				; another exception, then at once
	moveq	#0,d5
	trap	#6
	endm
pa	macro
	bfins	d3,(a1){7:30}
	endm
pb	macro
	move.l	(a1),d5
	cas.l	d5,d3,(a1)
	endm

;---------------------------------------------------------------- the exceptions
e0	macro
	trap	#1
	endm
e1	macro
	or.b	#2,ccr
	trapv
	endm
e2	macro
	moveq	#50,d0
	chk.w	(a0)+,d0
	endm
e3	macro
	moveq	#-1,d0
	chk.l	-(a0),d0
	endm
e4	macro
	lea	8(a0),a0
	divu.w	(a0)+,d2		; zero
	endm
e5	macro
	moveq	#0,d5
	divsl.l	d5,d3:d2
	endm
e6	macro
	dc.w	$4AFC
	endm
e7	macro
	dc.w	$A5A5
	endm
e8	macro
	dc.w	$F0FF
	endm
e9	macro
	move.l	(a0)+,d2
	move.w	d2,sr			; user: privilege violation; else a new SR
	endm
e10	macro
	cmp.l	d0,d0
	trapeq.w #$1234
	endm
e11	macro
	lea	(jt+1)(pc),a2
	jmp	(a2)
	endm
e12	macro
	lea	(jt-3)(pc),a2
	jmp	4(a2)
	endm
e13	macro
	lea	(jt-3)(pc),a2
	jsr	4(a2)
	endm
e14	macro
	pea	(jt+1)(pc)
	rts
	endm
e15	macro
	dc.w	$6000,$0005		; bra.w
	endm
e16	macro
	dc.w	$6100,$0007		; bsr.w
	endm
e17	macro
	pea	(jt+1)(pc)
	move.w	#$15,-(sp)
	rtr
	endm
e18	macro				; supervisor: a frame of an unknown format
	move.w	#$5000,-(sp)
	pea	(jt)(pc)
	move.w	#$2000,-(sp)
	rte
	endm
e19	macro				; supervisor: a throwaway frame, then an odd address
	move.w	#$0000,-(sp)
	pea	(jt+1)(pc)
	move.w	#$2004,-(sp)
	move.w	#$1000,-(sp)
	pea	(jt)(pc)
	move.w	#$2700,-(sp)
	rte
	endm
e20	macro				; a branch on the way out of the case, traced if anything is
	bra.s	.b\@
	nop
.b\@:	trap	#3
	endm
e21	macro
	movem.l	d0-d3,-(sp)
	moveq	#3,d0
.l\@:	dbra	d0,.l\@
	unlk	a5
	endm

e22	macro
	moveq	#2,d0
	lea	(jt-1)(pc),a2
	jmp	0(a2,d0.w)
	endm
e23	macro				; supervisor: a throwaway frame, then a good one
	clr.w	-(sp)
	pea	(jt)(pc)
	move.w	(mode).l,-(sp)
	move.w	#$1000,-(sp)
	pea	(jt)(pc)
	move.w	#$2700,-(sp)
	rte
	endm
e24	macro
	moveq	#77,d3
	chk2.w	4(a0),d3		; 0 to 20
	endm

CASE	macro
	lea	.n\@(pc),a6
	move.l	a6,(resume).l
	clr.w	-(sp)
	pea	.g\@(pc)
	move.w	(mode).l,-(sp)
	lea	(buf).l,a0
	lea	(buf+$200).l,a1
	lea	(buf+$300).l,a3
	lea	(usp0).l,a5
	move.l	a5,usp
	lea	(usp0-64).l,a5
	rte
.g\@:	\1
	\2
	trap	#2
.n\@:
	endm

BEHIND	macro
	CASE	p0,\1
	CASE	p1,\1
	CASE	p2,\1
	CASE	p3,\1
	CASE	p4,\1
	CASE	p5,\1
	CASE	p6,\1
	CASE	p7,\1
	CASE	p8,\1
	CASE	p9,\1
	CASE	pa,\1
	CASE	pb,\1
	endm

	cnop	0,16
	dc.w	$4E71,$4E71,$4E71,$4E71
jt:	trap	#4
	trap	#4
	trap	#4
	trap	#4

cases:	lea	(buf).l,a0
	move.l	#$00030002,(a0)+
	move.l	#$00000014,(a0)+
	clr.l	(a0)+
	clr.l	(a0)+
	clr.l	(buf+$300).l
	move.l	#usp0,a0
	move.l	a0,usp
	move.l	#$12345678,d2
	moveq	#77,d3
	moveq	#0,d4
	moveq	#0,d5
	fmove.l	#3,fp1
	BEHIND	e0
	BEHIND	e1
	BEHIND	e2
	BEHIND	e3
	BEHIND	e4
	BEHIND	e5
	BEHIND	e6
	BEHIND	e7
	BEHIND	e8
	BEHIND	e9
	BEHIND	e10
	BEHIND	e11
	BEHIND	e12
	BEHIND	e13
	BEHIND	e14
	BEHIND	e15
	BEHIND	e16
	BEHIND	e17
	BEHIND	e18
	BEHIND	e19
	BEHIND	e20
	BEHIND	e21
	BEHIND	e22
	BEHIND	e23
	BEHIND	e24
	rts

;---------------------------------------------------------------- handlers: bsr stubs, their return address is the vector's
stubs	equ	*-12			; (vector 3 first)
	rept	253
	bsr.w	handler
	endr
odd2:	pea	(stubs+8+4).l
	; the stack: return address (the stub's), then the frame
handler:
	movem.l	d0-d5/a0-a1,-(sp)
	move.l	32(sp),d1		; the vector
	sub.l	#stubs+4,d1
	move.l	(sum).l,d0
	rol.l	#1,d0
	add.l	d1,d0
	rol.l	#1,d0
	move.w	36(sp),d1		; SR
	add.l	d1,d0
	rol.l	#1,d0
	add.l	38(sp),d0		; PC
	rol.l	#1,d0
	move.w	42(sp),d1		; format
	add.l	d1,d0
	rol.l	#1,d0
	btst	#13,d1
	beq.s	.nf
	add.l	44(sp),d0
.nf:	lea	(sp),a0
	moveq	#7,d1
.r:	add.l	(a0)+,d0
	rol.l	#1,d0
	dbra	d1,.r
	move.l	usp,a1
	add.l	a1,d0
	rol.l	#1,d0
	add.l	sp,d0
	move.l	d0,(sum).l
	addq.l	#1,(count).l
	cmp.l	#20000,(count).l
	bhi.s	toomany
	move.l	32(sp),d1
	sub.l	#stubs+4,d1
	cmp.w	#9*4,d1			; a trace goes on, TRAP #6 too
	beq.s	back
	cmp.w	#38*4,d1
	beq.s	back
	lea	($9800-4).l,sp		; the case is over (its subroutine's return address stays: cases runs on this stack)
	move.w	#$2000,sr
	subq.l	#4,sp
	move.l	(resume).l,-(sp)
	rts
back:	movem.l	(sp)+,d0-d5/a0-a1
	addq.l	#4,sp
	rte
toomany:
	move.w	#99,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*

EXPECTED equ	$15ABCC3C	; the reference model's, with X080 = 0 and 1
