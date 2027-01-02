; SPDX-License-Identifier: GPL-2.0-or-later
; T087: how long the register lists take, and how long they hold an interrupt off (doc/ISA.md 3.2a).  A measurement, no test: for each row it logs
; the row, the clocks from its first instruction to the end of a NOP behind it, the most clocks from the interrupt's level to the handler's first instruction,
; and the long words that went over the bus.  Row 0 has only NOPs: what an interrupt costs anyway.
W	equ	16
VEC_AE	equ	unexp
VEC_IRQ	equ	h_irq
	include	"t_path.i"
CLK	equ	$F2AC
RAISED	equ	$F2B8
WIN	equ	$F2D0
RDB	equ	$F2D8
WRB	equ	$F2DC
M	equ	$20000			; 512 bytes; not cached at 0, cached at CA
VICT	equ	CA+$24000		; what has the same sets
NN	equ	48			; interrupts after 1 to NN clocks
ROW	set	0
; \1 the instruction, \2 a0, \3: 0 the lines are not in the cache, 1 they are, 2 not, and their places are dirty
row	macro
	moveq	#ROW,d0
	move.l	d0,(LOGREG).l
	lea	(\2).l,a5
	lea	pre\3(pc),a4
	jsr	(a4)
	move.l	#M,(WIN).l
	move.l	#M+512,(WIN+4).l
	clr.l	(RDB).l
	clr.l	(WRB).l
	nop
	move.l	a5,a0
	bra.s	.a\@
	cnop	0,16
.a\@:	move.l	(CLK).l,d6
	\1
	nop
	move.l	(CLK).l,d5
	sub.l	d6,d5
	move.l	d5,(LOGREG).l
	move.l	(RDB).l,d6
	add.l	(WRB).l,d6
	clr.l	(worst).l
	moveq	#1,d4
.b\@:	lea	pre\3(pc),a4
	jsr	(a4)
	move.l	a5,a0
	clr.w	(seen).l
	nop
	move.w	#$2000,sr
	move.w	d4,(IRQIN).l
	\1
.c\@:	tst.w	(seen).l
	beq.s	.c\@
	move.w	#$2700,sr
	addq.w	#1,d4
	cmp.w	#NN+1,d4
	bne.s	.b\@
	move.l	(worst).l,(LOGREG).l
	move.l	d6,(LOGREG).l
ROW	set	ROW+1
	endm

	begin	CB
	lea	(CA+$7000).l,sp
	dc.w	$FE00,$0048		; vand v0,v0,v0: the probe of doc/ISA.md, line F on a core without the 128-bit form
	row	nop,M,1
	row	<vloadm ind+0,v0,32>,CA+M,1
	row	<vloadm ind+0,v0,32>,CA+M,0
	row	<vloadm ind+0,v0,32>,CA+M,2
	row	<vstorem v0,32,ind+0>,CA+M,1
	row	<vstorem v0,32,ind+0>,CA+M,0
	row	<vstorem v0,32,ind+0>,CA+M,2
	row	<vloadm ind+0,v0,32>,M,0
	row	<vstorem v0,32,ind+0>,M,0
	row	<dc.w $FE10,$8F40>,CA+M,1	; DATASTM d8-d23,(a0)
	row	<dc.w $FE10,$8F42>,CA+M,1	; DATALDM (a0),d8-d23
	row	<dc.w $FE10,$0740>,CA+M,1	; DATASTM d0-d7
	row	<movem.l d0-d7/a0-a6,(a0)>,M,0
	row	<movem.l d0-d7/a0-a6,(a0)>,CA+M,1
	bra	pass

; the 8 lines away, or here
pre0:	move.l	a5,a1
	moveq	#31,d0
.p:	cpushl	dc,(a1)
	lea	16(a1),a1
	dbra	d0,.p
	nop
	rts
pre1:	move.l	a5,a1
	moveq	#31,d0
.p:	tst.l	(a1)
	lea	16(a1),a1
	dbra	d0,.p
	nop
	rts
pre2:	bsr.s	pre0
	lea	(VICT).l,a1		; four ways
	moveq	#3,d1
.w:	moveq	#31,d0
.p:	move.l	d0,(a1)
	lea	16(a1),a1
	dbra	d0,.p
	lea	$4000-512(a1),a1
	dbra	d1,.w
	nop
	rts
h_irq:	move.l	(CLK).l,d7
	sub.l	(RAISED).l,d7
	cmp.l	(worst).l,d7
	bls.s	.n
	move.l	d7,(worst).l
.n:	move.w	#0,(IPLREG).l
	move.w	#1,(seen).l
	nop
	rte
	cnop	0,4
worst:	dc.l	0
seen:	dc.w	0
