; SPDX-License-Identifier: GPL-2.0-or-later
; T087, the critic's x_imp.s: a known property (doc/ISA.md, "Bus errors").  A store over a long word's end fails in its second part, a younger one has written over its first byte:
; the frame has the whole operand, so the handler's write lies over the younger byte.  A core that does better only changes the number here.
; Failure number: 1 another exception, 2 the bytes in memory, 3 not one access error
BUF	equ	$02030000
	org	0
	dc.l	$1F000,start,h_ae
	dcb.l	253,unexp
	org	$20000
start:	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	#$0000C040,d0
	movec	d0,dtt1
	move.l	#$0200C060,d0
	movec	d0,dtt0
	lea	(BUF).l,a0
	clr.l	(a0)
	clr.l	4(a0)
	nop
	moveq	#0,d6
	move.l	#$11223344,d0
	move.l	#BUF+4,($F2E0).l
	nop
	move.l	d0,3(a0)
	move.b	#$99,3(a0)
	nop
	moveq	#3,d7
	cmp.l	#1,d6
	bne.s	fail
	moveq	#2,d7
	cmp.l	#$00000011,(a0)		; (not $99)
	bne.s	fail
	cmp.l	#$22334400,4(a0)
	bne.s	fail
	move.w	#$600D,($F102).l
	stop	#$2700
h_ae:	movem.l	d0-d1/a0,-(sp)
	addq.l	#1,d6
	move.l	#0,($F2E0).l
	nop
	move.l	$28+12(sp),a0		; WB1A, WB1D: as on the bus
	move.l	a0,d1
	and.w	#3,d1
	lsl.w	#3,d1
	move.l	$2C+12(sp),d0
	rol.l	d1,d0
	move.l	d0,(a0)
	nop
	movem.l	(sp)+,d0-d1/a0
	rte
unexp:	moveq	#1,d7
fail:	move.w	d7,($F100).l
	move.w	#$BAD0,($F102).l
	stop	#$2700
