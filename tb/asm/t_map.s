; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080 (T086): the map of marked blocks (EXT_MAP; without it there is nothing to test).  tb/unit/tb_extw.sv MAP=1 has the random programs.  +define+EXT_IDLE=12, the bench's default.
; $10xxxxxx to $1Fxxxxxx (DTT0) is copyback, $00xxxxxx (DTT1) noncachable: the same 1 MB, what memory holds.  Block n of 64 KB: $11000000 + n * $10000, n = 1 to 15.
; "stain" stores a new value at two places of all 15 blocks; "which" gives a bit for each block whose values are in memory: 2 << (n - 1).
; The number that is reported at a failure: 256 * the case in its table + one of these
;   1  a name alone changes nothing while nothing is in use					2  a start pushes the blocks of the table, and no other
;   3  ... and from then on stores into them go through, others do not				4  the start has been done, once
;   5  a start with the names of before pushes nothing, and stains elsewhere stay		6  the marks go, a start alone brings them back
;   7  a name while the unit is in use: at the next start, and only there			8  turns between three targets: no push after the first round
;   9  jobs that continue: named blocks up to 8192 pixels, everything from there on		10  ... an interrupt in between does not count
;  11  a job that continues after a lapse: everything						12  a job that does not: as before
;  13  an interrupt at every clock around names and a start: memory, one start			14  ... its latency in the push
;  15  ... and its handler uses the unit itself: the names of both are marked
;  20  EXT_SCREEN: an address without a mode is no name		21  a mode: everything is pushed	22  ... and goes through until the CPU flips
;  23  an address: its blocks are pushed, no other		24  back to one that is marked, and the same mode again: no push
;  25  a Copper names a picture: everything, without a store of the CPU		26  ... until the CPU flips	27  no picture, and the marks go
;  28  an interrupt at every clock around an address: pushed	29  ... whose handler names another one: both are, the handler's before its store
;  30  a name written by bytes: everything	39  ... until it is written as a whole			31  the mode goes off around the store of an address, then a mode is named: pushed
;  33  an interrupt between a start's question and the start, whose handler continues a job
;  34  a start at every clock around the end of the marks
;  35  everything goes through, an address, and a new mode right behind it: that stays		36  ... a start with a size that is none, then the CPU flips: that stays
;  37  an address, then a driver's screen opens, then its low word alone: a name
;  38  a mode, everything off, a driver's screen, the same mode: everything is pushed
;  40  scr_all without a picture, beside a job: no push			41  an address, a driver's screen, a mode of size 0: everything is pushed
;  50  not built with EXT_IDLE=12 (run_tests.sh takes care of it)
;  32  names and start by MOVEM, MOVE16, long words over their edges, words, 64-bit stores
FAILREG	equ	$F100
DONEREG	equ	$F102
IPLREG	equ	$F110
IRQIN	equ	$F148
CLOCK	equ	$F2AC
RAISED	equ	$F2B8
WLO	equ	$F2D0
WHI	equ	$F2D4
WWR	equ	$F2DC
OPTS	equ	$F2E8
POKE	equ	$F2F0
POKEC	equ	$F2FC
TEX	equ	$00DFF250
DST	equ	$00DFF254
ZDST	equ	$00DFF258
START	equ	$00DFF25E
SIZE	equ	$00DFF260
STEP	equ	$00DFF266
MODE	equ	$00DFF1F4
ADR	equ	$00DFF1EC
CB	equ	$11000000
LIMIT	equ	567			; 5 us, as in t_cpushirq
nirq	equ	$3600
maxl	equ	$3608
hand	equ	$360C			; what the handler does beside
late	equ	$3610			; its picture was not in memory yet
P1	equ	$2040			; the two places of a block
P2	equ	$C7F8

need	macro				; condition, test
	b\1.s	.ok\@
	moveq	#\2,d7
	bra	fail
.ok\@:
	endm
