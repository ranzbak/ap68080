; SPDX-License-Identifier: GPL-2.0-or-later
; FSAVE writes a NULL frame until the FPU has been used (since reset, or since FRESTORE of a NULL frame).  Every instruction that is none
; of the conditional ones uses it, also when it moves no FP number: M68000PRM FSAVE, MC68040UM 9.8.
; Failure: the number of the case; the frame's long word goes to $F104.
	org	0
	dc.l	$3000,start
	rept	9
	dc.l	bad
	endr
	dc.l	h_f
	rept	244
	dc.l	bad
	endr
	org	$400
buf	equ	$3100
NULL	equ	0
IDLE	equ	$41000000

t	macro				; \1 case, \2 frame; the instruction stands between t and e
	moveq	#\1,d7
	move.l	#\2,d6
	clr.l	-(sp)
	frestore (sp)+
	endm
e	macro
	bsr	check
	endm

start:	lea	buf,a0
	moveq	#1,d7
	moveq	#NULL,d6
	e				; nothing since reset
	moveq	#2,d7
	move.l	#IDLE,d6
	fmovem.x fp0-fp7,(a0)		; the first one since reset
	e
	t	3,IDLE
	fmovem.x (a0),fp3
	e
	t	4,IDLE
	moveq	#0,d0
	fmovem.x d0,(a0)		; an empty list
	e
	t	5,IDLE
	fmove.l	fpcr,d0
	e
	t	6,IDLE
	fmove.l	fpiar,a1
	e
	t	7,IDLE
	fmove.l	fpsr,(a0)
	e
	t	8,IDLE
	fmovem.l fpcr/fpsr/fpiar,(a0)
	e
	t	9,IDLE
	moveq	#0,d0
	fmove.l	d0,fpcr
	e
	t	10,IDLE
	fmovem.l (a0),fpcr/fpsr/fpiar
	e
	t	11,IDLE
	fmove.x	fp0,(a0)
	e
	t	12,IDLE
	fmove.d	fp0,(a0)
	e
	t	13,IDLE
	fmove.s	fp0,d0
	e
	t	14,IDLE
	fmove.l	fp0,d0
	e
	t	15,IDLE
	fmove.l	#1,fp0
	e
	t	16,IDLE
	ftst.x	fp0
	e
	t	17,NULL
	fnop
	e
	t	18,NULL
	fbeq	*+4
	fseq	d0
	ftrapeq
	moveq	#3,d0
	fdbt	d0,*
	e
	t	19,NULL
	dc.w	$F200,$2000		; no such command: F-line
	e
	t	20,IDLE
	dc.w	$F200,$580A		; FATAN.B D0,FP0
	fmove.l	#1,fp0
	e
	t	21,IDLE
	dc.w	$F208,$580A		; FATAN.B A0: unimplemented, and no place for the operand: no frame
	e
	move.w	#$600D,$F102
s:	bra.s	s
bad:	move.w	d7,$F100
	move.w	#$BAD0,$F102
	bra.s	s
check:	fsave	-(sp)
	move.l	(sp),$F104
	cmp.l	(sp)+,d6
	bne	bad
	rts
h_f:	btst	#5,6(sp)		; format 2 stacks the next instruction
	bne.s	.r
	addq.l	#4,2(sp)
.r:	rte
