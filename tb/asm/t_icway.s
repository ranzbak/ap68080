; SPDX-License-Identifier: GPL-2.0-or-later
; The instruction cache uses all four ways of every set (doc/MEMORY.md section 2): straight code of up to 30 KB is not read again in its second round.
; For every step and span: code is written into memory that was never fetched, one line of 64 bytes at every step (64: every set, 128: every other one, and a
; branch at the end of a line's first 16 bytes), and called twice.  The bench counts the beats of code read there ($F2CC); printed: $0SSSPPPP, step and span / 16, then the
; beats of round 1 and of round 2.  Each line adds its own address to d0 and one for each word behind it to d1: a line filled into or read from the wrong way shows.
; This program itself lies in sets that code of 30 KB and the line behind it leave alone (98 to 127).
;   1	the second round reads the bus
;   2	... or the first does not read every line
;   3	the sums are wrong: not each instruction ran once
FAILREG	equ	$F100
DONEREG	equ	$F102
LOG	equ	$F104
WLO	equ	$F2D0
WHI	equ	$F2D4
CRD	equ	$F2CC
CODE	equ	$20000			; the first 32 KB of every 64: the bench sees its registers at $F000 of each

failt	macro
	move.w	#\1,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
	endm

	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$1880
start:	move.l	#$0000C040,d0		; data is not cached
	movec	d0,dtt1
	move.l	#$00008000,d0
	movec	d0,cacr
	lea	(CODE).l,a5
	moveq	#64,d2			; the step
.step:	lea	spans(pc),a4
.span:	move.w	(a4)+,d3		; bytes / 16
	beq	.next
	bsr	gen
	move.l	a5,(WLO).l
	move.l	d3,d0
	lsl.l	#4,d0
	add.l	a5,d0
	move.l	d0,(WHI).l		; (fetch may run on into the line behind the span)
	bsr.s	round
	move.l	d7,d4
	bsr.s	round
	move.l	d2,d0
	swap	d0
	move.w	d3,d0
	move.l	d0,(LOG).l
	move.l	d4,(LOG).l
	move.l	d7,(LOG).l
	ifnd	MEASURE
	tst.l	d7
	beq.s	.ok1
	failt	1
	endc
.ok1:	move.l	d3,d0			; lines * 16 beats = bytes / 4 * 64 / step
	lsl.l	#8,d0
	divu.w	d2,d0
	ext.l	d0
	cmp.l	d0,d4
	bcc.s	.ok2
	failt	2
.ok2:	add.l	#$10000,a5
	bra	.span
.next:	add.l	d2,d2
	cmp.w	#256,d2
	bne	.step
	move.w	#$600D,(DONEREG).l
	stop	#$2700

; d7: beats read
round:	clr.l	(CRD).l
	moveq	#0,d0
	moveq	#0,d1
	jsr	(a5)
	cmp.l	d5,d0
	bne.s	.bad
	cmp.l	d6,d1
	bne.s	.bad
	nop
	move.l	(CRD).l,d7
	rts
.bad:	failt	3

; a5: the code, d2: step, d3: span / 16; d5, d6: what it leaves in d0 and d1
gen:	moveq	#0,d5
	moveq	#0,d6
	ext.l	d3
	move.l	d3,d1
	lsl.l	#4,d1
	add.l	a5,d1			; the end
	move.l	a5,a0
.l:	move.l	a0,a1
	move.w	#$0680,(a1)+		; addi.l #<address>,d0
	move.l	a0,(a1)+
	add.l	a0,d5
	moveq	#29-1,d0
.w:	move.w	#$5281,(a1)+		; addq.l #1,d1
	dbra	d0,.w
	cmp.w	#64,d2
	beq.s	.st
	move.l	#$60000072,(12,a0)	; bra.w to the next line but one
	addq.l	#3,d6
	bra.s	.n
.st:	add.l	#29,d6
.n:	move.l	a0,a2
	add.l	d2,a0
	cmp.l	d1,a0
	bcs.s	.l
	cmp.w	#64,d2			; the last line ends with rts
	beq.s	.r
	move.w	#$4E75,(12,a2)
	rts
.r:	move.w	#$4E75,(62,a2)
	subq.l	#1,d6
	rts

spans:	dc.w	4*64,8*64,12*64,16*64,24*64,30*64,0

unexp:	move.w	#$99,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
	ifgt	*-$2000
	fail	too long
	endc
