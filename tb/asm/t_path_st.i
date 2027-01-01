; SPDX-License-Identifier: GPL-2.0-only
; T087: stores of W bytes at every offset of a line, with the lines in every state.  MODE: DTT0.  Failure number: the turn; logged: state, offset, got, expected, address.
; Turn n: offset n mod 64, state n mod 11 (those of t_path_ld.i), instruction n mod 7.  Behind the store its bytes and the ones beside them are read back at
; once, then from memory: in write-through mode every time, in copyback mode after a push at every fourth; and everything at the end.
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
TAG	equ	$4000
N	equ	64*11
SH	equ	CW+$8800		; 256 bytes for each pair of lines: 32 in front of them, 128, 96 behind

; all 16-byte lines of the two (our lines have 64 bytes, a 68040's and the model's 16)
push8	macro
	move.l	a1,a3
	moveq	#7,d0
.p\@:	cpushl	dc,(a3)
	lea	16(a3),a3
	dbra	d0,.p\@
	endm
	begin	MODE
	lea	bases(pc),a5
	moveq	#3,d5
.b:	moveq	#3,d6
	move.l	(a5)+,a0
	sub.l	#CA,a0
	lea	TAG(a0),a0
.t:	moveq	#128/4,d2
	bsr	fillm
	lea	TAG-128(a0),a0
	dbra	d6,.t
	dbra	d5,.b
	lea	bases(pc),a5		; what is around the lines too, and its copy
	lea	(SH).l,a1
	moveq	#3,d5
.c:	move.l	(a5)+,a0
	sub.l	#CA+32,a0
	moveq	#192/4,d2
	bsr	fillm
	lea	-192(a0),a0
	moveq	#192/4-1,d1
.d:	move.l	(a0)+,(a1)+
	dbra	d1,.d
	lea	64(a1),a1
	dbra	d5,.c
	moveq	#-24,d6
	moveq	#0,d5			; the turn

turn:	move.w	d5,d7
	move.l	d5,d0
	lsr.l	#6,d0
	add.w	(CAP).l,d0
	and.w	#3,d0
	lea	CW+bases,a5
	move.l	(a5,d0.w*4),a1		; line A
	lea	64(a1),a2
	moveq	#63,d4
	and.l	d5,d4
	lea	(a1,d4.l),a0		; the operand
	lsl.w	#8,d0
	lea	(SH+32).l,a6
	add.l	d0,a6
	add.l	d4,a6			; its copy
	lea	(EXP).l,a0
	moveq	#W/4,d2
	bsr	fillm
	lea	(a1,d4.l),a0
	move.l	(seed).l,d2		; the mask of two of the instructions
	move.l	d5,d0
	divu	#7,d0
	swap	d0
	move.w	d0,d3			; the instruction
	subq.w	#4,d0
	beq.s	.m
	subq.w	#1,d0
	beq.s	.m
	moveq	#-1,d2
.m:	ifeq	W-8
	cmp.w	#4,d3
	bne.s	.m4
	moveq	#-1,d2			; (FMOVE.D has none)
.m4:
	endc
	move.l	d2,d1
	lsl.l	#8,d1
	ifeq	W-8
	lsl.l	#8,d1
	endc
	lsl.l	#8,d1			; byte 0's bit on top
	ifeq	W-16
	move.l	d2,d1
	swap	d1
	endc
	lea	(EXP).l,a3
	move.l	a6,a4
	moveq	#W-1,d0
.s:	add.l	d1,d1
	bcc.s	.s1
	move.b	(a3),(a4)
.s1:	addq.l	#1,a3
	addq.l	#1,a4
	dbra	d0,.s
	push8
	lea	ops(pc),a5
	add.w	(a5,d3.w*2),a5
	move.l	d5,d0
	divu	#11,d0
	swap	d0
	lea	states(pc),a4
	add.w	(a4,d0.w*2),a4
	lea	TAG(a1),a3
	move.l	a0,d3
	loadq	8,absl
	dc.l	EXP
	immq	9,0,0,0,0
	cmp.l	#o6,a5
	bne.s	.w
	ifeq	W-8			; its bytes as words, at RES
	lea	(EXP).l,a3
	move.l	a4,-(sp)
	lea	(RES).l,a4
	moveq	#3,d0
.w1:	moveq	#0,d1
	move.b	(a3)+,d1
	swap	d1
	move.b	(a3)+,d1
	move.l	d1,(a4)+
	dbra	d0,.w1
	move.l	(sp)+,a4
	endc
	lea	TAG(a1),a3
.w:	nop
	jmp	(a4)

s1:	tst.l	(a1)
	bra.s	s0
s2:	tst.l	(a2)
	bra.s	s0
