; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080, 68080 integer additions: ammx_trap
; Written by tb/tools/gen_x080_rows.py from ref/test_x080.cpp.
; Each test: registers and memory loaded, its instruction at CODE between ILLEGALs, everything compared behind it.  Failure
; number = the test; the bench logs what (1 vector, 2 PC, 3 SR, 4 A7, 5 the rest of memory, 8 and 9 accumulators, $1xx long word
; xx of the block, else an address), got, expected.  On a core with the other X080: passes at once.
X080	equ	1
CODE	equ	$1000
BUF	equ	$3FF0
BUFN	equ	$100
STACK	equ	$8000
NBLK	equ	15+64*X080		; the block: D0-D7, A0-A6, bits 63 to 32 of D0-D7, B0-B7, E0-E23
	org	0
	dc.l	$B800,start
V	set	0
	rept	62
	dc.l	vecs+V
V	set	V+4
	endr
start:	move.l	($F2E8).l,d0
	btst	#3,d0
	sne	d0
	cmp.b	#-X080,d0
	bne	pass
	move.l	($F2E8).l,d0
	btst	#17,d0
	bne	pass
	move.l	#recs,recp
	clr.w	num
next:	move.w	#$2700,sr
	lea	($B800).l,sp
	addq.w	#1,num
	move.l	recp,a5
	move.w	(a5)+,d7		; words of the instruction
	beq	pass
	lea	dflt,a0
	lea	work,a1
	moveq	#NBLK-1,d0
.c:	move.l	(a0)+,(a1)+
	dbra	d0,.c
	lea	(CODE-$110).w,a0
	move.w	#$2C0/4-1,d0
.i:	move.l	#$4AFC4AFC,(a0)+
	dbra	d0,.i
	lea	(CODE).w,a0
	subq.w	#1,d7
.w:	move.w	(a5)+,(a0)+
	dbra	d7,.w
	lea	(BUF).w,a0
	moveq	#BUFN/4-1,d0
.m:	move.l	#$5A5AA5C3,(a0)+
	dbra	d0,.m
.p:	move.w	(a5)+,d0		; bytes of memory
	beq.s	.pe
	move.w	d0,a0
	move.w	(a5)+,d0
	move.b	d0,(a0)
	bra.s	.p
.pe:	bsr	sum
	move.l	d1,msum
	bsr	delta
	move.w	(a5)+,srin
	lea	acc,a0
	movem.l	(a5)+,d0-d3
	movem.l	d0-d3,(a0)
	move.l	a5,recp
	cpusha	bc
	ifne	X080
	move.l	d0,d4			; the accumulators: bits 39 to 8, then 7 to 0 as a product (bits 47 to 40 cannot be read)
	dc.w	$4E7B,$481C		; MOVEC D4,ACC0
	dc.w	$4E7B,$281D		; MOVEC D2,ACC1
	moveq	#2,d2
	dc.w	$4C01,$2020		; MAAC D1,D2,ACC0
	dc.w	$4C03,$2021		; MAAC D3,D2,ACC1
	lea	work,a0
	lea	work+60,a1
	lea	quad,a2
	moveq	#7,d0
