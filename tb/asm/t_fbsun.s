; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: BSUN is taken in front of the conditional (MC68040UM 9.7.1, a pre-instruction exception), so FScc and FDBcc have
; written nothing: no destination, no memory, no address register, no counter.  Found by tools/rand/gen.py (seeds 20, 28).
;
;   1-5   FSNGLE, all bits of the destination kept: Dn, (An), (An)+, -(An), (d16,An)
;   6     FDBcc: the counter
;   7     the same FSNGLE without the enable bit does write
;   8     an exception that waits (overflow, enabled) is taken in front of the illegal FPU word behind it, whose own comes
;         when it is there again (MC68040UM table 8-4: priority 2 and 3; seeds 14, 36, 50)
;   9     FATAN.X D0, FETOX.D D0 (no place for that operand, no instruction of the FPU): line F, FPSR as it was (seed 2186)
;   98    an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102

check	macro				; number, D or A register, value, memory expected
	cmp.l	#1,d6
	bne	fail_\1
	cmp.l	#\3,\2
	bne	fail_\1
	cmp.l	#$11223344,(buf).l
	bne	fail_\1
	clr.l	d6
	endm

	org	0
	dc.l	$3400,start,unexp,unexp,h_ill
	rept	6
	dc.l	unexp
	endr
	dc.l	h_fl				; 11
	rept	36
	dc.l	unexp
	endr
	dc.l	h_bsun				; 48
	rept	4
	dc.l	unexp
	endr
	dc.l	h_ovfl				; 53
	rept	202
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$11223344,(buf).l
	clr.l	d6
	fmove.l	#$8000,fpcr			; BSUN enabled
	fmove.l	#$01000000,fpsr			; NAN
	move.l	#$55667788,d1
	fsngle	d1
	check	1,d1,$55667788
	lea	(buf).l,a1
	fsngle	(a1)
	check	2,a1,buf
	fsngle	(a1)+
	check	3,a1,buf
	addq.l	#1,a1
	fsngle	-(a1)
	check	4,a1,buf+1
	fsngle	(1,a1)
	check	5,a1,buf+1
	move.l	#$00010003,d2
	fdbngle	d2,fail_6
	check	6,d2,$00010003
	fmove.l	#0,fpcr
	fsngle	d1
	cmp.l	#$556677FF,d1
	bne	fail_7
	tst.l	d6
	bne	fail_7
	fmove.l	#$1000,fpcr			; 8
	fmove.l	#0,fpsr
	fmove.x	(big).l,fp0
	fmul.x	fp0,fp0
	dc.w	$F200,$007F
	cmp.l	#$00530004,d6
	bne	fail_8
	fmove.l	#0,fpcr				; 9
	fmove.l	#$0208,fpsr
	clr.l	d6
	dc.w	$F200,$480A
	dc.w	$F200,$5490
	cmp.l	#2,d6
	bne	fail_9
	fmove.l	fpsr,d0
	cmp.l	#$0208,d0
	bne	fail_9
	move.w	#$600D,(DONEREG).l
	bra.s	*

h_bsun:	fsave	-(sp)				; go on behind the conditional, all but FScc (d16,An) and FDBcc two words long
	frestore (sp)+
	fmove.l	#$01000000,fpsr
	addq.l	#1,d6
	move.l	([2,sp]),d5			; its two words
	addq.l	#4,2(sp)
	swap	d5
	and.w	#$38,d5
	cmp.w	#$28,d5
	beq.s	.w3
	cmp.w	#$08,d5
	bne.s	.w2
.w3:	addq.l	#2,2(sp)
.w2:	rte

h_ovfl:	fsave	-(sp)
	lea	$3400-8,sp			; (the frame is thrown away)
	move.w	#$53,d6
	swap	d6
	rte
h_fl:	addq.l	#1,d6
	rte
h_ill:	addq.l	#4,d6
	addq.l	#4,2(sp)
	rte

fail_1:	moveq	#1,d7
	bra.s	fail
fail_2:	moveq	#2,d7
	bra.s	fail
fail_3:	moveq	#3,d7
	bra.s	fail
fail_4:	moveq	#4,d7
	bra.s	fail
fail_5:	moveq	#5,d7
	bra.s	fail
fail_6:	moveq	#6,d7
	bra.s	fail
fail_7:	moveq	#7,d7
	bra.s	fail
fail_8:	moveq	#8,d7
	bra.s	fail
fail_9:	moveq	#9,d7
	bra.s	fail
unexp:	moveq	#98,d7
fail:	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

	cnop	0,16
buf:	dc.l	0
big:	dc.l	$7FFE0000,$80000000,0
