; SPDX-License-Identifier: GPL-2.0-or-later
; T087: CPUSH, CINV and resets beside loads and stores of W bytes, MOVE16, FMOVEM and FMOVE.D, over the ends of a line, a page and a 16 KB way.
; Part 1: a store into two lines A and B that are here or not, behind stores that fill the store buffer or not; right behind it CPUSH or CINV of the line or page of its first
;   byte, of its last one, of both, or of all; then, or after memory has been written behind the cache, a load of the same bytes.  Then both lines as the cache and as memory has them.
; Part 2: the pin, at any clock of a row of stores and loads over line ends, copyback and write-through by turns.  Memory then has the first n long words of the stores and nothing of the others (the bus takes 4 bytes at a time);
;   copyback too: an instruction line that is not here pushes out what is dirty, so a store may be in memory.  That a reset itself writes nothing: tb_dcw.
;   the cache, switched on again without CINV, has nothing.
; Failure: 1 the load behind, 2 the lines in the cache, 3 in memory, 4 memory right behind CPUSH, 5 a store out of order or with wrong bytes behind a reset, 6 a line that outlived one,
;   7 too few resets hit the row in its middle.  Logged for 1 to 4: the turn, store * 256 + maintenance, the operand's address, got, expected.
VEC_AE	equ	unexp
VEC_IRQ	equ	unexp
	include	"t_path.i"
TURNS	equ	500
SH	equ	CW+$8800		; what the 192 bytes around A and B must be: 32 in front of them
TURN	equ	CW+$8A00
WHAT	equ	CW+$8A04
RNO	equ	CW+$8A08		; resets so far, ... in the middle
RMID	equ	CW+$8A0A
Z	equ	CA+$30000
R	equ	$40000			; part 2: 128 stores, W + 4 apart
DLY	equ	$F168

pushw	macro				; all 16-byte lines of the window out
	lea	-32(a1),a3
	moveq	#11,d0
.p\@:	cpushl	dc,(a3)
	lea	16(a3),a3
	dbra	d0,.p\@
	endm

	begin	CB
	clr.l	(TURN).l
turn:	move.l	(seed).l,d0
	rndd0
	move.l	d0,(seed).l
	move.l	d0,d5
	moveq	#3,d1
	and.l	d5,d1
	lea	bases(pc),a1
	move.l	(a1,d1.l*4),a1		; A
	pushw
	lea	-CA(a1),a0		; new data behind the cache
	lea	-32(a0),a0
	moveq	#192/4,d2
	bsr	fillm
	lea	(EXP).l,a0
	moveq	#24/4,d2
	bsr	fillm
	lea	-CA-32(a1),a0
	lea	(SH).l,a4
	moveq	#192/4-1,d1
.c:	move.l	(a0)+,(a4)+
	dbra	d1,.c
	moveq	#31,d4			; the operand: mostly near B
	move.l	d5,d1
	lsr.l	#2,d1
	and.l	d1,d4
	add.l	#40,d4
	move.l	d5,d1
	rol.l	#6,d1
	moveq	#63,d2
	and.l	d1,d2
	btst	#6,d1
	beq.s	.o
	move.l	d2,d4
.o:	moveq	#0,d3			; which store
	move.w	d5,d3
	lsr.w	#7,d3
	divu	#6,d3
	clr.w	d3
	swap	d3
	moveq	#W,d6			; its bytes
	cmp.w	#3,d3
	bne.s	.o3
	moveq	#-16,d1			; MOVE16
	and.l	d1,d4
	moveq	#16,d6
.o3:	cmp.w	#4,d3
	bne.s	.o4
	moveq	#24,d6			; FMOVEM.X of two
	clr.w	(EXP+2).l
	clr.w	(EXP+14).l
	and.w	#$F800,(EXP+10).l	; (the registers have 53 bits)
	and.w	#$F800,(EXP+22).l
	bset	#7,(EXP+4).l
	bset	#7,(EXP+16).l
.o4:	cmp.w	#5,d3
	bne.s	.o5
	moveq	#8,d6			; FMOVE.D
.o5:	lea	(a1,d4.l),a0
	lea	(SH+32).l,a6
	add.l	d4,a6
	lea	(EXP).l,a3		; what the store leaves
	move.l	a6,a4
	move.l	d6,d1
	subq.l	#1,d1
.s:	move.b	(a3)+,(a4)+
	dbra	d1,.s
	move.l	a0,d1			; the 16 bytes of its first byte,
	moveq	#-16,d2
	and.l	d2,d1
	move.l	d1,a3
	move.l	a0,d1
	add.l	d6,d1
	subq.l	#1,d1			; of its last
	and.l	d2,d1
	move.l	d1,a4
	move.l	d5,d2			; the maintenance
	swap	d2
	and.l	#$FFF,d2
	divu	#10,d2
	clr.w	d2
	swap	d2
	move.w	d3,d0
	lsl.w	#8,d0
	add.w	d2,d0
	move.l	d0,(WHAT).l
