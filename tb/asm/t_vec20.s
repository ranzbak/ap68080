; SPDX-License-Identifier: GPL-2.0-or-later
; ipl_v20: a level 4 that goes to vector 20 (VBR + $50) in place of autovector 28.  Two devices, as in the machine: device 4
; (autovector) hides device 2 (vector 20) on the pins while both ask.  A handler answers its own device and shows its number:
; `seq` collects them, the first one in the upper digit.  Every handler checks the frame's format word and its own SR.
;   1  device 2 alone, mask 0          2  mask 4: not taken; mask 3: taken, once      3  mask 7, then 4: not taken
;   4  both at once: 4 first           5  both, waiting behind mask 4: the same
;   6  device 2, and 4 comes 1 to 100 clocks later: 42 or 24, nothing else            7  each of the two was seen
;   8  device 2 asks for 2 to 30 clocks at 30 places of a loop, all pins together, ipl_v20 a clock late, the level a clock
;      late: vector 20 once or nothing 9  the loop's result                          10  some were taken, some were not
;  11  STOP at mask 0: device 2 ends it, the frame returns behind it
;  12  STOP at mask 4: device 2 does not, a level 5 does; then mask 0: device 2
;  13  ipl_v20 beside level 5, 14 beside level 3: their autovectors                   15  another VBR
;  16  level 3, and device 2 comes 1 to 60 clocks later with ipl_v20 a clock late: never device 4's autovector
;   98 an unexpected exception   99 a wrong frame or SR in a handler

FAILREG	equ	$F100
DONEREG	equ	$F102
LOGREG	equ	$F104
IPLREG	equ	$F110
IPLWIN	equ	$F14A		; clocks to wait << 8 | clocks to stay / 2 << 4 | pins
IPLSTEP	equ	$F150		; clocks << 8 | pins then << 4 | pins now; 0 clocks: now, for good
IPLSKEW	equ	$F16E		; pins that change a clock late
V20	equ	$C		; ipl_v20 and level 4
seq	equ	$3600
dev4	equ	$3602		; the device asks
dev2	equ	$3604
stkpc	equ	$3608

failt	macro
	moveq	#\1,d7
	bra	fail
	endm
want	macro			; seq, test
	cmp.w	#\1,(seq).l
	beq.s	.ok\@
	failt	\2
.ok\@:
	endm

	org	0
	dc.l	$3400,start
	rept	18
	dc.l	unexp
	endr
	dc.l	h_2			; 20
	rept	6
	dc.l	unexp
	endr
	dc.l	h_3,h_4,h_5		; 27 to 29
	rept	226
	dc.l	unexp
	endr

	org	$400
start:	bsr	all
	move.l	#$80008000,d0		; again out of the caches
	movec	d0,cacr
	bsr	all
	move.w	#$600D,(DONEREG).l
s:	bra.s	s

all:	bsr	clear
	move.w	#1,(dev2).l		; 1
	move.w	#$2000,sr
	move.w	#V20,(IPLSTEP).l
	bsr	wait
	want	$2,1

	bsr	clear			; 2
	move.w	#$2400,sr
	move.w	#1,(dev2).l
	move.w	#V20,(IPLSTEP).l
	bsr	wait
	want	$0,2
	move.w	#$2300,sr
	bsr	wait
	want	$2,2

	bsr	clear			; 3
	move.w	#1,(dev2).l
	move.w	#V20,(IPLSTEP).l
	bsr	wait
	move.w	#$2400,sr
	bsr	wait
	want	$0,3

	bsr	clear			; 4
	move.w	#1,(dev2).l
	move.w	#1,(dev4).l
	move.w	#$2000,sr
	move.w	#4,(IPLSTEP).l
	bsr	wait
	want	$42,4

	bsr	clear			; 5
	move.w	#$2400,sr
	move.w	#1,(dev2).l
	move.w	#1,(dev4).l
	move.w	#4,(IPLSTEP).l
	bsr	wait
	want	$0,5
	move.w	#$2300,sr
	bsr	wait
	want	$42,5

	moveq	#0,d5			; 6: bit 0: 42 seen, bit 1: 24 seen
	move.w	#$100+$40+V20,d4
.six:	bsr	clear
	move.w	#1,(dev2).l
	move.w	#1,(dev4).l
	move.w	#$2000,sr
	move.w	d4,(IPLSTEP).l
	bsr	wait
	move.w	(seq).l,d0
	cmp.w	#$42,d0
	bne.s	.no42
	bset	#0,d5
	bra.s	.next
.no42:	bset	#1,d5
	cmp.w	#$24,d0
	beq.s	.next
	failt	6
.next:	add.w	#$100,d4
	cmp.w	#101<<8,d4
	bcs.s	.six
	cmp.w	#3,d5
	beq.s	.eight
	failt	7

.eight:	moveq	#0,d6			; 8 to 10
	moveq	#0,d5
	moveq	#0,d3
	bsr	places
	moveq	#8,d3
	bsr	places
	moveq	#4,d3
	bsr	places
	move.l	d6,(LOGREG).l
	tst.l	d6
	beq.s	.f10
	tst.l	d5
	bne.s	.stop