idle	macro				; the marks have gone: 4096 clocks, then 16384 for the map
	bsr	wait
	endm

	org	0
	dc.l	$3400,start
	rept	24
	dc.l	unexp
	endr
	dc.l	h_irq			; level 2
	rept	229
	dc.l	unexp
	endr

	org	$400
start:	move.l	(OPTS).l,d0
	btst	#16,d0
	beq	pass
	moveq	#0,d6
	swap	d0
	lsr.b	#3,d0
	cmp.b	#12,d0			; (every wait here is for that)
	need	eq,50
	move.l	#$100FC020,d0
	movec	d0,dtt0
	move.l	#$0000C040,d0
	movec	d0,dtt1
	move.l	#$80008000,d0
	movec	d0,cacr
	cinva	bc
	clr.l	(maxl).l
	clr.l	(nirq).l
	clr.l	(hand).l
	move.w	#0,(POKEC).l
	move.l	#$11110000,d5
	move.l	#START-2,(WLO).l
	move.l	#START+2,(WHI).l
	moveq	#0,d6

; the table, twice: the names in this order, and the other way round
	moveq	#0,d4
again:	lea	table(pc),a3
.t:	move.w	(a3),d0
	cmp.w	#-1,d0
	beq	.te
	addq.l	#1,d6
	idle
	bsr	stain
	bsr	names
	nop
	bsr	which
	tst.l	d0
	need	eq,1
	clr.l	(WWR).l
	move.w	6(a3),(START).l
	bsr	which
	moveq	#0,d1
	move.w	8(a3),d1
	cmp.l	d1,d0
	need	eq,2
	cmp.l	#1,(WWR).l
	need	eq,4
	bsr	stain
	bsr	which
	moveq	#0,d1
	move.w	8(a3),d1
	cmp.l	d1,d0
	need	eq,3
	lea	10(a3),a3
	bra	.t
.te:	not.l	d4
	tst.l	d4
	bne	again

; from here on: tex block 1 (size 8), dst 5, zdst 8
	moveq	#0,d6
	idle
	lea	base(pc),a3
	bsr	names
	move.w	#8,(START).l
	bsr	stain
	move.l	#0,(WLO).l		; all writes: the bench counts $11xxxxxx as the first megabyte.  Without that it counts none of them, and 24 has no other check
	move.l	#$00100000,(WHI).l
	nop
	clr.l	(WWR).l
	nop
	move.l	(WWR).l,d3
	move.l	#$11010000,(TEX).l
	move.l	#$11050000,(DST).l
	move.w	#8,(START).l
	nop
	cmp.l	(WWR).l,d3
	need	eq,5
	bsr	which
	cmp.l	#$0366,d0
	need	eq,5
	idle
	bsr	stain
	bsr	which
	tst.l	d0
	need	eq,6
	move.w	#8,(START).l
	bsr	which
	cmp.l	#$0366,d0
	need	eq,6
; a new target in use
	cpusha	dc
	bsr	stain
	move.l	#$110B0000,(DST).l
	nop
	bsr	which
	cmp.l	#$0366,d0
	need	eq,7
	move.w	#8,(START).l
	bsr	which
	cmp.l	#$1B66,d0
	need	eq,7
; three targets
	moveq	#3,d3
.fl:	addq.l	#1,d6
	bsr	stain
	clr.l	(WWR).l
	nop
	move.l	(WWR).l,d2
	lea	flips(pc),a0
	moveq	#2,d1
.f1:	move.l	(a0)+,(DST).l
	move.w	#$0100,(START).l
	dbra	d1,.f1
	nop
	cmp.w	#3,d3
	beq.s	.f2
	cmp.l	(WWR).l,d2
	need	eq,8
.f2:	bsr	which
	cmp.l	#$7B66,d0
	need	eq,8
	dbra	d3,.fl

; jobs that continue
	moveq	#0,d6
	idle
	move.l	#$11050000,(DST).l
	bsr	stain
	move.w	#2016,(START).l		; 63 units of 32 pixels
	moveq	#2,d1
