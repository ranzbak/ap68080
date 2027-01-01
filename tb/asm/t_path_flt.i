; SPDX-License-Identifier: GPL-2.0-only
; T087: an access error in any long word of a load or store of W bytes, at any address.  Failure number: 1000 x what is wrong + the turn;
; logged: case, offset, instruction, number of faults, FA and SSW of the instruction's frame, those of the long word's.
; The case, and what may go wrong there:
;  0  the operand runs from copyback memory into a write protected region ($02FFFFxx, $0300000x), 0 to W + 1 bytes before the border
;  1  ... from a protected region into another		2  ... from memory to where none is ($020FFFxx, $0210000x): loads only
;  3  every access to one long word ends in a bus error, until the handler turns that off; lines are brought in
;  4  ... not cached		5  ... write-through: the line is here (a load does not see it)
; (Memory in the handler: with a path of 4 bytes the long words in front of the one that fails are written already.  With LSW=16 none is, but for STOREM, which
; stays two read-modify-writes of a long word: its first may be written.  +cap=32775, or any other number with bit 15, asks for that; W = 16 always does.)
; The error must name what a MOVE.L of the first long word that fails would (FA, SSW); no register, An or byte of memory has changed in the handler, and the
; stacked PC is the instruction's (but for a store that ended in a bus error: that is over, and the handler does the write that failed).  After RTE
; the instruction does all of it, once.  (1: no fault or too many, 2: PC, 3: FA, 4: SSW, 5: a register, 6: An, 7: memory in the handler, 8: the result)
VEC_AE	equ	h_ae
VEC_IRQ	equ	unexp
	include	"t_path.i"
VBRC	equ	CW+$9C00		; the vectors: the stores behind a border reach address 0
SNAP	equ	CW+$8800		; the handler's view
SAVE	equ	CW+$8880		; 48 bytes around the operand
REFS	equ	CW+$8900

	begin	CB
	lea	(0).w,a0
	lea	(VBRC).l,a1
	move.w	#255,d1
.v:	move.l	(a0)+,(a1)+
	dbra	d1,.v
	move.l	#VBRC,d0
	movec	d0,vbr
	move.w	#(codes_e-codes)/8-1,(inum).l
iloop:	moveq	#5,d0
	move.w	d0,(cnum).l
cloop:	move.w	#W+2,(onum).l
	cmp.w	#3,(cnum).l
	blt.s	oloop
	move.w	#W+4,(onum).l
oloop:	bsr	one
	addq.l	#1,(turn).l
	subq.w	#1,(onum).l
	bpl.s	oloop
	subq.w	#1,(cnum).l
	bpl.s	cloop
	subq.w	#1,(inum).l
	bpl.s	iloop
	bra	pass

; one turn
one:	lea	codes(pc),a5
	move.w	(inum).l,d0
	lsl.w	#3,d0
	add.w	d0,a5			; the instruction: code, moves before, type
	move.w	(cnum).l,d4
	move.w	6(a5),d6		; 1: a store, 2: its stores may be bytes
	cmp.w	#2,d4
	bne.s	.c
	tst.w	d6
	beq.s	.c
	rts
; the operand: d5
.c:	lea	ctab(pc),a3
	move.w	d4,d0
	lsl.w	#4,d0
	add.w	d0,a3			; border, DTT0, DTT1 with the error, DTT1 in the handler
	move.l	(a3),d5
	moveq	#0,d1
	move.w	(onum).l,d1
	sub.l	d1,d5			; cases 3 to 5: from W + 4 in front of (border) to 0
	cmp.w	#3,d4
	blt.s	.o
	addq.l	#4,d5
.o:	move.l	d5,(opa).l
; the first long word that fails: number d3, or -1
	moveq	#-1,d3
	moveq	#0,d1
.f:	move.l	d1,d0
	lsl.l	#2,d0
	add.l	d5,d0			; the long word's address
	cmp.w	#1,d4
	beq.s	.f1
	cmp.w	#3,d4
	bge.s	.f2
	addq.l	#3,d0			; its last byte behind the border
	cmp.l	(a3),d0
	bcc.s	.hit
	bra.s	.nf
