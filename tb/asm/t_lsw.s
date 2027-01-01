; AP68080-T087: 8 bytes a step between the data cache and the AMMX unit, the FPU (LSW=16); with LSW=4 the same results.
;   1000 + 10 * maker + distance   STORE of a result, the distance (groups) behind the step that makes it; 1000: register e4 or e10, 2000: d2 or d3
;   3000  D0-D7: written by AMMX and read by an integer instruction, the other way round, and stored, at every distance
;   4000  LOAD, STORE at every offset of a line, in every address mode, the line here, not here, not cached; a load right behind a store beside it or over it
;   5000  FMOVE.D from and to memory at every offset, a result that is not there yet, unusual numbers; PACK to memory
; Expected: the same stored long behind the step, or what MOVE.L reads and writes.
; assembled with vasmm68k_mot -Fbin -m68040

FAILREG	equ	$F100
DONEREG	equ	$F102
STK	equ	$B800
BUF	equ	$C000		; the operands
OUT	equ	$C100		; the stores
REF	equ	$C300

; an AMMX instruction: \1 <vea> (reg n, or the field and bit 8), \2 b, \3 d, \4 code
rr	macro
	dc.w	$FE00|(((\1)&16)<<4)|((\1)&15)|(((\2)&16)<<3)|(((\3)&16)<<2),(((\2)&15)<<12)|(((\3)&15)<<8)|\4
	endm
mm	macro
	dc.w	$FE00|\1|(((\2)&16)<<3)|(((\3)&16)<<2),(((\2)&15)<<12)|(((\3)&15)<<8)|\4
	endm
fill	macro			; \1 groups that have nothing to do with it
	rept	\1
	rr	15,15,14,8
	endr
	endm
fail_ne	macro
	bne.l	fail
	endm

	org	0
	dc.l	STK
	dc.l	start
	rept	53
	dc.l	unexp
	endr
	dc.l	denorm			; 55: the FPU has no such number
	rept	8
	dc.l	unexp
	endr
	rept	192
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	#$0000C020,d0		; copyback
	movec	d0,dtt0
	move.l	($F2E8).l,d0
	btst	#3,d0
	beq.l	pass
	lea	(BUF).l,a0		; numbers that differ in every byte
	move.l	#$8123F567,d0
	move.w	#255,d7
.i:	move.l	d0,(a0)+
	mulu.l	#$41C64E6D,d0
	add.l	#$3039B,d0
	dbra	d7,.i

; ------------------------------------------------------------- a store behind what makes its value
; makers: a0 the operand, 8, 9, 20, 21 the sources, \1 the register (even)
m0	macro
	rr	8,9,\1,$10		; paddb
	endm
m1	macro
	mm	$10,9,\1,$13		; psubw (a0)
	endm
m2	macro
	rr	20,9,\1,$22		; pcmphib
	endm
m3	macro
	rr	20,9,\1,$0A		; peor
	endm
m4	macro
	rr	8,9,\1,$1B		; pmull
	endm
m5	macro
	mm	$10,9,\1,$29		; bsel (a0)
	endm
m6	macro
	dc.w	$FE3F|(((\1)&16)<<2),$9008|(((\1)&15)<<8),$3A10,$C5E7	; vperm #,e0,e1
	endm
m7	macro
	mm	$10,0,\1,$01		; load (a0)
	endm
m8	macro
	mm	$3C,0,\1,$01		; load #
	dc.l	$01234567,$89ABCDEF
	endm
m9	macro
	rr	8,0,\1,$02		; transhi e0-e3
	endm
m10	macro
	mm	$10,0,\1,$1E		; unpack1632 (a0)
	endm
m11	macro
	rr	8,9,\1,$1D		; bflyw
	endm
m12	macro
	rr	\1,20,0,$04		; store into a register
	endm
m13	macro
	rr	\1,20,21,$06		; packuswb into a register
	endm
m14	macro
	rr	\1,8,9,$07		; pack3216 into a register
	endm
m15	macro
	rr	8,20,\1,$38		; lslq
	endm
m16	macro
	rr	8,0,\1,$28		; c2p
	endm
m17	macro
	mm	$10,9,\1,$18		; pmul88 (a0)
	endm
; \1 number, \2 maker, \3 the distance, \4 the register, \5 1: the second one of a pair
dst	macro
	move.w	#\1+\3,d5
	lea	(OUT).l,a1
	moveq	#2,d7