.c1:	move.w	#$8000+2016,(START).l
	dbra	d1,.c1
	bsr	which
	cmp.l	#$0366,d0
	need	eq,9
	move.w	#$8000+97,(START).l	; 4: 256 units, the next one is asked
	bsr	which
	cmp.l	#$0366,d0
	need	eq,9
	move.w	#$8000+1,(START).l
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,9
	bsr	stain
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,9
	idle				; 256 units, then one that does not
	bsr	stain
	move.w	#2016,(START).l
	moveq	#3,d1
.c2:	move.w	#$8000+2016,(START).l
	dbra	d1,.c2
	move.w	#2016,(START).l
	move.w	#$8000+2016,(START).l
	bsr	which
	cmp.l	#$0366,d0
	need	eq,12
	move.w	#$2000,sr		; interrupts in a chain
	move.w	#$8000+1,d0
	move.w	#1,(START).l
	moveq	#45,d1
.c3:	move.w	#40,(IRQIN).l
	move.w	d0,(START).l
	move.w	d0,(START).l
	nop
	move.w	d0,(START).l
	move.w	d0,(START).l
	move.w	d0,(START).l
	dbra	d1,.c3
	moveq	#100,d1			; (none waits)
.c4:	nop
	dbra	d1,.c4
	clr.l	(maxl).l
	move.w	#$2700,sr
	bsr	stain
	bsr	which
	cmp.l	#$0366,d0
	need	eq,10
	idle
	bsr	stain
	move.w	#$8000+1,(START).l
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,11
	idle
	bsr	stain
	move.w	#1,(START).l
	bsr	which
	cmp.l	#$0366,d0
	need	eq,12

; other ways to write the same names and the start
	moveq	#0,d6
	lea	ways(pc),a3
.w:	move.l	(a3)+,d0
	beq.s	.we
	addq.l	#1,d6
	move.l	d0,a4
	idle
	clr.l	(TEX).l			; (what is kept is wrong)
	clr.l	(DST).l
	clr.l	(ZDST).l
	bsr	stain
	jsr	(a4)
	bsr	which
	move.l	#$0366,d1
	cmp.l	#w5,a4
	bne.s	.wn
	btst	#2,(OPTS+1).l		; LSW=16: a 64-bit store into the registers is one store, which is not looked into: everything
	beq.s	.wn
	move.l	#$FFFE,d1
.wn:	cmp.l	d1,d0
	need	eq,32
	bra.s	.w
.we:	lea	base(pc),a3		; ... and so it stays until every name, size and step has been written again
	bsr	names

; interrupts: d3 clocks after the write of $F148
	move.l	#START-2,(WLO).l
	move.l	#START+2,(WHI).l
	moveq	#8,d3
.i:	moveq	#0,d6
	move.w	d3,d6
	idle
	lea	base(pc),a3
	bsr	stain
	clr.l	(nirq).l
	clr.l	(hand).l
	clr.l	(WWR).l
	move.l	#$11010000,d0
	move.l	#$11050000,d1
	move.l	#$11080000,d2
	move.w	#$2000,sr
	move.w	d3,(IRQIN).l
	move.l	d0,(TEX).l
	move.l	d1,(DST).l
	move.l	d2,(ZDST).l
	move.w	#8,(START).l
	nop
.iw:	tst.l	(nirq).l
	beq.s	.iw
	move.w	#$2700,sr
	bsr	which
	cmp.l	#$0366,d0
	need	eq,13
	cmp.l	#1,(WWR).l
	need	eq,13
; ... the handler has a job of its own, for blocks 11 and 13, and puts the names back
	idle
	bsr	stain
	clr.l	(nirq).l
	move.l	#1,(hand).l
	move.w	#$2000,sr
	move.w	d3,(IRQIN).l
	move.l	d1,(DST).l
	move.l	d2,(ZDST).l
	move.w	#8,(START).l
	move.l	d1,(DST).l
	move.w	#8,(START).l
	nop