.f1:	cmp.l	(a3),d0			; its first byte in front of it
	bcs.s	.hit
	bra.s	.nf
.f2:	sub.l	(a3),d0			; within 3 bytes of the bad one
	addq.l	#3,d0
	cmp.l	#7,d0
	bcs.s	.hit
.nf:	addq.l	#1,d1
	cmp.w	#W/4,d1
	bne.s	.f
	bra.s	.nohit
.hit:	move.l	d1,d3
.nohit:	tst.w	d6			; loads fail in cases 2 to 5 only, and not where the line is here
	bne.s	.st
	cmp.w	#2,d4
	blt.s	.no
	cmp.w	#5,d4
	bne.s	.st
.no:	moveq	#-1,d3
.st:; memory around it, its copy
	setcr	CB,dtt0
	setcr	$0000C040,dtt1
	move.l	d5,d0
	and.w	#$FFF0,d0
	move.l	d0,a0			; 48 bytes from here
	move.l	d0,a4
	moveq	#3,d1
	lea	-16(a0),a1
.p:	cpushl	dc,(a1)			; (the next line may be the one that is not there)
	lea	16(a1),a1
	dbra	d1,.p
	move.l	a4,a0
	and.l	#$000FFFF0,d0
	move.l	d0,a0
	move.l	d0,(mema).l		; through $00xxxxxx
	lea	(SAVE).l,a1
	moveq	#3,d2
.q:	move.l	(seed).l,d0
	mulu.l	#$2C9277B5,d0
	add.l	#$AC564B05,d0
	move.l	d0,(seed).l
	swap	d0
	and.l	#$3F3F3F3F,d0
	add.l	#$10101010,d0
	move.l	d0,(a0)
	move.l	d0,(a1)+
	addq.l	#4,a0
	move.l	a0,d1
	and.l	#$000FFFFF,d1
	move.l	d1,a0
	add.l	d0,d0
	dbra	d2,.q1
	bra.s	.q2
.q1:	bra.s	.q
.q2:	moveq	#7,d2			; 32 bytes more
.r:	move.l	(seed).l,d0
	rol.l	#7,d0
	add.l	d2,d0
	move.l	d0,(seed).l
	and.l	#$3F3F3F3F,d0
	add.l	#$10101010,d0
	move.l	d0,(a0)
	move.l	d0,(a1)+
	addq.l	#4,a0
	move.l	a0,d1
	and.l	#$000FFFFF,d1
	move.l	d1,a0
	dbra	d2,.r
	nop
	cinva	dc			; (clean: what is in the cache has been pushed)
; registers
	loadq	8,absl
	dc.l	EXP0
	immq	9,0,0,0,0
	immq	10,$0100,$0100,$0100,$0100
	immq	11,-1,-1,-1,-1
	immq	14,$12,$34,$56,$78
	immq	15,$21,$43,$65,$7
	fmove.d	(EXP0).l,fp1
	bsr	olds
; DTTs, the bad long word
	move.l	4(a3),d0
	movec	d0,dtt0
	cmp.w	#5,d4
	bne.s	.nl
	move.l	d5,a0			; the lines are here
	tst.b	(a0)
	tst.b	W-1(a0)
	nop
.nl:	cmp.w	#3,d4
	blt.s	.nb
	move.l	(a3),($F2E0).l
	nop
.nb:	move.l	8(a3),d0
	movec	d0,dtt1
; what a long word there gives
	clr.w	(nf).l
	clr.l	(REFS).l
	clr.l	(REFS+4).l
	tst.l	d3
	bmi.s	.nor
	move.w	#1,(refm).l
	move.l	d3,d0
	lsl.l	#2,d0
	add.l	d5,d0
	move.l	d0,a0
	move.l	#.ref,(back).l
	move.l	(SAVE).l,d1
	tst.w	d6
	bne.s	.rs
	move.l	(a0),d1
	bra.s	.re
.rs:	cmp.w	#3,d4			; (a store with a bus error is no reference: it would have to be finished)
	bge.s	.re
	move.l	d1,(a0)
