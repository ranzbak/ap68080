; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080 (T029): stores of the FPU to a write-protected region (T020), each behind operations that run beside the CPU: one access error
; each, nothing done twice, the operations in front of it done.  FMOVEM to -(An) is left out: the EA in its frame differs from the model.
; assembled with vasmm68k_mot -Fbin -m68040 -no-opt; in lock step with the model (tb/run_lock.sh)
	org	0
	dc.l	$B000,start,h_ae
	rept	253
	dc.l	bad
	endr
	org	$400
start:	move.l	#$0100C040,d0
	movec	d0,dtt1
	move.l	#$80008000,d0
	movec	d0,cacr
	lea	$0200A000,a0
	moveq	#0,d6
	fmove.l	#0,fpcr
	fmove.l	#3,fp0
	fmove.l	#1,fp1
	fmove.s	#1.25,fp2
	fmove.l	#7,fp3
	moveq	#30,d7
.l:
prot	macro
	move.l	#$0200C004,d0
	movec	d0,dtt0
	fadd.x	fp0,fp1
	fmul.x	fp2,fp3
	endm
	prot
	fmove.s	fp1,(a0)
	fadd.s	(a0),fp2
	prot
	fdiv.x	fp2,fp4
	fmove.d	fp3,8(a0)
	fadd.d	8(a0),fp1
	prot
	fmove.x	fp3,(a0)+
	fsub.x	-12(a0),fp3
	prot
	lea -36(a0),a0
	fmovem.x fp1-fp3,(a0)
	fmovem.x (a0),fp4-fp6
	prot
	move.l	d7,(a0)
	fadd.l	(a0),fp0
	fmove.s	fp0,d3
	prot
	fmove.l	fpsr,(a0)
	fmove.l	(a0),fpsr
	prot
	fsave	-(a0)
	frestore (a0)+
	lea	$0200A000,a0
	fdiv.s	#3.7,fp3
	fdiv.s	#40.7,fp1
	dbra	d7,.l
	cmp.l	#7*31,d6
	bne	bad
	move.w	#$600D,($F102).l
	bra.s	*
bad:	move.w	d6,($F100).l
	bra.s	*
h_ae:	addq.l	#1,d6
	move.l	d0,-(sp)
	move.l	#$0200C020,d0
	movec	d0,dtt0
	move.l	(sp)+,d0
	rte