.q:	move.l	(a1)+,(a2)+
	move.l	(a0)+,(a2)+
	dbra	d0,.q
	lea	quad,a0
	dc.w	$FE18,$0001		; LOAD (a0)+,D0
	dc.w	$FE18,$0101		; LOAD (a0)+,D1
	dc.w	$FE18,$0201		; LOAD (a0)+,D2
	dc.w	$FE18,$0301		; LOAD (a0)+,D3
	dc.w	$FE18,$0401		; LOAD (a0)+,D4
	dc.w	$FE18,$0501		; LOAD (a0)+,D5
	dc.w	$FE18,$0601		; LOAD (a0)+,D6
	dc.w	$FE18,$0701		; LOAD (a0)+,D7
	lea	work+92,a0
	dc.w	$1058		; MOVEA.L (a0)+,B0
	dc.w	$1258		; MOVEA.L (a0)+,B1
	dc.w	$1458		; MOVEA.L (a0)+,B2
	dc.w	$1658		; MOVEA.L (a0)+,B3
	dc.w	$1858		; MOVEA.L (a0)+,B4
	dc.w	$1A58		; MOVEA.L (a0)+,B5
	dc.w	$1C58		; MOVEA.L (a0)+,B6
	dc.w	$1E58		; MOVEA.L (a0)+,B7
	dc.w	$FE18,$0801		; LOAD (a0)+,E0
	dc.w	$FE18,$0901		; LOAD (a0)+,E1
	dc.w	$FE18,$0A01		; LOAD (a0)+,E2
	dc.w	$FE18,$0B01		; LOAD (a0)+,E3
	dc.w	$FE18,$0C01		; LOAD (a0)+,E4
	dc.w	$FE18,$0D01		; LOAD (a0)+,E5
	dc.w	$FE18,$0E01		; LOAD (a0)+,E6
	dc.w	$FE18,$0F01		; LOAD (a0)+,E7
	dc.w	$FE58,$0001		; LOAD (a0)+,E8
	dc.w	$FE58,$0101		; LOAD (a0)+,E9
	dc.w	$FE58,$0201		; LOAD (a0)+,E10
	dc.w	$FE58,$0301		; LOAD (a0)+,E11
	dc.w	$FE58,$0401		; LOAD (a0)+,E12
	dc.w	$FE58,$0501		; LOAD (a0)+,E13
	dc.w	$FE58,$0601		; LOAD (a0)+,E14
	dc.w	$FE58,$0701		; LOAD (a0)+,E15
	dc.w	$FE58,$0801		; LOAD (a0)+,E16
	dc.w	$FE58,$0901		; LOAD (a0)+,E17
	dc.w	$FE58,$0A01		; LOAD (a0)+,E18
	dc.w	$FE58,$0B01		; LOAD (a0)+,E19
	dc.w	$FE58,$0C01		; LOAD (a0)+,E20
	dc.w	$FE58,$0D01		; LOAD (a0)+,E21
	dc.w	$FE58,$0E01		; LOAD (a0)+,E22
	dc.w	$FE58,$0F01		; LOAD (a0)+,E23
	endc
	move.l	#STACK,a0
	move.l	a0,usp
	move.l	a0,sp
	movem.l	work,d0-d7/a0-a6
	clr.w	-(sp)
	move.l	#CODE,-(sp)
	move.w	srin,-(sp)
	rte

vecs:	rept	62
	bsr.w	vec
	endr
vec:	move.l	(sp)+,vnum		; (the flags are in the frame)
	movem.l	d0-d7/a0-a6,got
	ifne	X080
	lea	quad,a0
	dc.w	$FE18,$0004		; STORE D0,(a0)+
	dc.w	$FE18,$1004		; STORE D1,(a0)+
	dc.w	$FE18,$2004		; STORE D2,(a0)+
	dc.w	$FE18,$3004		; STORE D3,(a0)+
	dc.w	$FE18,$4004		; STORE D4,(a0)+
	dc.w	$FE18,$5004		; STORE D5,(a0)+
	dc.w	$FE18,$6004		; STORE D6,(a0)+
	dc.w	$FE18,$7004		; STORE D7,(a0)+
	lea	got+92,a0
	dc.w	$10C8		; MOVE.L B0,(a0)+
	dc.w	$10C9		; MOVE.L B1,(a0)+
	dc.w	$10CA		; MOVE.L B2,(a0)+
	dc.w	$10CB		; MOVE.L B3,(a0)+
	dc.w	$10CC		; MOVE.L B4,(a0)+
	dc.w	$10CD		; MOVE.L B5,(a0)+
	dc.w	$10CE		; MOVE.L B6,(a0)+
	dc.w	$10CF		; MOVE.L B7,(a0)+
	dc.w	$FE18,$8004		; STORE E0,(a0)+
	dc.w	$FE18,$9004		; STORE E1,(a0)+
	dc.w	$FE18,$A004		; STORE E2,(a0)+
	dc.w	$FE18,$B004		; STORE E3,(a0)+
	dc.w	$FE18,$C004		; STORE E4,(a0)+
	dc.w	$FE18,$D004		; STORE E5,(a0)+
	dc.w	$FE18,$E004		; STORE E6,(a0)+
	dc.w	$FE18,$F004		; STORE E7,(a0)+
	dc.w	$FE98,$0004		; STORE E8,(a0)+
	dc.w	$FE98,$1004		; STORE E9,(a0)+
	dc.w	$FE98,$2004		; STORE E10,(a0)+
	dc.w	$FE98,$3004		; STORE E11,(a0)+
	dc.w	$FE98,$4004		; STORE E12,(a0)+
	dc.w	$FE98,$5004		; STORE E13,(a0)+
	dc.w	$FE98,$6004		; STORE E14,(a0)+
	dc.w	$FE98,$7004		; STORE E15,(a0)+
	dc.w	$FE98,$8004		; STORE E16,(a0)+
	dc.w	$FE98,$9004		; STORE E17,(a0)+
	dc.w	$FE98,$A004		; STORE E18,(a0)+
	dc.w	$FE98,$B004		; STORE E19,(a0)+
	dc.w	$FE98,$C004		; STORE E20,(a0)+
	dc.w	$FE98,$D004		; STORE E21,(a0)+
	dc.w	$FE98,$E004		; STORE E22,(a0)+
	dc.w	$FE98,$F004		; STORE E23,(a0)+
	lea	quad,a0
	lea	got+60,a1
	moveq	#7,d0
