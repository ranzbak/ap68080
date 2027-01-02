; SPDX-License-Identifier: GPL-2.0-or-later
; T020: what CACR's enable bits do when they are cleared over a filled cache.
; - Instruction cache, IE off: the program runs what is in memory (a changed routine, without CINV).
; - Data cache, DE off: only filling stops; a hit is still served, as on a 68040 (AP68040 rtl/ap68040_dmu.sv: cputest on real boards
;   needs it), for with copyback the line may be the only right copy.  Memory is changed by the bench's poke $F130, past the
;   cache ($01003500 is $3500 again, in fast RAM: chip RAM is never cached for data); what the program must see is the line.
; - Data cache, a store with DE off to a line that is there: the line has the new value when DE is set again.
; All parts run, whatever the first one gives.  Failure: the sum of 1 IE off, the old word ran; 2 DE off, the line was not served;
; 4 the store with DE off left the old value in the line; 99 an unexpected exception.

	org	0
	dc.l	$3000,start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	moveq	#0,d7			; what failed

	move.l	#$00008000,d0		; IE
	movec	d0,cacr
	moveq	#3,d1
.i:	bsr	f
	dbf	d1,.i
	moveq	#0,d0
	movec	d0,cacr
	move.w	#$7002,f		; moveq #2,d0
	nop				; (it is in memory)
	bsr	f
	subq.l	#2,d0
	beq.s	.d
	addq.w	#1,d7

.d:	move.l	#$80000000,d0		; DE
	movec	d0,cacr
	move.l	#$11112222,($01003500).l
	nop				; (else the store buffer serves the loads and no line is filled)
	move.l	($01003500).l,d0
	move.l	($01003500).l,d0
	moveq	#0,d1
	movec	d1,cacr
	move.w	#$BEEF,$F130		; $3500 = $BEEF0000, past the cache
	nop
	move.l	($01003500).l,d0
	cmp.l	#$11112222,d0
	beq.s	.w
	addq.w	#2,d7

.w:	move.l	#$80000000,d0
	movec	d0,cacr
	move.l	#$33334444,($01003540).l
	nop				; (else the store buffer serves the loads and no line is filled)
	move.l	($01003540).l,d0
	move.l	($01003540).l,d0
	movec	d1,cacr
	move.l	#$55556666,($01003540).l
	nop
	move.l	#$80000000,d0
	movec	d0,cacr
	move.l	($01003540).l,d0
	cmp.l	#$55556666,d0
	beq.s	.e
	addq.w	#4,d7

.e:	tst.w	d7
	bne.s	bad
	move.w	#$600D,$F102
stop:	bra.s	stop
unexp:	moveq	#99,d7
bad:	move.w	d7,$F100
	move.w	#$BAD0,$F102
	bra.s	stop

	ds.b	512			; away from what the fetch has read ahead
f:	moveq	#1,d0
	rts
