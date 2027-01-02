; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: code that empties the caches under itself, as WHDLoad's resload does (nop; cpusha bc; nop; movec d2,cacr; nop; cinva bc; nop;
; movec cacr,d2), copied to every place of a line, beside dirty lines, with every cache mode before and behind it.  Found on the board (Frontier).
; Test number: 1000 * pass + place in the line (0 to 62); 9999: an unexpected exception, its vector offset in d6, its PC in a6
FAILREG	equ	$F100
DONEREG	equ	$F102
BUF	equ	$02020000
	org	0
	dc.l	$3400
	dc.l	start
	rept	22
	dc.l	unexp
	endr
	rept	8
	dc.l	irq
	endr
	rept	224
	dc.l	unexp
	endr
	org	$400
irq:	move.l	d0,-(sp)			; +irq=rand: answer the level (tb_ap68080.sv, $F172)
	move.w	sr,d0
	lsr.w	#8,d0
	and.w	#7,d0
	move.w	d0,($F172).l
	move.l	(sp)+,d0
	rte
start:	lea	(modes).l,a4
	move.w	#8,($F172).l			; random interrupts, with +irq=rand
	move.w	#$2000,sr
	clr.w	d6
pass:	movem.l	(a4)+,d0/d1/d2/d3		; DTT0, ITT0, CACR before, CACR in the routine
	tst.l	d0
	beq	done
	dc.w	$F4F8
	movec	d0,dtt0
	movec	d1,itt0
	movec	d2,cacr
	moveq	#0,d4				; place
.place:	move.l	d3,d5
	moveq	#3,d7				; variants: 0 code just copied, 1 again (it is in the caches), 2 a word in front of it dirty, 3 behind it
.var:	lea	(BUF).l,a0
	move.l	d4,d0
	add.l	d0,a0
	lsl.l	#7,d0				; another set for every place
	add.l	d0,a0
	cmp.w	#3,d7
	bne.s	.nocopy
	lea	(code).l,a1
	move.l	a0,a2
	moveq	#(codeend-code)/2-1,d0
.copy:	move.w	(a1)+,(a2)+
	dbra	d0,.copy
.nocopy:
	lea	(BUF+$8000).l,a2		; dirty lines elsewhere
	moveq	#15,d0
.dirt:	move.l	d0,(a2)
	lea	68(a2),a2
	dbra	d0,.dirt
	cmp.w	#1,d7
	bne.s	.v2
	move.w	d7,-2(a0)
.v2:	tst.w	d7
	bne.s	.v3
	move.w	#$4E71,codeend-code(a0)
.v3:	move.l	d5,d2
	moveq	#0,d1
	jsr	(a0)
	cmp.l	#$1234,d1
	bne	bad
	dbra	d7,.var
	addq.l	#2,d4
	cmp.w	#64,d4
	bcs	.place
	add.w	#1000,d6
	bra	pass
code:	movec	cacr,d3
	nop
	dc.w	$F4F8
	nop
	movec	d2,cacr
	nop
	dc.w	$F4D8
	nop
	movec	cacr,d2
	movec	d3,cacr
	move.l	#$1234,d1
	rts
codeend:
; DTT0 write-through $02008000, copyback $0200C020, not cached $0200C040 for $02xxxxxx (ITT0 the same)
modes:	dc.l	$0200C020,$0200C020,$80008000,$80008000
	dc.l	$0200C020,$0200C000,$80008000,$80008000
	dc.l	$0200C020,$0200C020,$80008000,$00000000
	dc.l	$0200C020,$0200C020,$80008000,$00008000
	dc.l	$0200C020,$0200C020,$80008000,$80000000
	dc.l	$0200C020,$0200C040,$80008000,$80008000
	dc.l	$0200C020,$0200C040,$80008000,$00000000
	dc.l	$0200C020,$0200C020,$80000000,$80008000
	dc.l	$0200C020,$0200C020,$80000000,$00000000
	dc.l	$0200C000,$0200C000,$80008000,$80008000
	dc.l	$0200C000,$0200C000,$80008000,$00000000
	dc.l	$0200C040,$0200C020,$80008000,$80008000
	dc.l	$0200C040,$0200C040,$00000000,$00000000
	dc.l	$0200C020,$0200C020,$00008000,$80008000
	dc.l	0,0,0,0
done:	move.w	#$2700,sr
	move.w	#$600D,(DONEREG).l
	bra.s	*
bad:	add.w	d4,d6
	addq.w	#1,d6
	move.w	d6,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
unexp:	move.w	6(sp),d6
	move.l	2(sp),a6
	move.w	#9999,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
