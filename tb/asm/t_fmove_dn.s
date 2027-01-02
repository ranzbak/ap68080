; SPDX-License-Identifier: GPL-2.0-or-later
; A double in a data register (68080, doc/ISA.md 3.3): FMOVE.D and other operations from D0, D3 and D7 and FMOVE.D to them, each
; against the same instruction with the operand in memory: FPn, FPSR, the exception, all 64 bits of Dn; Bn, which shares the wide
; register with the upper half of Dn, stays.  On a 68040 (or a core without the 68080's instructions) both trap to vector 11.
; Failure: 1 FPn, 2 FPSR, 3 exceptions, 4 stored value, 5 its FPSR, 6 its exceptions, 7 Bn, 8 a 68040 must trap, 9 an exception, 10 FSAVE after FSIN.D D3;
; $F104 gets the operand's number, the register, FPCR.
loadq	macro					; (a0),Dn
	dc.w	$FE10,$0001|(\1)<<8
	endm
storeq	macro					; Dn,(a3)
	dc.w	$FE13,$0004|(\1)<<12
	endm
	org	0
	dc.l	$3000,start
	rept	9
	dc.l	unexp
	endr
	dc.l	h_11
	rept	36
	dc.l	unexp
	endr
	dc.l	h_x,h_x,h_x,h_x,h_x,h_x,h_x,h_x	; 48 to 55
	rept	200
	dc.l	unexp
	endr
exc	equ	$3100				; vectors, one byte each
opn	equ	$3104
crn	equ	$3108
m1	equ	$3110
m2	equ	$3140
d64	equ	$3180
	org	$400
start:	lea	(m1).w,a2
	lea	(m2).w,a3
	clr.l	(opn).w
	clr.l	(crn).w
	move.l	($F2E8).l,d0
	btst	#3,d0
	bne.s	x080
	moveq	#8,d5
	clr.l	(exc).w
	fmove.s	#1,fp0
	dc.w	$F203,$5400			; FMOVE.D D3,FP0
	cmp.b	#11,(exc+3).w
	bne	bad
	clr.l	(exc).w
	moveq	#77,d3
	dc.w	$F203,$7400			; FMOVE.D FP0,D3
	cmp.b	#11,(exc+3).w
	bne	bad
	cmp.l	#77,d3
	bne	bad
	bra	pass

; operand (a0) in register \1, whose B register is \1 too
in	macro					; register, command word, FPn before
	clr.l	(exc).w
	fmove.l	#0,fpsr
	fmove.s	#\3,fp2
	fmove.s	#\3,fp3
	dc.w	$F210,$4000|(5<<10)|(2<<7)|(\2)
	fmove.l	fpsr,d1
	move.l	(exc).w,a4
	clr.l	(exc).w
	fmove.l	#0,fpsr
	loadq	\1
	dc.w	$F200|(\1),$4000|(5<<10)|(3<<7)|(\2)
	fmove.l	fpsr,d2
	move.l	(exc).w,a5
	moveq	#1,d5
	bsr	cmp23
	endm
out	macro					; register: fp4 to it
	clr.l	(exc).w
	move.l	#$11111111,(a2)			; what it holds before
	move.l	#$22222222,4(a2)
	move.l	(a2),(d64).w
	move.l	4(a2),(d64+4).w
	exg	a0,a6
	lea	(d64).w,a0
	loadq	\1
	exg	a0,a6
	fmove.l	#0,fpsr
	fmove.d	fp4,(a2)
	fmove.l	fpsr,d1
	move.l	d1,a4
	move.l	(exc).w,a5
	clr.l	(exc).w
	fmove.l	#0,fpsr
	dc.w	$F200|(\1),$7400|(4<<7)
	storeq	\1
	fmove.l	fpsr,d1
	moveq	#4,d5
	bsr	cmpo
	endm
reg	macro
	move.l	#\1,(opn+2).w
	dc.w	$1040|(\1)<<9|$3C		; MOVEA.L #x,Bn : its size field says byte, so a long: see ap68080_x080.sv
	dc.l	$5A5A5A00|(\1)
	in	\1,$00,3
	in	\1,$22,3			; FADD
	in	\1,$44,3			; FDMOVE
	in	\1,$38,3			; FCMP
	in	\1,$20,3			; FDIV
	fmovem.x (a1),fp4
	out	\1
	moveq	#7,d5
	dc.w	$1008|(\1)|$400			; MOVE.L Bn,D2
	cmp.l	#$5A5A5A00|(\1),d2
	bne	bad
	endm

x080:	fmove.s	#1,fp0				; an instruction of the software does not take it: vector 11, format 2, IDLE
	move.l	#h_sin,($2C).w
	dc.w	$F203,$540A			; FATAN.D D3,FP0
	move.l	#h_11,($2C).w
	moveq	#10,d5
	cmp.l	#$41000000,(d64).w
	bne	bad
	moveq	#0,d6
.cr:	move.l	d6,(crn).w
	lea	tabd,a0
	lea	tabx,a1
	clr.l	(opn).w
.l:	addq.w	#1,(opn).w
	fmove.l	d6,fpcr
	reg	0
	reg	3
	reg	7
	addq.l	#8,a0
	lea	12(a1),a1
	cmp.l	#tabe,a0
	bne	.l
	lea	crs,a4
.n:	cmp.w	(a4)+,d6
	bne.s	.n
	move.w	(a4),d6
	cmp.w	#-1,d6
	bne	.cr
pass:	move.w	#$600D,$F102
s:	bra.s	s
crs:	dc.w	0,$30,$60,$90,$0400,$4000,$2000,$1800,$0200,-1

cmp23:	fmove.l	#0,fpcr				; (after an exception: the next instruction does not take it again)
	fmovem.x fp2,(a2)
	fmovem.x fp3,(a3)
	fmove.l	d6,fpcr
	cmpm.l	(a2)+,(a3)+
	bne	bad
	cmpm.l	(a2)+,(a3)+
	bne	bad
	cmpm.l	(a2)+,(a3)+
	bne	bad
	lea	-12(a2),a2
	lea	-12(a3),a3
	moveq	#2,d5
	cmp.l	d1,d2
	bne	bad
	moveq	#3,d5
	cmp.l	a4,a5
	bne	bad
	rts
cmpo:	move.l	(a2),d2
	cmp.l	(a3),d2
	bne	bad
	move.l	4(a2),d2
	cmp.l	4(a3),d2
	bne	bad
	moveq	#5,d5
	cmp.l	a4,d1
	bne	bad
	moveq	#6,d5
	cmp.l	(exc).w,a5
	bne	bad
	rts
unexp:	moveq	#9,d5
bad:	move.l	(opn).w,$F104
	move.l	(crn).w,$F104
	move.l	(a2),$F104
	move.l	(a3),$F104
	move.w	d5,$F100
	move.w	#$BAD0,$F102
	bra	s
h_sin:	fsave	-(sp)
	move.l	(sp),(d64).w
	moveq	#0,d5
	move.b	1(sp),d5
	lea	4(sp,d5.w),sp
	rte
h_11:	addq.l	#4,2(sp)
	move.b	#11,(exc+3).w
	rte
h_x:	move.l	d0,-(sp)
	move.l	(exc).w,d0			; a chain of the vectors
	lsl.l	#8,d0
	move.b	11(sp),d0
	move.l	d0,(exc).w
	fsave	-(sp)
	moveq	#0,d0
	move.b	1(sp),d0
	lea	4(sp,d0.w),sp
	move.l	(sp)+,d0
	rte
	cnop	0,4
; doubles; as many extended numbers for the stores
tabd:	dc.l	$3FF00000,0,$BFF80000,0,0,0,$80000000,0
	dc.l	$7FF00000,0,$FFF00000,0,$7FF80000,$12345678,$7FF00000,$00000001
	dc.l	$00000000,$00000001,$800FFFFF,$FFFFFFFF,$7FEFFFFF,$FFFFFFFF,$00100000,0
	dc.l	$400921FB,$54442D18,$C1E12345,$6789ABCD,$3CA00000,$00000001,$43F00000,$00000003
tabe:
tabx:	dc.l	$3FFF0000,$80000000,0,$BFFF0000,$C0000000,$00000800,0,0,0,$80000000,0,0
	dc.l	$7FFF0000,0,0,$FFFF0000,0,0,$7FFF0000,$C1234567,$89ABC800,$7FFF0000,$81234567,$89ABC800
	dc.l	$00000000,$12345678,$9ABCD800,$C0000000,$40000000,0		; denormal, unnormal: vector 55
	dc.l	$43FE0000,$FFFFFFFF,$FFFFF800,$43FF0000,$80000000,0		; the largest double; overflow
	dc.l	$3C000000,$FFFFFFFF,$FFFFF800,$BBE00000,$ABCDEF01,$23456800	; denormal doubles
	dc.l	$3A000000,$80000000,0,$C0100000,$ABCDEF01,$23456800