.re:	nop
.ref:	clr.w	(refm).l
.nor:	clr.w	(nf).l
; the instruction
	moveq	#-1,d7			; (STOREMask's mask)
	move.l	d5,a0
	add.w	4(a5),a0
	move.l	a0,(a0b).l
	move.l	(a5),a4
	lea	.back(pc),a6
	nop
	jmp	(a4)
.back:	nop
	move.l	a0,(a0a).l
	bsr	regs
	lea	(RES).l,a1
	lea	(SNAP+64).l,a2
	moveq	#9,d1
.z:	move.l	(a1)+,(a2)+
	dbra	d1,.z
	setcr	$0000C040,dtt1
	move.l	#0,($F2E0).l
	nop
; the faults
	moveq	#0,d0
	move.w	(nf).l,d0
	moveq	#1,d2
	tst.l	d3
	bpl.s	.n1
	tst.l	d0
	bne	err
	bra	.result
.n1:	tst.l	d0
	beq	err
	moveq	#3,d2
	cmp.w	#3,d4
	blt.s	.n2
	tst.w	d6			; a store with a bus error: frames of its own, one or two for the long word
	bne	.result
.n2:	moveq	#1,d2
	subq.l	#1,d0
	bne	err
	moveq	#2,d2
	move.l	(f_pc).l,d0
	and.l	#$FFFFFF,d0
	cmp.l	(a5),d0
	bne	err
	cmp.w	#2,d6			; (STOREM's stores have their own sizes)
	beq.s	.n3
	moveq	#3,d2
	move.l	(f_fa).l,d0
	cmp.l	(REFS).l,d0
	bne	err
	moveq	#4,d2
	move.l	(f_ssw).l,d0
	cmp.l	(REFS+4).l,d0
	bne	err
.n3:	moveq	#5,d2			; the registers that the handler saw: as before
	lea	(SNAP).l,a1
	lea	(OLD).l,a2
	moveq	#9,d1
.n4:	cmpm.l	(a1)+,(a2)+
	bne	err
	dbra	d1,.n4
	moveq	#6,d2
	move.l	(f_a0).l,d0
	cmp.l	(a0b).l,d0
	bne	err
	moveq	#7,d2
	ifeq	W-8
	tst.l	d3
	beq.s	.n5
	cmp.w	#2,d6
	beq.s	.n6
	tst.w	(CAP).l
	bpl.s	.n6
	endc
.n5:	tst.w	(memok).l
	bne	err
.n6:
; the result: a0, then the same again without an error
.result: moveq	#6,d2
	move.l	(a0a).l,d0
	cmp.w	#2,(cnum).l		; (no memory there: left, a0 stays)
	bne.s	.r1
	tst.l	d3
	bmi.s	.r1
	cmp.l	(a0b).l,d0
	bne	err
	bra	.done
.r1:
	moveq	#W,d1
	move.l	(a5),a4
	move.w	(a4),d4			; the instruction's word: its mode
	move.w	d4,d6
	lsr.w	#3,d6
	and.w	#7,d6
	cmp.w	#3,d6
	beq.s	.r3
	cmp.w	#4,d6
	beq.s	.r4
	moveq	#0,d1
.r3:	add.l	d5,d1
	move.l	d1,a1
	add.w	4(a5),a1
	bra.s	.r5
.r4:	move.l	d5,a1
.r5:	cmp.l	d0,a1
	bne	err
	moveq	#8,d2
	tst.w	6(a5)
	bne	.stores
; a load: its value again
	setcr	CB,dtt0
	bsr	olds
	move.l	d5,a0
	add.w	4(a5),a0
	lea	.again(pc),a6
	nop
	jmp	(a4)
.again:	nop
	bsr	regs
	lea	(RES).l,a1
	lea	(SNAP+64).l,a2
	moveq	#9,d1
.r7:	cmpm.l	(a1)+,(a2)+
	bne	err
	dbra	d1,.r7
	bra.s	.done
; a store: memory has its bytes, as the same store elsewhere leaves them, and nothing else has changed
.stores: bsr	apply
	setcr	CB,dtt0
	nop
	cpusha	dc
	move.l	(mema).l,a0
	lea	(SAVE).l,a1
	moveq	#11,d1
