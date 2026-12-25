; AP68080 (T017): double faults that need no bus error, and the RESET instruction.  The bench answers a halt with a reset
; ($F158 says how many times) and counts the resets in $F15A.
;   1  an address error whose vector is odd did not halt the core
;   2  RESET: the instruction behind it did not run, or changed a register or the flags
;   3  an interrupt that came during RESET was not taken behind it (its PC: only lock step sees whether it is right)
;   4  traced RESET: no trace, or its PC or address is wrong
;   5  a TRAP with a write-protected stack: no halt, or something was written
;   99 an unexpected exception

FAILREG	equ	$F100
DONEREG	equ	$F102
IPLREG	equ	$F110
IPLDLY	equ	$F148
HALTRST	equ	$F158
HALTCNT	equ	$F15A

pc_irq	equ	$3600
pc_tr	equ	$3604
ad_tr	equ	$3608

	org	0
	dc.l	$3400,start
	rept	7
	dc.l	unexp
	endr
	dc.l	h_trace			; 9
	rept	16
	dc.l	unexp
	endr
	dc.l	h_irq2			; 26
	rept	229
	dc.l	unexp
	endr

	org	$400
start:	move.l	#unexp,($C).l
	tst.w	(HALTCNT).l
	bne	phase1
	; RESET
	move.w	#$2700,sr
	move.l	#$1234,d1
	move.w	#1,($3610).l		; a store in front of it
	move.w	#$15,ccr
	reset
	move.w	sr,d0
	cmp.w	#$2715,d0
	bne	fail2
	cmp.l	#$1234,d1
	bne	fail2
	clr.l	(pc_irq).l
	move.w	#60,(IPLDLY).l
	move.w	#$2000,sr
	reset
r1:	moveq	#99,d0
.w:	tst.l	(pc_irq).l
	dbne	d0,.w
	beq	fail3
	move.w	#$A000,sr
r2:	reset
r3:	move.w	#$2000,sr
	cmp.l	#r3,(pc_tr).l
	bne	fail4
	cmp.l	#r2,(ad_tr).l
	bne	fail4
	; the double fault
	move.w	#1,(HALTRST).l
	move.l	#unexp+1,($C).l
	lea	(unexp+1).l,a0
	jmp	(a0)
	bra	fail1
	; no frame can be written: the supervisor stack is write protected by DTT0 (T020)
phase1:	cmp.w	#1,(HALTCNT).l
	bne.s	phase2
	move.l	#unexp,($C).l
	move.w	#2,(HALTRST).l
	clr.l	($37FC).l
	clr.l	($37F8).l
	move.l	#$0200C004,d0
	movec	d0,dtt0
	lea	($02003800).l,a7
	trap	#0
	bra	fail5
phase2:	tst.l	($37FC).l
	bne	fail5
	tst.l	($37F8).l
	bne	fail5
	move.w	#$600D,(DONEREG).l
	bra	*

fail1:	moveq	#1,d7
	bra.s	fail
fail2:	moveq	#2,d7
	bra.s	fail
fail3:	moveq	#3,d7
	bra.s	fail
fail4:	moveq	#4,d7
	bra.s	fail
fail5:	moveq	#5,d7
	bra.s	fail
unexp:	moveq	#99,d7
fail:	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*

h_irq2:	move.w	#0,(IPLREG).l
	move.l	2(sp),(pc_irq).l
	rte
h_trace:
	tst.l	(pc_tr).l		; the first one: RESET's
	bne.s	.x
	move.l	2(sp),(pc_tr).l
	move.l	8(sp),(ad_tr).l
.x:	rte