; a CINV: these 16 bytes stay as memory has them
	move.l	a3,d0
	cmp.w	#7,d2
	beq.s	.i
	move.l	a4,d0
	cmp.w	#8,d2
	beq.s	.i
	cmp.w	#9,d2
	bne.s	.ni
	move.l	a3,d1			; (in one line: the CPUSHL has taken it out)
	eor.l	d0,d1
	and.w	#$40,d1
	beq.s	.ni
.i:	sub.l	#CA,d0
	move.l	d0,a2
	move.l	a2,d0
	sub.l	a1,d0
	add.l	#CA+SH+32,d0
	move.l	d0,a5
	moveq	#3,d1
.ic:	move.l	(a2)+,(a5)+
	dbra	d1,.ic
.ni:	moveq	#0,d1
	move.w	d2,d1			; where memory is written behind the cache: a block that leaves
	divu	#3,d1
	swap	d1
	move.l	a3,d7			; (1, 4, 7: the first byte's; 2, 5, 8: the last one's; else any of the two)
	subq.w	#1,d1
	beq.s	.dl
	bpl.s	.d1
	btst	#30,d5
	beq.s	.dl
.d1:	move.l	a4,d7
.dl:	lea	after0(pc),a2
	btst	#29,d5
	beq.s	.a0
	tst.w	d2
	beq.s	.a0
	lea	after1(pc),a2
.a0:	loadq	8,absl			; the sources
	dc.l	EXP
	immq	9,0,0,0,0
	fmovem.x (EXP).l,fp0-fp1
	cmp.w	#5,d3
	bne.s	.fd
	fmove.d	(EXP).l,fp2
.fd:	lea	stores(pc),a5
	add.w	(a5,d3.w*2),a5
	lea	maint(pc),a6
	add.w	(a6,d2.w*2),a6
	btst	#26,d5			; what is here
	beq.s	.na
	tst.b	(a1)
.na:	btst	#27,d5
	beq.s	.nb
	tst.b	64(a1)
.nb:	nop
	btst	#28,d5
	beq.s	.go
	lea	(Z).l,a1		; stores that have to fetch their lines, or go out
	lea	(CW+$8B00).l,sp
	moveq	#15,d1
	and.l	d5,d1
	lsl.l	#8,d1
	add.l	d1,a1
	move.l	d5,(a1)
	move.l	d5,(sp)
	move.l	d5,4(sp)
	move.l	d5,64(a1)
.go:	jmp	(a5)

	cnop	0,16
s0:	storeq	8,ind+0
	jmp	(a6)
s1:	move.l	a0,a5
	storeq	8,inc+5
	jmp	(a6)
s2:	op3	$10,vaddb,8,9,24	; of a result that has just been made (the other operand is 0)
	storeq	24,ind+0
	jmp	(a6)
s3:	lea	(EXP).l,a5		; MOVE16
	move.l	a0,d0
	move.l	a0,a1
	move16	(a5)+,(a1)+
	jmp	(a6)
s4:	fmovem.x fp0-fp1,(a0)
	jmp	(a6)
s5:	fmove.d	fp2,(a0)
	jmp	(a6)
stores:	dc.w	s0-stores,s1-stores,s2-stores,s3-stores,s4-stores,s5-stores

	cnop	0,16
m0:	jmp	(a2)
m1:	cpushl	dc,(a3)
	jmp	(a2)
m2:	cpushl	dc,(a4)
	jmp	(a2)
m3:	cpushl	dc,(a3)
	cpushl	dc,(a4)
	jmp	(a2)
m4:	cpushp	dc,(a3)
	jmp	(a2)
m5:	cpushp	dc,(a4)
	jmp	(a2)
m6:	cpusha	dc
	jmp	(a2)
m7:	cinvl	dc,(a3)
	jmp	(a2)
m8:	cinvl	dc,(a4)
	jmp	(a2)
m9:	cpushl	dc,(a3)
	cinvl	dc,(a4)
	jmp	(a2)
maint:	dc.w	m0-maint,m1-maint,m2-maint,m3-maint,m4-maint,m5-maint,m6-maint,m7-maint,m8-maint,m9-maint

	cnop	0,16
after1:	move.l	d7,a5			; a device writes into the block
	sub.l	#CA,a5
	move.l	#$5A3C2D1E,4(a5)
after0:	loadq	24,ind+0
	storeq	24,absl
	dc.l	RES
	lea	(STK).l,sp
	moveq	#3,d1
	and.l	d5,d1
	lea	bases(pc),a1
	move.l	(a1,d1.l*4),a1
	move.l	d7,a5
	sub.l	a1,a5
	add.l	#SH+32,a5
	lea	after1(pc),a3
	cmp.l	a2,a3
	bne.s	.n
	move.l	#$5A3C2D1E,4(a5)
