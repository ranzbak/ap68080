; SPDX-License-Identifier: GPL-2.0-only
; T087: a store of W bytes into the unit's registers with the map of blocks (EXT_MAP; without it nothing is tested): at $DFF24C to $25C, every 4 bytes, the same blocks
; are written back as with W/4 MOVE.L.  Random names, two rounds.  The blocks and the two places in each are t_map.s's.  (With EXT_IDLE=12, the bench's default; with the image's 17 it is ten times as long.)
; (FMOVE.D with a start in it: everything, its value is not known when the core asks for it.)
; Failure: 1 other blocks	2 the registers do not have the bytes	3 the starts are not one	4 no turn had a few blocks only	5 stores behind it stay
; Logged: what is wrong, what MOVE.L gave, address, instruction.
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
CLOCK	equ	$F2AC
WLO	equ	$F2D0
WHI	equ	$F2D4
WWR	equ	$F2DC
UNIT	equ	$00DFF200
CBM	equ	$11000000
P1	equ	$2040
P2	equ	$C7F8
	ifeq	W-8
KINDS	equ	3
	else
KINDS	equ	2
	endc

	begin	CB
	move.l	(OPTS).l,d0
	btst	#16,d0
	beq	pass
	setcr	$100FC020,dtt0
	move.l	#$11110000,(val).l
	moveq	#1,d6			; rounds
.r:	moveq	#KINDS-1,d5
.k:	lea	(UNIT+$4C).l,a3
.a:	bsr	regset			; d2 to d7 of this turn: names and the start
	moveq	#0,d4
	bsr	turn			; MOVE.L
	move.l	d0,d3
	moveq	#1,d4
	bsr	turn
	moveq	#1,d7
	cmp.w	#2,d5
	bne.s	.eq
	move.l	(after).l,d2		; FMOVE.D: these blocks, or more
	not.l	d1
	and.l	d1,d2
	bne	bad
	move.l	d0,d2
	not.l	d2
	and.l	d3,d2
	bne	bad
	bra.s	.ok
.eq:	cmp.l	d3,d0
	bne	bad
	cmp.l	(after).l,d1
	bne	bad
.ok:
	moveq	#2,d7
	lea	(TAB).l,a0
	move.l	a3,d0
	and.l	#$FFFF,d0
	move.l	d0,a1
	moveq	#W/4-1,d1
.s:	move.l	(a0)+,d0
	cmp.l	(a1)+,d0
	bne	bad
	dbra	d1,.s
	tst.l	d3
	beq.s	.n
	cmp.l	#$FFFEFFFE,d3
	beq.s	.n
	addq.l	#1,(few).l
.n:	addq.l	#4,a3
	cmp.l	#UNIT+$60,a3
	bne	.a
	dbra	d5,.k
	dbra	d6,.r
	moveq	#4,d7
	move.l	(few).l,d0
	beq	bad
	bra	pass
bad:	move.l	d0,(LOGREG).l
	move.l	d3,(LOGREG).l
	move.l	a3,(LOGREG).l
	move.l	d5,(LOGREG).l
	bra	fail

; what the store writes: TAB, as the registers at a3 want it
regset:	lea	(TAB).l,a0
	move.l	a3,d1
	and.w	#$FF,d1
	moveq	#3,d2
.l:	move.l	(seed).l,d0
	mulu.l	#$2C9277B5,d0
	add.l	#$AC564B05,d0
	move.l	d0,(seed).l
	swap	d0
	cmp.w	#$5C,d1
	beq.s	.st
	bhi.s	.sz
	and.l	#$000F0000,d0		; a name
	or.l	#$11000000,d0
	bra.s	.p
.st:	and.l	#$F,d0			; (a word that means nothing, and the start)
	or.l	#$11010001,d0
	bra.s	.p
.sz:	moveq	#0,d0
	cmp.w	#$60,d1
	bne.s	.p
	move.l	#$00080000,d0		; the size
.p:	move.l	d0,(a0)+
	addq.w	#4,d1
	dbra	d2,.l
	rts

; one turn, d4 1: the instruction d5, 0: MOVE.L; result d0: blocks in memory, d1: the same for stores behind it
turn:	bsr	idle
	clr.l	(UNIT+$4C).l
	move.l	#$11010000,(UNIT+$50).l
	move.l	#$11050000,(UNIT+$54).l
	move.l	#$11080000,(UNIT+$58).l
	move.l	#$00080000,(UNIT+$60).l
	move.l	#0,(UNIT+$64).l
	bsr	stain
	move.l	#UNIT+$5C,(WLO).l
	move.l	#UNIT+$60,(WHI).l
	lea	(TAB).l,a0
	move.l	a3,a1
	loadq	8,ind+0
	ifeq	W-8
	fmove.d	(a0),fp1
	endc
	nop
	clr.l	(WWR).l
	nop
	tst.w	d4
	bne.s	.wide
	rept	W/4
	move.l	(a0)+,(a1)+
	endr
	bra.s	.go
	cnop	0,4
.wide:	tst.w	d5
	beq	.k0
	cmp.w	#1,d5
	beq.w	.k1
	ifeq	W-8
	fmove.d	fp1,(a1)
	bra.s	.go
.k1:	lea	W(a1),a1
	storeq	8,dec+1
	else
.k1:	lea	W(a1),a1
	storeq	8,dec+1
	endc
	bra.s	.go
.k0:	storeq	8,ind+1
.go:	move.l	a3,d0
	add.l	#W-1,d0
	cmp.l	#UNIT+$5F,d0		; the start was in it?
	bcc.s	.had
	move.w	#8,(UNIT+$5E).l
.had:	nop
	moveq	#3,d7
	cmp.l	#1,(WWR).l
	bne	bad
	bsr	which
	move.l	d0,-(sp)
	bsr	stain
	bsr	which
	move.l	d0,d1
	move.l	(sp)+,d0
	tst.w	d4
	bne.s	.x
	move.l	d1,(after).l
.x:	rts

; until nothing is marked
idle:	move.l	(CLOCK).l,d1
	add.l	#22000,d1
.i:	cmp.l	(CLOCK).l,d1
	bhi.s	.i
	bsr	stain
	bsr	which
	tst.l	d0
	bne.s	idle
	rts
stain:	move.l	(val).l,d0
	add.l	#$01010000,d0
	move.l	d0,(val).l
	lea	(CBM+$10000).l,a0
	moveq	#14,d1
.f:	move.l	d0,(P1,a0)
	move.l	d0,d2
	not.l	d2
	move.l	d2,(P2,a0.l)
	addq.l	#1,d0
	add.l	#$10080,a0
	dbra	d1,.f
	nop
	rts
which:	lea	($10000).l,a0
	moveq	#0,d0
	moveq	#1,d1
	move.l	(val).l,d2
.f:	cmp.l	(P1,a0),d2
	bne.s	.a
	bset	d1,d0
.a:	not.l	d2
	swap	d0
	cmp.l	(P2,a0.l),d2
	bne.s	.b
	bset	d1,d0
.b:	swap	d0
	not.l	d2
	addq.l	#1,d2
	add.l	#$10080,a0
	addq.w	#1,d1
	cmp.w	#16,d1
	bne.s	.f
	rts
	cnop	0,16
TAB:	dcb.l	4,0
val:	dc.l	0
after:	dc.l	0
few:	dc.l	0
