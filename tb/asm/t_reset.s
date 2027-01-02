; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: the caches and the two resets (doc/MEMORY.md section 4).  Before a reset of the core the bench raises rst_req and waits for
; rst_ack, as the wrapper has to.  The bench's memory repeats every megabyte: $01 noncachable, $02 copyback, $03 write-through.
; assembled with vasmm68k_mot -Fbin -m68040 -no-opt
;   1-3   RESET: dirty lines are in memory afterwards, the data cache is empty, the instruction cache keeps its lines
;   4     RESET again at once, with nothing dirty
;   then dirty lines in every way of a set and in the last set, clean ones that memory has overtaken, the caches off, and a reset
;   while stores run
;   10-12 the dirty blocks are in memory, and only they; 13 so are the stores in front of the reset; 14 CACR and the E bits are 0
;   15,16 both caches are empty: with the caches on again, without CINV, memory's data and code count

FAILREG	equ	$F100
DONEREG	equ	$F102
HALTCNT	equ	$F15A		; resets so far
TRESET	equ	$F168		; reset the core this many clocks later
POKED	equ	$F2F4
POKEA	equ	$F2F0
M	equ	$20000
NC	equ	$01000000
CB	equ	$02000000
WT	equ	$03000000
W	equ	$4000		; bytes between two lines of one set
STUB	equ	$5000

chkl	macro				; <ea>, value, number
	move.l	\1,d6
	cmp.l	#\2,d6
	beq.s	.ok\@
	move.w	#\3,d7
	bra	fail
.ok\@:
	endm
modes	macro
	move.l	#$0200C020,d0
	movec	d0,dtt0
	move.l	#$0100C040,d0
	movec	d0,dtt1
	move.l	#$80008000,d0
	movec	d0,cacr
	endm

	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	move.w	(HALTCNT).l,d0
	bne	second
	modes
	cinva	bc
	move.l	#$70014E75,(STUB).l	; moveq #1,d0 ; rts
	jsr	(STUB).l
;---------------------------------------- the RESET instruction
	move.l	#$11111111,(NC+M).l
	move.l	#$22222222,(CB+M).l
	move.l	#$33333333,(CB+M+W-4).l	; the last set
	chkl	(NC+M).l,$11111111,1	; still in the cache only
	move.l	#$70024E75,(POKED).l	; the code changes behind the cache
	move.l	#STUB,(POKEA).l
	move.l	(NC+M).l,d0
	reset
	chkl	(NC+M).l,$22222222,1
	chkl	(NC+M+W-4).l,$33333333,1
	move.l	#$44444444,(NC+M).l
	chkl	(CB+M).l,$44444444,2
	jsr	(STUB).l
	chkl	d0,1,3
	reset
	chkl	(CB+M).l,$44444444,4
	reset
	chkl	(NC+M).l,$44444444,4

;---------------------------------------- then the pin
	cinva	bc
	jsr	(STUB).l		; cached: it returns 2
	lea	(CB+M).l,a0
	moveq	#4,d1
.i:	move.l	#$A0A0A0A0,(NC-CB,a0)	; a line's first two blocks
	move.l	#$A0A0A0A0,(NC-CB+16,a0)
	move.l	d1,(a0)			; dirty, five lines of a set: one is evicted
	move.l	#$B0B0B0B0,(NC-CB+16,a0) ; the clean block changes in memory
	lea	W(a0),a0
	dbra	d1,.i
	move.l	#$C0C0C0C0,(CB+M+W-4).l
	move.l	(WT+M+$100).l,d0	; a clean line
	move.l	#$D0D0D0D0,(NC+M+$100).l
	move.l	#$70034E75,(POKED).l
	move.l	#STUB,(POKEA).l
	move.l	(NC+M).l,d0
	jsr	(STUB).l
	chkl	d0,2,5			; (the old code is cached)
	moveq	#0,d0
	movec	d0,cacr
	lea	(CB+M+$2000).l,a0
	moveq	#0,d1
	move.w	#1500,(TRESET).l
.l:	addq.l	#1,d1
	move.l	d1,(a0)			; the last number, then its copy
	move.l	d1,(4,a0)
	bra.s	.l

second:	cmp.w	#1,d0
	bne	unexp
	movec	cacr,d0
	movec	dtt0,d1
	movec	dtt1,d2
	and.w	#$8000,d1
	and.w	#$8000,d2
	or.w	d1,d0
	or.w	d2,d0
	chkl	d0,0,14
	lea	(NC+M).l,a0
	moveq	#4,d1
.c:	cmp.l	(a0),d1
	bne	.f
	chkl	(16,a0),$B0B0B0B0,11
	lea	W(a0),a0
	dbra	d1,.c
	chkl	(NC+M+W-4).l,$C0C0C0C0,12
	move.l	(NC+M+$2000).l,d0
	sub.l	(NC+M+$2004).l,d0
	bmi	.f13
	subq.l	#1,d0
	bgt	.f13
	move.l	(NC+M+$2000).l,d0
	cmp.l	#10,d0
	blt	.f13
	modes
	chkl	(WT+M+$100).l,$D0D0D0D0,15
	chkl	(CB+M).l,4,15
	jsr	(STUB).l
	chkl	d0,3,16
	move.w	#$600D,(DONEREG).l
	bra.s	*
.f:	moveq	#10,d7
	bra.s	fail
.f13:	moveq	#13,d7

fail:	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

unexp:	moveq	#99,d7
	bra.s	fail