.l\@:	mm	$3C,0,\4,$01
	dc.l	$5A5A5A5A,$A5A5A5A5
	mm	$3C,0,\4+1,$01
	dc.l	$5A5A5A5A,$A5A5A5A5
	lea	8(a0),a0
	m\2	\4
	fill	\3-1
	mm	$11,\4+\5,0,$04		; store ,(a1)
	lea	16(a1),a1
	fill	9
	mm	$29,\4+\5,0,$04		; store ,-8(a1)
	dc.w	-8
	move.l	-16(a1),d6
	cmp.l	-8(a1),d6
	fail_ne
	move.l	-12(a1),d6
	cmp.l	-4(a1),d6
	fail_ne
	dbra	d7,.l\@
	endm
mk	macro
	lea	(BUF).l,a0
	dst	1000+10*\1,\1,1,12,\2
	dst	1000+10*\1,\1,2,12,\2
	dst	1000+10*\1,\1,3,12,\2
	dst	1000+10*\1,\1,4,12,\2
	dst	1000+10*\1,\1,5,12,\2
	lea	(BUF).l,a0
	dst	2000+10*\1,\1,1,2,\2
	dst	2000+10*\1,\1,2,2,\2
	dst	2000+10*\1,\1,3,2,\2
	dst	2000+10*\1,\1,4,2,\2
	dst	2000+10*\1,\1,5,2,\2
	endm
	lea	(BUF+$60).l,a2
	mm	$1A,0,8,$01		; load (a2)+
	mm	$1A,0,9,$01
	mm	$1A,0,10,$01
	mm	$1A,0,11,$01
	mm	$3C,0,20,$01
	dc.l	$00817FFF,$8000007F
	mm	$3C,0,21,$01
	dc.l	$00FFFE12,$00010100
	mk	0,0
	mk	1,0
	mk	2,0
	mk	3,0
	mk	4,0
	mk	5,0
	mk	6,0
	mk	7,0
	mk	8,0
	mk	9,0
	mk	9,1
	mk	10,0
	mk	10,1
	mk	11,0
	mk	11,1
	mk	12,0
	mk	13,0
	mk	14,0
	mk	15,0
	mk	16,0
	mk	17,0

; ------------------------------------------------------------- D0-D7
; \1 the distance
dreg	macro
	moveq	#2,d7
	lea	(BUF).l,a0
.l\@:	lea	(OUT).l,a1
	move.w	#3000+\1,d5		; AMMX, then MOVE.L
	moveq	#-1,d3
	moveq	#-1,d4
	rr	8,9,3,$11		; paddw e0,e1,d3
	fill	\1-1
	move.l	d3,(a1)
	rr	8,9,12,$11
	mm	$29,12,0,$04
	dc.w	16
	move.l	20(a1),d4
	cmp.l	(a1),d4
	fail_ne
	cmp.l	d3,d4
	fail_ne
	move.w	#3010+\1,d5		; ... as an address
	moveq	#0,d3
	fill	8
	mm	$3C,0,3,$01		; load #8,d3
	dc.l	$11111111,8
	fill	\1-1
	move.l	(a0,d3.l),d4
	cmp.l	8(a0),d4
	fail_ne
	move.w	#3020+\1,d5		; MOVE.L, then AMMX and a store
	mm	$3C,0,3,$01
	dc.l	$12345678,$9ABCDEF0
	fill	8
	move.l	4(a0),d3
	fill	\1-1
	rr	3,0,13,$01		; load d3,e5
	mm	$29,13,0,$04
	dc.w	24
	cmp.l	#$12345678,24(a1)
	fail_ne
	move.l	28(a1),d4
	cmp.l	4(a0),d4
	fail_ne
	move.w	#3030+\1,d5		; MOVE.L, then a store of both halves
	move.l	8(a0),d3
	fill	\1-1
	mm	$11,3,0,$04
	cmp.l	#$12345678,(a1)
	fail_ne
	move.l	4(a1),d4
	cmp.l	8(a0),d4
	fail_ne
	move.w	#3040+\1,d5		; AMMX, MOVE.L into the same register, a store
	rr	8,9,3,$11
	move.l	12(a0),d3
	fill	\1-1
	mm	$11,3,0,$04
	rr	8,9,12,$11
	mm	$29,12,0,$04
	dc.w	16
	move.l	(a1),d4
	cmp.l	16(a1),d4
	fail_ne
	move.l	4(a1),d4
	cmp.l	12(a0),d4
	fail_ne
	move.w	#3050+\1,d5		; two AMMX steps into the same register
	rr	8,9,3,$11
	fill	\1-1
	rr	8,9,3,$13
	mm	$11,3,0,$04
	rr	8,9,12,$13
	fill	6
	mm	$29,12,0,$04
	dc.w	16
	move.l	(a1),d4
	cmp.l	16(a1),d4
	fail_ne
	move.l	4(a1),d4
	cmp.l	20(a1),d4
	fail_ne
	move.w	#3060+\1,d5		; an E register whose number ends like that of Dn
	rr	8,9,3,$11
	rr	8,9,11,$13
	fill	\1-1
	mm	$11,11,0,$04
	cmp.l	16(a1),d4
	rr	8,9,12,$13
	fill	6
	mm	$29,12,0,$04
	dc.w	16
	move.l	(a1),d4
	cmp.l	16(a1),d4
	fail_ne
	move.l	4(a1),d4
	cmp.l	20(a1),d4
	fail_ne
	move.w	#3070+\1,d5		; the multiplier makes Dn, then a store
	rr	8,9,3,$11
	fill	8
	move.l	12(a0),d3
	moveq	#77,d2
	fill	4
	muls.l	d2,d3
	fill	\1-1
	mm	$11,3,0,$04
	move.l	12(a0),d4
	muls.l	d2,d4
	cmp.l	4(a1),d4
	fail_ne
	move.w	#3080+\1,d5		; ... and right behind an AMMX step that makes it as well
	rr	8,9,2,$11
	muls.l	d4,d2
	fill	\1-1
	mm	$11,2,0,$04
	rr	8,9,12,$11
	mm	$29,12,0,$04
	dc.w	16
	move.l	(a1),d6
	cmp.l	16(a1),d6
	fail_ne
	move.l	20(a1),d6
	muls.l	d4,d6
	cmp.l	4(a1),d6
	fail_ne
	addq.l	#4,a0
	dbra	d7,.l\@
	endm
	dreg	1
	dreg	2
	dreg	3
	dreg	4
	dreg	5
	dreg	6