.ix:	tst.l	(nirq).l
	beq.s	.ix
	move.w	#$2700,sr
	bsr	stain
	bsr	which
	cmp.l	#$7B66,d0
	need	eq,15
	cmp.w	#40,d3
	blo.s	.i1
	addq.w	#4,d3
.i1:	addq.w	#1,d3
	cmp.w	#260,d3
	blo	.i
	moveq	#0,d6
	clr.l	(hand).l
	cmp.l	#LIMIT,(maxl).l
	need	ls,14

; the screen.  scr_n is 2: three blocks from the address on
	move.l	(OPTS).l,d0
	btst	#15,d0
	beq	bytes
	idle
	bsr	stain
	move.l	#$11050000,(ADR).l
	nop
	bsr	which
	tst.l	d0
	need	eq,20
	move.w	#$0102,(MODE).l
	move.w	#$30,(POKEC).l
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,21
	bsr	short
	bsr	stain
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,22
	move.l	#$110A0000,(ADR).l
	nop
	bsr	stain
	bsr	which
	cmp.l	#$1FE6,d0		; (and the address of before: the mode has named it; and the unit's names)
	need	eq,23
	move.l	#$11050000,(ADR).l
	bsr	which
	cmp.l	#$1FE6,d0
	need	eq,23
	move.l	#0,(WLO).l
	move.l	#$00100000,(WHI).l
	moveq	#3,d1
.s1:	bsr	stain
	clr.l	(WWR).l
	nop
	move.l	(WWR).l,d3
	move.l	#$11050000,(ADR).l
	move.w	#$0102,(MODE).l
	nop
	cmp.l	(WWR).l,d3
	need	eq,24
	move.l	#$110A0000,(ADR).l
	nop
	cmp.l	(WWR).l,d3
	need	eq,24
	dbra	d1,.s1
	idle				; the picture holds the marks
	bsr	stain
	bsr	which
	cmp.l	#$1FE6,d0
	need	eq,24
	moveq	#0,d1
	move.w	#$0102,d1		; another mode, and an address right behind it: the length is not known yet
	bsr	pair
	moveq	#0,d1
	move.w	#$0103,d1
	bsr	pair
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,21
	bsr	short
	bsr	stain
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,22
	move.l	#$110A0000,(ADR).l
	nop
	bsr	stain
	bsr	which
	cmp.l	#$1FE6,d0
	need	eq,23
	move.w	#$0102,(MODE).l		; everything; then an address and another mode behind it, by one instruction
	bsr	short
	move.l	#$110A0000,d0
	moveq	#0,d1
	move.l	#$01030000,d2
	lea	(ADR).l,a0
	movem.l	d0-d2,(a0)
	nop
	bsr	short
	bsr	stain
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,35
	move.w	#$0102,(MODE).l		; everything; a start whose texture has a size that is none; the CPU flips
	bsr	short
	move.w	(SIZE).l,d2
	move.w	#16,(START).l		; (the first one after the marks went is asked in any case)
	nop
	move.w	#3,(SIZE).l
	bsr	short			; (nothing left to ask about)
	move.w	#16,(START).l
	nop
	bsr	short
	move.l	#$110A0000,(ADR).l
	nop
	bsr	short
	bsr	stain
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,36
	move.w	d2,(SIZE).l
	move.w	#$10,(POKEC).l
	idle
	move.w	#$30,(POKEC).l
	move.l	#$110A0000,(ADR).l
	nop
	bsr	stain
	bsr	which
	cmp.l	#$1F66,d0		; (the marks of $1105 have gone)
	need	eq,23
	move.w	#$70,(POKEC).l		; a Copper
	bsr	short
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,25
	move.l	#$11060000,(ADR).l	; ... an address does not end it
	bsr	short
	bsr	stain
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,25
	move.w	#$30,(POKEC).l
	bsr	short
	bsr	stain
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,25
	move.l	#$11060000,(ADR).l	; the next one does
	nop
	bsr	stain
	bsr	which
	cmp.l	#$1FE6,d0
	need	eq,26
	move.w	#$10,(POKEC).l
	idle
	bsr	stain
	bsr	which
	tst.l	d0
	need	eq,27
