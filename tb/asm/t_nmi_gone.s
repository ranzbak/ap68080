; SPDX-License-Identifier: GPL-2.0-or-later
; Interrupt requests that go away before they are taken, and level 7 on the pins through a reset (UM 8.2.9: a request is
; held until it is acknowledged; level 7 asks when the level changes from a lower one to 7).
;   1  IPL 7 through the reset and 1 to 12 clocks after it: a normal reset
;   2  the same, 13 to 72 clocks, then for good: past the reset routine it is still no change to 7, so nothing at mask 7
;      (the AP68040 fails here: it calls the first level after a reset a change)
;   3  level 7, mask 7, comes and goes inside a divide: not taken      4  the same, mask 0      5  level 3, mask 0
;   6  a new change to 7 inside the level 7 handler: a second interrupt, inside the first
;   7  level 7 at mask 7 for 2 to 30 clocks, at 24 places of a loop: at most once each time
;   8  the loop's result;  9  level 7 or 3 at mask 0, the same places: the loop's result
;  10  7 or 9 took none at all
;   98 an unexpected exception   99 a wrong frame or SR in a handler
; Logged: how many of the 360 requests of 7, and interrupts in 9, were taken.

FAILREG	equ	$F100
DONEREG	equ	$F102
LOGREG	equ	$F104
IPLREG	equ	$F110
RSTREG	equ	$F168		; reset the core after this many clocks
RST7	equ	$F146		; IPL 7 through the resets to come and this many clocks after them, 255: on
IPLWIN	equ	$F14A		; clocks to wait << 8 | clocks to stay / 2 << 4 | level
cnt	equ	$3600		; interrupts taken
hold	equ	$3602		; the clocks of tests 1 and 2
nest	equ	$3604		; test 6: the handler asks again

	org	0
	dc.l	$3400,start
	rept	25
	dc.l	unexp
	endr
	dc.l	h_l3
	rept	3
	dc.l	unexp
	endr
	dc.l	h_l7
	rept	224
	dc.l	unexp
	endr

	org	$400
start:	moveq	#1,d7
	move.w	(hold).l,d0		; 0 at the first start
	cmp.w	#13,d0
	bcs.s	.t1
	moveq	#2,d7
.t1:	moveq	#30,d1			; what the pins ask for has time to come
.w:	dbra	d1,.w
	tst.w	(cnt).l
	bne	fail
	cmp.w	#255,d0
	beq.s	.done
	addq.w	#1,d0
	cmp.w	#73,d0
	bne.s	.go
	move.w	#255,d0
.go:	move.w	d0,(hold).l
	move.w	d0,(RST7).l
	move.w	#4,(RSTREG).l
.r:	bra.s	.r
.done:	move.w	#0,(RST7).l
	move.w	#0,(IPLREG).l
	nop

;------------------------------------------------ 3-5: inside a divide
	moveq	#3,d7
	move.w	#$0E27,d5		; after 14 clocks, for 4, level 7
	bsr	divide
	moveq	#4,d7
	move.w	#$2000,sr
	bsr	divide
	moveq	#5,d7
	move.w	#$0E23,d5
	bsr	divide
	move.w	#$2700,sr

;------------------------------------------------ 6: a new change inside the handler
	moveq	#6,d7
	move.w	#1,(nest).l
	move.w	#7,(IPLREG).l
	nop
	moveq	#100,d1
.n:	dbra	d1,.n
	cmp.w	#2,(cnt).l
	bne	fail
	clr.w	(cnt).l
	move.w	#0,(IPLREG).l
	nop

;------------------------------------------------ 7, 8: mask 7, the places of the loop
	move.l	#$8000,d0		; from the instruction cache: without it the requests end while the loop is fetched
	movec	d0,cacr
	moveq	#0,d6			; taken
	moveq	#7,d4			; level
	bsr.s	places
	moveq	#10,d7
	move.l	d6,(LOGREG).l
	beq	fail
;------------------------------------------------ 9: mask 0
	moveq	#0,d6
	move.w	#$2000,sr
	bsr.s	places
	moveq	#3,d4
	bsr.s	places
	move.w	#$2700,sr
	moveq	#10,d7
	move.l	d6,(LOGREG).l
	beq	fail
	move.w	#$600D,(DONEREG).l
s:	bra.s	s

; d4: the level.  Mask 7: at most one interrupt a request (a request below the mask comes again while it is held)
places:	moveq	#1,d3			; clocks to wait
.p:	moveq	#1,d2			; clocks to stay / 2
.c:	clr.w	(cnt).l
	move.w	d3,d5
	lsl.w	#4,d5
	or.w	d2,d5
	lsl.w	#4,d5
	or.w	d4,d5
	lea	data(pc),a0
	moveq	#0,d0
	moveq	#9,d1
	move.w	d5,(IPLWIN).l
	nop
.l:	add.l	(a0)+,d0		; ten rounds: loads, a multiply, a store, branches
	muls.w	#3,d0
	move.l	d0,-(sp)
	bsr.s	.sub
	move.l	(sp)+,d0
	dbra	d1,.l
	moveq	#8,d7
	cmp.l	#$FFFF7A3F,d0
	bne	fail
	moveq	#0,d0
	move.w	(cnt).l,d0
	add.l	d0,d6
	move.w	sr,d1
	and.w	#$0700,d1
	beq.s	.any
	moveq	#7,d7
	cmp.w	#1,d0
	bhi	fail
.any:	addq.w	#1,d2
	cmp.w	#16,d2
	bne.s	.c
	addq.w	#1,d3
	cmp.w	#25,d3
	bne.s	.p
	rts
.sub:	add.l	#1,(4,sp)
	rts

; d5: the request
divide:	move.l	#$12345678,d2
	moveq	#3,d1
	move.w	d5,(IPLWIN).l
	nop				; it has left
	divs.l	d1,d2
	move.w	#0,(IPLWIN).l
	nop
	nop
	tst.w	(cnt).l
	bne.s	fail
	rts

unexp:	moveq	#98,d7
fail:	move.w	#$2700,sr
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	s

h_l7:	addq.w	#1,(cnt).l
	move.l	d0,-(sp)
	move.w	sr,d0
	and.w	#$2700,d0
	cmp.w	#$2700,d0
	bne.s	bad
	cmp.w	#$007C,(4+6,sp)
	bne.s	bad
	tst.w	(nest).l
	beq.s	.x
	clr.w	(nest).l
	move.w	#0,(IPLREG).l
	nop
	moveq	#20,d0
.a:	dbra	d0,.a
	move.w	#7,(IPLREG).l
	nop
	moveq	#20,d0
.b:	dbra	d0,.b
.x:	move.l	(sp)+,d0
	rte
h_l3:	addq.w	#1,(cnt).l
	move.l	d0,-(sp)
	move.w	sr,d0
	and.w	#$2700,d0
	cmp.w	#$2300,d0
	bne.s	bad
	cmp.w	#$006C,(4+6,sp)
	bne.s	bad
	move.l	(sp)+,d0
	rte
bad:	moveq	#99,d7
	bra	fail

	even
data:	dc.l	1,2,3,4,5,6,7,8,9,10