.s1:	move.l	(a0),d0
	cmp.l	(a1)+,d0
	bne	err
	addq.l	#4,a0
	move.l	a0,d0
	and.l	#$000FFFFF,d0
	move.l	d0,a0
	dbra	d1,.s1
.done:	rts
; the store into the copy
apply:	setcr	CB,dtt0
	moveq	#15,d0
	and.l	d5,d0
	add.l	#SAVE,d0
	move.l	d0,a0
	add.w	4(a5),a0
	move.l	(a5),a4
	lea	.ab(pc),a6
	nop
	jmp	(a4)
.ab:	nop
	rts
; the registers an instruction may change, before it, and RES + 0 to 39
olds:	lea	(OLDV).l,a1
	loadq	12,ind+1
	loadq	13,dis+1,7
	fmove.d	(EXP0).l,fp2
	w64	$01,dis+1,0,2,3
	bsr.s	regs
	lea	(RES).l,a1
	lea	(OLD).l,a2
	moveq	#9,d1
.o:	move.l	(a1)+,(a2)+
	dbra	d1,.o
	rts
regs:	lea	(RES).l,a1
	storeq	12,ind+1
	storeq	13,dis+1,W
	fmove.d	fp2,32(a1)
	rts

err:	mulu.w	#1000,d2
	add.l	(turn).l,d2
	moveq	#0,d0
	move.w	(cnum).l,d0
	move.l	d0,(LOGREG).l
	move.w	(onum).l,d0
	move.l	d0,(LOGREG).l
	move.w	(inum).l,d0
	move.l	d0,(LOGREG).l
	move.w	(nf).l,d0
	move.l	d0,(LOGREG).l
	move.l	(f_fa).l,(LOGREG).l
	move.l	(f_ssw).l,(LOGREG).l
	move.l	(REFS).l,(LOGREG).l
	move.l	(REFS+4).l,(LOGREG).l
	move.w	d2,d7
	bra	fail

h_ae:	movem.l	d0-d2/a0-a2,-(sp)	; 24 bytes
	tst.w	(refm).l
	beq.s	.h1
	move.l	$14+24(sp),(REFS).l
	moveq	#0,d0
	move.w	$C+24(sp),d0
	and.w	#$0FFF,d0
	move.l	d0,(REFS+4).l
	move.l	(back).l,2+24(sp)
	movem.l	(sp)+,d0-d2/a0-a2
	rte
.h1:	addq.w	#1,(nf).l
	cmp.w	#8,(nf).l
	bhi	unexp
	move.l	$14+24(sp),(f_fa).l
	moveq	#0,d0
	move.w	$C+24(sp),d0
	and.w	#$0FFF,d0
	move.l	d0,(f_ssw).l
	move.l	2+24(sp),(f_pc).l
	move.l	a0,(f_a0).l
	setcr	$0000C040,dtt1
	move.l	#0,($F2E0).l
	nop
	bsr	regs
	lea	(RES).l,a1
	lea	(SNAP).l,a2
	moveq	#9,d1
.h2:	move.l	(a1)+,(a2)+
	dbra	d1,.h2
	tst.b	19+24(sp)
	bmi.s	.wb
; memory has not changed: as the cache has it, where memory is
	clr.w	(memok).l
	setcr	CB,dtt0
	move.l	(mema).l,a0
	add.l	#CA,a0
	cmp.l	#CA+$FFFF0,a0		; (over the border it goes on elsewhere)
	bcs.s	.h3
	add.l	#$F00000,a0
.h3:	lea	(SAVE).l,a1
	moveq	#3,d1
	move.w	(cnum).l,d0
	cmp.w	#2,d0
	beq.s	.h6
.h4:	move.l	(a0)+,d0
	cmp.l	(a1)+,d0
	beq.s	.h5
	addq.w	#1,(memok).l
.h5:	dbra	d1,.h4
.h6:	lea	ctab(pc),a1		; from now on it is allowed
	move.w	(cnum).l,d0
	lsl.w	#4,d0
	move.l	12(a1,d0.w),d0
	movec	d0,dtt1
	move.w	(cnum).l,d0
	cmp.w	#2,d0
	bne.s	.h7
	move.l	a6,2+24(sp)		; no memory: leave it