; a handler that continues a job when the marks have gone, around a start: everything, also between that start's question and the start itself
	move.l	#START,(WLO).l
	move.l	#START+2,(WHI).l
	moveq	#8,d3
.q:	moveq	#0,d6
	move.w	d3,d6
	move.w	#$10,(POKEC).l
	idle
	clr.l	(nirq).l
	clr.l	(late).l
	move.l	#3,(hand).l
	clr.l	(WWR).l
	nop
	move.w	#$2000,sr
	move.w	d3,(IRQIN).l
	move.w	#8,(START).l
	nop
.qw:	tst.l	(nirq).l
	beq.s	.qw
	move.w	#$2700,sr
	tst.l	(late).l
	beq.s	.qn
	bsr	stain
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,33
.qn:	addq.w	#1,d3
	cmp.w	#70,d3
	blo	.q
; a start at every clock around the end of the marks: they stay, or are made again
	moveq	#0,d4
	moveq	#0,d3
.z:	moveq	#0,d6
	move.w	d3,d6
	idle
	lea	.zc(pc),a0
	add.l	d3,a0
	add.l	d3,a0
	move.w	#8,(START).l
	nop
	move.l	(CLOCK).l,d1
	add.l	#4096-170,d1
.zw:	cmp.l	(CLOCK).l,d1
	bhi.s	.zw
	jmp	(a0)
.zc:	rept	100
	add.l	d0,d0
	endr
	move.w	#8,(START).l
	move.w	#$30,(POKEC).l		; the unit works; the map would be cleared by then
	nop
	bsr	short
	bsr	short
	bsr	short
	bsr	stain
	bsr	which
	move.w	#$10,(POKEC).l
	tst.l	d4
	bne.s	.zn
	move.l	d0,d4
	need	ne,34
.zn:	cmp.l	d0,d4
	need	eq,34
	addq.w	#1,d3
	cmp.w	#100,d3
	bls	.z
; interrupts around an address
	move.w	#$30,(POKEC).l
	moveq	#8,d3
.a:	moveq	#0,d6
	move.w	d3,d6
	move.w	#$10,(POKEC).l
	idle
	move.w	#$30,(POKEC).l
	bsr	stain
	clr.l	(nirq).l
	clr.l	(hand).l
	move.l	#$110A0000,d1
	move.w	#$2000,sr
	move.w	d3,(IRQIN).l
	move.l	d1,(ADR).l
	nop
.aw:	tst.l	(nirq).l
	beq.s	.aw
	move.w	#$2700,sr
	bsr	which
	cmp.l	#$1F66,d0
	need	eq,28
	move.w	#$10,(POKEC).l
	idle
	move.w	#$30,(POKEC).l
	bsr	stain
	clr.l	(nirq).l
	clr.l	(late).l
	move.l	#2,(hand).l
	move.w	#$2000,sr
	move.w	d3,(IRQIN).l
	move.l	#$01020304,(ADR).l	; names nothing, and what names nothing goes at once at its second pass
	move.l	d1,(ADR).l
	nop
.ax:	tst.l	(nirq).l
	beq.s	.ax
	move.w	#$2700,sr
	bsr	which
	and.w	#$1C1C,d0
	cmp.w	#$1C1C,d0
	need	eq,29
	tst.l	(late).l
	need	eq,29
	addq.w	#1,d3
	cmp.w	#70,d3
	blo	.a
; the mode goes off at every clock around an address: what was asked about that store says nothing about the next one
	moveq	#0,d3