.q:	move.l	(a0),(a1)+
	addq.l	#8,a0
	dbra	d0,.q
	endc
	move.l	recp,a5
	move.l	vnum,d1
	sub.l	#vecs-4,d1
	lsr.l	#2,d1			; the vector
	moveq	#1,d0
	moveq	#0,d2
	move.w	(a5)+,d2
	cmp.l	d1,d2
	bne	bad
	moveq	#2,d0
	move.l	2(sp),d1
	move.l	(a5)+,d2
	cmp.l	d1,d2
	bne	bad
	moveq	#3,d0
	moveq	#0,d1
	move.w	(sp),d1
	moveq	#0,d2
	move.w	(a5)+,d2
	cmp.l	d1,d2
	bne	bad
	move.l	usp,a0
	btst	#13,d1
	beq.s	.usr
	lea	8(sp),a0
.usr:	move.l	a0,d1
	moveq	#4,d0
	move.l	(a5)+,d2		; 0: not looked at
	beq.s	.a7
	cmp.l	d1,d2
	bne	bad
.a7:	bsr	delta
	lea	work,a0
	lea	got,a1
	move.l	#$100,d0
.r:	move.l	(a0)+,d2
	move.l	(a1)+,d1
	cmp.l	d1,d2
	bne	bad
	addq.w	#1,d0
	cmp.w	#$100+NBLK,d0
	bne.s	.r
	movem.l	(a5)+,d4-d7
	ifne	X080			; less the low bits expected
	moveq	#2,d3
	moveq	#8,d0
	move.l	d4,d2
	dc.w	$4C05,$3C20		; MSAC D5,D3,ACC0
	dc.w	$4E7A,$181C		; MOVEC ACC0,D1
	cmp.l	d1,d2
	bne	bad
	moveq	#9,d0
	move.l	d6,d2
	dc.w	$4C07,$3C21		; MSAC D7,D3,ACC1
	dc.w	$4E7A,$181D		; MOVEC ACC1,D1
	cmp.l	d1,d2
	bne	bad
	endc
.x:	move.w	(a5)+,d0		; memory: address, expected, before
	beq.s	.xe
	moveq	#0,d2
	move.w	(a5)+,d2
	moveq	#0,d1
	move.w	d0,a0
	move.b	(a0),d1
	cmp.b	d1,d2
	bne	bad
	move.w	(a5)+,d1
	move.b	d1,(a0)
	bra.s	.x
.xe:	bsr	sum			; nothing else has changed
	moveq	#5,d0
	move.l	msum,d2
	cmp.l	d1,d2
	bne	bad
	move.l	a5,recp
	bra	next

sum:	lea	(BUF).w,a0
	moveq	#BUFN/4-1,d0
	moveq	#0,d1
.s:	rol.l	#1,d1
	add.l	(a0)+,d1
	dbra	d0,.s
	rts
delta:	lea	work,a1			; (offset, long word) into the block
.d:	move.w	(a5)+,d0
	bmi.s	.e
	move.l	(a5)+,(a1,d0.w)
	bra.s	.d
.e:	rts

pass:	move.w	#$600D,$F102
s:	bra.s	s
bad:	move.l	d0,$F104
	move.l	d1,$F104
	move.l	d2,$F104
	move.w	num,$F100
	move.w	#$BAD0,$F102
	bra.s	s

	cnop	0,4
