; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: a store into code counts from the very next instruction on (doc/ISA.md C18, doc/MEMORY.md section 4), without CINV or CPUSH.
; The program runs in the mirror of the bench's memory at $02000000, whose cache mode DTT0 sets, in four passes: write-through, copyback,
; without the data cache, without both caches.  assembled with vasmm68k_mot -Fbin -m68040 -no-opt
;   Test number: 10000 * pass (from 0) +
;   d + 100 (a taken branch between) + 4 * place of the store in its line:  the instruction d = 2 ... 30 bytes behind the store's
;           opcode changes, eight times, in the same line (place 0) and in the next (place 62)
;   1000    a byte: the immediate word's low byte
;   1001    MOVEM.L over the 16 instructions behind it, all of them new; 1002 one that starts in the middle of the next line's end
;   1003    MOVE16 onto the 16 bytes behind it
;   1004    a long word over a line end: both instructions
;   1005    an instruction becomes a branch, and one again
;   1006    code written to a place that was never executed, called at once, two lines of it; then the same place again
;   1007    the instruction is in the pipe but its line has left the cache: DIV holds the store back while fetch runs through six lines of one set
;   1008    the store's line and the next one, changed by a loop that runs in a third
;   1009    fresh code whose store waits in the buffer behind six write-through stores
;   1010    a long word over a line end, of which only the first line is in the cache; 1011 only the second
;   1012    the line comes into the cache while a store of the FPU waits for its data
;   1013    a load misses at every distance from the call of new code

FAILREG	equ	$F100
DONEREG	equ	$F102
BUF	equ	$02030000	; no code there before 1006
SET	equ	$2000		; bytes between two lines of one set

ok	macro				; if not Z: test \1
	beq.s	.ok\@
	move.w	#\1,d7
	bra	fail
.ok\@:
	endm

smc	macro				; distance, place, branch
	move.w	#$7001,d1
	moveq	#7,d5
	lea	.t\@(pc),a0
	bra	.s\@
	cnop	0,64
	dcb.w	\2/2,$4E71
.s\@:	move.w	d1,(a0)
	if	\3
	bra.s	.t\@
	dcb.w	(\1-4)/2,$7800		; moveq #0,d4
	else
	dcb.w	(\1-2)/2,$7800
	endc
.t\@:	moveq	#0,d0
	cmp.b	d1,d0
	ok	\1+100*\3+4*\2
	addq.b	#1,d1
	dbra	d5,.s\@
	endm

	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	lea	(modes).l,a4
	clr.w	d6			; 10000 * pass
	jmp	(pass+$02000000).l
modes:	dc.l	$02008000,$80008000	; DTT0, CACR
	dc.l	$0200C020,$80008000
	dc.l	$0200C040,$00008000
	dc.l	$0200C040,$00000000

pass:	movem.l	(a4)+,d0/d1
	dc.w	$F4F8			; cpusha bc
	movec	d0,dtt0
	movec	d1,cacr

place	set	0
	rept	2
dist	set	2
	rept	15
	smc	dist,place,0
	if	dist>4
	smc	dist,place,1
	endc
dist	set	dist+2
	endr
place	set	62
	endr

;---------------------------------------- 1000 a byte
	moveq	#5,d5
	moveq	#3,d1
	lea	.b+3(pc),a0
.l0:	move.b	d1,(a0)
.b:	move.w	#0,d0
	cmp.w	d1,d0
	ok	1000
	addq.b	#1,d1
	dbra	d5,.l0

;---------------------------------------- 1001, 1002 MOVEM.L: 16 times ADDQ or SUBQ
movm	macro				; place, test
	lea	.m\@(pc),a0
	move.l	#$52805280,d1		; addq.l #1,d0
	moveq	#5,d5
	bra	.s\@
	cnop	0,64
	dcb.w	\1/2,$4E71
.s\@:	move.l	d1,d0
	move.l	d1,d2
	move.l	d1,d3
	move.l	d1,d4
	move.l	d1,a1
	move.l	d1,a2
	move.l	d1,a3
	moveq	#0,d0
	exg	d1,a5
	move.l	a5,d1
	movem.l	d1-d4/a1-a3/a5,(a0)
.m\@:	dcb.w	16,$4E75		; rts: never executed
	btst	#0,d5
	bne.s	.o\@
	neg.l	d0
.o\@:	moveq	#16,d2
	cmp.l	d2,d0
	ok	\2
	eor.l	#$01000100,d1		; subq.l #1,d0
	dbra	d5,.s\@
	endm
	movm	0,1001
	movm	34,1002

;---------------------------------------- 1003 MOVE16
	lea	.new(pc),a2
	moveq	#3,d5
	bra	.l3
	cnop	0,16