.o:	moveq	#0,d6
	move.w	d3,d6
	move.w	#$10,(POKEC).l
	idle
	bsr	stain
	lea	.chain(pc),a0
	moveq	#80,d0
	sub.l	d3,d0
	add.l	d0,a0
	add.l	d0,a0
	move.l	#$11020000,d1
	bsr	.go
	nop
	move.w	#$0102,(MODE).l
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,31
	addq.w	#1,d3
	cmp.w	#81,d3
	bne	.o
	bra	lowword
.go:	move.l	d0,($3700).l		; (these leave first: the mode goes off some clocks later)
	move.l	d0,($3700).l
	move.l	d0,($3700).l
	move.w	#0,(POKEC).l
	jmp	(a0)
.chain:	rept	80
	add.l	d0,d0
	endr
	move.l	d1,(ADR).l
	rts

; an address while nothing is on names nothing; a driver's screen opens, and the low word alone names the picture
lowword:
	moveq	#0,d6
	idle
	move.l	#$110A0000,(ADR).l
	nop
	bsr	stain
	bsr	which
	and.w	#$1C00,d0
	need	eq,37
	move.w	#$30,(POKEC).l
	tst.w	(POKEC).l		; (it is seen when it has arrived)
	move.w	#$0100,(ADR+2).l
	nop
	bsr	which
	and.w	#$1C00,d0
	cmp.w	#$1C00,d0
	need	eq,37
; a mode, everything goes off (a RESET), a driver's screen opens, the same mode again: that is a new one
	move.w	#$0102,(MODE).l
	bsr	short
	move.w	#0,(POKEC).l
	idle
	move.w	#$30,(POKEC).l
	tst.w	(POKEC).l
	bsr	stain
	move.w	#$0102,(MODE).l
	nop
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,38
	move.w	#0,(POKEC).l

; half a word of a name
bytes:	moveq	#0,d6
	idle
	move.b	#$05,(DST+1).l
	bsr	stain
	move.w	#1,(START).l
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,30
	idle				; ... until the whole of it is written
	move.w	#8,(SIZE).l
	move.w	#2,(STEP).l
	move.l	#$11010000,(TEX).l
	move.l	#$11050000,(DST).l
	move.l	#$11080000,(ZDST).l
	bsr	stain
	move.w	#1,(START).l
	bsr	which
	cmp.l	#$0366,d0
	need	eq,39

; scr_all is high because nobody has named a picture, and the unit works: what nobody uses stays in the cache
	idle
	bsr	stain
	move.w	#$FF51,(POKEC).l
	move.l	#$110F5000,(POKE).l
	bsr	short
	bsr	which
	tst.l	d0
	need	eq,40
	move.w	#0,(POKEC).l

; a player over a driver's screen: the address while nothing is on, the screen opens, then a mode without a size of its own
	idle
	move.l	#$110A0000,(ADR).l
	move.w	#$10,(POKEC).l
	tst.w	(POKEC).l
	bsr	stain
	move.w	#$0006,(MODE).l
	nop
	bsr	which
	cmp.l	#$FFFE,d0
	need	eq,41
	move.w	#0,(POKEC).l
pass:	move.l	(maxl).l,($F104).l
	move.w	#$600D,(DONEREG).l
	bra.s	*

fail:	lsl.w	#8,d6
	or.w	d6,d7
	move.l	d0,($F104).l
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
unexp:	moveq	#99,d7
	bra.s	fail

	cnop	0,16
jobl:	dc.l	$11010000,$11050000,$11080000,$00000001
ways:	dc.l	w1,w2,w3,w4,w5,0
w1:	movem.l	jobl(pc),d0-d3
	movem.l	d0-d3,(TEX).l
	rts
w2:	lea	jobl(pc),a0
	move16	(a0)+,(TEX).l
	rts
w3:	lea	jobl(pc),a0		; long words over the edges: $24E, $252, $256, $25A, then the start
	lea	(TEX-2).l,a1
	move.w	#0,d0
	swap	d0
	move.w	(a0)+,d0
	move.l	d0,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.w	#1,(START).l
	rts
