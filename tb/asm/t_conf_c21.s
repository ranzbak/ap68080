; SPDX-License-Identifier: GPL-2.0-or-later
; doc/ISA.md C21: MOVE16 with address bits 3-0 not zero.  68040: ignored, the lines that hold the addresses are moved.  68080: 16
; bytes from and to any address.  An (An)+ grows by 16 on both, from the value it had.
	include	"asm/conf.i"
SRC	equ	BUF+$200
DST	equ	BUF+$300		; 64 bytes, the target is in the second line
EXP	equ	BUF+$400		; what DST must be

m16	macro			; three words, offsets of source and target (0 to 15), growth of A0, of A1
	move.l	#\4,d4
	move.l	#\5,d5
	bsr	fill
	lea	(SRC+16+\4).l,a0
	lea	(DST+16+\5).l,a1
	run	$0015,<dc.w \1,\2,\3>,RAN,8,$15,RAN,8,$15
	want	regs+8*4,SRC+16+\4+\6,SRC+16+\4+\6
	want	regs+9*4,DST+16+\5+\7,DST+16+\5+\7
	bsr	comp
	endm
forms	macro			; offsets of source and target
	m16	$F621-1,$9000,$4E71,\1,\2,16,16			; (a0)+,(a1)+
	m16	$F600,0,(DST+16+\2)&$FFFF,\1,\2,16,0	; (a0)+,xxx.l
	m16	$F610,0,(DST+16+\2)&$FFFF,\1,\2,0,0	; (a0),xxx.l
	m16	$F609,0,(SRC+16+\1)&$FFFF,\1,\2,0,16	; xxx.l,(a1)+
	m16	$F619,0,(SRC+16+\1)&$FFFF,\1,\2,0,0	; xxx.l,(a1)
	endm
start:
	forms	0,0
	forms	1,0
	forms	0,1
	forms	4,0
	forms	8,12
	forms	15,15
	forms	2,13
	bra	pass

fill:	lea	(SRC).l,a0
	moveq	#63,d0
	move.w	(num).l,d1
	lsl.b	#3,d1
.s:	move.b	d1,(a0)+
	addq.b	#5,d1
	dbf	d0,.s
	lea	(DST).l,a0
	lea	(EXP).l,a1
	moveq	#63,d0
.d:	move.b	#$EE,(a0)+
	move.b	#$EE,(a1)+
	dbf	d0,.d
	tst.w	(x80).l
	bne.s	.x
	moveq	#0,d4			; a 68040: whole lines
	moveq	#0,d5
.x:	lea	(SRC+16).l,a0
	lea	(EXP+16).l,a1
	add.l	d4,a0
	add.l	d5,a1
	moveq	#15,d0
.e:	move.b	(a0)+,(a1)+
	dbf	d0,.e
	rts
comp:	addq.w	#1,(num).l
	lea	(DST).l,a0
	lea	(EXP).l,a1
	moveq	#15,d2
.c:	move.l	(a0)+,d0
	move.l	(a1)+,d1
	cmp.l	d1,d0
	bne	fail
	dbf	d2,.c
	rts