.new:	dcb.w	8,$5480			; addq.l #2,d0
	dcb.w	8,$5680			; #3
	dcb.w	8,$5880			; #4
	dcb.w	8,$5A80			; #5
	cnop	0,16
	dcb.w	6/2,$4E71
.l3:	moveq	#0,d0
	lea	.t3(pc),a1		; (4 bytes)
	dc.w	$F622,$9000		; move16 (a2)+,(a1)+
.t3:	dcb.w	8,$4E75
	moveq	#7,d1
	sub.w	d5,d1			; 4, 5, ...: one more than wanted, times 8
	subq.w	#2,d1
	lsl.w	#3,d1
	cmp.w	d1,d0
	ok	1003
	dbra	d5,.l3

;---------------------------------------- 1004 over a line end
	move.l	#$70017401,d1		; moveq #1,d0; moveq #1,d2
	moveq	#5,d5
	lea	.t4(pc),a0
	bra	.l4
	cnop	0,64
	dcb.w	54/2,$4E71
.l4:	move.l	d1,(a0)
	moveq	#0,d3
	moveq	#0,d3
	moveq	#0,d3
.t4:	moveq	#0,d0			; the line's last word
	moveq	#0,d2
	cmp.b	d1,d2
	ok	1004
	cmp.b	d2,d0
	ok	1004
	add.l	#$00010001,d1
	dbra	d5,.l4

;---------------------------------------- 1005 branch and no branch
	moveq	#7,d5
	move.w	#$6004,d1		; bra.s .y
	lea	.t5(pc),a0
.l5:	moveq	#0,d0
	move.w	d1,(a0)
.t5:	moveq	#1,d0			; $7001
	moveq	#1,d2
	moveq	#1,d3			; (skipped)
.y:	btst	#0,d5
	beq.s	.n5
	tst.l	d0			; the branch: D0 is still 0
	ok	1005
	move.w	#$7001,d1
	bra.s	.e5
.n5:	subq.l	#1,d0
	ok	1005
	move.w	#$6004,d1
.e5:	dbra	d5,.l5

;---------------------------------------- 1006 fresh code: 40 times ADDQ or SUBQ, RTS
	lea	(BUF).l,a1
	move.w	d6,d1			; a place of its own in every pass
	lsr.w	#4,d1
	lea	(a1,d1.w),a1
	and.w	#0,d1
	move.l	a1,d1
	and.l	#$FFFFFFF0,d1
	move.l	d1,a1
	move.l	#$52805280,d1
	moveq	#5,d5
.l6:	move.l	a1,a0
	moveq	#19,d2
.w6:	move.l	d1,(a0)+
	dbra	d2,.w6
	move.w	#$4E75,(a0)
	moveq	#0,d0
	jsr	(a1)
	btst	#0,d5
	bne.s	.o6
	neg.l	d0
.o6:	moveq	#40,d2
	cmp.l	d2,d0
	ok	1006
	eor.l	#$01000100,d1
	dbra	d5,.l6

;---------------------------------------- 1007 the line is gone, the instruction is not
	lea	chain+SET(pc),a0
	move.w	#$7001,d1
	moveq	#15,d5
.l7:	move.l	#$7FFFFFFF,d2
	moveq	#3,d3
	lea	.r7(pc),a1
	bra	chain
.r7:	cmp.b	d1,d0
	ok	1007
	addq.b	#1,d1
	dbra	d5,.l7

;---------------------------------------- 1008 a loop changes the two lines behind it
	moveq	#3,d5
	move.l	#$52805280,d1
	bra	.l8
	cnop	0,64
.l8:	lea	.t8(pc),a0
	moveq	#31,d2
	moveq	#0,d0
.w8:	move.l	d1,(a0)+
	dbra	d2,.w8
	bra	.t8
	cnop	0,64
.t8:	dcb.w	64,$4E75
	btst	#0,d5
	bne.s	.o8
	neg.l	d0
.o8:	moveq	#64,d2
	cmp.l	d2,d0
	ok	1008
	eor.l	#$01000100,d1
	dbra	d5,.l8

;---------------------------------------- 1009 the store of the code is the last of seven that wait
	lea	(BUF+$1000).l,a1
	lea	(BUF+$01000000+$1800).l,a2
	move.l	#$70004E75,d1		; moveq #0,d0; rts
	moveq	#7,d5
	move.l	d1,(a1)
.l9:	jsr	(a1)
	tst.l	(a1)			; the data cache has the line: the store stays there
	add.l	#$00010000,d1
	dc.w	$F489			; cinvl ic,(a1): the store finds no code there
	rept	6
	move.l	d1,(a2)+
	endr
	move.l	d1,(a1)
	jsr	(a1)
	swap	d1
	cmp.b	d1,d0
	ok	1009
	swap	d1
	dbra	d5,.l9

