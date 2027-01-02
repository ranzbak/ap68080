; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080, 68080 integer additions: have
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
; 1: ADDIW.L (manual)
	dc.w	$0002,$06C0,$8001,$0000
	dc.w	0
	dc.l	$00123456
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001004
	dc.w	$2711
	dc.l	$00008000
	dc.w	0
	dc.l	$0011B457
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 2: ADDIW.L overflow, 2(a0)
	dc.w	$0003,$06E8,$0001,$0002,$4002,$007F,$4003,$00FF,$4004,$00FF,$4005,$00FF
	dc.w	$0000
	dc.w	32
	dc.l	$00004000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001006
	dc.w	$270A
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$4002,$0080,$007F,$4003,$0000,$00FF,$4004,$0000,$00FF,$4005,$0000,$00FF
	dc.w	$0000
; 3: ADDIW.L a7 as address register
	dc.w	$0002,$06CF,$0001,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 4: ADDIW.L #1,#
	dc.w	$0002,$06FC,$0001,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 5: ADDIW.L to d16(pc)
	dc.w	$0003,$06FA,$0001,$0000,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 6: CMPIW.L less
	dc.w	$0002,$4E01,$0006,$0000
	dc.w	4
	dc.l	$00000005
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001004
	dc.w	$2719
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 7: CMPIW.L equal, extended
	dc.w	$0002,$4E01,$8000,$0000
	dc.w	4
	dc.l	$FFFF8000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001004
	dc.w	$2714
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 8: CMPIW.L d16(pc)
	dc.w	$0003,$4E3A,$0001,$0080,$1084,$0012,$1085,$0034,$1086,$0056,$1087,$0078
	dc.w	$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001006
	dc.w	$2710
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 9: CMPIW.L #,An
	dc.w	$0002,$4E08,$0001,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 10: EXTUB.L (manual)
	dc.w	$0001,$4BC0,$0000
	dc.w	0
	dc.l	$ABCDEFE3
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001002
	dc.w	$2710
	dc.l	$00008000
	dc.w	0
	dc.l	$000000E3
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 11: EXTUB.L zero
	dc.w	$0001,$4BC7,$0000
	dc.w	28
	dc.l	$ABCDEF00
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001002
	dc.w	$2714
	dc.l	$00008000
	dc.w	28
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 12: EXTUW.L
	dc.w	$0001,$4DC3,$0000
	dc.w	12
	dc.l	$1234FFFF
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001002
	dc.w	$2710
	dc.l	$00008000
	dc.w	12
	dc.l	$0000FFFF
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 13: 4FC0 is free
	dc.w	$0001,$4FC0,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 14: MOVZ2 in user mode
	dc.w	$0002,$0E50,$20D2,$0000
	dc.w	32
	dc.l	$00004000
	dc.w	-1
	dc.w	$0000
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0008
	dc.l	$00001000
	dc.w	$0000
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 15: MOVES still works
	dc.w	$0002,$0E50,$1000,$4000,$0012,$4001,$0034,$0000
	dc.w	32
	dc.l	$00004000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001004
	dc.w	$271F
	dc.l	$00008000
	dc.w	4
	dc.l	$11121234
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 16: MOVES ([4,a0],8),d1 too
	dc.w	$0005,$0E70,$1000,$0162,$0004,$0008,$4004,$0000,$4005,$0000,$4006,$0040
	dc.w	$4007,$0040,$4048,$0012,$4049,$0034,$0000
	dc.w	32
	dc.l	$00004000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$0000100A
	dc.w	$271F
	dc.l	$00008000
	dc.w	4
	dc.l	$11121234
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 17: BRA.S+ 128
	dc.w	$0001,$6001,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001082
	dc.w	$271F
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 18: BRA.S+ 254
	dc.w	$0001,$607F,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001100
	dc.w	$271F
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 19: BRA.S+ -256
	dc.w	$0001,$6081,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00000F02
	dc.w	$271F
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 20: BRA.S+ -132
	dc.w	$0001,$60FD,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00000F7E
	dc.w	$271F
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 21: BNE.S+ not taken
	dc.w	$0001,$6601,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001002
	dc.w	$271F
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 22: BEQ.S+ taken
	dc.w	$0001,$6703,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001084
	dc.w	$271F
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 23: BSR.S+
	dc.w	$0001,$6101,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001082
	dc.w	$271F
	dc.l	$00007FFC
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$7FFC,$0000,$0000,$7FFD,$0000,$0000,$7FFE,$0010,$0000,$7FFF,$0002,$0000
	dc.w	$0000