w4:	lea	jobl(pc),a0
	lea	(TEX).l,a1
	moveq	#7,d0
.l:	move.w	(a0)+,(a1)+
	dbra	d0,.l
	rts
w5:	btst	#3,(OPTS+3).l		; 64-bit stores
	beq.s	w4
	lea	jobl(pc),a5
	lea	(TEX).l,a6
	dc.w	$FE15,$0201		; load (a5),d2
	dc.w	$FE16,$2004		; store d2,(a6)
	addq.l	#8,a5
	addq.l	#8,a6
	dc.w	$FE15,$0201
	dc.w	$FE16,$2004
	rts
wait:	movem.l	d0/d1,-(sp)
	move.l	#22000,d0
	bra.s	wx
pair:	movem.l	d0/d2/a0,-(sp)		; the mode, then the address, by one instruction: nothing can come between them
	swap	d1
	move.l	#$11050000,d0
	moveq	#0,d2
	exg	d1,d2
	lea	(MODE+4).l,a0
	movem.l	d0-d2,-(a0)
	nop
	movem.l	(sp)+,d0/d2/a0
	rts
short:	movem.l	d0/d1,-(sp)
	move.l	#3000,d0
wx:	move.l	(CLOCK).l,d1
	add.l	d0,d1
.i:	cmp.l	(CLOCK).l,d1
	bhi.s	.i
	movem.l	(sp)+,d0/d1
	rts
stain:	movem.l	d0-d2/a0,-(sp)
	add.l	#$01010000,d5
	lea	(CB+$10000).l,a0
	moveq	#14,d1
	move.l	d5,d0
.f:	move.l	d0,(P1,a0)
	move.l	d0,d2
	not.l	d2
	move.l	d2,(P2,a0.l)
	addq.l	#1,d0
	add.l	#$10080,a0		; (another set of the cache)
	dbra	d1,.f
	movem.l	(sp)+,d0-d2/a0
	nop
	rts
which:	movem.l	d1-d4/a0,-(sp)		; a block that is half in memory: bit 31 too
	lea	($10000).l,a0
	moveq	#0,d0
	moveq	#1,d3
	move.l	d5,d2
.f:	moveq	#0,d1
	cmp.l	(P1,a0),d2
	bne.s	.a
	addq.w	#1,d1
.a:	move.l	d2,d4
	not.l	d4
	cmp.l	(P2,a0.l),d4
	bne.s	.b
	addq.w	#2,d1
.b:	tst.w	d1
	beq.s	.n
	bset	d3,d0
	cmp.w	#3,d1
	beq.s	.n
	bset	#31,d0
.n:	addq.l	#1,d2
	addq.l	#1,d3
	add.l	#$10080,a0		; (another set of the cache)
	cmp.w	#16,d3
	bne.s	.f
	movem.l	(sp)+,d1-d4/a0
	rts
; a3: size, dstep, tex, dst, zdst as blocks (0: none, $8n: with $12 in front)
names:	movem.l	d0-d2,-(sp)
	tst.l	d4
	bne.s	.r
	bsr	.tex
	bsr	.dst
	bsr	.zdst
	bsr	.size
	bsr	.step
	bra.s	.x
.r:	bsr	.step
	bsr	.size
	bsr	.zdst
	bsr	.dst
	bsr	.tex
.x:	movem.l	(sp)+,d0-d2
	rts
.size:	moveq	#0,d0
	move.b	(a3),d0
	swap	d0
	move.l	d0,(SIZE).l
	rts
.step:	move.b	1(a3),d0
	ext.w	d0
	move.w	d0,(STEP).l
	rts
.tex:	move.b	2(a3),d0
	bsr.s	.ad
	move.l	d1,(TEX).l
	rts
.dst:	move.b	3(a3),d0
	bsr.s	.ad
	move.l	d1,(DST).l
	rts
.zdst:	move.b	4(a3),d0
	bsr.s	.ad
	move.w	d1,(ZDST+2).l		; (two halves)
	swap	d1
	move.w	d1,(ZDST).l
	rts
