; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: the cache modes of DTT0/1 and ITT0/1 (doc/ISA.md section 4, doc/MEMORY.md sections 2 and 3).
; The bench's memory repeats every megabyte, so one long word is reached in every mode at the same time:
;   $01xxxxxx  DTT1: noncachable, serialised: what memory holds now, and a change of memory behind the cache
;   $02xxxxxx  DTT0: copyback, or what a test sets
;   $03xxxxxx  no DTT: write-through
; assembled with vasmm68k_mot -Fbin -m68040 -no-opt
;   1-5   write-through: a store is in memory at once and the line stays cached
;   10-19 copyback: only a push writes memory; a store that misses brings its line in; clean blocks are not written; 20 CINVL
;   21-22 eviction
;   24-28 a store over a line end; CPUSHP leaves the next page alone; CINVA drops
;   30-34 a line that is there when its region becomes noncachable
;   35-38 without CACR.DE
;   40-41 serialised: every access once, in order, none from a wrong path
;   42-43 an ITT that makes code noncachable; 44-45 stores that only the cache takes between accesses of a device
;   50-   write protection: vector 2, format $7, nothing changed; 67-73 where one region ends and the next is protected: SSW.MA
;   90-93 random stores and loads against a copy

FAILREG	equ	$F100
DONEREG	equ	$F102
LOGN	equ	$F188
LOG	equ	$F300
DEV	equ	$00DFF400
M	equ	$20000
NC	equ	$01000000+M
CB	equ	$02000000+M
WT	equ	$03000000+M

f_fw	equ	$3600
f_pc	equ	$3604
f_fa	equ	$3608
f_ssw	equ	$360C

setcr	macro
	move.l	#\1,d0
	movec	d0,\2
	endm
chkl	macro				; <ea>, value, number
	move.l	\1,d6
	cmp.l	#\2,d6
	beq.s	.ok\@
	move.w	#\3,d7
	bra	fail
.ok\@:
	endm

	org	0
	dc.l	$3400
	dc.l	start
	dc.l	h_acc
	rept	29
	dc.l	unexp
	endr
	dc.l	h_trap			; 32
	rept	223
	dc.l	unexp
	endr

	org	$400
start:	setcr	$0200C020,dtt0
	setcr	$0100C040,dtt1
	setcr	$80008000,cacr
	cinva	bc

;---------------------------------------- write-through
	lea	(WT).l,a0
	lea	(NC).l,a1
	move.l	#$11111111,(a1)
	chkl	(a0),$11111111,1
	move.l	#$22222222,(a0)
	chkl	(a1),$22222222,2
	move.l	#$33333333,(a1)		; memory changes, the line does not
	chkl	(a0),$22222222,3
	move.w	#$4444,2(a0)
	chkl	(a1),$33334444,4
	chkl	(a0),$22224444,5
	cinva	dc

;---------------------------------------- copyback
	lea	(CB+$100).l,a0
	lea	(NC+$100).l,a1
	moveq	#15,d1
	move.l	#$A0A0A000,d2
.f1:	move.l	d2,(a1)+
	addq.l	#1,d2
	dbra	d1,.f1
	lea	(NC+$100).l,a1
	chkl	(a0),$A0A0A000,10
	move.l	#$55555555,(a0)
	chkl	(a1),$A0A0A000,11
	chkl	(a0),$55555555,12
	cpushl	dc,(a0)
	chkl	(a1),$55555555,13
	move.b	#$66,$21(a0)		; a miss
	chkl	$20(a1),$A0A0A008,14
	chkl	$20(a0),$A066A008,15
	move.l	#$77777777,$10(a1)	; a clean block, and a dirty one
	move.l	#$88888888,$24(a1)
	lea	$20(a0),a2
	cpushl	dc,(a2)
	chkl	$10(a1),$77777777,16
	chkl	$20(a1),$A066A008,17
	chkl	$24(a1),$A0A0A009,18
	chkl	$10(a0),$77777777,19	; the push has made the line invalid
	clr.l	$80(a1)
	clr.l	$90(a1)
	move.l	a0,$80(a0)
	move.l	#$99999999,$90(a0)
	lea	$80(a0),a2
	cinvl	dc,(a2)			; these 16 bytes, not their neighbours
	chkl	$80(a0),0,20
	chkl	$90(a0),$99999999,20

;---------------------------------------- eviction: 12 lines of one set
	lea	(CB+$240).l,a0
	lea	(NC+$240).l,a1
	moveq	#11,d1
