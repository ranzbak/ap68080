; SPDX-License-Identifier: GPL-2.0-or-later
; AP68080: one word of a routine that empties the caches under itself is patched shortly before: the word behind CPUSHA BC was ILLEGAL
; in memory and becomes NOP.  WHDLoad on the board (Frontier): illegal instruction there.
; Test number: 1000 * mode + 100 * kind + place / 2; 9999: another exception, its frame's vector offset in d6, its PC in a6
FAILREG	equ	$F100
DONEREG	equ	$F102
BUF	equ	$02020000
	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	unexp
	endr
	org	$400
start:	lea	(modes).l,a4
	clr.w	d6
mode:	movem.l	(a4)+,d0/d1/d2
	tst.l	d0
	beq	done
	dc.w	$F4F8
	movec	d0,dtt0
	movec	d1,itt0
	movec	d2,cacr
	moveq	#0,d7				; kind
modki:	moveq	#0,d4				; place
modpl:	lea	(BUF).l,a0
	move.l	d4,d0
	add.l	d0,a0
	lsl.l	#7,d0
	add.l	d0,a0
	move.w	d7,d0
	mulu	#$2400,d0
	add.l	d0,a0
	move.l	a0,a5				; the routine
	lea	(code).l,a1
	move.l	a0,a2
	moveq	#(codeend-code)/2-1,d0
copy:	move.w	(a1)+,(a2)+
	dbra	d0,copy
	move.w	#$4AFC,(patch-code,a5)
	dc.w	$F4F8				; the old code is in memory
	move.w	d6,d5
	move.w	d7,d0
	mulu	#100,d0
	add.w	d0,d5
	move.w	d4,d0
	lsr.w	#1,d0
	add.w	d0,d5				; the test's number
	move.w	#$4E71,d3
	move.l	#$80008000,d2
	moveq	#0,d1
	lea	(ktab).l,a3
	move.l	(a3,d7.w*4),a3
	jmp	(a3)
ktab:	dc.l	k0,k1,k2,k3,k4,k5
k0:	move.w	d3,(patch-code,a5)		; and at once
	jsr	(a5)
	bra	back
k1:	jsr	(codeend-code-2,a5)		; the routine's line is in the instruction cache (its RTS)
	move.w	d3,(patch-code,a5)
	jsr	(a5)
	bra	back
k2:	move.w	(a5),d0				; the line is in the data cache
	move.w	d3,(patch-code,a5)
	dcb.w	20,$4E71
	jsr	(a5)
	bra	back
k3:	move.b	#$4E,(patch-code,a5)		; bytes
	move.b	#$71,(patch-code+1,a5)
	jsr	(a5)
	bra	back
k4:	jsr	(codeend-code-2,a5)
	move.w	d3,(patch-code,a5)
	move.l	(a5),d0
	dc.w	$F478				; cpusha dc: only the data cache
	jsr	(a5)
	bra	back
k5:	move.w	d3,(patch-code,a5)
	move.l	#$00008000,d0			; the data cache is switched off with the patch in it
	movec	d0,cacr
	jsr	(a5)
	move.l	#$80008000,d0
	movec	d0,cacr
back:	cmp.l	#$1234,d1
	bne	bad
	addq.l	#2,d4
	cmp.w	#64,d4
	bcs	modpl
	addq.w	#1,d7
	cmp.w	#6,d7
	bcs	modki
	add.w	#1000,d6
	bra	mode
code:	nop
	nop
	dc.w	$F4F8
patch:	nop
	movec	d2,cacr
	nop
	dc.w	$F4D8
	nop
	movec	cacr,d2
	move.l	#$1234,d1
	rts
codeend:
modes:	dc.l	$0200C020,$0200C020,$80008000
	dc.l	$0200C020,$0200C000,$80008000
	dc.l	$02008000,$0200C000,$80008000
	dc.l	$0200C020,$0200C040,$80008000
	dc.l	$0200C020,$0200C020,$80000000
	dc.l	0,0,0
done:	move.w	#$600D,(DONEREG).l
	bra.s	*
bad:	move.w	d5,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
unexp:	move.w	6(sp),d0
	cmp.w	#$10,d0
	beq.s	bad
	move.w	d0,d6
	move.l	2(sp),a6
	move.w	#9999,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*
