; AP68040-60: interrupts and bus errors inside the AMMX instructions that take
; more than one step (PMUL, BSEL, VPERM, STOREM, MACL, BFLYW, TRANS, PACK, UNPACK)
; assembled with vasmm68k_mot -Fbin -m68040
;
; Those keep something between their steps (the products, the masked operand,
; the byte mask) or change something only once (An, an accumulator).  The
; exception handlers here use the same instructions, so whatever is left
; from the interrupted one is overwritten.
;   1..200  an interrupt this many clocks after it is asked for, the
;           sequence of them all running
;   301..   a bus error on one of the operand's long words ($F140, armed
;           through $F142), the handler returns with RTE; from 311 on MOVE16
; Expected values: sw/ammxtest/gen.py's functions (the PRM), on A and B.
; Without the unit: passes at once.

FAILREG	equ	$F100
DONEREG	equ	$F102
STK	equ	$B800
OPA	equ	$C000			; A twice, around it 8 bytes
DST	equ	$C020

A_H	equ	$81234567
A_L	equ	$89ABCDEF
B_H	equ	$F00F7FFF
B_L	equ	$80015AA5

imm	macro				; load #\2_\3,E register \1 (0-7)
	dc.w	$FE3C|(((\1+8)&16)<<2),(((\1+8)&15)<<8)|1
	dc.l	\2,\3
	endm
; the E register \1 against \2 \3; failure number in d7
chkq	macro
	dc.w	$FE16|(((\1+8)&16)<<3),(((\1+8)&15)<<12)|4	; store e\1,(a6)
	cmp.l	#\2,(a6)
	bne	fail
	cmp.l	#\3,4(a6)
	bne	fail
	endm
chkl	macro
	cmp.l	#\2,\1
	bne	fail
	endm

	org	0
	dc.l	STK
	dc.l	start
	dc.l	berr
	rept	23
	dc.l	unexp
	endr
	dc.l	irq2
	rept	229
	dc.l	unexp
	endr

	org	$400
start:	move.l	($F2E8).l,d0
	btst	#3,d0
	beq	pass
	move.l	#$0000C040,d0		; DTT0: not cached, every access on the bus
	movec	d0,dtt0
	move.l	#$00008000,d0
	movec	d0,cacr
	lea	(DST+16).l,a6
	lea	(OPA).l,a0
	move.l	#A_H,(a0)+
	move.l	#A_L,(a0)+
	move.l	#A_H,(a0)+
	move.l	#A_L,(a0)+
	imm	0,A_H,A_L
	imm	1,B_H,B_L
	clr.l	(irqs).l
	move.w	#$2000,sr
; ------------------------------------------------------------- interrupts
	moveq	#0,d6
irql:	addq.w	#1,d6
	move.w	d6,d7
	lea	(OPA).l,a0
	lea	(DST).l,a1
	clr.l	(a1)
	clr.l	4(a1)
	clr.l	8(a1)
	clr.l	12(a1)
	imm	4,$55555555,$55555555
	imm	5,$55555555,$55555555
	move.l	#$12345678,d0
	move.l	#A_L,d1
	dc.w	$4E7A,$281C		; movec acc0,d2: cleared
	move.w	d6,($F148).l
	dc.w	$FE08,$9A1A		; pmulh e0,e1,e2
	dc.w	$FE18,$9B18		; pmul88 (a0)+,e1,e3
	dc.w	$FE08,$9C29		; bsel e0,e1,e4
	dc.w	$FE18,$9D29		; bsel (a0)+,e1,e5
	dc.w	$4C00,$1020		; maac d0,d1,acc0
	dc.w	$FE20,$9E1B		; pmull -(a0),e1,e6
	dc.w	$FE3F,$9F08,$3210,$AB78	; vperm #$3210ab78,e0,e1,e7
	dc.w	$FE11,$9805		; storem e1,e0,(a1)
	dc.w	$FE50,$921D		; bflyw (a0),e1,e10:e11
	dc.w	$FE48,$0403		; translo e0-e3,e12:e13
	dc.w	$FE29,$8906,8		; packuswb e0,e1,8(a1)
	dc.w	$FE50,$061E		; unpack1632 (a0),e14:e15
	dc.w	$FF08,$8907		; pack3216 e0,e1,e16
	dc.w	$4C00,$1020		; maac d0,d1,acc0
	dc.w	$4E7A,$281C		; movec acc0,d2
	; the interrupt may still have to come
	move.w	#400,d3