.e1:	clr.l	(a1)
	move.l	d1,(a0)
	move.w	d1,$32(a0)
	add.l	#$4000,a0
	add.l	#$4000,a1
	dbra	d1,.e1
	lea	(CB+$240).l,a0		; (which of them memory has by now differs from the model)
	moveq	#11,d1
.e4:	move.w	#21,d7
	cmp.l	(a0),d1
	bne	fail
	cmp.w	$32(a0),d1
	bne	fail
	add.l	#$4000,a0
	dbra	d1,.e4
	cpusha	dc
	lea	(NC+$240).l,a1
	moveq	#11,d1
.e5:	move.w	#22,d7
	cmp.l	(a1),d1
	bne	fail
	cmp.w	$32(a1),d1
	bne	fail
	add.l	#$4000,a1
	dbra	d1,.e5

;---------------------------------------- line end; page
	lea	(CB+$1000).l,a0
	lea	(NC+$1000).l,a1
	clr.l	-4(a1)
	clr.l	(a1)
	move.l	#$12345678,-2(a0)
	chkl	-2(a0),$12345678,24
	move.l	-4(a1),d1
	or.l	(a1),d1
	chkl	d1,0,25
	lea	-8(a0),a2		; the page before
	cpushp	dc,(a2)
	chkl	-4(a1),$00001234,26
	chkl	(a1),0,27
	cinva	dc
	lea	(CB+$1000).l,a0
	chkl	(a0),0,28		; dropped

;---------------------------------------- the region becomes noncachable
	lea	(CB+$1100).l,a0
	lea	(NC+$1100).l,a1
	clr.l	(a1)
	clr.l	$44(a1)
	move.l	#$9ABCDEF0,(a0)
	move.l	#$9ABCDEF1,$44(a0)
	setcr	$0200C040,dtt0
	chkl	(a0),$9ABCDEF0,30	; pushed, then read
	chkl	(a1),$9ABCDEF0,31
	move.w	#$1111,$44(a0)		; pushed, then written
	chkl	$44(a1),$1111DEF1,32
	setcr	$0200C020,dtt0
	move.l	#$DEADBEEF,(a1)
	chkl	(a0),$DEADBEEF,33	; the lines are gone
	chkl	$44(a0),$1111DEF1,34
	move.l	#$01010101,(a0)
	setcr	$00008000,cacr		; DE
	chkl	(a0),$01010101,35
	move.l	#$02020202,$84(a0)	; no line comes in for this one
	chkl	$84(a1),$02020202,36
	setcr	$80008000,cacr
	chkl	(a1),$DEADBEEF,37
	cpusha	dc
	chkl	(a1),$01010101,38

;---------------------------------------- serialised
	setcr	$0000C040,dtt0		; $00xxxxxx, the program's own data as well
	lea	(DEV).l,a2
	lea	(DEV).l,a3
	moveq	#4,d1
.s0:	clr.l	(a2)+
	dbra	d1,.s0
	nop
	clr.l	(LOGN).l
	nop
	move.w	#$1234,(a3)
	move.w	(a3),d1
	move.l	d1,4(a3)
	addq.w	#1,(a3)
	move.b	1(a3),d2
	move.l	2(a3),d3		; two words
	moveq	#3,d4
.s1:	subq.w	#1,d4
	beq.s	.s2			; wrong once at least: behind it a load and a store
	nop
	bra.s	.s1
.s2:	bra.s	.s3
	move.l	8(a3),d5
	move.l	d5,12(a3)
.s3:	cmp.w	#99,d4
	bne.s	.s4
	move.l	8(a3),d5
	move.l	d5,12(a3)
.s4:	nop
	lea	(LOG).l,a4
	lea	s_exp(pc),a5
	move.w	#40,d7
.s5:	move.l	(a5)+,d1
	beq.s	.s6
	cmp.l	(a4)+,d1
	bne	fail
	bra.s	.s5
.s6:	chkl	(LOGN).l,(s_end-s_exp)/4,41

