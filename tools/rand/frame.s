; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: the fixed part of the random programs of tools/rand/gen.py: vectors, handlers, tables.  gen.py assembles it
; once and puts code, data, lengths and the second vector table over it.
; An exception whose stacked PC is that of the instruction itself goes on behind it: `lens` has the length of every
; instruction of `code`, in words.  The handlers of the FPU's exceptions throw its frame away.
lens	equ	$20000			; one byte for each word of code
code	equ	$10000
ANS	equ	$0300F172		; +irq=rand: level answered; 8, 0: raise more, no more (a DTT0 region that is never cached)

	org	0
	dc.l	$3000,start
	dc.l	h_acc,h_skip,h_skip,h_rte,h_rte,h_rte,h_skip,h_rte,h_skip,h_line_f	; 2 to 11
	dc.l	bad,bad,h_skip,bad
	rept	9
	dc.l	bad
	endr
	dc.l	h_1,h_2,h_3,h_4,h_5,h_6,h_7
	dc.l	h_super						; TRAP #0: supervisor, ISP, nothing masked
	rept	15
	dc.l	h_rte
	endr
	dc.l	h_bsun,h_fp,h_fp,h_fp,h_fp,h_fp,h_fp,h_fp	; 48 to 55
	rept	200
	dc.l	bad
	endr

	org	$400
start:	move.l	#$0300C040,d0
	movec	d0,dtt0
	jmp	(code).l

h_acc:	btst	#2,12(sp)		; SSW.ATC: a protected region, before the instruction has done anything
	bne.s	h_prot
	btst	#0,12(sp)		; SSW.RW: a read; else a store that has left its instruction
	bne.s	h_skip
h_rte:	rte
h_prot:	cmp.l	#$6000,20(sp)		; the stack: no return address may be missing, so protect no more and do it again
	bcc.s	h_skip
	move.l	d0,-(sp)
	moveq	#0,d0
	movec	d0,dtt1
	move.l	(sp)+,d0
	rte
h_line_f:
	btst	#5,6(sp)		; format 2: an unimplemented FPU instruction, the PC is the next one's
	bne.s	h_fp
h_skip:	movem.l	d0/a0,-(sp)
	move.l	10(sp),d0
	sub.l	#code,d0
	cmp.l	#$E000,d0
	bcc.s	h_out
	lsr.l	#1,d0
	add.l	#lens,d0
	move.l	d0,a0
	moveq	#0,d0
	move.b	(a0),d0
	beq.s	bad			; no instruction starts there
	add.l	d0,d0
	add.l	d0,10(sp)
	movem.l	(sp)+,d0/a0
	rte
h_out:	cmp.l	#$F0000,d0		; a jump to where no memory is
	bcs.s	bad
	move.l	a4,10(sp)
	movem.l	(sp)+,d0/a0
	rte
bad:	movem.l	10(sp),d0/a0
	move.w	#1,($0300F100).l
	move.w	#$BAD0,($0300F102).l
	bra.s	*
h_bsun:	bsr.s	drop			; the PC is that of the FBcc
	bra.s	h_skip
h_fp:	bsr.s	drop
	rte
drop:	move.l	a0,-(sp)
	move.l	sp,a0
	fsave	-(sp)
	move.l	a0,sp
	move.l	(sp)+,a0
	rts
h_super: move.w	#$2000,(sp)
	rte

irq	macro
h_\1:	move.w	#\1,(ANS).l
	rte
	endm
	irq	1
	irq	3
	irq	6
	irq	7
h_4:	movem.l	d0-d3/a0-a1,-(sp)
	move.w	#4,(ANS).l
	mulu.l	d1,d2
	movem.l	(sp)+,d0-d3/a0-a1
	rte
task	macro				; a task switch as far as the FPU goes
h_\1:	move.w	#\1,(ANS).l
	fsave	-(sp)
	fmovem.x fp0-fp7,-(sp)
	fmovem.l fpcr/fpsr/fpiar,-(sp)
	clr.l	-(sp)
	frestore (sp)+
	fmove.l	#3,fp0
	fdiv.l	#7,fp0
	fmove.x	fp0,fp1
	fmovem.l (sp)+,fpcr/fpsr/fpiar
	fmovem.x (sp)+,fp0-fp7
	frestore (sp)+
	rte
	endm
	task	2
	task	5