vnum:	ds.l	1
recp:	ds.l	1
msum:	ds.l	1
acc:	ds.l	4
srin:	ds.w	1
num:	ds.w	1
quad:	ds.l	16
work:	ds.l	NBLK
got:	ds.l	NBLK
dflt:
	dc.l	$01020300,$11121311,$21222322,$31323333,$41424344,$51525355,$61626366,$71727377,$01020308,$11121319,$2122232A,$3132333B
	dc.l	$4142434C,$5152535D,$6162636E,$D0D0D000,$D0D0D001,$D0D0D002,$D0D0D003,$D0D0D004,$D0D0D005,$D0D0D006,$D0D0D007,$B0B0B000
	dc.l	$B0B0B001,$B0B0B002,$B0B0B003,$B0B0B004,$B0B0B005,$B0B0B006,$B0B0B007,$E0E1E2E3,$E4E5E600,$E0E1E2E3,$E4E5E601,$E0E1E2E3
	dc.l	$E4E5E602,$E0E1E2E3,$E4E5E603,$E0E1E2E3,$E4E5E604,$E0E1E2E3,$E4E5E605,$E0E1E2E3,$E4E5E606,$E0E1E2E3,$E4E5E607,$E0E1E2E3
	dc.l	$E4E5E608,$E0E1E2E3,$E4E5E609,$E0E1E2E3,$E4E5E60A,$E0E1E2E3,$E4E5E60B,$E0E1E2E3,$E4E5E60C,$E0E1E2E3,$E4E5E60D,$E0E1E2E3
	dc.l	$E4E5E60E,$E0E1E2E3,$E4E5E60F,$E0E1E2E3,$E4E5E610,$E0E1E2E3,$E4E5E611,$E0E1E2E3,$E4E5E612,$E0E1E2E3,$E4E5E613,$E0E1E2E3
	dc.l	$E4E5E614,$E0E1E2E3,$E4E5E615,$E0E1E2E3,$E4E5E616,$E0E1E2E3,$E4E5E617
	org	$10000
