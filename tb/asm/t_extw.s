; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080 (T083): the data cache beside a unit that writes to memory (EXT_WRITER; without it there is nothing to test).  tb/unit/tb_extw.sv has the random programs.
; $02xxxxxx (DTT0) is copyback, $00xxxxxx (DTT1) noncachable: what memory holds.  A poke with bit 0 of $F2FC is the unit's write.  +define+EXT_IDLE=12, the bench's default.
;   1  stores are copyback: memory does not have them		2  a store into the unit's registers pushes 300 dirty lines, all
;   3  ... and they stay in the cache: no read			4  stores are write-through now
;   5  a line that was read, changed by the unit, read again: new	6  ... a byte stored beside: the unit's bytes stay
;   7  4096 clocks later stores are copyback again			8  the next register store pushes again
;   9  an interrupt during the push: 1, and memory is right		10  ... its latency
;  11  ... taken in front of the store, which has not been done
FAILREG	equ	$F100
DONEREG	equ	$F102
IPLREG	equ	$F110
IRQIN	equ	$F148
CLOCK	equ	$F2AC
RAISED	equ	$F2B8
WLO	equ	$F2D0
WHI	equ	$F2D4
WRD	equ	$F2D8
OPTS	equ	$F2E8
POKEA	equ	$F2F0
POKED	equ	$F2F4
POKEC	equ	$F2FC
UNIT	equ	$00DFF25E
SEEN	equ	$F25E			; the same word in this bench
CB	equ	$02000000
M	equ	$20000
D	equ	CB+M
LINES	equ	300
LIMIT	equ	567			; 5 us, as in t_cpushirq
nirq	equ	$3600
nown	equ	$3604
maxl	equ	$3608
seen	equ	$360C

need	macro				; condition, test
	b\1.s	.ok\@
	moveq	#\2,d7
	bra	fail
.ok\@:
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
	btst	#12,d0
	beq	pass
	btst	#16,d0			; (EXT_MAP: t_map)
	bne	out
	move.l	#$0200C020,d0
	movec	d0,dtt0
	move.l	#$0000C040,d0
	movec	d0,dtt1
	move.l	#$80008000,d0
	movec	d0,cacr
	cinva	bc
	clr.l	(maxl).l
	clr.l	(nown).l
	move.w	#1,(POKEC).l
	move.l	#$11110000,d5

	bsr	fill
	move.l	(M+64).l,d0
	cmp.l	(D+64).l,d0
	need	ne,1
	move.w	#1,(UNIT).l
	bsr	memok
	need	eq,2
	move.l	#D,(WLO).l
	move.l	#D+LINES*64,(WHI).l
	clr.l	(WRD).l
	lea	(D).l,a0
	move.w	#LINES*16-1,d1
.r:	tst.l	(a0)+
	dbra	d1,.r
	tst.l	(WRD).l
	need	eq,3

	move.w	#1,(UNIT).l		; (that took more than 4096 clocks)
	move.l	#$12345678,(D+128).l
	nop
	cmp.l	#$12345678,(M+128).l
	need	eq,4

	move.l	(D+260).l,d0
	move.l	#$A1A2A3A4,(POKED).l
	move.l	#D+260,(POKEA).l
.w:	move.w	(CLOCK).l,d0		; (a device read, as the unit's status would be)
	move.w	(CLOCK).l,d0
	move.l	(D+260).l,d0
	cmp.l	#$A1A2A3A4,d0
	need	eq,5
	move.l	#$B1B2B3B4,(POKED).l
	move.l	#D+260,(POKEA).l
	move.b	#$55,(D+264).l
	move.w	(CLOCK).l,d0
	move.b	#$66,(D+259).l
	nop
	cmp.l	#$B1B2B3B4,(M+260).l
	need	eq,6
	cmp.l	#$B1B2B3B4,(D+260).l
	need	eq,6
	cmp.b	#$55,(M+264).l
	need	eq,6
	cmp.b	#$66,(D+259).l
	need	eq,6

	move.w	#3000,d1
.i:	nop
	dbra	d1,.i
	move.l	#$87654321,(D+128).l
	nop
	cmp.l	#$12345678,(M+128).l
	need	eq,7
	move.w	#1,(UNIT).l
	cmp.l	#$87654321,(M+128).l
	need	eq,8

; interrupts
	lea	delays(pc),a2
nexti:	move.w	(a2)+,d3
	beq	pass
	move.w	#3000,d1		; copyback again
.j:	nop
	dbra	d1,.j
	add.l	#$01010000,d5
	bsr	fill
	clr.l	(nirq).l
	move.w	#0,(SEEN).l
	move.w	#$2000,sr
	move.w	d3,(IRQIN).l
	nop
unitst:	move.w	#1,(UNIT).l
	move.w	#$2700,sr
	cmp.l	#1,(nirq).l
	need	eq,9
	bsr	memok
	need	eq,9
	bra	nexti
pass:	move.l	(maxl).l,($F104).l
	cmp.l	#LIMIT,(maxl).l
	need	ls,10
	move.l	(OPTS).l,d0
	btst	#12,d0
	beq.s	out
	cmp.l	#5,(nown).l
	need	hs,11
out:	move.w	#$600D,(DONEREG).l
	bra.s	*
delays:	dc.w	200,777,3001,9973,20011,30103,41,0

fail:	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
unexp:	moveq	#99,d7
	bra.s	fail

fill:	lea	(D).l,a0
	move.l	d5,d0
	move.w	#LINES*16-1,d1
.f:	move.l	d0,(a0)+
	addq.l	#1,d0
	dbra	d1,.f
	rts
memok:	lea	(M).l,a0		; eq: memory has what fill stored
	move.l	d5,d0
	move.w	#LINES*16-1,d1
.f:	cmp.l	(a0)+,d0
	bne.s	.x
	addq.l	#1,d0
	dbra	d1,.f
	cmp.l	d0,d0
.x:	rts

	cnop	0,64
h_irq:	move.l	(CLOCK).l,d6
	move.w	#0,(IPLREG).l
	sub.l	(RAISED).l,d6
	addq.l	#1,(nirq).l
	cmp.l	#unitst,2(sp)
	bne.s	.e
	addq.l	#1,(nown).l
	tst.w	(SEEN).l		; the unit has not got it
	beq.s	.l
	moveq	#11,d7
	bra	fail
.l:	cmp.l	(maxl).l,d6
	bls.s	.e
	move.l	d6,(maxl).l
.e:	rte
