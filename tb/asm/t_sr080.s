; AP68080 (T017): SR in both settings of X080 (doc/ISA.md sections 3 and 4; the bench's $F2E8 bit 3 says which).
; With the 68080's part bit 11 is stored, and user mode may read SR, set and clear bit 11 and read control registers; a plain
; 68040 has none of it.  Every instruction is run in user mode, the handler counts privilege violations and skips it.
;   1  bit 11 after MOVE to SR, or in a frame, or after RTE     n: the n-th user mode instruction trapped, or did not
FAILREG	equ	$F100
DONEREG	equ	$F102
OPTS	equ	$F2E8
npriv	equ	$3600
skip	equ	$3604
fsr	equ	$3608

	org	0
	dc.l	$3400,start
	rept	6
	dc.l	unexp
	endr
	dc.l	h_priv			; 8
	rept	23
	dc.l	unexp
	endr
	dc.l	h_super			; 32
	dc.l	h_look			; 33
	rept	222
	dc.l	unexp
	endr

	org	$400
start:	move.l	(OPTS).l,d6
	and.l	#8,d6			; 0: a 68040
	move.l	#$3C00,a0
	move.l	a0,usp
	moveq	#1,d7
	move.w	#$2700,sr
	move.w	#$FFFF,d0
	and.w	#$2FFF,d0
	move.w	d0,sr
	move.w	sr,d1
	move.w	#$271F,d2
	bsr	want
	cmp.w	d2,d1
	bne	fail
	trap	#1			; the frame has it, RTE brings it back
	move.w	sr,d1
	and.w	#$0F00,d1
	move.w	#$0700,d2
	bsr	want
	cmp.w	d2,d1
	bne	fail
	move.w	(fsr).l,d1
	and.w	#$0F00,d1
	cmp.w	d2,d1
	bne	fail

; name, vector expected with and without the 68080's part (1: privilege violation)
user	macro
	addq.l	#1,d7
	clr.w	(npriv).l
	lea	.e\@(pc),a0
	move.l	a0,(skip).l
	move.w	#$0015,sr
	\1
.e\@:	trap	#0
	tst.l	d6
	beq.s	.o\@
	cmp.w	#\2,(npriv).l
	bne	fail
	bra.s	.x\@
.o\@:	cmp.w	#\3,(npriv).l
	bne	fail
.x\@:
	endm
	user	<move.w sr,d1>,0,1			; 2
	user	<move.w sr,(usp0).l>,0,1
	user	<ori.w #$0800,sr>,0,1
	move.w	(fsr).l,d1
	and.w	#$0F00,d1
	moveq	#0,d2
	bsr	want
	cmp.w	d2,d1
	bne	fail
	user	<andi.w #$F7FF,sr>,0,1			; 5
	user	<ori.w #$0801,sr>,1,1
	user	<andi.w #$FFFF,sr>,1,1
	user	<eori.w #$0800,sr>,1,1
	user	<move.w d1,sr>,1,1
	user	<movec vbr,d1>,0,1			; 10
	user	<movec d1,vbr>,1,1
	user	<movec cacr,d1>,0,1
	user	<move.w ccr,d1>,0,0
	user	<move.l usp,a1>,1,1
	user	<stop #$2000>,1,1			; 15
	user	reset,1,1
	user	rte,1,1
	user	nop,0,0
	move.w	#$600D,(DONEREG).l
	bra	*
usp0	equ	$3B00

want:	tst.l	d6
	beq.s	.x
	or.w	#$0800,d2
.x:	rts

h_priv:	addq.w	#1,(npriv).l
	move.l	(skip).l,2(sp)
	rte
h_super:
	move.w	(sp),(fsr).l
	or.w	#$2000,(sp)
	and.w	#$FFE0,(sp)
	rte
h_look:	move.w	(sp),(fsr).l
	rte
unexp:	moveq	#99,d7
fail:	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*
