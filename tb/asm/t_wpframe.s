; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: the frame of a store into a region that DTT1 protects, for the stores whose transfer code is not that of the mode:
; MOVES (SSW.TM is the bus's 1 or 5, for every DFC: doc/ISA.md 4.1) and the store of MOVE16 (a long word of its own: C23).
; And where there is no memory in the region either: the protection is reported in front of the bus error of the read.
; Found by tools/rand/gen.py (seeds 20, 36, 40, 44, 122, 163).
;
;   1-8   MOVES.L with DFC 0 to 7: SSW, fault address
;   9     MOVE16 (A0)+,(A1)+: SSW, fault address, both registers as they were
;   10    AND.L #,(An): a write (RW clear), no bus error
;   11    the same, its second word in the region, its first in memory: SSW.MA too
;   12    FMOVE.P FP0,(An)+: the access error, not vector 55 (MC68040UM table 8-4); An as it was
;   13    FSNGLE (An) with BSUN enabled and a NaN: the access error, not vector 48; FPSR as it was (seed 4388)
;   98    an unexpected exception; 99: no exception

FAILREG	equ	$F100
DONEREG	equ	$F102
REG	equ	$02000000			; protected for both modes; no memory there

	org	0
	dc.l	$3400,start,h_acc
	rept	253
	dc.l	unexp
	endr

	org	$400
start:	move.l	#REG|$C004,d0
	movec	d0,dtt1
	lea	(REG+$14).l,a1
	moveq	#0,d6
.loop:	movec	d6,dfc
	move.l	d6,d7
	addq.l	#1,d7
	lea	(.next,pc),a5
	moves.l	d0,(a1)
	moveq	#99,d7
	bra	fail
.next:	move.w	d6,d5
	and.w	#4,d5
	or.w	#$0401,d5			; ATC, a write, long, TT 0, TM 1 or 5
	cmp.w	d5,d1
	bne	fail
	cmp.l	a1,d2
	bne	fail
	addq.l	#1,d6
	cmp.w	#8,d6
	bne.s	.loop

	moveq	#9,d7
	lea	(buf).l,a0
	lea	(REG+$20).l,a1
	lea	(.m16,pc),a5
	move16	(a0)+,(a1)+
	moveq	#99,d7
	bra	fail
.m16:	cmp.w	#$0405,d1
	bne	fail
	cmp.l	#REG+$20,d2
	bne	fail
	cmp.l	#REG+$20,a1
	bne	fail
	cmp.l	#buf,a0
	bne	fail

	moveq	#10,d7
	lea	(REG+$30).l,a1
	lea	(.and,pc),a5
	and.l	#$12345678,(a1)
	bra	fail
.and:	cmp.w	#$0405,d1
	bne	fail
	cmp.l	a1,d2
	bne	fail
	moveq	#11,d7
	move.l	#$0400C004,d0
	movec	d0,dtt1
	lea	($03FFFFFE).l,a1
	lea	(.ma,pc),a5
	and.l	#$12345678,(a1)
	bra	fail
.ma:	cmp.w	#$0C05,d1
	bne	fail
	cmp.l	a1,d2
	bne	fail
	moveq	#12,d7
	lea	($04000000).l,a1
	lea	(.pack,pc),a5
	fmove.p	fp0,(a1)+{#3}
	bra	fail
.pack:	cmp.w	#$0405,d1
	bne	fail
	cmp.l	#$04000000,d2
	bne	fail
	cmp.l	d2,a1
	bne	fail
	moveq	#13,d7
	fmove.l	#$8000,fpcr
	fmove.l	#$01000000,fpsr
	lea	(.bsun,pc),a5
	fsngle	(a1)
	bra	fail
.bsun:	cmp.w	#$0425,d1
	bne	fail
	fmove.l	fpsr,d0
	cmp.l	#$01000000,d0
	bne	fail
	move.w	#$600D,(DONEREG).l
	bra.s	*

h_acc:	move.w	12(sp),d1
	move.l	20(sp),d2
	lea	60(sp),sp
	jmp	(a5)

unexp:	moveq	#98,d7
fail:	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

	cnop	0,16
buf:	dc.l	1,2,3,4