recs:
; 1: AMMX code that traps
	dc.w	$0002,$FE00,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 2: AMMX code that traps
	dc.w	$0002,$FE00,$000D,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 3: AMMX code that traps
	dc.w	$0002,$FE00,$000E,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 4: AMMX code that traps
	dc.w	$0002,$FE00,$000F,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 5: AMMX code that traps
	dc.w	$0002,$FE00,$001F,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 6: AMMX code that traps
	dc.w	$0002,$FE00,$0027,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 7: AMMX code that traps
	dc.w	$0002,$FE00,$002B,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 8: AMMX code that traps
	dc.w	$0002,$FE00,$003A,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 9: AMMX code that traps
	dc.w	$0002,$FE00,$003B,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 10: AMMX code that traps
	dc.w	$0002,$FE00,$003C,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 11: AMMX code that traps
	dc.w	$0002,$FE00,$003D,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 12: AMMX code that traps
	dc.w	$0002,$FE00,$003E,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 13: AMMX code that traps
	dc.w	$0002,$FE00,$003F,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 14: AMMX code that traps
	dc.w	$0002,$FE00,$0040,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 15: AMMX code that traps
	dc.w	$0002,$FE00,$0041,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 16: AMMX code that traps
	dc.w	$0002,$FE00,$0042,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 17: AMMX code that traps
	dc.w	$0002,$FE00,$0043,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 18: AMMX code that traps
	dc.w	$0002,$FE00,$0044,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 19: AMMX code that traps
	dc.w	$0002,$FE00,$0045,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 20: AMMX code that traps
	dc.w	$0002,$FE00,$0046,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 21: AMMX code that traps
	dc.w	$0002,$FE00,$0047,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 22: AMMX code that traps
	dc.w	$0002,$FE00,$0048,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 23: AMMX code that traps
	dc.w	$0002,$FE00,$0049,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 24: AMMX code that traps
	dc.w	$0002,$FE00,$004A,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 25: AMMX code that traps
	dc.w	$0002,$FE00,$004B,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 26: AMMX code that traps
	dc.w	$0002,$FE00,$004C,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 27: AMMX code that traps
	dc.w	$0002,$FE00,$004D,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 28: AMMX code that traps
	dc.w	$0002,$FE00,$004E,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 29: AMMX code that traps
	dc.w	$0002,$FE00,$004F,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 30: AMMX code that traps
	dc.w	$0002,$FE00,$0050,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 31: AMMX code that traps
	dc.w	$0002,$FE00,$0051,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 32: AMMX code that traps
	dc.w	$0002,$FE00,$0052,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 33: AMMX code that traps
	dc.w	$0002,$FE00,$0053,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 34: AMMX code that traps
	dc.w	$0002,$FE00,$0054,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 35: AMMX code that traps
	dc.w	$0002,$FE00,$0055,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 36: AMMX code that traps
	dc.w	$0002,$FE00,$0056,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 37: AMMX code that traps
	dc.w	$0002,$FE00,$0057,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 38: AMMX code that traps
	dc.w	$0002,$FE00,$0058,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 39: AMMX code that traps
	dc.w	$0002,$FE00,$0059,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 40: AMMX code that traps
	dc.w	$0002,$FE00,$005A,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 41: AMMX code that traps
	dc.w	$0002,$FE00,$005B,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 42: AMMX code that traps
	dc.w	$0002,$FE00,$005C,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 43: AMMX code that traps
	dc.w	$0002,$FE00,$005D,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 44: AMMX code that traps
	dc.w	$0002,$FE00,$005E,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 45: AMMX code that traps
	dc.w	$0002,$FE00,$005F,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 46: AMMX code that traps
	dc.w	$0002,$FE00,$0060,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 47: AMMX code that traps
	dc.w	$0002,$FE00,$0061,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 48: AMMX code that traps
	dc.w	$0002,$FE00,$0062,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 49: AMMX code that traps
	dc.w	$0002,$FE00,$0063,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 50: AMMX code that traps
	dc.w	$0002,$FE00,$0064,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 51: AMMX code that traps
	dc.w	$0002,$FE00,$0065,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 52: AMMX code that traps
	dc.w	$0002,$FE00,$0066,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 53: AMMX code that traps
	dc.w	$0002,$FE00,$0067,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 54: AMMX code that traps
	dc.w	$0002,$FE00,$0068,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 55: AMMX code that traps
	dc.w	$0002,$FE00,$0069,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 56: AMMX code that traps
	dc.w	$0002,$FE00,$006A,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 57: AMMX code that traps
	dc.w	$0002,$FE00,$006B,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 58: AMMX code that traps
	dc.w	$0002,$FE00,$006C,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 59: AMMX code that traps
	dc.w	$0002,$FE00,$006D,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 60: AMMX code that traps
	dc.w	$0002,$FE00,$006E,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 61: AMMX code that traps
	dc.w	$0002,$FE00,$006F,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 62: AMMX code that traps
	dc.w	$0002,$FE00,$0070,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 63: AMMX code that traps
	dc.w	$0002,$FE00,$0071,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 64: AMMX code that traps
	dc.w	$0002,$FE00,$0072,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 65: AMMX code that traps
	dc.w	$0002,$FE00,$0073,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 66: AMMX code that traps
	dc.w	$0002,$FE00,$0074,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 67: AMMX code that traps
	dc.w	$0002,$FE00,$0075,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 68: AMMX code that traps
	dc.w	$0002,$FE00,$0076,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 69: AMMX code that traps
	dc.w	$0002,$FE00,$0077,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 70: AMMX code that traps
	dc.w	$0002,$FE00,$0078,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 71: AMMX code that traps
	dc.w	$0002,$FE00,$0079,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 72: AMMX code that traps
	dc.w	$0002,$FE00,$007A,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 73: AMMX code that traps
	dc.w	$0002,$FE00,$007B,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 74: AMMX code that traps
	dc.w	$0002,$FE00,$007C,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 75: AMMX code that traps
	dc.w	$0002,$FE00,$007D,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 76: AMMX code that traps
	dc.w	$0002,$FE00,$007E,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 77: AMMX code that traps
	dc.w	$0002,$FE00,$007F,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 78: AMMX code that traps
	dc.w	$0002,$FE00,$0080,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 79: AMMX code that traps
	dc.w	$0002,$FE00,$0081,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 80: AMMX code that traps
	dc.w	$0002,$FE00,$0082,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 81: AMMX code that traps
	dc.w	$0002,$FE00,$0083,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 82: AMMX code that traps
	dc.w	$0002,$FE00,$0084,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 83: AMMX code that traps
	dc.w	$0002,$FE00,$0085,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 84: AMMX code that traps
	dc.w	$0002,$FE00,$0086,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 85: AMMX code that traps
	dc.w	$0002,$FE00,$0087,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 86: AMMX code that traps
	dc.w	$0002,$FE00,$0088,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 87: AMMX code that traps
	dc.w	$0002,$FE00,$0089,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 88: AMMX code that traps
	dc.w	$0002,$FE00,$008A,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 89: AMMX code that traps
	dc.w	$0002,$FE00,$008B,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 90: AMMX code that traps
	dc.w	$0002,$FE00,$008C,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 91: AMMX code that traps
	dc.w	$0002,$FE00,$008D,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 92: AMMX code that traps
	dc.w	$0002,$FE00,$008E,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 93: AMMX code that traps
	dc.w	$0002,$FE00,$008F,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 94: AMMX code that traps
	dc.w	$0002,$FE00,$0090,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 95: AMMX code that traps
	dc.w	$0002,$FE00,$0091,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 96: AMMX code that traps
	dc.w	$0002,$FE00,$0092,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 97: AMMX code that traps
	dc.w	$0002,$FE00,$0093,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 98: AMMX code that traps
	dc.w	$0002,$FE00,$0094,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 99: AMMX code that traps
	dc.w	$0002,$FE00,$0095,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 100: AMMX code that traps
	dc.w	$0002,$FE00,$0096,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 101: AMMX code that traps
	dc.w	$0002,$FE00,$0097,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 102: AMMX code that traps
	dc.w	$0002,$FE00,$0098,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 103: AMMX code that traps
	dc.w	$0002,$FE00,$0099,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 104: AMMX code that traps
	dc.w	$0002,$FE00,$009A,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 105: AMMX code that traps
	dc.w	$0002,$FE00,$009B,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 106: AMMX code that traps
	dc.w	$0002,$FE00,$009C,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 107: AMMX code that traps
	dc.w	$0002,$FE00,$009D,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 108: AMMX code that traps
	dc.w	$0002,$FE00,$009E,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 109: AMMX code that traps
	dc.w	$0002,$FE00,$009F,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 110: AMMX code that traps
	dc.w	$0002,$FE00,$00A0,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 111: AMMX code that traps
	dc.w	$0002,$FE00,$00A1,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 112: AMMX code that traps
	dc.w	$0002,$FE00,$00A2,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 113: AMMX code that traps
	dc.w	$0002,$FE00,$00A3,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 114: AMMX code that traps
	dc.w	$0002,$FE00,$00A4,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 115: AMMX code that traps
	dc.w	$0002,$FE00,$00A5,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 116: AMMX code that traps
	dc.w	$0002,$FE00,$00A6,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 117: AMMX code that traps
	dc.w	$0002,$FE00,$00A7,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 118: AMMX code that traps
	dc.w	$0002,$FE00,$00A8,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 119: AMMX code that traps
	dc.w	$0002,$FE00,$00A9,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 120: AMMX code that traps
	dc.w	$0002,$FE00,$00AA,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 121: AMMX code that traps
	dc.w	$0002,$FE00,$00AB,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 122: AMMX code that traps
	dc.w	$0002,$FE00,$00AC,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 123: AMMX code that traps
	dc.w	$0002,$FE00,$00AD,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 124: AMMX code that traps
	dc.w	$0002,$FE00,$00AE,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 125: AMMX code that traps
	dc.w	$0002,$FE00,$00AF,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 126: AMMX code that traps
	dc.w	$0002,$FE00,$00B0,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 127: AMMX code that traps
	dc.w	$0002,$FE00,$00B1,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 128: AMMX code that traps
	dc.w	$0002,$FE00,$00B2,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 129: AMMX code that traps
	dc.w	$0002,$FE00,$00B3,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 130: AMMX code that traps
	dc.w	$0002,$FE00,$00B4,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 131: AMMX code that traps
	dc.w	$0002,$FE00,$00B5,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 132: AMMX code that traps
	dc.w	$0002,$FE00,$00B6,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 133: AMMX code that traps
	dc.w	$0002,$FE00,$00B7,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 134: AMMX code that traps
	dc.w	$0002,$FE00,$00B8,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 135: AMMX code that traps
	dc.w	$0002,$FE00,$00B9,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 136: AMMX code that traps
	dc.w	$0002,$FE00,$00BA,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 137: AMMX code that traps
	dc.w	$0002,$FE00,$00BB,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 138: AMMX code that traps
	dc.w	$0002,$FE00,$00BC,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 139: AMMX code that traps
	dc.w	$0002,$FE00,$00BD,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 140: AMMX code that traps
	dc.w	$0002,$FE00,$00BE,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 141: AMMX code that traps
	dc.w	$0002,$FE00,$00BF,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 142: AMMX code that traps
	dc.w	$0002,$FE00,$00C0,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 143: AMMX code that traps
	dc.w	$0002,$FE00,$00C1,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 144: AMMX code that traps
	dc.w	$0002,$FE00,$00C2,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 145: AMMX code that traps
	dc.w	$0002,$FE00,$00C3,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 146: AMMX code that traps
	dc.w	$0002,$FE00,$00C4,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 147: AMMX code that traps
	dc.w	$0002,$FE00,$00C5,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 148: AMMX code that traps
	dc.w	$0002,$FE00,$00C6,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 149: AMMX code that traps
	dc.w	$0002,$FE00,$00C7,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 150: AMMX code that traps
	dc.w	$0002,$FE00,$00C8,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 151: AMMX code that traps
	dc.w	$0002,$FE00,$00C9,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 152: AMMX code that traps
	dc.w	$0002,$FE00,$00CA,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 153: AMMX code that traps
	dc.w	$0002,$FE00,$00CB,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 154: AMMX code that traps
	dc.w	$0002,$FE00,$00CC,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 155: AMMX code that traps
	dc.w	$0002,$FE00,$00CD,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 156: AMMX code that traps
	dc.w	$0002,$FE00,$00CE,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 157: AMMX code that traps
	dc.w	$0002,$FE00,$00CF,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 158: AMMX code that traps
	dc.w	$0002,$FE00,$00D0,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 159: AMMX code that traps
	dc.w	$0002,$FE00,$00D1,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 160: AMMX code that traps
	dc.w	$0002,$FE00,$00D2,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 161: AMMX code that traps
	dc.w	$0002,$FE00,$00D3,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 162: AMMX code that traps
	dc.w	$0002,$FE00,$00D4,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 163: AMMX code that traps
	dc.w	$0002,$FE00,$00D5,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 164: AMMX code that traps
	dc.w	$0002,$FE00,$00D6,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 165: AMMX code that traps
	dc.w	$0002,$FE00,$00D7,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 166: AMMX code that traps
	dc.w	$0002,$FE00,$00D8,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 167: AMMX code that traps
	dc.w	$0002,$FE00,$00D9,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 168: AMMX code that traps
	dc.w	$0002,$FE00,$00DA,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 169: AMMX code that traps
	dc.w	$0002,$FE00,$00DB,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 170: AMMX code that traps
	dc.w	$0002,$FE00,$00DC,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 171: AMMX code that traps
	dc.w	$0002,$FE00,$00DD,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 172: AMMX code that traps
	dc.w	$0002,$FE00,$00DE,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 173: AMMX code that traps
	dc.w	$0002,$FE00,$00DF,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 174: AMMX code that traps
	dc.w	$0002,$FE00,$00E0,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 175: AMMX code that traps
	dc.w	$0002,$FE00,$00E1,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 176: AMMX code that traps
	dc.w	$0002,$FE00,$00E2,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 177: AMMX code that traps
	dc.w	$0002,$FE00,$00E3,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 178: AMMX code that traps
	dc.w	$0002,$FE00,$00E4,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 179: AMMX code that traps
	dc.w	$0002,$FE00,$00E5,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 180: AMMX code that traps
	dc.w	$0002,$FE00,$00E6,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 181: AMMX code that traps
	dc.w	$0002,$FE00,$00E7,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 182: AMMX code that traps
	dc.w	$0002,$FE00,$00E8,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 183: AMMX code that traps
	dc.w	$0002,$FE00,$00E9,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 184: AMMX code that traps
	dc.w	$0002,$FE00,$00EA,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 185: AMMX code that traps
	dc.w	$0002,$FE00,$00EB,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 186: AMMX code that traps
	dc.w	$0002,$FE00,$00EC,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 187: AMMX code that traps
	dc.w	$0002,$FE00,$00ED,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 188: AMMX code that traps
	dc.w	$0002,$FE00,$00EE,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 189: AMMX code that traps
	dc.w	$0002,$FE00,$00EF,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 190: AMMX code that traps
	dc.w	$0002,$FE00,$00F0,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 191: AMMX code that traps
	dc.w	$0002,$FE00,$00F1,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 192: AMMX code that traps
	dc.w	$0002,$FE00,$00F2,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 193: AMMX code that traps
	dc.w	$0002,$FE00,$00F3,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 194: AMMX code that traps
	dc.w	$0002,$FE00,$00F4,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 195: AMMX code that traps
	dc.w	$0002,$FE00,$00F5,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 196: AMMX code that traps
	dc.w	$0002,$FE00,$00F6,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 197: AMMX code that traps
	dc.w	$0002,$FE00,$00F7,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 198: AMMX code that traps
	dc.w	$0002,$FE00,$00F8,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 199: AMMX code that traps
	dc.w	$0002,$FE00,$00F9,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 200: AMMX code that traps
	dc.w	$0002,$FE00,$00FA,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 201: AMMX code that traps
	dc.w	$0002,$FE00,$00FB,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 202: AMMX code that traps
	dc.w	$0002,$FE00,$00FC,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 203: AMMX code that traps
	dc.w	$0002,$FE00,$00FD,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 204: AMMX code that traps
	dc.w	$0002,$FE00,$00FE,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 205: AMMX code that traps
	dc.w	$0002,$FE00,$00FF,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 206: AMMX word that traps
	dc.w	$0004,$FE10,$4101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 207: AMMX word that traps
	dc.w	$0004,$FE10,$8101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 208: AMMX word that traps
	dc.w	$0004,$FE10,$C101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 209: AMMX word that traps
	dc.w	$0004,$FE10,$2101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 210: AMMX word that traps
	dc.w	$0004,$FE90,$0101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 211: AMMX word that traps
	dc.w	$0004,$FE90,$1101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 212: AMMX word that traps
	dc.w	$0004,$FE10,$0204,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 213: AMMX word that traps
	dc.w	$0004,$FE50,$0004,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 214: AMMX word that traps
	dc.w	$0004,$FE10,$1F04,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 215: AMMX word that traps
	dc.w	$0004,$FE50,$0104,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 216: AMMX word that traps
	dc.w	$0004,$FF38,$0004,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 217: AMMX word that traps
	dc.w	$0004,$FF39,$0004,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 218: AMMX word that traps
	dc.w	$0004,$FE3C,$0004,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 219: AMMX word that traps
	dc.w	$0004,$FE3A,$0004,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 220: AMMX word that traps
	dc.w	$0004,$FE3B,$0004,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 221: AMMX word that traps
	dc.w	$0004,$FF3C,$0105,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 222: AMMX word that traps
	dc.w	$0004,$FE3C,$0106,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 223: AMMX word that traps
	dc.w	$0004,$FE3C,$0107,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 224: AMMX word that traps
	dc.w	$0004,$FE3C,$0124,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 225: AMMX word that traps
	dc.w	$0004,$FE3C,$0125,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 226: AMMX word that traps
	dc.w	$0004,$FE3C,$0126,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 227: AMMX word that traps
	dc.w	$0004,$FE50,$0126,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 228: AMMX word that traps
	dc.w	$0004,$FE3D,$0101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 229: AMMX word that traps
	dc.w	$0004,$FE3E,$0101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 230: AMMX word that traps
	dc.w	$0004,$FF38,$0101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 231: AMMX word that traps
	dc.w	$0004,$FF39,$0101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 232: AMMX word that traps
	dc.w	$0004,$FF3A,$0101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 233: AMMX word that traps
	dc.w	$0004,$FF3B,$0101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 234: AMMX word that traps
	dc.w	$0004,$FF3D,$0101,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 235: AMMX word that traps
	dc.w	$0004,$FE01,$0402,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 236: AMMX word that traps
	dc.w	$0004,$FE10,$0402,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 237: AMMX word that traps
	dc.w	$0004,$FE00,$0502,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 238: AMMX word that traps
	dc.w	$0004,$FE80,$0402,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 239: AMMX word that traps
	dc.w	$0004,$FE00,$1403,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 240: AMMX word that traps
	dc.w	$0004,$FE02,$0403,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 241: AMMX word that traps
	dc.w	$0004,$FE02,$042A,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 242: AMMX word that traps
	dc.w	$0004,$FE10,$042A,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 243: AMMX word that traps
	dc.w	$0004,$FE80,$042A,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 244: AMMX word that traps
	dc.w	$0004,$FE00,$142A,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 245: AMMX word that traps
	dc.w	$0004,$FE00,$111C,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 246: AMMX word that traps
	dc.w	$0004,$FE00,$131D,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 247: AMMX word that traps
	dc.w	$0004,$FE00,$031E,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 248: AMMX word that traps
	dc.w	$0004,$FE00,$121E,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 249: AMMX word that traps
	dc.w	$0004,$FE80,$021E,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 250: AMMX word that traps
	dc.w	$0004,$FE00,$1128,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 251: AMMX word that traps
	dc.w	$0004,$FE80,$0128,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 252: AMMX word that traps
	dc.w	$0004,$FE3F,$0010,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 253: AMMX word that traps
	dc.w	$0004,$FE3F,$00F0,$0000,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000B
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
	dc.w	0
