; SPDX-License-Identifier: GPL-2.0-or-later
; The youngest of several overlapping stores (doc/TRAPS.md V10, task T050).
;
; Two stores to the same bytes wait in the store buffer, and a load reads
; bytes that both of them write: it must get the younger one's, whatever
; entries of the ring the two sit in.  The first store is a long word at
; offset 0, the second a long word, word or byte at offset 0 to 3; the load
; reads each size at offset 0 to 3, 0 to 3 instructions behind the stores;
; 0 to 3 stores to another line go before them.  The data differs in bits
; both ways, so the OR of the two is wrong as well.
; Each load is checked against the same load after a NOP, when the buffer
; is empty.  Data is write-through (CACR on, no transparent translation).
; Failure: test = 1 + stores before * 4 + instructions between; $F104 logs
; what was read, what was wanted, offsets (store * 256 + load).

FAILREG	equ	$F100
DONEREG	equ	$F102
LOGREG	equ	$F104
BUF	equ	$9000

; stores before, instructions between, size of the second store, of the load
one	macro
	moveq	#0,d3
.s\@:	moveq	#0,d4
.l\@:	move.l	d7,(a0)
	move.l	d7,4(a0)
	moveq	#0,d1
	moveq	#0,d2
	nop
	rept	\1
	move.l	d7,(a1)
	endr
	move.l	d0,(a0)
	move.\3	d6,(a0,d3.l)
	rept	\2
	moveq	#0,d5
	endr
	move.\4	(a0,d4.l),d1
	nop
	move.\4	(a0,d4.l),d2
	cmp.l	d1,d2
	beq.s	.ok\@
	moveq	#1+\1*4+\2,d7
	bra	fail
.ok\@:	addq.l	#1,d4
	cmp.l	#4,d4
	bne.s	.l\@
	addq.l	#1,d3
	cmp.l	#4,d3
	bne.s	.s\@
	endm

gaps	macro
	one	\1,0,\2,\3
	one	\1,1,\2,\3
	one	\1,2,\2,\3
	one	\1,3,\2,\3
	endm

sizes	macro
	gaps	\1,l,l
	gaps	\1,l,w
	gaps	\1,l,b
	gaps	\1,w,l
	gaps	\1,w,w
	gaps	\1,w,b
	gaps	\1,b,l
	gaps	\1,b,w
	gaps	\1,b,b
	endm

	org	0
	dc.l	$8F00
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	lea	(BUF).l,a0
	lea	(BUF+$100).l,a1
	move.l	#$A5C3F00F,d0
	move.l	#$5AA53CC3,d6
	move.l	#$11223344,d7
	tst.l	(a0)			; both lines into the cache
	tst.l	(a1)
	sizes	0
	sizes	1
	sizes	2
	sizes	3
	move.w	#$600D,(DONEREG).l
	bra	*

fail:	move.w	d7,(FAILREG).l
	move.l	d1,(LOGREG).l
	move.l	d2,(LOGREG).l
	lsl.l	#8,d3
	add.l	d4,d3
	move.l	d3,(LOGREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*
unexp:	move.w	#99,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra	*
