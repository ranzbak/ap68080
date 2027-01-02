; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: a store over a line end, where there is no memory: two bus errors, some clocks apart (doc/MEMORY.md section 4).  Whatever
; else asks for the instruction boundary in between (an interrupt, a changed instruction cache), both are access errors with
; a frame of their own; the second is no double fault.  (The model alone makes one of the two, so the number is not tested.)
; Found by tools/rand/gen.py (seed 922).
;
;   1-128    an interrupt 1 to 128 clocks after the store: the access errors, one interrupt
;   201-216  CINVL 0 to 15 instructions behind the store: the access errors
;   301-304  FMOVEM.X (A2),FP0/FP1 whose second register lies where no memory is, a list and a list in D3, and FMOVEM.X FP0/FP1,-(A2)
;            into a protected region: the fault address (the first byte of a register, with -(An) of the lowest one), FP1 as it was
;   305  a MOVEM that has got its first word from the store in front of it, whose error stops it: only for lock step (seed 4855)
;   306-308  FMOVE.L, .W and .B FP2 to a protected region (T080): the instruction has not begun, so FPSR has none of its bits and FPIAR not its address
;            (found by tools/rand/gen.py, seed 294: the FPU has made the number long before the store fails)
;   309-314  the same for FMOVE.S (inexact), .D and .X (T081), with FPSR's exception byte 0 and all ones; behind each, two stores that are done: FPSR has their status, not that of the one that failed
;   998      an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
IPLREG	equ	$F110
IPLDLY	equ	$F148
NOMEM	equ	$0AC96B7E

	org	0
	dc.l	$3400,start,h_acc
	rept	23
	dc.l	unexp
	endr
	dc.l	h_irq				; 26
	rept	229
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$80008000,d0
	cinva	bc
	movec	d0,cacr
	lea	(NOMEM).l,a0
	lea	(IPLDLY).l,a1
	moveq	#0,d7
.irq:	addq.l	#1,d7
	moveq	#0,d5				; access errors
	moveq	#0,d6				; interrupts
	move.w	#$2000,sr
	move.w	d7,(a1)
	clr.l	(a0)
	moveq	#63,d0
.w:	tst.l	d6
	bne.s	.w1
	dbf	d0,.w
	bra	fail				; (it did not come)
.w1:	nop
	tst.w	d5
	beq	fail
	cmp.w	#1,d6
	bne	fail
	cmp.w	#128,d7
	bne.s	.irq

	move.w	#$2700,sr
	move.w	#201,d7
	lea	(.i0+32).l,a2
.ci:	moveq	#0,d5
	clr.l	(a0)
	jmp	(a2)
.i0:	rept	16
	addq.l	#1,d4
	endr
	cinvl	ic,(a3)
	addq.l	#1,d4
	nop
	tst.w	d5
	beq	fail
	addq.w	#1,d7
	subq.l	#2,a2
	cmp.w	#217,d7
	bne.s	.ci

	lea	(.r1,pc),a5
	fmove.w	#7,fp1
	move.w	#301,d7
	lea	($03FFFFF4).l,a2
	fmovem.x (a2),fp0/fp1
	bra	fail
.r1:	cmp.l	#$04000000,d1
	bne	fail
	fcmp.w	#7,fp1
	fbne	fail
	addq.w	#1,d7
	lea	(.r2,pc),a5
	move.l	#$C0,d3
	fmovem.x (a2),d3
	bra	fail
.r2:	cmp.l	#$04000000,d1
	bne	fail
	fcmp.w	#7,fp1
	fbne	fail
	addq.w	#1,d7
	move.l	#$0200C004,d0
	movec	d0,dtt1
	lea	(.r3,pc),a5
	lea	($02000101).l,a2
	fmovem.x fp0/fp1,-(a2)
	bra	fail
.r3:	cmp.l	#$020000E9,d1
	bne	fail
	addq.w	#1,d7
	lea	(.r4,pc),a5
	move.l	#$03,d3
	fmovem.x d3,-(a2)
	bra	fail
.r4:	cmp.l	#$020000E9,d1
	bne	fail
	cmp.l	#$02000101,a2
	bne	fail
	addq.w	#1,d7
	lea	($006C21C8).l,a0
	lea	(.r5,pc),a5
	moveq	#-1,d0
	move.l	d4,($3000).w			; (they keep the bus busy: the error comes late)
	move.l	d4,($3010).w
	move.l	d4,($3020).w
	clr.l	(-2,a0)
	movem.w	(a0),d0/d3-d4/a3-a4
	bra	fail
.r5:	nop
	fmove.s	#1.5,fp2
	lea	($02000100).l,a0
ist	macro				; format, FPn, FPSR
	addq.w	#1,d7
	lea	(.s\@,pc),a5
	fmove.l	#\3,fpsr
	fmove.l	#$1234,fpiar
	fmove.\1	\2,(a0)
	bra	fail
.s\@:	fmove.l	fpsr,d0
	fmove.l	fpiar,d3
	cmp.l	#\3,d0
	bne	fail
	cmp.l	#$1234,d3
	bne	fail
	cmp.l	a0,d1
	bne	fail
	endm
	ist	l,fp2,0
	ist	w,fp2,0
	ist	b,fp2,0
	fmove.x	#1,fp3
	fdiv.x	#3,fp3
done	macro				; two stores, the second exact: FPSR has INEX2 of the first in AINEX only; then the inexact one alone
	fmove.l	#0,fpsr
	fmove.s	fp3,($3000).w
	fmove.s	fp2,($3004).w
	fmove.l	fpsr,d0
	cmp.l	#$8,d0
	bne	fail
	fmove.l	#0,fpsr
	fmove.d	fp2,($3000).w
	fmove.l	fpsr,d0
	tst.l	d0
	bne	fail
	fmove.s	fp3,($3004).w
	fmove.l	fpsr,d0
	cmp.l	#$208,d0
	bne	fail
	endm
	rept	2
	ist	s,fp3,$FF00*(REPTN&1)
	done
	ist	d,fp3,$FF00*(REPTN&1)
	done
	ist	x,fp3,$FF00*(REPTN&1)
	done
	endr

	move.w	#$600D,(DONEREG).l
	bra	*

h_acc:	cmp.w	#$7008,(6,sp)
	bne	unexp
	addq.l	#1,d5
	cmp.w	#300,d7
	bls.s	.r
	move.l	(20,sp),d1			; FA
	move.l	a5,(2,sp)
.r:	rte
h_irq:	move.w	#0,(IPLREG).l
	addq.l	#1,d6
	rte

unexp:	move.w	#998,d7
fail:	move.w	d7,(FAILREG).l
	bra	*