.f10:	failt	10

.stop:	bsr	clear			; 11
	move.w	#1,(dev2).l
	move.w	#(60<<8)+(V20<<4),(IPLSTEP).l
	stop	#$2000
.back:	want	$2,11
	cmp.l	#.back,(stkpc).l
	beq.s	.stop4
	failt	11
.stop4:	bsr	clear			; 12
	move.w	#1,(dev2).l
	move.w	#(200<<8)+(5<<4)+V20,(IPLSTEP).l
	stop	#$2400
	bsr	wait
	want	$5,12
	move.w	#$2000,sr
	bsr	wait
	want	$52,12

	bsr	clear			; 13
	move.w	#$2000,sr
	move.w	#8+5,(IPLSTEP).l
	bsr	wait
	want	$5,13
	bsr	clear			; 14
	move.w	#$2000,sr
	move.w	#8+3,(IPLSTEP).l
	bsr	wait
	want	$3,14

	bsr	clear			; 15
	move.l	#unexp,($2070).l
	move.l	#h_7,($2050).l
	nop
	move.l	#$2000,d0
	movec	d0,vbr
	move.w	#1,(dev2).l
	move.w	#$2000,sr
	move.w	#V20,(IPLSTEP).l
	bsr	wait
	moveq	#0,d0
	movec	d0,vbr
	want	$7,15

	move.w	#$100+(V20<<4)+8,d4	; 16
.lag:	bsr	clear
	move.w	#1,(dev2).l
	move.w	#$2000,sr
	move.w	d4,(IPLSKEW).l
	move.w	#3,(IPLREG).l
	bsr	wait
	move.w	(seq).l,d0
	moveq	#3,d1
.dig:	move.w	d0,d2
	and.w	#15,d2
	cmp.w	#4,d2
	beq.s	.f16
	lsr.w	#4,d0
	dbra	d1,.dig
	add.w	#$100,d4
	cmp.w	#61<<8,d4
	bcs.s	.lag
	move.w	#0,(IPLSKEW).l
	bra	clear
.f16:	failt	16

clear:	move.w	#$2700,sr
	clr.w	(dev4).l
	clr.w	(dev2).l
	move.w	#0,(IPLSTEP).l
	nop
	bsr.s	wait
	clr.w	(seq).l
	rts
wait:	moveq	#120,d0
.w:	dbra	d0,.w
	rts

; d3: the late pins; d6: how many were taken, d5: how many were not
places:	bsr	clear
	move.w	d3,(IPLSKEW).l
	moveq	#1,d4			; clocks to wait
.p:	moveq	#1,d2			; clocks to stay / 2
.c:	clr.w	(seq).l
	move.w	#$2000,sr
	move.w	d4,d0
	lsl.w	#4,d0
	or.w	d2,d0
	lsl.w	#4,d0
	or.w	#V20,d0
	lea	data(pc),a0
	moveq	#9,d1
	move.w	d0,(IPLWIN).l
	moveq	#0,d0
.l:	add.l	(a0)+,d0		; ten rounds: loads, a multiply, a store, branches
	muls.w	#3,d0
	move.l	d0,-(sp)
	bsr.s	.sub
	move.l	(sp)+,d0
	dbra	d1,.l
	cmp.l	#$FFFF7A3F,d0
	beq.s	.r
	failt	9
.r:	move.w	#$2700,sr
	addq.l	#1,d5
	tst.w	(seq).l
	beq.s	.any
	subq.l	#1,d5
	addq.l	#1,d6
	want	$2,8
.any:	addq.w	#1,d2
	cmp.w	#16,d2
	bne.s	.c
	addq.w	#1,d4
	cmp.w	#31,d4
	bne.s	.p
	move.w	#0,(IPLSKEW).l
	rts
.sub:	add.l	#1,(4,sp)
	rts

unexp:	moveq	#98,d7
fail:	move.w	#$2700,sr
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	s

; number, vector, level
hand	macro
h_\1:	move.l	d0,-(sp)
	move.w	(seq).l,d0
	lsl.w	#4,d0
	addq.w	#\1,d0
	move.w	d0,(seq).l
	move.l	(4+2,sp),(stkpc).l
	cmp.w	#4*\2,(4+6,sp)
	bne	bad
	move.w	sr,d0
	and.w	#$2700,d0
	cmp.w	#$2000+(\3<<8),d0
	bne	bad
	ifeq	\3-4
	ifeq	\2-28
	clr.w	(dev4).l
	else
	clr.w	(dev2).l
	endc
	endc
	bra	pins
	endm
	hand	2,20,4
	hand	3,27,3
	hand	4,28,4
	hand	5,29,5
	hand	7,20,4

pins:	moveq	#4,d0			; what the pins show now
	tst.w	(dev4).l
	bne.s	.p
	moveq	#V20,d0
	tst.w	(dev2).l
	bne.s	.p
	moveq	#0,d0
.p:	move.w	d0,(IPLSTEP).l
	nop
	move.l	(sp)+,d0
	rte
bad:	moveq	#99,d7
	bra	fail

data:	dc.l	1,2,3,4,5,6,7,8,9,10
