; SPDX-License-Identifier: GPL-2.0-or-later
; T087: a BANK prefix in front of any instruction of the 128-bit AMMX is not correct (doc/ISA.md section 8, row 11): vector 4, the PC of the prefix, and nothing is done.
; All 256 codes behind $FExx and $FFxx with a V register, a0 and (a0)+, and all moves between CAS, CMP2 and CHK2 (the critic's x_bank.s).  For comparison CAS.L.
; Failure number: 1 another PC, 2 no trap or another vector, 3 a register or the memory has changed.
MEM	equ	$30000
	org	0
	dc.l	$1F000,start
	dcb.l	2,unexp
	dc.l	h4
	dcb.l	251,unexp
	org	$20000
bk	macro				; operation word, second word
	dc.w	BP,\1,\2
	nop
	endm
start:	lea	(MEM).l,a0
	lea	(MEM+$100).l,a1
	lea	(MEM).l,a2
	move.l	#$11223344,d0
	moveq	#127,d1
.f:	move.l	d0,(a2)+
	dbra	d1,.f
	lea	(first).l,a5
BP	set	$7104
first:	bk	$0ED0,$0001		; CAS.L d1,d0,(a0)
	rept	2
i	set	0
	rept	256
	bk	$FE00,i
	bk	$FE10,i
	bk	$FF18,$1100+i
i	set	i+1
	endr
	; VMOVE8, VMOVE16, .BM, .WM: memory to memory, one register twice, to and from a V register
	bk	$0ED8,$4419
	bk	$0ED0,$5411
	bk	$0ED8,$5418
	bk	$0EE0,$C411
	dc.w	BP,$0EE8,$D419,0		; (with an extension word, so no nop)
	bk	$0ED0,$5401
	bk	$0EC1,$5410
	bk	$0EC1,$C411
	bk	$0EC1,$4410
	bk	$0ED0,$4401
	; the counted ones
	bk	$04D0,$0411
	bk	$0AD8,$0419
	bk	$0CD0,$0411
	bk	$04C1,$0411
	bk	$0AC1,$0411
	bk	$0CC1,$0411
	bk	$04D0,$0401
BP	set	$7908			; (third operand's bits)
	endr
last:	moveq	#3,d7
	cmp.l	#MEM,a0
	bne	fail
	cmp.l	#MEM+$100,a1
	bne	fail
	lea	(MEM).l,a2
	moveq	#127,d1
.c:	cmp.l	(a2)+,d0
	bne	fail
	dbra	d1,.c
	moveq	#2,d7
	cmp.l	#last,a5
	bne	fail
	move.w	#$600D,($F102).l
	stop	#$2700
h4:	moveq	#1,d7
	cmp.l	2(sp),a5
	bne	fail
	addq.l	#8,a5
	move.l	a5,2(sp)
	rte
unexp:	moveq	#2,d7
fail:	move.w	d7,($F100).l
	move.w	#$BAD0,($F102).l
	stop	#$2700
