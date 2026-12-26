; AP68080 (T068): FNOP is one uop when fetch goes on behind it.  Where the branch cache still says that a branch at this
; address is taken, it must turn that back as any branch does.  A taken FBcc is trained, FNOP is written over it, and it runs again,
; from the same places, so that the branch history is the same; then the other way round.
; (A pending exception at FNOP: t_fpexc; FSAVE behind it: t_fpu_null; its clocks: t_overlap.)
FAILREG	equ	$F100
DONEREG	equ	$F102
	org	0
	dc.l	$8000,start
	rept	254
	dc.l	unexp
	endr
	org	$400
start:	move.l	#$00008000,d0		; instruction cache on
	movec	d0,cacr
	fmove.l	#0,fpcr
	moveq	#19,d6
	move.l	#$F28F0006,d5		; fbt.w hit
	move.l	#$F2800000,d4		; fnop
	moveq	#0,d2			; what sub gives with d5
	moveq	#5,d3			; ... with d4
again:	bsr	put
	moveq	#7,d7
.t:	bsr	sub
	cmp.l	d2,d1
	bne	bad
	dbra	d7,.t
	exg	d4,d5
	exg	d2,d3
	dbra	d6,again
	move.w	#$600D,DONEREG
	bra	*
put:	move.l	d5,(x).l
	cpusha	bc
	rts
unexp:	moveq	#99,d6
bad:	addq.w	#1,d6
	move.w	d6,FAILREG
	move.w	#$BAD0,DONEREG
	bra	*
	cnop	0,16
sub:	moveq	#0,d1
	fadd.x	fp0,fp1
x:	fbt.w	hit
	addq.l	#1,d1
	addq.l	#4,d1
hit:	rts
