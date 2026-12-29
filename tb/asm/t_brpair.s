; T084: a conditional branch resolved in the clock right behind another one learns too, also when it is predicted wrong.
; Every round first empties the history of taken branches (.w), so the direction table always gives the same counter.  The counter is
; taught one direction with the data cache off (the compares' operands come one by one: the branches are far apart), then the branch goes
; the other way N times with the cache on, when it is resolved a clock behind the one in front.  $F104 prints the clocks of the N rounds;
; the last branch wrong every time costs 15 more a round.
FAILREG	equ	$F100
DONEREG	equ	$F102
PRINT	equ	$F104
CLOCK	equ	$F2AC
BUF	equ	$A000
N	equ	256

	org	0
	dc.l	$B000,start
	rept	254
	dc.l	unexp
	endr
clock	macro
	movec	a2,cacr
	nop
	move.l	(a4),\1
	movec	a3,cacr
	endm
front	macro				; a branch that is in the branch cache, but not taken
	cmp.l	(a0)+,d0
	bne.w	.e\@
.e\@:
	endm
; \1 number, \2 how many branches in front, \3 1: taught not taken, then taken; 0: the other way, \4 most clocks a round
pass	macro
	moveq	#\3,d3			; the last branch is taken in every round if this is 0, in none if 1
	movec	a2,cacr			; the data cache off
	moveq	#0,d0			; the branches in front taken once, to get them into the branch cache
	moveq	#0,d7
	bsr	.r\1
	moveq	#1,d0
	moveq	#7,d7
	bsr	.r\1
	movec	a3,cacr
	eori.l	#1,d3
	moveq	#7,d7			; the operands into the cache; two rounds to learn
	bsr	.r\1
	clock	d5
	move.w	#N-1,d7
	bsr	.r\1
	clock	d6
	sub.l	d5,d6
	move.l	d6,PRINT
	moveq	#\1,d5
	cmp.l	#N*(\4),d6
	bhi	bad
	move.l	d3,d6			; as many taken as there should be
	subq.l	#1,d6
	andi.l	#N,d6
	cmp.l	d6,d4
	bne	bad
	bra	.o\1
	cnop	0,16
.r\1:	moveq	#0,d4
	moveq	#0,d2
	or.l	d3,d2			; (BUF has ones)
	tst.l	d0			; .w's and d7's DBRA end at words 6 and 4 of their 16 bytes, the others at 2, 5, 7: they share no counter
.s\1:	moveq	#9,d6
.w\1:	dbra	d6,.w\1
	bra.w	.b\1
	cnop	0,16
.t\1:	addq.l	#1,d4
	bra.w	.n\1
	cnop	0,16
.b\1:
	rept	6-3*(\2)		; the last branch ends its 16 bytes
	tst.l	d0
	endr
	rept	\2
	front
	endr
	cmp.l	(a0)+,d2
	bne.s	.t\1
.n\1:	lea	(BUF).l,a0
	dbra	d7,.s\1
	rts
.o\1:
	endm

	org	$400
start:	move.l	#$00008000,a2
	move.l	#$80008000,a3
	movec	a3,cacr
	lea	(CLOCK).l,a4
	lea	(BUF).l,a0
	moveq	#1,d0
	moveq	#7,d1
.i:	move.l	d0,(a0)+
	dbra	d1,.i
	lea	(BUF).l,a0
	pass	1,0,1,50
	pass	2,1,1,50
	pass	3,2,1,50
	pass	4,0,0,50
	pass	5,1,0,50
	pass	6,2,0,50
	move.w	#$600D,DONEREG
	bra	*
unexp:	moveq	#99,d5
bad:	move.w	d5,FAILREG
	move.w	#$BAD0,DONEREG
	bra	*