;---------------------------------------- 1010, 1011 over a line end, one of the lines is in the cache
	lea	.ta+2(pc),a1
	move.l	#$60EE0000,d1		; bra.s .b10
	moveq	#7,d5
.l10:	moveq	#5,d4
.w10:	bsr	.ta			; (the prediction learns to stay in this line)
	dbra	d4,.w10
	dc.w	$F489			; cinvl ic,(a1): the line behind it
	moveq	#0,d0
	move.l	d1,-2(a1)
	bsr	.ta
	moveq	#1,d2
	btst	#17,d1
	beq.s	.c10
	moveq	#2,d2
.c10:	cmp.l	d2,d0
	ok	1010
	eor.l	#$001A0000,d1		; $60F4: bra.s .a10
	dbra	d5,.l10
	bra	.x10
	cnop	0,64
	dcb.w	46/2,$4E71
.b10:	moveq	#2,d0
	rts
	nop
.a10:	moveq	#1,d0
	rts
	nop
	nop
	nop
.ta:	bra.s	.a10
	dc.w	0
	cnop	0,64
.x10:	lea	.tb(pc),a1
	move.l	#$4E717001,d1		; moveq #1,d0 in the second line
	moveq	#7,d5
	bra	.l11
	cnop	0,64
	dcb.b	64+62,0
	dc.w	0
.tb:	moveq	#0,d0
	rts
	cnop	0,64
.l11:	bsr	.tb
	move.l	d1,-2(a1)
	bsr	.tb
	cmp.b	d1,d0
	ok	1011
	addq.b	#1,d1
	dbra	d5,.l11

;---------------------------------------- 1012 the line comes into the cache while the store waits in EX
fpst	macro				; words between the store and the call
	moveq	#3,d5
.k\@:	moveq	#0,d1			; the new word, $7010 + d5, from the FPU
	move.w	d5,d1
	add.w	#$7010+\1,d1
	move.w	d1,d2
	mulu.w	#7,d2
	fmove.l	d2,fp0
	dc.w	$F489			; cinvl ic,(a1)
	fdiv.w	#7,fp0
	fmove.w	fp0,(a1)
	dcb.w	\1,$7600		; moveq #0,d3
	jsr	(a1)
	cmp.b	d1,d0
	ok	1012
	dbra	d5,.k\@
	endm
	lea	(BUF+$2000).l,a1
	move.l	#$70004E75,(a1)		; moveq #0,d0; rts
	jsr	(a1)
k	set	0
	rept	16
	fpst	k
k	set	k+4
	endr

;---------------------------------------- 1013 a load misses at every distance from the call of new code, stores wait
missld	macro				; words between the load and the call
	moveq	#3,d5
.k\@:	add.l	#$00010000,d1
	and.l	#$707FFFFF,d1
	tst.l	(a1)
	move.l	d1,(a1)
	dc.w	$F489			; cinvl ic,(a1)
	lea	64(a2),a2		; a line of its own each time
	move.l	d1,(a3)			; write-through
	move.l	d1,(a3)
	tst.l	(a2)
	dcb.w	\1,$7600		; moveq #0,d3
	jsr	(a1)
	swap	d1
	cmp.b	d1,d0
	ok	1013
	swap	d1
	dbra	d5,.k\@
	endm
	lea	(BUF+$3000).l,a1
	lea	(BUF+$4000).l,a2
	lea	(BUF+$01000000+$1800).l,a3
	add.w	d6,a2
	move.l	#$70004E75,d1
	move.l	d1,(a1)
k	set	0
	rept	32
	missld	k
k	set	k+1
	endr

	add.w	#10000,d6
	cmp.w	#30000,d6
	bls	pass
	move.w	#$600D,(DONEREG).l
	bra.s	*

fail:	add.w	d6,d7
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

unexp:	move.w	#9999,d7
	bra.s	fail

;---------------------------------------- 1007: lines of one set, one more than the ways and the queue's rows
	cnop	0,64
chain:	divul.l	d3,d4:d2		; both slow, and the store waits for them
	divul.l	d3,d4:d2
	divul.l	d3,d4:d2
	move.w	d1,(a0)
	bra	chain+SET
	dcb.b	chain+SET-*,0
	moveq	#0,d0			; changed
	bra	chain+2*SET
	dcb.b	chain+2*SET-*,0
	bra	chain+3*SET
	dcb.b	chain+3*SET-*,0
	bra	chain+4*SET
	dcb.b	chain+4*SET-*,0
	bra	chain+5*SET
	dcb.b	chain+5*SET-*,0
	bra	chain+6*SET
	dcb.b	chain+6*SET-*,0
	jmp	(a1)