.h7:	movem.l	(sp)+,d0-d2/a0-a2
	rte
; the store that failed: the handler does it (MC68040UM 8.4.6): WB1, its data as on the bus
.wb:	move.l	$28+24(sp),a0
	move.l	a0,d1
	and.w	#3,d1
	lsl.w	#3,d1
	move.l	$2C+24(sp),d0
	rol.l	d1,d0
	move.w	$12+24(sp),d1
	and.w	#$60,d1
	beq.s	.wl
	swap	d0
	cmp.w	#$40,d1
	beq.s	.ww
	lsr.w	#8,d0
	move.b	d0,(a0)
	bra.s	.we
.ww:	move.w	d0,(a0)
	bra.s	.we
.wl:	move.l	d0,(a0)
.we:	nop
	bra.s	.h7

	cnop	0,16
; the instructions: a0 before it, minus the operand's address; 0: a load, 1: a store, 2: a store with a mask
codes:	dc.l	i0
	dc.w	0,0
	dc.l	i1
	dc.w	0,0
	dc.l	i2
	dc.w	W,0
	dc.l	i3
	dc.w	0,0
	dc.l	i4
	dc.w	-4,0
	dc.l	i5
	dc.w	0,0
	dc.l	i6
	dc.w	0,1
	dc.l	i7
	dc.w	W,1
	dc.l	i8
	dc.w	0,2
	dc.l	i9
	dc.w	0,1
	ifeq	W-8
	dc.l	i10
	dc.w	8,1
	dc.l	i11
	dc.w	0,0
	endc
codes_e:
i0:	loadq	12,ind+0
	jmp	(a6)
i1:	op3	$10,vaddb,inc+0,9,12
	jmp	(a6)
i2:	op3	$18,vmul88,dec+0,10,12
	jmp	(a6)
	ifeq	W-8
i3:	w64	$1D,inc+0,9,12		; BFLYW: e4:e5
	else
i3:	mergeb	inc+0,9,12
	endc
	jmp	(a6)
i4:	op3	$29,bsel,dis+0,11,13,4
	jmp	(a6)
i5:	op3	$18,vmul88,ind+0,10,13
	jmp	(a6)
i6:	storeq	8,inc+0
	jmp	(a6)
i7:	storeq	8,dec+0
	jmp	(a6)
	ifeq	W-8
i8:	w64	$05,ind+0,8,11		; STOREM, all
	else
i8:	storemask 8,7,ind+0		; (d7)
	endc
	jmp	(a6)
	ifeq	W-8
i9:	w64	$06,inc+0,14,15		; PACKUSWB
	else
i9:	packuswb 14,15,inc+0
	endc
	jmp	(a6)
	ifeq	W-8
i10:	fmove.d	fp1,-(a0)
	jmp	(a6)
i11:	fmove.d	(a0)+,fp2
	jmp	(a6)
	endc
	cnop	0,4
; the border or the bad long word; DTT0; DTT1; DTT1 when the handler allows it
ctab:	dc.l	$03000000,CB,$0300C004,$0300C000
	dc.l	$03000000,$0200C024,$0300C000,$0300C000
	dc.l	$02100000,CB,$0000C040,$0000C040
	dc.l	CA+$21040,CB,$0000C040,$0000C040
	dc.l	CA+$21040,NC,$0000C040,$0000C040
	dc.l	CA+$21040,WT,$0000C040,$0000C040
turn:	dc.l	0
opa:	dc.l	0
mema:	dc.l	0
back:	dc.l	0
a0a:	dc.l	0
a0b:	dc.l	0
f_fa:	dc.l	0
f_ssw:	dc.l	0
f_pc:	dc.l	0
f_a0:	dc.l	0
refm:	dc.w	0
nf:	dc.w	0
memok:	dc.w	0
inum:	dc.w	0
cnum:	dc.w	0
onum:	dc.w	0
	cnop	0,16
EXP0:	dc.l	$21324354,$65761728,$394A5B6C,$7D0E1F2A
OLDV:	dc.l	$A5B4C3D2,$E1F00F1E,$2D3C4B5A,$69788796,$01234567,$89ABCDEF,$13579BDF
OLD:	dcb.l	10,0
