; SPDX-License-Identifier: GPL-2.0-or-later
; PCR (MOVEC $808, doc/ISA.md C11) in the three settings of PCR_MODE, which the bench gives in bits 5 and 6 of $F2E8:
; 0 never there, 1 there after the key, 2 always there.  Without X080 (bit 3) never.
; In the frame of t_conf_c*.s the two expectations of a check are here: PCR hidden, as on a 68040; PCR there.
; Failure: the check's number, from 1; behind the pin reset from 1001.
	include	"asm/conf.i"
KEY	equ	$04400101
HALTCNT	equ	$F15A			; resets so far
TRESET	equ	$F168			; reset the core this many clocks later
; is PCR there from now on?  \1 = 0: before the key or after a reset, 1: after the key
state	macro
	move.w	#\1,d0
	bsr	setst
	endm
; reads: supervisor and user mode, with trace, An
; \1 the value
reads	macro
	moveq	#-1,d1
	run	$2700,<dc.w $4E7A,$1808>,$10,0,$2700,RAN,6,$2700
	want	regs+4,-1,\1
	moveq	#-1,d1
	run	$0015,<dc.w $4E7A,$1808>,$20,0,$15,RAN,6,$15
	want	regs+4,-1,\1
	moveq	#-1,d1
	run	$A71F,<dc.w $4E7A,$1808>,$10,0,$A71F,$2024,4,$A71F
	want	regs+4,-1,\1
	suba.l	a2,a2
	run	$001F,<dc.w $4E7A,$A808>,$20,0,$1F,RAN,6,$1F
	want	regs+10*4,0,\1
	endm
start:
	cinva	bc
	move.l	#$80008000,d0
	movec	d0,cacr
	tst.w	(HALTCNT).l
	bne	second
; hidden (there: PCR_MODE 2)
	state	0
	reads	KEY
	move.l	#KEY,d3			; the key in user mode: never
	run	$0000,<dc.w $4E7B,$3808>,$20,0,0,$20,0,0
	reads	KEY
	move.l	d3,(sp)			; a write that is not reached
	moveq	#0,d0
	beq.s	.over
	dc.w	$4E7B,$3808
.over:	reads	KEY
	moveq	#31,d5			; the key with one wrong bit, each; then 0, -1 and what a program for a 68080 may write
.bit:	move.l	#KEY,d3
	bchg	d5,d3
	run	$2700,<dc.w $4E7B,$3808>,$10,0,$2700,RAN,6,$2700
	dbf	d5,.bit
	moveq	#0,d3
	run	$2700,<dc.w $4E7B,$3808>,$10,0,$2700,RAN,6,$2700
	reads	$04400100
	moveq	#3,d3
	run	$A700,<dc.w $4E7B,$3808>,$10,0,$A700,$2024,4,$A700
	moveq	#-1,d3
	run	$2700,<dc.w $4E7B,$3808>,$10,0,$2700,RAN,6,$2700
	reads	KEY
; the key, and a read right behind it
	state	1
	move.l	#KEY,a3
	run	$2700,<dc.w $4E7B,$B808,$4E7A,$1808>,$10,0,$2700,RAN,10,$2700
	reads	KEY
; only ESS can change
	move.l	#$FFFFFFFE,d3
	run	$2700,<dc.w $4E7B,$3808>,$10,0,$2700,RAN,6,$2700
	reads	$04400100
	moveq	#1,d3
	run	$2700,<dc.w $4E7B,$3808>,$10,0,$2700,RAN,6,$2700
	reads	KEY
	run	$0000,<dc.w $4E7B,$3808>,$20,0,0,$20,0,0
; the RESET instruction hides it: a reboot by software is one, and a jump into the ROM.  It resets no register
	moveq	#0,d3
	run	$2700,<dc.w $4E7B,$3808>,$10,0,$2700,RAN,6,$2700
	reset
	state	0
	reads	$04400100
	state	1
	move.l	#KEY,d3
	run	$2700,<dc.w $4E7B,$3808>,$10,0,$2700,RAN,6,$2700
	reads	KEY
	moveq	#0,d3
	run	$2700,<dc.w $4E7B,$3808>,$10,0,$2700,RAN,6,$2700
; and the pin does
	move.w	#40,(TRESET).l
	bra	*
second:	move.w	#1000,(num).l
	state	0
	reads	KEY
	bra	pass

; (x80).l = PCR is there: the mode is 2, or it is 1 and d0 is 1
setst:	moveq	#0,d1
	move.b	($F2EB).l,d2
	btst	#3,d2
	beq.s	.set
	lsr.b	#5,d2
	and.w	#3,d2
	add.w	d0,d2
	cmp.w	#2,d2
	blt.s	.set
	moveq	#1,d1
.set:	move.w	d1,(x80).l
	rts
