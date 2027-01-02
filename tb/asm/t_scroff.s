; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080 (S04, EXT_SCREEN; without it there is nothing to test): a picture is switched off, the mode first, so the address of 0 is asked (first pass) while ext_scr is high, and ext_scr falls before its second pass.
; The mode of the next picture must be pushed: it is not the store that was asked.  At every clock of the fall; the clock it is about comes only with +wait=rand +noburst +slowack=6.  Reported: 256 * the case + 1 (not pushed), 2 (a push for nothing).
FAILREG	equ	$F100
DONEREG	equ	$F102
CLOCK	equ	$F2AC
WLO	equ	$F2D0
WHI	equ	$F2D4
OPTS	equ	$F2E8
POKEC	equ	$F2FC
MODE	equ	$00DFF1F4
ADR	equ	$00DFF1EC
CB	equ	$02000000
M	equ	$20000
D	equ	CB+M
FEW	equ	24
LINES	equ	300

need	macro				; condition, test
	b\1.s	.ok\@
	moveq	#\2,d7
	bra	fail
.ok\@:
	endm
idle	macro				; copyback again
	move.l	(CLOCK).l,d1
	add.l	#6000,d1
.i\@:	cmp.l	(CLOCK).l,d1
	bhi.s	.i\@
	endm

	org	0
	dc.l	$3400,start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	move.l	(OPTS).l,d0
	btst	#15,d0
	beq	pass
	btst	#16,d0			; (EXT_MAP: t_map)
	bne	pass
	move.l	#$0200C020,d0
	movec	d0,dtt0
	move.l	#$0000C040,d0
	movec	d0,dtt1
	move.l	#$80008000,d0
	movec	d0,cacr
	cinva	bc
	move.l	#$11110000,d5
	move.l	#D,(WLO).l
	move.l	#D+LINES*64,(WHI).l

	moveq	#0,d3
.s:	idle
	move.w	#$10,(POKEC).l
	tst.w	(POKEC).l
	add.l	#$01010000,d5
	moveq	#FEW,d2
	bsr	fill
	nop
	lea	.chain(pc),a0
	move.l	#80,d0
	sub.l	d3,d0
	add.l	d0,a0
	add.l	d0,a0
	moveq	#0,d1
	move.l	#ADR,a1
	bsr	.go
	nop
	bsr	memok
	need	ne,2			; nothing named: nothing pushed
	move.w	#$0102,(MODE).l		; a picture
	bsr	memok
	beq.s	.ok
	move.l	d3,d6
	moveq	#1,d7
	bra	fail
.ok:	addq.l	#1,d3
	cmp.l	#81,d3
	bne	.s
	bra	pass
.go:	move.w	#0,(POKEC).l		; the mode goes off
	jmp	(a0)
.chain:	rept	80
	add.l	d0,d0
	endr
	move.l	d1,(a1)
	rts
pass:	move.w	#$600D,(DONEREG).l
	bra.s	*

fail:	lsl.w	#8,d6
	or.w	d6,d7
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
unexp:	moveq	#99,d7
	bra.s	fail

fill:	lea	(D).l,a0
	move.l	d5,d0
	move.w	d2,d1
	lsl.w	#4,d1
	subq.w	#1,d1
.f:	move.l	d0,(a0)+
	addq.l	#1,d0
	dbra	d1,.f
	rts
memok:	movem.l	d0/a0,-(sp)		; eq: memory has what fill stored
	lea	(M).l,a0
	move.l	d5,d0
	move.w	d2,d1
	lsl.w	#4,d1
	subq.w	#1,d1
.f:	cmp.l	(a0)+,d0
	bne.s	.x
	addq.l	#1,d0
	dbra	d1,.f
	cmp.l	d0,d0
.x:	movem.l	(sp)+,d0/a0
	rts