; ------------------------------------------------------------- every offset
; \1 number, \2: what makes the line cold
offs	macro
	moveq	#0,d1
.o\@:	move.w	#\1,d5
	add.w	d1,d5
	lea	(BUF).l,a0
	lea	(OUT).l,a1
	lea	(REF).l,a2
	moveq	#55,d7			; OUT and REF alike
.c\@:	move.l	(a0,d7.w*4),(a1,d7.w*4)
	move.l	(a0,d7.w*4),(a2,d7.w*4)
	dbra	d7,.c\@
	add.l	d1,a0
	add.l	d1,a1
	add.l	d1,a2
	\2
	mm	$18,0,12,$01		; load (a0)+,e4
	mm	$30,0,13,$01		; load 24(a0,d1.w),e5
	dc.w	$1018
	\2
	mm	$19,12,0,$04		; store e4,(a1)+
	mm	$31,13,0,$04		; store e5,24(a1,d1.w)
	dc.w	$1018
	move.l	-8(a0),(a2)+		; the same by MOVE.L
	move.l	-4(a0),(a2)+
	move.l	24(a0,d1.w),24(a2,d1.w)
	move.l	28(a0,d1.w),28(a2,d1.w)
	lea	(BUF).l,a3
	add.l	d1,a3
	addq.l	#8,a3
	cmp.l	a0,a3
	fail_ne
	\2
	mm	$20,0,12,$01		; load -(a0),e4
	\2
	mm	$21,12,0,$04		; store e4,-(a1)
	subq.l	#8,a2
	subq.l	#8,a3
	cmp.l	a0,a3
	fail_ne
	sub.l	d1,a1
	sub.l	d1,a2
	cmp.l	#OUT,a1
	fail_ne
	moveq	#55,d7
.k\@:	move.l	(a1,d7.w*4),d6
	cmp.l	(a2,d7.w*4),d6
	fail_ne
	dbra	d7,.k\@
	addq.w	#1,d1
	cmp.w	#72,d1
	bne	.o\@
	endm
none	macro
	endm
cold	macro
	cpushl	dc,(a0)
	cpushl	dc,(a1)
	endm
	offs	4000,none
	offs	4100,cold
	move.l	#$0000C060,d0		; not cached
	cpusha	dc
	movec	d0,dtt0
	offs	4200,none
	move.l	#$0000C000,d0		; write-through
	movec	d0,dtt0
	offs	4300,none
	offs	4400,cold
	move.l	#$0000C020,d0
	movec	d0,dtt0
