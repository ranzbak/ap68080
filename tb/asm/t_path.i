; SPDX-License-Identifier: GPL-2.0-or-later
; Frame of t_path_*.s and t_v128_*.s (T087, plan/in-progress/T087-path.md section 11): the way between data cache and AMMX or FPU.
; W = 8: today's AMMX and FP doubles.  W = 16: the 128-bit form, the same programs.  The program sets W, VEC_AE and VEC_IRQ and includes this.
; Expected values come from byte loads and stores only.
;   $00xxxxxx (DTT1) not cached: memory itself, and the bench's registers	$02xxxxxx (DTT0) what is tested
;   $01xxxxxx no DTT: write-through: tables, copies and the stack		(the bench has the same megabyte at all three)
; The word +cap=<n> ($F160, 7 if not given) is the seed: other values give other orders and data.
; On a core without AMMX every program passes at once.
FAILREG	equ	$F100
DONEREG	equ	$F102
LOGREG	equ	$F104
IPLREG	equ	$F110
IRQIN	equ	$F148
CAP	equ	$F160
OPTS	equ	$F2E8
POKEA	equ	$F2F0
POKED	equ	$F2F4
POKEC	equ	$F2FC
CW	equ	$01000000
CA	equ	$02000000
WT	equ	$0200C000		; DTT0
CB	equ	$0200C020
NC	equ	$0200C040
STK	equ	CW+$7000
RES	equ	CW+$7100		; results, 16-byte places
EXP	equ	CW+$7180

	include	"v128.i"		; ind, inc, dec, dis, idx, and the 128-bit instructions

; register number 0-31 (W = 8: 0-7 D0-D7, 8-31 E0-E23; W = 16: V0-V31), EA, extension word
loadq	macro
	ifeq	W-8
	w64	$01,\2,0,\1,\3
	else
	vloadm	\2,\1,1,\3
	endc
	endm
storeq	macro
	ifeq	W-8
	w64	$04,\2,\1,0,\3
	else
	vstorem	\1,1,\2,\3
	endc
	endm
; 64-bit code, 128-bit name, EA or register a, b, d, extension word
op3	macro
	ifeq	W-8
	w64	\1,\3,\4,\5,\6
	else
	\2	\3,\4,\5,\6
	endc
	endm
; 64-bit code, EA or register, b, d, extension word
w64	macro
	iflt	(\2)-32
	dc.w	$FE00|((\2)&15)|(((\2)&16)<<4)|(((\3)&16)<<3)|(((\4)&16)<<2),(((\3)&15)<<12)|(((\4)&15)<<8)|(\1)
	else
	dc.w	$FE00|((\2)&63)|(((\3)&16)<<3)|(((\4)&16)<<2),(((\3)&15)<<12)|(((\4)&15)<<8)|(\1)
	endc
	ifnb	\5
	dc.w	\5
	endc
	endm
; #four words to a register
immq	macro
	ifeq	W-8
	dc.w	$FE3C|(((\1)&16)<<2),(((\1)&15)<<8)|$01,\2,\3,\4,\5
	else
	veor	\1,\1,\1		; (the lists have no #imm)
	vor	vimm,\1,\1,\2,\3,\4,\5
	endc
	endm
setcr	macro
	move.l	#\1,d0
	movec	d0,\2
	endm
need	macro				; condition, test
	b\1.s	.ok\@
	move.w	#\2,d7
	bra	fail
.ok\@:
	endm
; xorshift32 in d0, d1 used
rndd0	macro
	move.l	d0,d1
	lsl.l	#8,d1
	lsl.l	#5,d1
	eor.l	d1,d0
	move.l	d0,d1
	clr.w	d1
	swap	d1
	lsr.w	#1,d1
	eor.l	d1,d0
	move.l	d0,d1
	lsl.l	#5,d1
	eor.l	d1,d0
	endm

	org	0
	dc.l	STK
	dc.l	start
	dc.l	VEC_AE
	rept	23
	dc.l	unexp
	endr
	dc.l	VEC_IRQ			; level 2
	rept	229
	dc.l	unexp
	endr
	org	$400
; the program's start: caches on, the seed; \1: DTT0
begin	macro
start:	move.l	(OPTS).l,d0
	btst	#3,d0
	beq	pass
	setcr	$0000C040,dtt1
	ifeq	W-16
	move.l	(OPTS).l,d0
	btst	#17,d0			; the bench says that the 128-bit form is there; if not, an instruction tells
	bne.s	.have
	move.l	#pass,($2C).w
	vand	v0,v0,v0
	move.l	#unexp,($2C).w
.have:
	endc
	setcr	\1,dtt0
	setcr	$80008000,cacr
	cinva	bc
	moveq	#0,d0
	move.w	(CAP).l,d0
	mulu.l	#$9E3779B1,d0
	or.l	#1,d0
	move.l	d0,(seed).l
	endm
	bra	start
; from a0, d2 long words: bytes $10 to $4F, so that any 8 of them are an ordinary double
fillm:	move.l	(seed).l,d0
.f:	mulu.l	#$2C9277B5,d0
	add.l	#$AC564B05,d0
	move.l	d0,d1
	swap	d1
	and.l	#$3F3F3F3F,d1
	add.l	#$10101010,d1
	move.l	d1,(a0)+
	subq.l	#1,d2
	bne.s	.f
	move.l	d0,(seed).l
	rts
pass:	move.w	#$2700,sr
	setcr	$0000C040,dtt1
	move.w	#$600D,(DONEREG).l
	stop	#$2700
unexp:	move.w	#999,d7
fail:	move.w	#$2700,sr
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	stop	#$2700
	cnop	0,4
seed:	dc.l	1
