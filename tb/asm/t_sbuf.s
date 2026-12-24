; AP68040: the store buffer (STORE_BUF, ap68040_dmu.sv) -- order and
; visibility of buffered stores
; assembled with vasmm68k_mot -Fbin -m68040
;
; The bench mirrors its first 64 KB of memory at $01000000 (MIRROR01).
; Translation is off; DTT0 makes $00xxxxxx noncachable serialized, so the
; mirror at $01xxxxxx is cachable write-through (no TTR match) and, with
; the bench's SB_LO $01, the only memory the store buffer takes.  A read
; or write at $00xxxxxx is a bus transfer of its own, never buffered.
; The watch window ($F2D0-$F2DC) counts the bus writes to WIN..WIN+$100;
; a write to $F298 copies that count into $F29C as the write reaches the
; bus (tb_ap68040.sv).
;
;   1  four buffered long stores, then a noncachable write: the four are
;      on the bus before it
;   2  a buffered store, then a load of the same address (not cached):
;      the load sees it
;   3  a buffered store, then a noncachable load of its alias
;   4  a load allocates the line, a store hits it (written into the line
;      and buffered), the load hits the new data, the alias has it too
;   5  byte and word stores at every lane, read back through the alias
;   6  buffered stores, then MOVE16 of their line: the copy has them
;   7  a buffered byte store, then TAS of it
;   8  a misaligned long store (the engine's own bus writes) between
;      buffered stores: all in order, all written
;   9  64 buffered long stores in a loop, then a count of the bus writes
;  Run with STORE_BUF 0 too: every case holds without the buffer.

FAILREG	equ	$F100
DONEREG	equ	$F102
STAMP	equ	$F108
WSTART	equ	$F2D0
WEND	equ	$F2D4
WCOUNT	equ	$F2DC
PROBE	equ	$F298
PCOUNT	equ	$F29C
WIN	equ	$01007000	; buffered (cachable write-through)
WINA	equ	$00007000	; its alias, noncachable

failt	macro
	move.w	#\1,d7
	bra	fail_all
	endm

chkl	macro
	cmp.l	#\2,\1
	beq.s	.ok\@
	failt	\3
.ok\@:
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
	; clear the test area through the alias
	lea	(WINA).l,a0
	move.w	#$400/4-1,d1
.clr:	clr.l	(a0)+
	dbf	d1,.clr
	move.l	#WIN,(WSTART).l
	move.l	#WIN+$100,(WEND).l
	clr.l	(WCOUNT).l

;---------------------------------------------------------------- 1
	lea	(WIN).l,a0
	move.l	#1,(a0)
	move.l	#2,4(a0)
	move.l	#3,8(a0)
	move.l	#4,12(a0)
	move.l	d0,(PROBE).l
	move.l	(PCOUNT).l,d1
	chkl	d1,4,1

;---------------------------------------------------------------- 2
	move.l	#$11111111,$10(a0)
	move.l	$10(a0),d1
	chkl	d1,$11111111,2

;---------------------------------------------------------------- 3
	move.l	#$22222222,$20(a0)
	move.l	(WINA+$20).l,d1
	chkl	d1,$22222222,3

;---------------------------------------------------------------- 4
	move.l	$30(a0),d1		; allocates the line (0)
	chkl	d1,0,40
	move.l	#$33333333,$30(a0)	; hits it
	move.l	$30(a0),d1
	chkl	d1,$33333333,41
	move.l	(WINA+$30).l,d1
	chkl	d1,$33333333,42
	move.l	$34(a0),d1		; the rest of the line unchanged
	chkl	d1,0,43

;---------------------------------------------------------------- 5
	move.b	#$A1,$40(a0)
	move.b	#$A2,$41(a0)
	move.w	#$B3B4,$42(a0)
	move.w	#$C1C2,$44(a0)
	move.b	#$C3,$46(a0)
	move.b	#$C4,$47(a0)
	move.l	(WINA+$40).l,d1
	chkl	d1,$A1A2B3B4,5
	move.l	(WINA+$44).l,d1
	chkl	d1,$C1C2C3C4,50

;---------------------------------------------------------------- 6
	move.l	#$61616161,$50(a0)
	move.l	#$62626262,$54(a0)
	move.l	#$63636363,$58(a0)
	move.l	#$64646464,$5C(a0)
	lea	$50(a0),a1
	lea	$60(a0),a2
	move16	(a1)+,(a2)+
	move.l	(WINA+$60).l,d1
	chkl	d1,$61616161,6
	move.l	(WINA+$6C).l,d1
	chkl	d1,$64646464,60

;---------------------------------------------------------------- 7
	move.b	#$05,$70(a0)
	tas	$70(a0)
	beq.s	.f7
	bmi.s	.f7
	move.b	(WINA+$70).l,d1
	cmp.b	#$85,d1
	beq.s	.t8
.f7:	failt	7

;---------------------------------------------------------------- 8
.t8:	move.l	#$81818181,$80(a0)
	move.l	#$12345678,$85(a0)	; misaligned: the engine writes it
	move.l	#$83838383,$8C(a0)
	move.l	(WINA+$80).l,d1
	chkl	d1,$81818181,8
	move.l	(WINA+$84).l,d1
	chkl	d1,$00123456,80
	move.l	(WINA+$88).l,d1
	chkl	d1,$78000000,81
	move.l	(WINA+$8C).l,d1
	chkl	d1,$83838383,82

;---------------------------------------------------------------- 9
	clr.l	(WCOUNT).l
	move.l	#WIN+$100,(WSTART).l
	move.l	#WIN+$200,(WEND).l
	lea	(WIN+$100).l,a0
	moveq	#15,d1
	move.l	#$5A5A5A5A,d0
	move.w	d0,(STAMP).l
.l9:	move.l	d0,(a0)+
	move.l	d0,(a0)+
	move.l	d0,(a0)+
	move.l	d0,(a0)+
	dbf	d1,.l9
	move.w	d0,(STAMP).l		; (the cycles of the loop)
	move.l	d0,(PROBE).l
	move.l	(PCOUNT).l,d1
	chkl	d1,64,9
	move.l	(WINA+$1FC).l,d1
	chkl	d1,$5A5A5A5A,90

;---------------------------------------------------------------- done
	move.w	#$600D,(DONEREG).l
	bra.s	*

fail_all:
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

unexp:
	failt	99