; a load behind a store, \1 groups between them: -12 to 12 bytes from it
ovl	macro
	moveq	#0,d1
.o\@:	move.w	#4500+100*\1,d5
	add.w	d1,d5
	lea	(OUT+52).l,a1
	lea	(a1,d1.w),a2
	clr.l	-16(a1)
	moveq	#9,d7
	lea	(OUT+40).l,a3
.c\@:	move.l	d5,(a3)+
	dbra	d7,.c\@
	rr	8,8,12,$11
	fill	6
	mm	$11,12,0,$04		; store e4,(a1)
	fill	\1
	mm	$2A,0,13,$01		; load -12(a2),e5
	dc.w	-12
	mm	$11,8,0,$04		; store, store, load
	mm	$29,9,0,$04
	dc.w	4
	fill	\1
	mm	$2A,0,11,$01
	dc.w	-12
	move.l	-12(a2),d6
	move.l	-8(a2),d3
	fill	6
	lea	(REF).l,a3
	mm	$13,11,0,$04
	cmp.l	(a3),d6
	fail_ne
	cmp.l	4(a3),d3
	fail_ne
	mm	$13,13,0,$04
	mm	$11,12,0,$04
	move.l	d5,8(a1)
	move.l	-12(a2),d6
	move.l	-8(a2),d3
	cmp.l	(a3),d6
	fail_ne
	cmp.l	4(a3),d3
	fail_ne
	move.l	#$C0FFEE11,(a1)		; a long word store, a load of 8 bytes
	fill	\1
	mm	$2A,0,13,$01
	dc.w	-12
	mm	$11,12,0,$04		; ... a store of 8 bytes, a byte
	move.b	-12(a2),d6
	mm	$13,13,0,$04
	move.b	d6,8(a3)
	move.b	-12(a2),d6
	cmp.b	8(a3),d6
	fail_ne
	move.l	#$C0FFEE11,(a1)
	move.l	-12(a2),d6
	cmp.l	(a3),d6
	fail_ne
	move.l	-8(a2),d6
	cmp.l	4(a3),d6
	fail_ne
	addq.w	#1,d1
	cmp.w	#25,d1
	bne	.o\@
	endm
	ovl	0
	ovl	1
	ovl	2
	ovl	3

; ------------------------------------------------------------- doubles
	moveq	#0,d1
.fo:	move.w	#5000,d5
	add.w	d1,d5
	lea	(OUT).l,a1
	lea	(REF).l,a2
	moveq	#31,d7
.fc:	move.l	d5,(a1,d7.w*4)
	move.l	d5,(a2,d7.w*4)
	dbra	d7,.fc
	add.l	d1,a1
	add.l	d1,a2
	move.l	#$3FF80000,(a1)		; 1.5
	move.l	#$12345678,4(a1)
	cpushl	dc,(a1)
	fmove.d	(a1)+,fp0
	fadd.d	-8(a1),fp0		; 3
	fmove.d	fp0,8(a1)		; not there yet
	fmove.d	fp0,-(a1)
	move.l	#$40080000,(a2)
	move.l	#$12345678,4(a2)
	move.l	#$40080000,16(a2)
	move.l	#$12345678,20(a2)
	sub.l	d1,a1
	sub.l	d1,a2
	cmp.l	#OUT,a1
	fail_ne
	moveq	#31,d7
.fk:	move.l	(a1,d7.w*4),d6
	cmp.l	(a2,d7.w*4),d6
	fail_ne
	dbra	d7,.fk
	addq.w	#1,d1
	cmp.w	#66,d1
	bne	.fo
	moveq	#2,d4			; (more than once: from the cache)
again:
	move.w	#5090,d5		; four registers right behind each other
	lea	(four).l,a0
	lea	(OUT).l,a1
	fmove.d	(a0)+,fp0
	fmove.d	(a0)+,fp1
	fmove.d	(a0)+,fp2
	fmove.d	(a0)+,fp3
	fmove.d	fp0,(a1)+
	fmove.d	fp1,(a1)+
	fmove.d	fp2,(a1)+
	fmove.d	fp3,(a1)+
	moveq	#7,d7