; 24: BRA.W odd
	dc.w	$0002,$6000,$0101,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0003
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 25: BRA.L odd
	dc.w	$0003,$60FF,$0000,$0101,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0003
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 26: DBF.L borrows from the upper word
	dc.w	$0002,$51C8,$0101,$0000
	dc.w	0
	dc.l	$00010000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001102
	dc.w	$271F
	dc.l	$00008000
	dc.w	0
	dc.l	$0000FFFF
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 27: DBF.L ends at -1
	dc.w	$0002,$51C8,$0101,$0000
	dc.w	0
	dc.l	$00000000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001004
	dc.w	$271F
	dc.l	$00008000
	dc.w	0
	dc.l	$FFFFFFFF
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 28: DBF.L with 0000FFFF left goes on
	dc.w	$0002,$51C8,$FF81,$0000
	dc.w	0
	dc.l	$00020000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00000F82
	dc.w	$271F
	dc.l	$00008000
	dc.w	0
	dc.l	$0001FFFF
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 29: DBEQ.L condition true
	dc.w	$0002,$57C8,$0101,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001004
	dc.w	$271F
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 30: DBF.W
	dc.w	$0002,$51C8,$0100,$0000
	dc.w	0
	dc.l	$00010000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001004
	dc.w	$271F
	dc.l	$00008000
	dc.w	0
	dc.l	$0001FFFF
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 31: MOVEC of no register, user mode
	dc.w	$0002,$4E7A,$0888,$0000
	dc.w	-1
	dc.w	$0000
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0008
	dc.l	$00001000
	dc.w	$0000
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 32: MOVEC of no register
	dc.w	$0002,$4E7A,$0888,$0000
	dc.w	-1
	dc.w	$271F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001000
	dc.w	$271F
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 33: MOVE sr,d0, user mode
	dc.w	$0001,$40C0,$0000
	dc.w	-1
	dc.w	$081F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001002
	dc.w	$081F
	dc.l	$00008000
	dc.w	0
	dc.l	$0102081F
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 34: ORI #$800,sr, user mode
	dc.w	$0002,$007C,$0800,$0000
	dc.w	-1
	dc.w	$001F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001004
	dc.w	$081F
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 35: ANDI #$F7FF,sr, user mode
	dc.w	$0002,$027C,$F7FF,$0000
	dc.w	-1
	dc.w	$081F
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0004
	dc.l	$00001004
	dc.w	$001F
	dc.l	$00008000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 36: ORI #$801,sr, user mode
	dc.w	$0002,$007C,$0801,$0000
	dc.w	-1
	dc.w	$0000
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0008
	dc.l	$00001000
	dc.w	$0000
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 37: ANDI #$F7FE,sr, user mode
	dc.w	$0002,$027C,$F7FE,$0000
	dc.w	-1
	dc.w	$0000
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0008
	dc.l	$00001000
	dc.w	$0000
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 38: EORI #$800,sr, user mode
	dc.w	$0002,$0A7C,$0800,$0000
	dc.w	-1
	dc.w	$0000
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0008
	dc.l	$00001000
	dc.w	$0000
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 39: EORI #$F7FF,sr, user mode
	dc.w	$0002,$0A7C,$F7FF,$0000
	dc.w	-1
	dc.w	$0000
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0008
	dc.l	$00001000
	dc.w	$0000
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 40: MOVE d0,sr, user mode
	dc.w	$0001,$46C0,$0000
	dc.w	-1
	dc.w	$0000
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0008
	dc.l	$00001000
	dc.w	$0000
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
; 41: the Apollo bit goes into the frame
	dc.w	$0001,$A000,$0000
	dc.w	-1
	dc.w	$0800
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$000A
	dc.l	$00001000
	dc.w	$0800
	dc.l	$00000000
	dc.w	-1
	dc.l	$00000000,$00000000,$00000000,$00000000
	dc.w	$0000
	dc.w	0
