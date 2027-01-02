; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: a group cut in front of the branch in its second slot: the next instruction is that branch, not what is at its target.
;   1     trace, BRA, BSR and a predicted Bcc behind another instruction: the exceptions' addresses, in order
;   2     the push of a BSR has an access error, the instruction in front of it has not

FAILREG	equ	$F100
DONEREG	equ	$F102

	org	0
	dc.l	$1F000,start,h_acc
	rept	6
	dc.l	unexp
	endr
	dc.l	h_trc				; 9
	rept	22
	dc.l	unexp
	endr
	dc.l	h_trap				; 32
	rept	223
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$80008000,d0
	cinva	bc
	movec	d0,cacr
	move.l	#$0200C004,d0			; $02xxxxxx is write protected
	movec	d0,dtt1
	moveq	#3,d6
	moveq	#5,d5				; (the first time it is not in the cache, and the Bcc is not predicted)
again:	moveq	#1,d7
	lea	(want,pc),a4
	move.w	#$A000,sr
path:	moveq	#0,d1
	moveq	#5,d2
	moveq	#5,d3
	divu.l	d6,d4
	addq.l	#1,d1
i1:	bra.s	i2
	nop
i2:	divu.l	d6,d4
	addq.l	#1,d1
i3:	bsr.s	sub
i4:	divu.l	d6,d4
	cmp.l	d2,d3
i5:	beq.s	i6
	nop
i6:	move.w	#$2700,sr
	cmp.l	#wend,a4
	bne	fail
	cmp.l	#12,d1
	bne	fail

	moveq	#2,d7
	moveq	#0,d1
	lea	($02000104).l,a0
	move.l	a0,usp
	move.w	#$0000,sr
	divu.l	d6,d4
	addq.l	#1,d1
i7:	bsr.s	sub
	trap	#0
	cmp.l	#11,d1
	bne	fail
	dbf	d5,again
	move.w	#$600D,(DONEREG).l
	bra	*

sub:	add.l	#10,d1
s1:	rts

	cnop	0,4
want:	dc.l	path+2,path+4,path+6,i1-2,i1,i2,i2+4,i3,sub,s1,i4,i4+4,i5,i6,i6+4
wend:
h_trc:	move.l	(a4)+,a5
	cmp.l	(2,sp),a5
	bne	fail
	rte
h_trap:	or.w	#$2700,(sp)
	rte
h_acc:	lea	(i7,pc),a5
	cmp.l	(2,sp),a5
	bne	fail
	lea	($1E000).l,a0
	move.l	a0,usp
	rte
unexp:	move.w	#998,d7
fail:	move.w	d7,(FAILREG).l
	bra	*
