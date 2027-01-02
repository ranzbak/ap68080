; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: chip RAM up to $7FFFFF (chip8m, $F180 bit 1; doc/MEMORY.md section 1).  The bench's memory of 1 MB is mirrored (bit 2): the addresses count.
; assembled with vasmm68k_mot -Fbin -m68040 -no-opt
;   1     off: a loop at $240000 is fetched again in every round, and it runs
;   10+   on: a loop there is fetched once: in each 2 MB, and in the last lines before a border
;   20+   the CPU writes over it: the new code runs
;   30+   the chipset writes over it, with its snoop: the new code runs
;   40+   data there is never in the data cache
;   50    on: $800000 is no chip RAM: fetched again in every round
FAILREG	equ	$F100
DONEREG	equ	$F102
MAP	equ	$F180
BEATS	equ	$F2CC		; beats of code read in the window
WIN	equ	$F2D0
ROUNDS	equ	50

	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	move.w	#5,(MAP).l
	bsr	caches
	move.w	#1,(num).l
	lea	($240000).l,a0
	bsr	put
	bsr	round
	cmp.l	#ROUNDS,d0		; more than one long word a round
	bls	fail
	move.w	#7,(MAP).l
	bsr	caches
	lea	(places).l,a2
	moveq	#0,d7
.p:	move.l	(a2)+,d0
	beq	.end
	move.l	d0,a0
	move.w	d7,d0
	add.w	#10,d0
	move.w	d0,(num).l
	bsr	put
	bsr	round
	cmp.l	#64,d0			; its line, the next ones that fetch asks for; not 50 rounds
	bhi	fail
	add.w	#10,(num).l
	move.w	#$7205,(a0)		; moveq #5,d1: written by the CPU
	jsr	(a0)
	cmp.l	#5*ROUNDS,d2
	bne	fail
	add.w	#10,(num).l
	move.w	#2,($F2FC).l		; written by the chipset
	move.l	#$72067400,($F2F4).l	; moveq #6,d1; moveq #0,d2
	move.l	a0,($F2F0).l
	nop
	tst.l	(MAP).l
	tst.l	(MAP).l
	tst.l	(MAP).l
	jsr	(a0)
	cmp.l	#6*ROUNDS,d2
	bne	fail
	add.w	#10,(num).l
	clr.w	($F2FC).l		; data: memory changes without a word to the core
	move.l	$20(a0),d1
	move.l	d1,d3
	not.l	d3
	move.l	d3,($F2F4).l
	lea	$20(a0),a1
	move.l	a1,($F2F0).l
	nop
	tst.l	(MAP).l
	tst.l	(MAP).l
	tst.l	(MAP).l
	cmp.l	$20(a0),d3
	bne	fail
	move.l	d1,$20(a0)
	addq.w	#1,d7
	bra	.p
.end:	move.w	#50,(num).l
	lea	($840000).l,a0
	bsr	put
	bsr	round
	cmp.l	#ROUNDS,d0
	bls	fail
	move.w	#$600D,(DONEREG).l
	bra.s	*

fail:	move.w	(num).l,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
unexp:	move.w	#99,(num).l
	bra.s	fail

caches:	nop
	cinva	bc
	move.l	#$80008000,d0
	movec	d0,cacr
	rts
put:	lea	(code).l,a1		; to a0; the window is its 64 bytes
	moveq	#(codee-code)/2-1,d1
	move.l	a0,a3
.c:	move.w	(a1)+,(a3)+
	dbra	d1,.c
	move.l	a0,(WIN).l
	lea	64(a0),a3
	move.l	a3,(WIN+4).l
	clr.l	(BEATS).l
	nop
	rts
round:	jsr	(a0)			; d0: the beats
	cmp.l	#ROUNDS,d2
	bne	fail
	nop
	move.l	(BEATS).l,d0
	rts
	cnop	0,16
code:	moveq	#1,d1
	moveq	#0,d2
	moveq	#ROUNDS-1,d3
.l:	add.l	d1,d2
	bsr.s	.s
	dbra	d3,.l
	rts
.s:	nop
	rts
codee:
	cnop	0,4
places:	dc.l	$220000,$3FFFC0,$420000,$5FFFC0,$620000,$7FFFC0,0
num:	dc.w	0