.w:	cmp.l	(irqs).l,d6
	dbeq	d3,.w
	bne	fail
	chkq	2,$07E622B3,$3B2AEE45
	chkq	3,$E661B33A,$2A0945C1
	chkq	4,$85534567,$D5554DF5
	chkq	5,$85534567,$D5554DF5
	chkq	6,$610D3A99,$09ABC10B
	chkq	7,$67452381,$7FFFEFF0
	chkq	10,$7132C566,$09AC2894
	chkq	11,$6EEC3A98,$F6568CB6
	chkq	12,$89AB8001,$3B2A2A09
	chkq	13,$CDEF5AA5,$EE4545C1
	chkq	14,$00842418,$0042AE39
	chkq	15,$008C345A,$00CEBE7B
	chkq	16,$222CAE7D,$0BFF02D4
	chkl	8(a1),$00FF0000
	chkl	12(a1),$00FF00FF
	chkq	0,A_H,A_L
	chkq	1,B_H,B_L
	chkl	(a1),$F00F7F00
	chkl	4(a1),$80015AA5
	chkl	d2,$EF2BC6D1
	chkl	a0,OPA+8
	cmp.w	#200,d6
	bne	irql
	move.w	#$2700,sr
; ------------------------------------------------------------- bus errors
; \1 number, \2 \3 the instruction, \4 the operand's address, \5 a0 before,
; \6 after: the first access to $F140 ends in TEA
flt	macro
	move.w	#\1,d7
	imm	2,$55555555,$55555555
	move.l	#A_L,d1
	dc.w	$4E7A,$281C
	move.l	#A_H,(\4).l
	move.l	#A_L,(\4+4).l
	lea	(\5).l,a0
	clr.l	(bes).l
	ifeq	\4-$F140		; (the written word stays in memory)
	move.w	#A_H&$FFFF,($F142).l
	else
	move.w	#A_L&$FFFF,($F142).l
	endc
	nop
	dc.w	\2,\3
	nop				; (a store's error comes behind it)
	chkl	(bes).l,1
	chkl	a0,\6
	endm
	tst.w	($F140).l		; armed at reset: the first one
	flt	301,$FE18,$9A1A,$F13C,$F13C,$F144	; pmulh (a0)+,e1,e2
	chkq	2,$07E622B3,$3B2AEE45
	flt	302,$FE18,$9A1A,$F140,$F140,$F148
	chkq	2,$07E622B3,$3B2AEE45
	flt	303,$FE20,$9A18,$F13C,$F144,$F13C	; pmul88 -(a0),e1,e2
	chkq	2,$E661B33A,$2A0945C1
	flt	304,$FE20,$9A18,$F140,$F148,$F140
	chkq	2,$E661B33A,$2A0945C1
	flt	305,$FE18,$9A1B,$F13C,$F13C,$F144	; pmull (a0)+,e1,e2
	chkq	2,$610D3A99,$09ABC10B
	flt	306,$FE18,$9A29,$F13C,$F13C,$F144	; bsel (a0)+,e1,e2
	chkq	2,$85534567,$D5554DF5
	flt	307,$FE20,$9A29,$F140,$F148,$F140	; bsel -(a0),e1,e2
	chkq	2,$85534567,$D5554DF5
	flt	308,$FE18,$9805,$F13C,$F13C,$F144	; storem e1,e0,(a0)+: $EF
	chkl	($F13C).l,$F00F7F67
	chkl	($F140).l,$80015AA5
	flt	309,$4C18,$1020,$F140,$F140,$F144	; maac (a0)+,d1,acc0
	dc.w	$4E7A,$281C		; movec acc0,d2
	chkl	d2,$3AA3773F
	flt	310,$4C20,$1020,$F140,$F144,$F140	; maac -(a0),d1,acc0
	dc.w	$4E7A,$281C
	chkl	d2,$3AA3773F
; MOVE16: \1 number, \2 \3 the instruction, (a0)+ or (a0) to (a1)+, \4 the
; source, \5 what a0 goes up by, \6 the destination
flt16	macro
	move.w	#\1,d7
	lea	(\4).l,a0
	lea	(\6).l,a1
	clr.l	-4(a1)
	clr.l	16(a1)
	clr.l	(bes).l
	move.w	#A_L&$FFFF,($F142).l
	nop
	dc.w	\2,\3
	ifeq	\2-$F610
	dc.w	(\6)&$FFFF
	endc
	nop
	chkl	(bes).l,1
	chkl	a0,\4+\5
	lea	(\4).l,a0
	lea	(\6).l,a1
	tst.l	-4(a1)
	bne	fail
	moveq	#3,d1
.l\@:	move.l	(a0)+,d0
	cmp.l	(a1)+,d0
	bne	fail
	dbra	d1,.l\@
	tst.l	(a1)
	bne	fail
	endm
	flt16	311,$F620,$9000,$F13A,16,DST+4	; move16 (a0)+,(a1)+
	flt16	312,$F620,$9000,$F140,16,DST+5
	flt16	313,$F620,$9000,$F140,16,DST+16
	flt16	314,$0ED8,$5419,$F139,16,DST+8	; the 68080's
	flt16	315,$F610,$0000,$F133,0,DST+7	; move16 (a0),abs
	flt16	316,$F610,$0000,$F140,0,DST+3

pass:	move.w	#$600D,(DONEREG).l
	stop	#$2700
unexp:	move.w	#999,d7
fail:	move.w	#$2700,sr
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	stop	#$2700

; both handlers: the same instructions with other values, on E8-E10
clob	macro
	dc.w	$FEA7,$0004		; store e8,-(sp)
	dc.w	$FEA7,$1004		; store e9,-(sp)
	dc.w	$FE7C,$0001		; load #,e8
	dc.l	$0F1E2D3C,$4B5A6978
	dc.w	$FF00,$011B		; pmull e8,d0,d1 -- d1 saved below
	dc.w	$FFC0,$0129		; bsel e8,e8,e9
	dc.w	$FFFF,$0100,$0123,$4567	; vperm #$01234567,e8,e8,e9
	dc.w	$FFC0,$0118		; pmul88 e8,e8,e9
	subq.l	#8,sp
	dc.w	$FE97,$1105		; storem e9,d1,(sp)
	addq.l	#8,sp
	dc.w	$FE5F,$0101		; load (sp)+,e9
	dc.w	$FE5F,$0001		; load (sp)+,e8
	endm
irq2:	move.w	#0,($F110).l
	dc.w	$FE27,$1004		; store d1,-(sp)
	clob
	dc.w	$FE1F,$0101		; load (sp)+,d1
	addq.l	#1,(irqs).l
	rte
berr:	dc.w	$FE27,$1004
	clob
	dc.w	$FE1F,$0101
	addq.l	#1,(bes).l
	; the store that failed is done only when the handler has done it (MC68040UM 8.4.6): WB1, its data as on the bus
	tst.b	19(sp)
	bpl.s	.nowb
	movem.l	d0-d1/a0,-(sp)
	move.l	52(sp),a0
	move.l	a0,d1
	and.w	#3,d1
	lsl.w	#3,d1
	move.l	56(sp),d0
	rol.l	d1,d0			; the first byte is on top
	move.w	30(sp),d1
	and.w	#$60,d1			; SIZE: 0 long, $20 byte, $40 word
	beq.s	.wbl
	swap	d0
	cmp.w	#$40,d1
	beq.s	.wbw
	lsr.w	#8,d0
	move.b	d0,(a0)
	bra.s	.wbe
.wbw:	move.w	d0,(a0)
	bra.s	.wbe
.wbl:	move.l	d0,(a0)
.wbe:	movem.l	(sp)+,d0-d1/a0
.nowb:
	rte
	cnop	0,4
irqs:	dc.l	0
bes:	dc.l	0
