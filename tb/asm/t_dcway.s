; SPDX-License-Identifier: GPL-2.0-or-later
; The data cache uses all four ways of every set (doc/MEMORY.md section 2): a loop over up to 64 KB does not miss in its second round.
; For every step and span: write each line, read it, then the round that counts: write and read it again.  Bus beats are counted by the bench
; ($F2D0-$F2DC) and printed: $00MSSPPP, M: 1 write-through, 2 copyback, SS: step / 64, PPP: span in lines, then beats read, beats written.
; Four regions in turn, so a loop finds an empty cache or one full of other lines, dirty ones in copyback mode.  At the end of each turn
; CPUSHA, and memory is compared with a copy written past the cache: a line pushed from or filled into the wrong way shows there.
; Then twice over all of them, each line written or read by chance: a dirty line is the victim behind a clean one.
;   1	the second round reads the bus
;   2	... or writes it, in copyback mode
;   3	a long word read is wrong
;   4	memory after CPUSHA is wrong
FAILREG	equ	$F100
DONEREG	equ	$F102
LOG	equ	$F104
WLO	equ	$F2D0
WHI	equ	$F2D4
WRD	equ	$F2D8
WWR	equ	$F2DC
MIR	equ	$01000000		; the same memory, cached (DTT0); at 0 noncachable (DTT1)
OFS	equ	$34			; the long word of each line: the bench sees its registers in every 64 KB, those at $F030 + 64 * n do no harm here
DATA	equ	$20000+OFS		; 4 * 64 KB
COPY	equ	$40000			; from DATA to its copy

failt	macro
	move.w	#\1,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
	endm

	org	0
	dc.l	$3400
	dc.l	start
	dc.l	berr
	rept	253
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$0000C040,d0
	movec	d0,dtt1
	tst.l	($F140).l		; the bus error that is armed at reset: a fill would find it
	move.l	#MIR,(WLO).l
	move.l	#MIR+$1000000,(WHI).l
	move.l	#$0100C000,d0
	movec	d0,dtt0
	move.l	#$80008000,d0
	movec	d0,cacr
	moveq	#0,d5
	moveq	#0,d4			; goes into every long word written
	move.l	#$00100000,d6
	bsr	run
	move.l	#$0100C020,d0
	movec	d0,dtt0
	move.l	#$00200000,d6
	bsr	run
	move.w	#$600D,(DONEREG).l
	stop	#$2700

; one mode
run:	bsr	clear
	lea	(MIR+DATA).l,a5		; the region
	moveq	#64,d2			; the step
.step:	lea	spans(pc),a4
.span:	move.w	(a4)+,d3		; lines of 64 bytes
	beq	.next
	bsr	write
	bsr	read
	clr.l	(WRD).l
	clr.l	(WWR).l
	bsr	write
	bsr	read
	move.l	d2,d0
	lsl.l	#6,d0			; step / 64 * 4096
	or.l	d6,d0
	add.w	d3,d0
	move.l	d0,(LOG).l
	move.l	(WRD).l,d0
	move.l	d0,(LOG).l
	move.l	(WWR).l,d1
	move.l	d1,(LOG).l
	ifnd	MEASURE
	tst.l	d0
	beq.s	.ok1
	failt	1
.ok1:	btst	#21,d6
	beq.s	.ok2
	tst.l	d1
	beq.s	.ok2
	failt	2
	endc
.ok2:	add.l	#$10000,a5
	cmpa.l	#MIR+DATA+$40000,a5
	bne	.span
	bsr	check
	lea	(MIR+DATA).l,a5
	bra	.span
.next:	add.l	d2,d2
	cmp.w	#256,d2
	bne	.step
	bsr	check
	bsr	mixed
	bsr	mixed
	bsr	check
	rts

; a0: address, d1: end of the span
range:	move.l	a5,a0
	move.w	d3,d1
	ext.l	d1
	lsl.l	#6,d1
	add.l	a5,d1
	rts

write:	bsr	range
	addq.l	#1,d4
	move.l	a0,a1
	sub.l	#MIR-COPY,a1
.w:	move.l	a0,d0
	add.l	d4,d0
	move.l	d0,(a0)
	move.l	d0,(a1)
	add.l	d2,a0
	add.l	d2,a1
	cmp.l	d1,a0
	bcs.s	.w
	nop
	rts

read:	bsr	range
.r:	move.l	(a0),d0
	sub.l	d4,d0
	cmp.l	a0,d0
	bne.s	.bad
	add.l	d2,a0
	cmp.l	d1,a0
	bcs.s	.r
	rts
.bad:	failt	3

; all 256 KB: a line is written or read, by chance, so that a set holds clean and dirty lines
mixed:	lea	(MIR+DATA).l,a0
	lea	(DATA+COPY).l,a1
	move.w	#4096-1,d1
.m:	add.l	#$9E3779B1,d5
	bmi.s	.st
	move.l	(a0),d0
	cmp.l	(a1),d0
	beq.s	.n
	failt	3
.st:	addq.l	#1,d4
	move.l	d4,(a0)
	move.l	d4,(a1)
.n:	lea	64(a0),a0
	lea	64(a1),a1
	dbra	d1,.m
	rts

check:	dc.w	$F478			; cpusha dc
	nop
	lea	(DATA).l,a0
	lea	(DATA+COPY).l,a1
	move.w	#4096-1,d1
.c:	move.l	(a0),d0
	cmp.l	(a1),d0
	bne.s	.bad
	lea	64(a0),a0
	lea	64(a1),a1
	dbra	d1,.c
	rts
.bad:	failt	4

clear:	dc.w	$F478
	nop
	lea	(DATA).l,a0
	lea	(DATA+COPY).l,a1
	move.w	#4096-1,d1
.z:	clr.l	(a0)
	clr.l	(a1)
	lea	64(a0),a0
	lea	64(a1),a1
	dbra	d1,.z
	rts

spans:	dc.w	8*16,16*16,24*16,32*16,48*16,60*16,64*16,0

berr:	rte				; ... read it again
unexp:	move.w	#$99,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
