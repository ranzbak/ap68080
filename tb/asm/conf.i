; SPDX-License-Identifier: GPL-2.0-or-later
; Frame of t_conf_c*.s: a row of doc/ISA.md section 6 as a 68040 (X080 = 0) and as a 68080, in one program.  Every check has
; both expectations; bit 3 of $F2E8 (the bench's X080) picks.  An instruction runs through RTE, with the registers as the
; program set them, and always ends in an exception: its own or the TRAP #0 behind it.
; Failure: the check's number, counted from 1; $F104 logs what was compared and what was wanted.
FAILREG	equ	$F100
DONEREG	equ	$F102
LOGREG	equ	$F104
SSTK	equ	$B800
USTK	equ	$B000
BUF	equ	$C000			; for the programs
regs	equ	$A000			; D0-D7, A0-A6 behind the instruction
rusp	equ	$A03C
rssp	equ	$A040
fsr	equ	$A044			; its frame: SR, format and vector, PC, long word at 8
fvec	equ	$A046
fpc	equ	$A048
fea	equ	$A04C
ret	equ	$A050
num	equ	$A054
x80	equ	$A056			; 0: a 68040
RAN	equ	$0080			; TRAP #0

	org	0
	dc.l	SSTK,start0
	rept	254
	dc.l	exc
	endr

; SR; instruction; as a 68040: format and vector, stacked PC minus the instruction's address, stacked SR; as a 68080: the same
run	macro
	move.l	#.r\@,(ret).l
	lea	(SSTK).l,sp
	clr.w	-(sp)
	move.l	#.i\@,-(sp)
	move.w	#\1,-(sp)
	rte
.i\@:	\2
	trap	#0
	dc.w	$4AFC
.r\@:	bsr	pick
	dc.w	\3,\4,\5,\6,\7,\8
	dc.l	.i\@
	endm
; address of a long word, what it is on a 68040, on a 68080
want	macro
	move.l	(\1).l,d0
	bsr	cmpl
	dc.l	\2,\3
	endm

	org	$400
exc:	movem.l	d0-d7/a0-a6,(regs).l
	move.l	usp,a0
	move.l	a0,(rusp).l
	move.l	sp,(rssp).l
	move.w	(sp),(fsr).l
	move.l	2(sp),(fpc).l
	move.w	6(sp),(fvec).l
	move.l	8(sp),(fea).l
	move.w	#$2700,sr
	lea	(SSTK).l,sp
	move.l	(ret).l,a0
	jmp	(a0)

cmpl:	addq.w	#1,(num).l
	move.l	(sp)+,a0
	move.l	(a0)+,d1
	move.l	(a0)+,d2
	tst.w	(x80).l
	beq.s	.x
	move.l	d2,d1
.x:	cmp.l	d1,d0
	bne	fail
	jmp	(a0)

pick:	addq.w	#1,(num).l
	move.l	(sp)+,a0
	move.l	a0,a1
	tst.w	(x80).l
	beq.s	.x
	addq.l	#6,a1
.x:	moveq	#0,d0
	moveq	#0,d1
	move.w	(fvec).l,d0
	move.w	(a1)+,d1
	cmp.l	d1,d0
	bne	fail
	move.w	(a1)+,d1
	move.l	(fpc).l,d0
	sub.l	12(a0),d0
	ext.l	d1
	cmp.l	d1,d0
	bne	fail
	moveq	#0,d1
	moveq	#0,d0
	move.w	(a1)+,d1
	move.w	(fsr).l,d0
	cmp.l	d1,d0
	bne	fail
	jmp	16(a0)

fail:	move.l	d0,(LOGREG).l
	move.l	d1,(LOGREG).l
	move.w	(num).l,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*
pass:	move.w	#$600D,(DONEREG).l
	bra	*

start0:	clr.w	(num).l
	move.l	($F2E8).l,d0
	and.w	#8,d0
	move.w	d0,(x80).l
	lea	(USTK).l,a0
	move.l	a0,usp
	bra	start