.n:	tst.w	d2			; memory right behind a CPUSH or CINV: the block that it names
	beq.s	.nm
	move.l	d7,a3
	sub.l	#CA,a3
	moveq	#3,d1
.m:	move.l	(a3)+,d3
	move.l	(a5)+,d4
	moveq	#4,d0
	cmp.l	d3,d4
	bne	bad
	dbra	d1,.m
.nm:	move.l	a0,a4			; the load
	sub.l	a1,a4
	add.l	#SH+32,a4
	lea	(RES).l,a3
	moveq	#W/4-1,d1
.l:	move.l	(a3)+,d3
	move.l	(a4)+,d4
	moveq	#1,d0
	cmp.l	d3,d4
	bne	bad
	dbra	d1,.l
	lea	-32(a1),a3		; the cache
	lea	(SH).l,a4
	moveq	#192/4-1,d1
.r:	move.l	(a3)+,d3
	move.l	(a4)+,d4
	moveq	#2,d0
	cmp.l	d3,d4
	bne	bad
	dbra	d1,.r
	pushw				; memory
	lea	-CA-32(a1),a3
	lea	(SH).l,a4
	moveq	#192/4-1,d1
.v:	move.l	(a3)+,d3
	move.l	(a4)+,d4
	moveq	#3,d0
	cmp.l	d3,d4
	bne.s	bad
	dbra	d1,.v
	addq.l	#1,(TURN).l
	cmp.l	#TURNS,(TURN).l
	bne	turn

	cpusha	dc			; part 2
	move.l	#boot2,($4).w
	clr.l	(RNO).l
	bra	arm
bad:	move.w	d0,d7
	lea	(LOGREG).l,a5
	move.l	(TURN).l,d0
	move.w	d0,(a5)
	move.l	(WHAT).l,d0
	move.w	d0,(a5)
	move.l	a0,d0
	swap	d0
	move.w	d0,(a5)
	swap	d0
	move.w	d0,(a5)
	swap	d3
	move.w	d3,(a5)
	swap	d3
	move.w	d3,(a5)
	swap	d4
	move.w	d4,(a5)
	swap	d4
	move.w	d4,(a5)
	bra	fail

boot2:	setcr	$0000C040,dtt1
	setcr	CB,dtt0
	setcr	$80008000,cacr		; (no CINV)
	lea	(R).l,a0		; memory: the first n are there
	moveq	#127,d1
	moveq	#0,d2			; n
	moveq	#0,d3			; one was not
	moveq	#5,d7
.v:	moveq	#W/8-1,d4
.v8:	move.l	#$12345678,d5
	bsr.s	.one
	move.l	#$9ABCDEF1,d5
	bsr.s	.one
	dbra	d4,.v8
.vn:	tst.l	(a0)+			; between them
	bne	fail
	dbra	d1,.v
	tst.l	d2
	beq.s	.nom
	cmp.l	#128*W/4,d2
	beq.s	.nom
	addq.w	#1,(RMID).l
	bra.s	.nom
.one:	move.l	(a0)+,d0		; a long word of an operand: as it was, and then so are all behind it
	beq.s	.old
	tst.l	d3
	bne	fail
	addq.l	#1,d2
	cmp.l	d0,d5
	bne	fail
	rts
.old:	moveq	#1,d3
	rts
.nom:	lea	(R).l,a0		; the cache has none of it
	move.w	#128*(W+4)/4-1,d1
.w:	move.l	d1,(a0)+
	dbra	d1,.w
	nop
	lea	(R+CA).l,a0
	move.w	#128*(W+4)/4-1,d1
	moveq	#6,d7
.x:	cmp.l	(a0)+,d1
	bne	fail
	dbra	d1,.x
	cpusha	dc
	addq.w	#1,(RNO).l
	cmp.w	#100,(RNO).l
	bne.s	arm
	moveq	#7,d7
	cmp.w	#25,(RMID).l
	bcs	fail
	bra	pass

arm:	lea	(R).l,a0
	move.w	#128*(W+4)/4-1,d1
.c:	clr.l	(a0)+
	dbra	d1,.c
	btst	#0,(RNO+1).l
	beq.s	.cb
	setcr	WT,dtt0
.cb:	immq	8,$1234,$5678,$9ABC,$DEF1
	lea	(R+CA).l,a0
	moveq	#127,d1
	move.w	(RNO).l,d0
	mulu	#DSTEP,d0
	addq.l	#8,d0
	move.w	d0,(DLY).l
	cnop	0,16
.l:	storeq	8,ind+0
	loadq	9,ind+0
	loadq	10,dis+0,60
	lea	W+4(a0),a0
	dbra	d1,.l
.wait:	bra.s	.wait

	cnop	0,4
bases:	dc.l	CA+$20040,CA+$20FC0,CA+$23FC0,CA+$27FC0