s4:	tst.l	(a3)
	tst.l	64+TAG(a3)
s3:	tst.l	(a1)
	tst.l	(a2)
	bra.s	s0
s8:	bsr.s	full
	bra.s	s0
s9:	tst.l	(a1)
	tst.l	(a2)
	tst.l	(a3)
	tst.l	TAG(a3)
s0:	nop
	jmp	(a5)
s5:	tst.l	(a1)
	nop
	tst.b	63(a2)
	jmp	(a5)
s6:	tst.l	(a2)
	nop
	tst.b	63(a1)
	jmp	(a5)
s7:	nop
	tst.b	(a1)
	jmp	(a5)
s10:	nop
	tst.b	(a1)
	tst.b	(a2)
	jmp	(a5)
full:	moveq	#3,d1
.f:	tst.l	(a3)
	tst.l	64(a3)
	lea	TAG(a3),a3
	dbra	d1,.f
	rts
states:	dc.w	s0-states,s1-states,s2-states,s3-states,s4-states,s5-states,s6-states,s7-states,s8-states,s9-states,s10-states
ops:	dc.w	o0-ops,o1-ops,o2-ops,o3-ops,o4-ops,o5-ops,o6-ops
	cnop	0,16
o0:	storeq	8,ind+0
	bra	done
o1:	storeq	8,inc+0
	add.l	#W,d3
	bra	done
o2:	lea	W(a0),a0
	storeq	8,dec+0
	bra	done
o3:	op3	$10,vaddb,8,9,24	; made one step in front of it
	storeq	24,dis+0,0
	bra	done
	ifeq	W-8
o4:	fmove.d	(EXP).l,fp1
	fmove.d	fp1,(a0)+
	addq.l	#8,d3
	bra	done
o5:	w64	$05,ind+0,8,2		; STOREM e0,d2,(a0)
	bra	done
o6:	loadq	12,absl
	dc.l	RES
	loadq	13,absl
	dc.l	RES+8
	w64	$06,inc+0,12,13		; PACKUSWB e4,e5,(a0)+
	addq.l	#8,d3
	bra	done
	else
o4:	storemask v8,2,inc+0		; the mask in d2
	add.l	#W,d3
	bra	done
o5:	w64	$01,2,0,20		; ... in d20, our e12
	lea	24(a0),a0
	storemask v8,20,idx+0,$6800
	lea	-24(a0),a0
	bra	done
o6:	unpackbusw 8,12
	lea	W(a0),a0
	packuswb v13,v12,dec+0
	endc

; the long words around it: d2 as many
done:	cmp.l	d3,a0
	bne	bad
	move.l	a1,a3			; the lines' address of the operand
	add.l	d4,a3
	move.l	a6,a4
	moveq	#3,d0
	and.l	d4,d0
	sub.l	d0,a3
	sub.l	d0,a4
	subq.l	#4,a3
	subq.l	#4,a4
	moveq	#W/4+2,d2
.r:	move.l	(a3)+,d0
	move.l	(a4)+,d1
	cmp.l	d0,d1
	bne	bad
	dbra	d2,.r
	move.l	a3,-(sp)
	ifeq	MODE-CB
	moveq	#3,d0
	and.l	d5,d0
	subq.l	#3,d0
	bne	.nextp
	push8
	endc
	nop
	move.l	(sp)+,a3
	sub.l	#CA+4*(W/4+3),a3
	lea	-4*(W/4+3)(a4),a4
	moveq	#W/4+2,d2
.v:	move.l	(a3)+,d0
	move.l	(a4)+,d1
	cmp.l	d0,d1
	bne	bad
	dbra	d2,.v
	bra.s	.next
.nextp:	addq.l	#4,sp
.next:	addq.l	#1,d5
	cmp.l	#N,d5
	bne	turn

	cpusha	dc			; everything
	lea	bases(pc),a5
	lea	(SH).l,a4
	moveq	#3,d5
	move.w	#900,d7
.x:	move.l	(a5)+,a3
	sub.l	#CA+32,a3
	moveq	#192/4-1,d2
.y:	move.l	(a3)+,d0
	move.l	(a4)+,d1
	cmp.l	d0,d1
	bne	bad
	dbra	d2,.y
	lea	64(a4),a4
	dbra	d5,.x
	bra	pass
bad:	move.l	d5,d2
	divu	#11,d2
	move.l	d2,(LOGREG).l
	move.l	d4,(LOGREG).l
	move.l	d0,(LOGREG).l
	move.l	d1,(LOGREG).l
	move.l	a3,(LOGREG).l
	bra	fail
	cnop	0,4
bases:	dc.l	CA+$20000,CA+$20100,CA+$20FC0,CA+$23FC0	; (as in t_path_ld.i, but none shares a line)
