; SPDX-License-Identifier: GPL-2.0-or-later
; doc/ISA.md C10: MOVEC Rc,Rn in user mode.  68040: privilege violation.  68080: it runs, for the registers this core has.
; MOVEC Rn,Rc stays privileged, and in user mode so do the registers that do not exist (4.2: the privilege comes first).
	include	"asm/conf.i"
VT	equ	$D000			; the vector table
MSTK	equ	$AC00
; second word, the value the register has: a 68040's
cr	macro
	moveq	#-1,d1
	run	$2700,<dc.w $4E7A,$1000+\1>,RAN,6,$2700,RAN,6,$2700
	want	regs+4,\2,\2
	moveq	#-1,d1
	run	$0015,<dc.w $4E7A,$1000+\1>,$20,0,$15,RAN,6,$15
	want	regs+4,-1,\2
	suba.l	a2,a2
	run	$001F,<dc.w $4E7A,$A000+\1>,$20,0,$1F,RAN,6,$1F
	want	regs+10*4,0,\2
	run	$0015,<dc.w $4E7B,$1000+\1>,$20,0,$15,$20,0,$15
	endm
; one of the 68080's: an accumulator, which a read clears
accld	macro
	tst.w	(x80).l
	beq.s	.n\@
	move.l	#\2,d0
	dc.w	$4E7B,\1
.n\@:	moveq	#-1,d1
	endm
cr80	macro
	accld	\1,\2
	run	$2700,<dc.w $4E7A,$1000+\1>,$10,0,$2700,RAN,6,$2700
	want	regs+4,-1,\2
	accld	\1,\2
	run	$0015,<dc.w $4E7A,$1000+\1>,$20,0,$15,RAN,6,$15
	want	regs+4,-1,\2
	run	$0015,<dc.w $4E7B,$1000+\1>,$20,0,$15,$20,0,$15
	endm
; one that neither has
none	macro
	run	$2700,<dc.w $4E7A,$1000+\1>,$10,0,$2700,$10,0,$2700
	run	$2700,<dc.w $4E7B,$1000+\1>,$10,0,$2700,$10,0,$2700
	run	$0015,<dc.w $4E7A,$1000+\1>,$20,0,$15,$20,0,$15
	run	$0015,<dc.w $4E7B,$1000+\1>,$20,0,$15,$20,0,$15
	endm
start:
	lea	(VT).l,a0		; no register with a value that another one has, or that it has after reset
	move.w	#255,d0
.v:	move.l	#exc,(a0)+
	dbf	d0,.v
	lea	(VT).l,a0
	movec	a0,vbr
	move.l	#MSTK,a0
	movec	a0,msp
	moveq	#5,d0
	movec	d0,sfc
	moveq	#6,d0
	movec	d0,dfc
	move.l	#$80000000,d0		; (the instruction cache stays off, as this program leaves room for no flush)
	movec	d0,cacr
	move.l	#$12340364,d0		; the TTs without their E bit
	movec	d0,itt0
	move.l	#$23450144,d0
	movec	d0,itt1
	move.l	#$34560260,d0
	movec	d0,dtt0
	move.l	#$45670304,d0
	movec	d0,dtt1
	cr	$000,5
	cr	$001,6
	cr	$002,$80000000
	cr	$003,0
	cr	$004,$12340364
	cr	$005,$23450144
	cr	$006,$34560260
	cr	$007,$45670304
	cr	$800,USTK
	cr	$801,VT
	cr	$803,MSTK
	cr	$804,SSTK
	cr	$805,0
	cr	$806,0
	cr	$807,0
	cr80	$81C,$1234ABCD
	cr80	$81D,$FEDC5678
	none	$008
	none	$009
	none	$802
	none	$808			; PCR: C11
	none	$809
	none	$81B
	none	$81E
	none	$C00
	none	$FFF
	bra	pass
