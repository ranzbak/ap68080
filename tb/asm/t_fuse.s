; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: a Bcc in one group with the instruction that sets its flags (FUSE, ex_t.lb).  The branch goes by a random bit, so half of its
; predictions are wrong, and the instruction on the path that was wrong is in EX when that is known.  It must not leave anything behind: every
; place counts the times when it was on the right path, and that has to be the number of ones.
;
; Every place has the flags set by CMP, TST, BTST, CMP from memory, MOVE to memory, MOVE from memory to memory; the branch goes around the instruction, or to it; none or one more
; instruction in front.  The number of a failure: 32 * place + those.  998: an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
NOMEM	equ	$0AC96B00

	org	0
	dc.l	$1F000,start,h_acc,unexp,h_ill
	rept	27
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
	move.l	#$0200C004,d0
	movec	d0,dtt1
	lea	(NOMEM).l,a0
	lea	($20000).l,a2
	lea	($20100).l,a3
	move.l	#$12345678,d6

flags	macro				; 0 to 5: Z if the bit, d0, is 0
	ifeq	\1
	cmp.l	d5,d0				; (d5 = 0)
	endc
	ifeq	\1-1
	tst.b	d0
	endc
	ifeq	\1-2
	btst	#0,d0
	endc
	ifeq	\1-3
	cmp.l	(a3),d5				; the bit is there, too
	endc
	ifeq	\1-4
	move.b	d0,(8,a2)
	endc
	ifeq	\1-5
	move.l	(a3),(8,a2)
	endc
	endm

one	macro				; number, flags, 1: the branch goes to it, 1: one more in front; the instruction
	move.w	#32*\1+8*\3+16*\4+\2,d7
	moveq	#0,d1				; the ones
	moveq	#0,d2				; the instruction's count: a sum, or the shifts of a 1
	moveq	#1,d3
	moveq	#0,d5
	clr.l	(a2)
	clr.l	(4,a2)
	moveq	#39,d4
.l\@:	mulu.l	#1103515245,d6
	add.l	#12345,d6
	bfextu	d6{8:1},d0
	move.l	d0,(a3)
	add.l	d0,d1
	divu.l	#3,d5				; the queue fills
	ifne	\4
	move.l	d0,a5
	endc
	flags	\2
	ifne	\3
	bne.s	.do\@
	bra.s	.no\@
	cnop	0,4
.do\@:	\5
	else
	beq.s	.no\@
	\5
	endc
.no\@:	seq	d5				; Z is that of the flags above, or the instruction has cleared it
	and.l	#1,d5
	add.l	d0,d5
	cmp.l	#1,d5				; so exactly one of them
	bne	fail
	moveq	#0,d5
	dbf	d4,.l\@
	add.l	(a2),d2
	add.l	(4,a2),d2
	cmp.l	#1,d3
	beq.s	.cmp\@
	bfffo	d3{0:32},d2			; a rotated 1
	neg.l	d2
	add.l	#31,d2
	and.l	#31,d1
.cmp\@:	cmp.l	d1,d2
	bne	fail
	endm

all	macro				; number, the instruction (it clears Z)
f	set	0
	rept	6
	one	\1,f,0,0,<\2>
	one	\1,f,1,0,<\2>
	one	\1,f,0,1,<\2>
	one	\1,f,1,1,<\2>
f	set	f+1
	endr
	endm

	moveq	#1,d0
again:	move.l	d0,-(sp)
	all	1,<addq.l #1,d2>
	all	2,<addq.l #1,(a2)>
	all	3,<addq.l #1,(4,a2,d5.l)>
	all	4,<rol.l #1,d3>
	all	5,<trap #0>
	all	6,<illegal>
	all	7,<tst.l (a0)>
	lea	($02000100).l,a4
	bra	second

	cnop	0,4
h_trap:	addq.l	#1,d2
	and.w	#$FFFB,(sp)
	rte
h_acc:	cmp.w	#$7008,(6,sp)
	bne	unexp
h_ill:	addq.l	#1,d2
	and.w	#$FFFB,(sp)			; the next instruction, without Z
	addq.l	#2,(2,sp)
	rte
unexp:	move.w	#998,d7
fail:	move.w	d7,(FAILREG).l
	bra	*

second:	all	8,<move.l d7,(a4)>			; write protected
	; a pair behind the pair: both bits count
	move.w	#320,d7
	moveq	#0,d1
	moveq	#0,d2
	moveq	#0,d5
	moveq	#99,d4
.l:	mulu.l	#1103515245,d6
	add.l	#12345,d6
	bfextu	d6{8:1},d0
	bfextu	d6{5:1},d3
	add.l	d0,d1
	add.l	d3,d1
	add.l	d3,d1
	divu.l	#3,d5
	cmp.l	d5,d0
	beq.s	.a
	addq.l	#1,d2
.a:	cmp.l	d5,d3
	beq.s	.b
	addq.l	#2,d2
.b:	tst.l	d0
	bne.s	.c
	tst.l	d3
	bne.s	.d
	bra.s	.e
.c:	tst.l	d3
	beq.s	.d
	subq.l	#1,d2
	subq.l	#1,d1
.d:	btst	#0,d0
	beq.s	.e
	not.l	d2
	not.l	d2
.e:	cmp.l	d1,d2
	bne	fail
	dbf	d4,.l
	move.l	(sp)+,d0
	dbf	d0,again
	move.w	#$600D,(DONEREG).l
	bra	*