.f4:	move.l	-(a1),d6
	cmp.l	-(a0),d6
	fail_ne
	dbra	d7,.f4
	move.w	#5095,d5		; a result that is no ordinary number, right behind what makes it
	lea	(huge).l,a0
	lea	(OUT).l,a1
	fmove.d	(a0),fp1
	fmove.d	(a0),fp2
	fadd.x	fp2,fp1
	fmove.d	fp1,(a1)
	fmove.d	fp2,8(a1)
	cmp.l	#$7FF00000,(a1)
	fail_ne
	tst.l	4(a1)
	fail_ne
	move.l	12(a1),d6
	cmp.l	4(a0),d6
	fail_ne
	dbra	d4,again
	move.w	#5100,d5		; what the FPU does not take at once: zeros, infinities, NaN, denormals
	lea	(odd).l,a0
	lea	(OUT).l,a1
	moveq	#oddn-1,d7
fnext:	addq.w	#1,d5
	moveq	#0,d4
	tst.l	(a0)			; ... a denormal: the frame names the operand
	beq.s	.fz
	cmp.l	#$80000000,(a0)
	beq.s	.fz
	cmp.l	#$000FFFFF,(a0)
	beq.s	.fd
	bra.s	.fl
.fz:	tst.l	4(a0)
	beq.s	.fl
.fd:	moveq	#1,d4
.fl:	fmove.d	(a0),fp1
	fnop
	tst.l	d4
	fail_ne
	fmove.d	fp1,(a1)
	fmove.x	fp1,16(a1)
	fmove.x	16(a1),fp2
	fneg.x	fp2
	fneg.x	fp2
	fmove.d	fp2,8(a1)
	move.l	(a0)+,d6
	cmp.l	(a1),d6
	fail_ne
	cmp.l	8(a1),d6
	fail_ne
	move.l	(a0)+,d6
	cmp.l	4(a1),d6
	fail_ne
	cmp.l	12(a1),d6
	fail_ne
fskip:	dbra	d7,fnext
; PACK to memory: as into a register
	moveq	#0,d1
.po:	move.w	#5200,d5
	add.w	d1,d5
	lea	(OUT).l,a1
	add.l	d1,a1
	rr	8,20,2,$10
	mm	$19,2,21,$06		; packuswb d2,e13,(a1)+
	rr	8,9,13,$13
	mm	$21,13,8,$07		; pack3216 e5,e0,-(a1)
	mm	$29,20,2,$06		; packuswb e12,d2,8(a1)
	dc.w	8
	move.l	(a1),(REF+16).l
	move.l	4(a1),(REF+20).l
	rr	12,13,8,$07
	mm	$39,12,0,$04		; store e4,(REF).l
	dc.l	REF
	rr	12,20,2,$06
	mm	$39,12,0,$04
	dc.l	REF+8
	cmp.l	#OUT,a1
	blt.l	fail
	lea	(REF).l,a2
	move.l	(a2),d6
	cmp.l	(a1),d6
	fail_ne
	move.l	4(a2),d6
	cmp.l	4(a1),d6
	fail_ne
	move.l	8(a2),d6
	cmp.l	8(a1),d6
	fail_ne
	move.l	12(a2),d6
	cmp.l	12(a1),d6
	fail_ne
	addq.w	#1,d1
	cmp.w	#66,d1
	bne	.po

pass:	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	#$600D,(DONEREG).l
	stop	#$2700
denorm:	tst.l	d4
	beq.s	unexp
	move.w	#5150,d5
	cmp.l	8(sp),a0
	bne.s	fail
	lea	(STK).l,sp
	clr.l	-(sp)
	frestore (sp)+
	addq.l	#8,a0
	move.w	#5100+oddn,d5
	sub.w	d7,d5
	bra	fskip
unexp:	move.w	#99,d5
fail:	moveq	#0,d0
	cpusha	dc
	movec	d0,cacr
	move.w	d5,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	stop	#$2700

	cnop	0,16
huge:	dc.l	$7FEFFFFF,$FFFFFFFF
four:	dc.l	$3FF80000,$11111111,$40080001,$22222222,$40100002,$33333333,$40180003,$44444444
odd:	dc.l	0,0
	dc.l	$80000000,0
	dc.l	0,1			; a denormal by its second long word only
	dc.l	0,$80000000
	dc.l	$7FF00000,0
	dc.l	$FFF00000,0
	dc.l	$7FF80000,1
	dc.l	$000FFFFF,$FFFFFFFF
	dc.l	$00100000,0
	dc.l	$7FEFFFFF,$FFFFFFFF
	dc.l	$3FF00000,$80000000
	dc.l	$80000000,$00000001
oddn	equ	(*-odd)/8