;---------------------------------------- stores that only the cache takes, in the buffer between stores and a read of a device
	setcr	$0200C020,dtt1
	lea	(CB+$80).l,a2
	clr.l	(a2)
	nop
	clr.l	(LOGN).l
	nop
	move.l	(a2),d1
	move.l	d1,(a3)
	move.b	d1,(a3)
	move.l	d1,(a2)
	move.l	d1,4(a2)
	move.l	d1,(a2)
	move.l	d1,4(a2)
	move.l	d1,(a2)
	move.b	d1,4(a3)
	move.b	8(a3),d2
	nop
	lea	(LOG).l,a4
	chkl	(a4)+,$0F00F400,44
	chkl	(a4)+,$0800F400,44
	chkl	(a4)+,$0800F404,44
	chkl	(a4)+,$8800F408,44
	chkl	(LOGN).l,4,45

;---------------------------------------- ITT: the code at $02xxxxxx is not kept in the cache
	setcr	$0100C040,dtt1
	lea	(NC+$2000).l,a1
	lea	(CB+$2000).l,a0
	move.l	#$72014E75,(a1)		; moveq #1,d1; rts
	setcr	$0200C000,itt0
	jsr	(a0)
	jsr	(a0)
	setcr	$0200C040,itt0		; its line goes
	move.l	#$72024E75,(a1)
	nop
	jsr	(a0)
	chkl	d1,2,42
	move.l	#$72034E75,(a1)
	nop
	jsr	(a0)
	chkl	d1,3,43
	setcr	0,itt0

;---------------------------------------- write protection
	setcr	$0200C004,dtt0
	lea	(NC+$3000).l,a1
	lea	(CB+$3000).l,a0
	moveq	#-1,d3
prot	macro				; instruction, FA offset, SSW, number.  D3 = -1, A0 = CB+$3000, A1 = NC+$3000
	bsr	pinit
	lea	.a\@(pc),a4
	lea	.b\@(pc),a5
.a\@:	\1
.b\@:	chkl	(f_fw).l,$7008,\4
	chkl	(f_pc).l,.a\@,\4
	chkl	(f_fa).l,CB+$3000+\2,\4
	chkl	(f_ssw).l,\3,\4
	bsr	pcheck
	endm
	prot	<move.l d3,(a0)>,0,$0405,50
	prot	<move.w d3,2(a0)>,2,$0445,51
	prot	<move.b d3,1(a0)>,1,$0425,52
	prot	<move.l d3,$3E(a0)>,$3E,$0405,53
	prot	<add.l d3,(a0)>,0,$0405,54
	prot	<move.w d3,(a0)+>,0,$0445,55
	prot	<move.l d3,-(a0)>,-4,$0405,56
	prot	<tas (a0)>,0,$0725,57
	prot	<cas.w d3,d3,(a0)>,0,$0745,58
	prot	<clr.b $41(a0)>,$41,$0425,59
	prot	<cas2.w d3:d3,d3:d3,(a0):(a1)>,0,$0745,66
	setcr	1,dfc
	prot	<moves.l d3,(a0)>,0,$0401,60
	chkl	(a0),0,61		; a read goes through
	move.l	a7,a6
	lea	-60(a7),a7
	move.l	a7,usp
	bsr	pinit
	lea	w_u(pc),a4
	lea	w_ur(pc),a5
	move	#0,sr
w_u:	move.l	d3,(a0)
w_ur:	trap	#0
w_uv:	move.l	a6,a7
	chkl	(f_fw).l,$7008,62
	chkl	(f_pc).l,w_u,63
	chkl	(f_ssw).l,$0401,64
	bsr	pcheck
edge	macro				; instruction, address in A0, SSW, number, DTT1, DTT0, FA offset: an operand over the end of a region
	move.l	#\2,a0
	move.l	#$5A5AA5A5,(a0)
	setcr	\5,dtt1
	setcr	\6,dtt0
	clr.l	(f_fw).l
	lea	.a\@(pc),a4
	lea	.b\@(pc),a5
	moveq	#-1,d3
.a\@:	\1
.b\@:	chkl	(f_fw).l,$7008,\4
	chkl	(f_pc).l,.a\@,\4
	chkl	(f_fa).l,\2+\7,\4
	chkl	(f_ssw).l,\3,\4
	setcr	0,dtt0
	setcr	$0100C040,dtt1
	cpusha	dc
	chkl	(a0),$5A5AA5A5,\4
	endm
	setcr	0,dtt0
	edge	<move.l d3,(a0)>,$01FFFFFE,$0C05,67,$0100C040,$0200C004,0
	edge	<move.w d3,1(a0)>,$01FFFFFE,$0C45,68,$0100C040,$0200C004,1
	edge	<cas.l d3,d3,(a0)>,$01FFFFFD,$0F05,69,$0100C040,$0200C004,0
	edge	<move.l d3,(a0)>,$02FFFFFF,$0C05,70,$0200C020,$0300C004,0
	edge	<move.l d3,(a0)>,$01FFFFFE,$0405,71,$0200C020,$0100C004,0
	setcr	$0200C004,dtt0
	move.l	#$01FFFFFE,a0
	clr.l	(f_fw).l
	chkl	(a0),$5A5AA5A5,72	; a read goes through
	move.l	d3,-2(a0)		; and a store that ends at the edge
	chkl	(f_fw).l,0,73
	chkl	-2(a0),-1,73
	setcr	$0200C020,dtt0

