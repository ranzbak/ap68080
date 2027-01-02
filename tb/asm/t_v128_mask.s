; SPDX-License-Identifier: GPL-2.0-or-later
; T087: STOREMask behind the instruction that makes its mask, with its data register written just before (found by the critic).  All such pairs: tb/run_mask.sh.  Without the 128-bit form nothing is tested.
	org 0
	dc.l $0100E000,start
	org $1000
	dcb.l 256,unexp
	org $10000
start:	move.l	($F2E8).l,d0
	btst	#17,d0
	beq	pass
	move.l #.be,($8).w
	tst.w ($F140).l
	nop
.be:	lea ($0100E000).l,sp
	lea ($1000).w,a0
	movec a0,vbr
	move.l #$0200C020,d0
	movec d0,dtt0
	move.l #$80008000,d0
	movec d0,cacr
	cinva bc
	moveq	#3,d7			; (more than once: the instructions must come from the cache)
again:	lea	(tab).l,a0
	lea	($02020000).l,a1
	moveq	#3,d0
.c:	move.l	#$11111111,(a1)+
	dbra	d0,.c
	lea	($02020000).l,a1
	dc.w	$FE18,$A043	; vloadm (a0)+,v10
	move.l	#-1,d2
	nop
	dc.w	$FE0A,$AA4D	; bsel v10,v10,v10	(v10 stays what it is)
	dc.w	$FE10,$0201	; load (a0),d2		(the mask: $F000)
	dc.w	$FE11,$A244	; storemask v10,d2,(a1)
	nop
	move.w	#1,($F100).l
	cmp.l	#$A0A1A2A3,(a1)
	bne.s	bad
	move.w	#2,($F100).l
	cmp.l	#$11111111,4(a1)	; (the fault: these are written too, with the mask that D2 had before)
	bne.s	bad
	dbra	d7,again
pass:	move.w	#$600D,($F102).l
	stop	#$2700
unexp:
bad:	move.w	#$BAD0,($F102).l
	stop	#$2700
	cnop	0,16
tab:	dc.l	$A0A1A2A3,$A4A5A6A7,$A8A9AAAB,$ACADAEAF,0,$F000,0,0
