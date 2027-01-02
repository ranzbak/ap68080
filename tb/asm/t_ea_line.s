; SPDX-License-Identifier: GPL-2.0-or-later
; T015: operands that cross a 64-byte line and a 4 KB boundary, and long instructions that do.
;
; Every routine under T runs with a0 = base + offset for the offsets -8 to 4 and a1 at a boundary of its own (base + $840, -8 to 7
; from the checksum), twice in a row: base moves on after that, so the first run finds its lines outside the data cache and the
; second inside. The base is a 4 KB boundary at first; with the second stride it is mostly only a line's. Before that, once
; with the caches off. Registers, flags and the 32 bytes round both boundaries go into the checksum in d7, which was taken from the
; AP68040 (tb/ref040). A routine may change d0-d3, a0-a4 and the stack pointer (a2 holds its old value).
ram	equ	$10000			; $F000 bytes of data: the benches have registers at $F1xx of every 64 KB
code	equ	$40000			; copies of the long instructions
base2	equ	$840
sum1	equ	$2C89C6EB

	org	0
	dc.l	$3F00
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:	lea	ram,a0			; data
	move.l	#$12345678,d0
	move.w	#$F000/4-1,d1
f1:	move.l	d0,(a0)+
	rol.l	#5,d0
	addq.l	#7,d0
	dbf	d1,f1
	moveq	#0,d7
	bsr	copies
	clr.l	cache
again:	move.l	cache,d0
	movec	d0,cacr
	move.l	#$1000,stride
	bsr	all
	bsr	longs
	tst.l	cache
	bne.s	on
	move.l	#$80008000,cache
	bra.s	again
on:	move.l	#$1040,stride
	bsr	all
	move.l	d7,$F104
	moveq	#1,d0
	cmp.l	#sum1,d7
	bne.s	bad
	move.w	#$600D,$F102
stop:	bra.s	stop

unexp:	moveq	#99,d0
bad:	move.w	d0,$F100
fail:	move.w	#$BAD0,$F102
	bra.s	fail

cache:	dc.l	0
stride:	dc.l	0

all:	lea	ram+$1000,a6
	moveq	#-8,d6
p1:	lea	tab,a5
p2:	move.l	(a5)+,d5
	beq.s	p4
	bsr.s	set
	jsr	([(-4).w,a5])
	bsr	sum
	tst.l	cache
	beq.s	p3
	bsr.s	set
	jsr	([(-4).w,a5])
	bsr	sum
p3:	add.l	stride,a6
	cmp.l	#ram+$E000,a6
	blo.s	p2
	sub.l	#$D000,a6
	bra.s	p2
p4:	addq.l	#1,d6
	cmp.l	#5,d6
	bne.s	p1
	rts

set:	moveq	#15,d0
	and.l	d7,d0
	lea	(base2-8,a6,d0.l),a1
	lea	(a6,d6.l),a0
	move.l	d7,d0
	rol.l	#7,d0
	move.l	d0,d1
	eor.l	#$8091A2B3,d1
	move.l	d1,d2
	not.l	d2
	move.l	d2,d3
	swap	d3
	move.l	a0,a3
	move.l	a1,a4
	move.w	d7,ccr
	rts

sum:	move.w	ccr,d4
	eor.w	d4,d7
	rol.l	#3,d7
	add.l	d0,d7
	rol.l	#3,d7
	add.l	d1,d7
	rol.l	#3,d7
	add.l	d2,d7
	rol.l	#3,d7
	add.l	d3,d7
	rol.l	#3,d7
	add.l	a0,d7
	rol.l	#3,d7
	add.l	a1,d7
	rol.l	#3,d7
	add.l	a3,d7
	lea	-16(a6),a0
	moveq	#7,d4
s1:	rol.l	#5,d7
	add.l	(a0)+,d7
	dbf	d4,s1
	lea	base2-16(a6),a0
	moveq	#7,d4
s2:	rol.l	#5,d7
	add.l	(a0)+,d7
	dbf	d4,s2
	rts

N	set	0
T	macro				; the next routine
	rts
r\<N>:
N	set	N+1
	endm

LATER	macro				; a load of more than the store wrote, \1 instructions behind it
	T
	move.\0	d1,1(a0)
	rept	\1-1
	add.l	d2,d3
	endr
	move.l	(a0),d0
	endm