;---------------------------------------- random
	lea	(CB+$8000).l,a0		; 8 tags, 4 sets, copyback
	lea	(WT+$5000).l,a1		; the copy
	lea	(NC+$8000).l,a2
	move.l	#$1234567,d0
	move.w	#1599,d1
.r1:	move.l	d0,d2			; xorshift
	moveq	#13,d3
	lsl.l	d3,d2
	eor.l	d2,d0
	move.l	d0,d2
	moveq	#17,d3
	lsr.l	d3,d2
	eor.l	d2,d0
	move.l	d0,d2
	lsl.l	#5,d2
	eor.l	d2,d0
	move.l	d0,d2
	and.l	#$17C,d2		; line and long word
	move.l	d0,d3
	rol.l	#8,d3
	move.l	d3,d4
	and.l	#3,d4
	add.l	d4,d2			; the byte
	move.l	d3,d4
	and.l	#$1C000,d4		; the tag
	move.l	d4,d5
	lsr.l	#5,d5			; $200 a tag in the copy
	add.l	d2,d5
	add.l	d2,d4
	btst	#25,d0
	bne.s	.r2
	btst	#26,d0
	bne.s	.r3
	move.l	d0,(a0,d4.l)
	move.l	d0,(a1,d5.l)
	bra.s	.r4
.r3:	move.b	d0,(a0,d4.l)
	move.b	d0,(a1,d5.l)
	bra.s	.r4
.r2:	move.w	#90,d7
	move.l	(a0,d4.l),d6
	btst	#27,d0
	bne.s	.r5
	cmp.l	(a1,d5.l),d6
	bne	fail
	bra.s	.r4
.r5:	move.w	#91,d7
	move.w	(a0,d4.l),d6
	cmp.w	(a1,d5.l),d6
	bne	fail
.r4:	dbra	d1,.r1
	cpusha	dc
	moveq	#7,d1			; memory now
.r6:	move.w	#$17F,d2
.r7:	move.w	#92,d7
	move.b	(a2,d2.w),d3
	cmp.b	(a1,d2.w),d3
	bne	fail
	dbra	d2,.r7
	add.l	#$4000,a2
	add.l	#$200,a1
	dbra	d1,.r6

	move.w	#$600D,(DONEREG).l
.d:	bra.s	.d

unexp:	move.w	#99,d7
fail:	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
.f:	bra.s	.f

; what (An)+ and -(An) did is undone before the comparison
pinit:	clr.l	(f_fw).l
	lea	(CB+$3000).l,a0
	clr.l	-4(a1)
	clr.l	(a1)
	clr.l	$3C(a1)
	clr.l	$40(a1)
	rts
pcheck:	move.l	-4(a1),d6
	or.l	(a1),d6
	or.l	$3C(a1),d6
	or.l	$40(a1),d6
	or.l	#CB+$3000,d6
	cmp.l	d6,a0
	beq.s	.ok
	move.w	#65,d7
	bra	fail
.ok:	lea	(CB+$3000).l,a0
	rts

h_trap:	move.w	#$2700,(sp)
	move.l	#w_uv,2(sp)
	rte

h_acc:	moveq	#0,d6
	move.w	6(sp),d6
	move.l	d6,(f_fw).l
	move.w	$C(sp),d6
	and.w	#$0FFF,d6
	move.l	d6,(f_ssw).l
	move.l	2(sp),(f_pc).l
	move.l	$14(sp),(f_fa).l
	move.l	a5,2(sp)
	rte

; the accesses in order: bit 31 a read, 27-24 byte lanes, address
s_exp:	dc.l	$0C00F400,$8C00F400,$0F00F404,$8C00F400,$0C00F400,$8400F401,$8300F402,$8C00F404,0
s_end	equ	*-4
