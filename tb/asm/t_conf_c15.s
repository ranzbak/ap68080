; SPDX-License-Identifier: GPL-2.0-or-later
; doc/ISA.md C15: operation words the 68080 reuses, one of each group of section 3.  68040: the exception, or what its own instruction
; with that word does.  68080: the new instruction.  Every such word on a 68040: t_x080_off; every row with all its cases: t_x080_*.
	include	"asm/conf.i"
ILL	equ	$0010			; vector 4
LNF	equ	$002C			; vector 11
PRV	equ	$0020			; vector 8
; run (conf.i) with the same memory and registers every time; the wide ones stay as they are
go	macro
	move.l	#$01020304,(BUF).l
	move.l	#$01020304,(BUF+4).l
	lea	(BUF).l,a0
	lea	(BUF+$40).l,a1
	move.l	#$FFFF8004,d1
	move.l	#$00000003,d2
	run	\1,<\2>,\3,\4,\5,\6,\7,\8
	endm
start:
	tst.w	(x80).l
	beq.s	.b
	lea	($00123456).l,a0
	dc.w	$4350			; lea (a0),b1
.b:	go	$0010,<dc.w $06C1,$8001>,ILL,0,$10,RAN,6,$19		; addiw.l #$8001,d1
	want	regs+4,$FFFF8004,$FFFF0005
	go	$0010,<dc.w $4E01,$8004>,ILL,0,$10,RAN,6,$14		; cmpiw.l #$8004,d1
	go	$0010,<dc.w $4BC1>,ILL,0,$10,RAN,4,$10			; extub.l d1
	want	regs+4,$FFFF8004,$00000004
	go	$0010,<dc.w $4DC1>,ILL,0,$10,RAN,4,$10			; extuw.l d1
	want	regs+4,$FFFF8004,$00008004
	go	$0010,<dc.w $323D,$8123>,ILL,0,$10,RAN,6,$18		; moviw.l #$8123,d1
	want	regs+4,$FFFF8004,$FFFF8123
	go	$0010,<dc.w $4CC2,$1FAC>,ILL,0,$10,RAN,6,$10		; perm d2,d1
	want	regs+4,$FFFF8004,$0480FFFF
	; the BANK prefix, and one before an instruction that does not take it
	go	$0010,<dc.w $7101,$4281>,ILL,0,$10,RAN,6,$14		; clr.l e1
	want	regs+4,$FFFF8004,$FFFF8004
	go	$0010,<dc.w $7101,$5281>,ILL,0,$10,ILL,0,$10
	want	regs+4,$FFFF8004,$FFFF8004
	; B registers
	go	$0010,<dc.w $1209>,ILL,0,$10,RAN,4,$10			; move.l b1,d1
	want	regs+4,$FFFF8004,$00123456
	go	$0010,<dc.w $41C9>,ILL,0,$10,RAN,4,$10			; lea (b1),a0
	want	regs+32,BUF,$00123456
	go	$0010,<dc.w $C381>,ILL,0,$10,RAN,4,$18			; cmp.l b1,d1
	go	$0010,<dc.w $5009>,ILL,0,$10,RAN,4,$10			; addq.l #8,b1
	go	$0010,<dc.w $1209>,ILL,0,$10,RAN,4,$10
	want	regs+4,$FFFF8004,$0012345E
	go	$0010,<dc.w $4368,2>,ILL,0,$10,RAN,6,$10		; lea 2(a0),b1
	go	$0010,<dc.w $1209>,ILL,0,$10,RAN,4,$10
	want	regs+4,$FFFF8004,BUF+2
	go	$0010,<dc.w $1241>,ILL,0,$10,RAN,4,$10			; movea.l d1,b1
	; MACL: a MULU.L with a reserved bit for a 68040
	go	$0010,<dc.w $4C01,$2020>,RAN,6,$1A,RAN,6,$10		; d2 = d1 * d2, or acc0 += d1 * d2
	want	regs+8,$FFFE800C,$00000003
	; the space of MOVES: privileged on a 68040, in supervisor mode a MOVES
	go	$0010,<dc.w $0E90,$1010>,PRV,0,$10,RAN,6,$10		; movex.l (a0),d1
	want	regs+4,$FFFF8004,$04030201
	moveq	#5,d0
	movec	d0,sfc
	go	$2710,<dc.w $0E90,$1010>,RAN,6,$2710,RAN,6,$2710
	want	regs+4,$01020304,$04030201
	go	$0010,<dc.w $0E10,$081E>,PRV,0,$10,RAN,6,$10		; clr8 (a0)
	want	BUF+4,$01020304,0
	go	$0010,<dc.w $0E90,$1000>,PRV,0,$10,PRV,0,$10		; a MOVES is one on both
	; line F
	go	$0010,<dc.w $F631,$1000>,LNF,0,$10,RAN,6,$10		; touch 0(a1,d1.w)
	go	$0010,<dc.w $F629,$1000>,LNF,0,$10,LNF,0,$10
	go	$0010,<dc.w $FE10,$0101>,LNF,0,$10,RAN,6,$10		; load (a0),d1
	want	regs+4,$FFFF8004,$01020304
	go	$0010,<dc.w $FE11,$2004>,LNF,0,$10,RAN,6,$10		; store d2,(a1)
	go	$0010,<dc.w $FE10,$010D>,LNF,0,$10,LNF,0,$10		; code $0D: free
	go	$0010,<dc.w $F800,0>,LNF,0,$10,LNF,0,$10
	; nothing of line A, no ABS and no other reuse of an illegal word
	go	$0010,<dc.w $A141>,$28,0,$10,$28,0,$10
	go	$0010,<dc.w $7181>,ILL,0,$10,ILL,0,$10
	go	$0010,<dc.w $4AFC>,ILL,0,$10,ILL,0,$10
	go	$0010,<dc.w $4E78>,ILL,0,$10,ILL,0,$10
	bra	pass