.ad:	moveq	#0,d1			; 0, or $11n0F014 ($12n0F014)
	and.w	#$FF,d0
	beq.s	.az
	move.b	d0,d1
	bclr	#7,d1
	bne.s	.a2
	or.w	#$1100,d1
	bra.s	.a1
.a2:	or.w	#$1200,d1
.a1:	swap	d1
	move.w	#$F014,d1
.az:	rts

	cnop	0,4
; size, dstep, tex, dst, zdst, 0, start, mask
job	macro
	dc.b	\1,\2,\3,\4,\5,0
	dc.w	\6,\7
	endm
base:	job	8,2,1,5,8,1,$0366
table:	job	8,2,1,0,0,1,$0006	; sizes
	job	7,2,1,0,0,1,$0006
	job	6,2,1,0,0,1,$0006
	job	5,2,1,0,0,1,$0006
	job	0,2,1,0,0,1,$0006
	job	9,2,1,0,0,1,$001E
	job	1,2,1,0,0,1,$001E
	job	10,2,1,0,0,1,$1FFE
	job	2,2,3,0,0,1,$7FF8
	job	3,2,1,0,0,1,$FFFE
	job	4,2,1,0,0,1,$FFFE
	job	11,2,1,0,0,1,$FFFE
	job	12,2,1,0,0,1,$FFFE
	job	13,2,1,0,0,1,$FFFE
	job	15,2,1,0,0,1,$FFFE
	job	8,2,0,5,0,1,$0060	; targets
	job	8,2,0,0,5,1,$0060
	job	8,2,0,15,0,1,$8000
	job	8,2,0,7,8,1,$0380
	job	9,2,1,11,14,2047,$D81E
	job	8,2,0,$85,0,1,$0060	; at $1205xxxx: the same modulo 4 MB
	job	8,2,$85,0,0,1,$0000	; ... which does not count for what is only read
	job	8,2,0,0,0,1,$0000
	job	8,0,1,5,0,1,$0066	; steps
	job	8,1,1,5,0,1,$0066
	job	8,3,1,5,0,1,$0066
	job	8,4,1,5,0,1,$0066
	job	8,5,1,5,0,1,$FFFE
	job	8,8,1,5,0,1,$FFFE
	job	8,-2,1,5,0,1,$FFFE
	job	8,2,1,5,0,$8001,$FFFE	; continues what was before the marks
	dc.w	-1
flips:	dc.l	$11050000,$110B0000,$110D0000

	cnop	0,64
h_irq:	move.l	(CLOCK).l,d7
	move.w	#0,(IPLREG).l
	sub.l	(RAISED).l,d7
	addq.l	#1,(nirq).l
	cmp.l	(maxl).l,d7
	bls.s	.l
	move.l	d7,(maxl).l
.l:	cmp.l	#1,(hand).l
	blo.s	.e
	bne.s	.s
	movem.l	d0-d1,-(sp)
	move.l	#$110B0000,(DST).l
	move.l	#$110D0000,(ZDST).l
	move.w	#8,(START).l
	move.l	#$11050000,(DST).l
	move.l	#$11080000,(ZDST).l
	movem.l	(sp)+,d0-d1
.e:	rte
.s:	cmp.l	#3,(hand).l
	beq.s	.c
	move.l	#$11020000,(ADR).l
	nop
	move.l	d0,-(sp)
	move.l	d5,d0
	addq.l	#2,d0
	cmp.l	($32140).l,d0		; what "stain" wrote at P1 of block 3, which nothing else marks: the picture is out before the store that names it
	beq.s	.k
	move.l	#1,(late).l
.k:	move.l	(sp)+,d0
	rte
.c:	tst.l	(WWR).l			; the start of the program has not been done: this one continues a job that nobody knows
	bne.s	.d
	move.l	#1,(late).l
	move.w	#$8008,(START).l
.d:	rte