SIZED	macro
	T				; load
	move.\1	(a0),d0
	T
	add.\1	(a0)+,d0
	addx.\1	d1,d0
	T
	cmp.\1	-(a0),d0
	T
	tst.\1	3(a0)
	T				; two loads, the second waits for the first's fill
	move.\1	(a0),d0
	move.\1	(a1),d1
	add.\1	d0,d1
	T				; store, and its loads: the same bytes, some of them, with others
	move.\1	d1,(a0)
	move.\1	(a0),d0
	T
	move.\1	d1,(a0)
	move.l	-2(a0),d0
	move.w	1(a0),d2
	move.b	(a0),d3
	T
	move.\1	d1,(a0)+
	move.\1	d2,(a0)+
	move.\1	d3,(a0)+
	move.l	-5(a0),d0
	LATER.\1	1
	LATER.\1	2
	LATER.\1	3
	LATER.\1	4
	LATER.\1	5
	T				; stores that lie over each other
	move.l	d1,(a0)
	move.\1	d2,1(a0)
	move.\1	d3,-1(a0)
	move.l	(a0),d0
	T
	move.\1	d1,-(a0)
	move.\1	d2,-(a1)
	move.\1	(a0)+,d0
	move.\1	(a1)+,d3
	T
	clr.\1	(a0)
	T				; read, change, write
	add.\1	d1,(a0)
	T
	add.\1	d1,(a0)
	sub.\1	d2,(a0)
	move.\1	(a0),d0
	T
	addq.\1	#3,(a0)+
	T
	not.\1	-(a0)
	T
	negx.\1	(2,a0,d6.l)
	T
	andi.\1	#$5A,(a0)
	T				; memory to memory
	move.\1	(a0),(a1)
	T
	move.\1	(a1)+,(a0)+
	move.\1	(a1)+,(a0)+
	T
	move.\1	-(a0),-(a1)
	move.\1	-(a0),-(a1)
	T
	move.\1	(a0),2(a0)
	move.\1	2(a0),(a0)
	T
	move.\1	d1,(a0)
	move.\1	(a0),(a1)
	move.\1	(a1),d0
	T
	cmpm.\1	(a0)+,(a1)+
	T
	cmpm.\1	(a0)+,(a0)+
	T
	addx.\1	-(a0),-(a1)
	subx.\1	-(a1),-(a0)
	T				; the stack
	move.l	sp,a2
	move.l	a0,sp
	move.\1	d1,-(sp)
	move.\1	d2,-(sp)
	move.\1	(sp)+,d0
	move.\1	(sp)+,(a1)
	move.l	a2,sp
	endm

	SIZED	b
	SIZED	w
	SIZED	l
	T
	movea.w	(a0),a3
	T
	adda.w	(a0),a3
	cmpa.l	(a0),a3
	T
	move.l	(a0),a3			; an address from a crossing load
	move.l	a1,(a0)
	move.l	(a0),a3
	move.l	(a3),d0
	T
	bset	d1,(a0)
	bclr	#3,3(a0)
	bchg	d2,-1(a0)
	T
	asl.w	(a0)
	roxr.w	1(a0)
	T
	move.w	ccr,(a0)
	move.w	(a0),ccr
	T
	st	(a0)
	sne	3(a0)
	T				; pointers in memory
	move.l	a1,(a0)
	move.w	([a0]),d0
	T
	move.l	a1,(a0)
	add.l	d1,([a0],2)
	T
	move.l	a1,(a0)
	lea	([a0],d6.l,4),a3
	T
	move.l	a1,(a0)
	move.l	([a0]),([a0],1)
	T
	move.l	a0,(a0)
	move.l	([a0]),([a0])
	T				; the pointer for a jump, the stack for its return address
	move.l	#j1,(a0)
	jsr	([a0])
	add.l	#$1234,d0
	T
	move.l	#j2,(a0)
	jmp	([a0])
j1:	addq.l	#3,d0
	rts
j2:	addq.l	#5,d0
	T
	move.l	sp,a2
	move.l	a0,sp
	bsr.s	j1
	jsr	j1
	pea	(a1)
	pea	2(sp)
	move.l	(sp)+,a3
	move.l	(sp)+,d1
	move.l	a2,sp
	T
	move.l	sp,a2
	lea	4(a0),sp
	move.l	#j3,-(sp)
	rts
j3:	move.l	a2,sp
	rts

K	set	0
ENT	macro
	dc.l	r\<K>
K	set	K+1
	endm
	even
tab:	rept	N
	ENT
	endr
	dc.l	0

; ---------------------------------------------------------------- long instructions
; Copy i starts i words before a boundary (of 4 KB, and of a line $840 behind it), so every word of the routine is once
; the first behind it.  Copied with the caches off, never changed again.
COPIES	equ	(lend-lcode)/2
copies:	lea	code,a1
	moveq	#0,d0
c1:	add.l	#$1000,a1
	addq.l	#1,d0
	move.l	d0,d1
	add.l	d1,d1
	move.l	a1,a2
	sub.l	d1,a2
	bsr.s	copy
	lea	base2(a1),a2
	sub.l	d1,a2
	bsr.s	copy
	cmp.w	#COPIES,d0
	bne.s	c1
	nop
	rts
copy:	lea	lcode,a0
	moveq	#COPIES-1,d2
c2:	move.w	(a0)+,(a2)+
	dbf	d2,c2
	rts

longs:	lea	code,a5
	moveq	#0,d5
l1:	add.l	#$1000,a5
	addq.l	#1,d5
	move.l	a5,a6
	bsr.s	l2
	lea	base2(a5),a6
	bsr.s	l2
	lea	base2(a5),a6		; again, from the instruction cache
	bsr.s	l2
	cmp.w	#COPIES,d5
	bne.s	l1
	rts
l2:	move.l	d5,d6
	neg.l	d6
	lea	(a6,d6.l*2),a2		; the copy
	lea	ram+$2000,a6
	moveq	#2,d6
	bsr	set
	move.l	a0,ram+$5000
	move.l	a1,ram+$5004
	move.l	#$12345678,a4
	jsr	(a2)
	bra	sum

lcode:	move.l	([ram+$5000-$12345678.l,a4],$1000.l),([ram+$5004-$12345678.l,a4],$1002.l)	; 11 words
	addi.l	#$89ABCDEF,([ram+$5000-$12345678.l,a4],$1004.l)
	beq.s	lx
	move.w	#$1234,$12(a0)
	bra.w	lx
	nop
lx:	move.l	#$01234567,$12340.l
	rts
lend:
