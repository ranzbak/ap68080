; AP68040: the store buffer (STORE_BUF) under sim/ddr3_cpu's counter loop
; (ddr3_cpu_test.asm phase 5): store the next counter, read back the
; previous location and the one just written, at successive long words.
; assembled with vasmm68k_mot -Fbin -m68040
;
; Translation off, no DTT match above $00xxxxxx: $01xxxxxx (the bench's
; mirror of its first 64 KB) is cachable write-through, buffered with
; SB_LO $01.  DTT0 makes $00xxxxxx noncachable (the registers, the alias).
;   1  the loop's read-backs (just written, previous)
;   2  memory, through the noncachable alias, after the loop

FAILREG	equ	$F100
DONEREG	equ	$F102
CNT	equ	$01002000	; buffered (cachable write-through)
CNTA	equ	$00002000	; its alias, noncachable
CBASE	equ	$5EED0000
CNTN	equ	64

failt	macro
	move.w	#\1,d7
	bra	fail_all
	endm

	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:
	move.l	#$0000C040,d0	; DTT0: $00xxxxxx noncachable, serialized
	movec	d0,dtt0
	moveq	#0,d0
	movec	d0,dtt1
	movec	d0,tc
	move.l	#$80008000,d0	; both caches on
	movec	d0,cacr
	cinva	bc
	lea	(CNTA).l,a0
	move.w	#CNTN-1,d1
.clr:	clr.l	(a0)+
	dbf	d1,.clr

;---------------------------------------------------------------- 1
	movea.l	#CNT,a0
	move.l	#CBASE+1,d0
	move.l	d0,(a0)
	move.w	#CNTN-2,d6
cn_loop:
	movea.l	a0,a1
	move.l	d0,d5
	lea	4(a0),a0
	addq.l	#1,d0
	move.l	d0,(a0)		; store the new counter
	move.l	(a1),d3		; read the previous one back
	move.l	d5,d4
	move.l	a1,d2
	cmp.l	d4,d3
	bne	f_cnt
	move.l	(a0),d3		; read back the one just written
	move.l	d0,d4
	move.l	a0,d2
	cmp.l	d4,d3
	bne	f_cnt2
	dbra	d6,cn_loop

;---------------------------------------------------------------- 2
	lea	(CNTA).l,a0
	move.l	#CBASE+1,d0
	move.w	#CNTN-1,d6
.chk:	cmp.l	(a0)+,d0
	bne	f_mem
	addq.l	#1,d0
	dbra	d6,.chk

	move.w	#$600D,(DONEREG).l
	bra.s	*

f_cnt:	failt	1
f_cnt2:	failt	2
f_mem:	failt	3

fail_all:
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

unexp:
	failt	99
