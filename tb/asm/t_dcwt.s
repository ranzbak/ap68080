; AP68040-60: dc_wt (the side-band write-through window, DC_WT_PAGE): with
; the bench's +dcwt the window is $00000000-$00FFFFFF, all of its memory,
; and copyback pages there must be cached write-through (MC68040UM 4.3:
; the write-through rules, by the bus transfers the bench counts in its
; window $F2D0-$F2DC, as t_cmodes does).  Run with +dcwt; t_cmodes with
; +dcwt must fail (its copyback cases see the writes).
; assembled with vasmm68k_mot -Fbin -m68040
;
; User data goes through MOVES (SFC = DFC = 1) under DTT0 = copyback;
; supervisor data (the bench registers, the memory checks) is
; noncachable (DTT1).
;   1    a read miss fills the line (4 reads); a write hit updates the line
;        and writes through (1 write)
;   2    a write miss writes through without allocating (1 write; the
;        next read of that line misses: 4 reads)
;   3    CINVL of a line written loses nothing: memory has the store

FAILREG	equ	$F100
DONEREG	equ	$F102
WLO	equ	$F2D0
WHI	equ	$F2D4
WRD	equ	$F2D8
WWR	equ	$F2DC
L0	equ	$9000
L1	equ	$A000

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

; counters: reads \1, writes \2, else test \3
cnt	macro
	move.l	(WRD).l,d1
	chkl	d1,\1,\3
	move.l	(WWR).l,d1
	chkl	d1,\2,\3
	clr.l	(WRD).l
	clr.l	(WWR).l
	endm

; memory (supervisor, noncachable) at \1 must hold \2, else test \3
mem	macro
	clr.l	(WHI).l			; the window empty (start above its end)
	move.l	(\1).l,d1
	chkl	d1,\2,\3
	move.l	#L1+16,(WHI).l
	endm

	org	0
	dc.l	$3400
	dc.l	start
	rept	254
	dc.l	unexp
	endr

	org	$400
start:
	move.l	#$0000A040,d0		; DTT1: supervisor data noncachable
	movec	d0,dtt1
	moveq	#1,d0
	movec	d0,sfc
	movec	d0,dfc
	move.l	#$10101010,(L0).l
	move.l	#$11111111,(L1).l
	move.l	#$80008000,d0
	movec	d0,cacr
	move.l	#L0,(WLO).l
	move.l	#L1+16,(WHI).l
	clr.l	(WRD).l
	clr.l	(WWR).l

	cinva	dc
	move.l	#$00008020,d0		; DTT0: user data, copyback
	movec	d0,dtt0
	moves.l	(L0).l,d2		; 1: miss, fill
	chkl	d2,$10101010,1
	cnt	4,0,1
	move.l	#$20202020,d2		; write hit: through
	moves.l	d2,(L0).l
	cnt	0,1,1
	moves.l	(L0).l,d3
	chkl	d3,$20202020,1
	cnt	0,0,1
	mem	L0,$20202020,1
	move.l	#$21212121,d2		; 2: write miss, no allocate
	moves.l	d2,(L1+4).l
	cnt	0,1,2
	mem	L1+4,$21212121,2
	moves.l	(L1).l,d3
	chkl	d3,$11111111,2
	cnt	4,0,2
	move.l	#$22222222,d2		; 3: a write hit, then CINVL
	moves.l	d2,(L1).l
	cnt	0,1,3
	lea	(L1).l,a0
	cinvl	dc,(a0)
	nop
	cnt	0,0,3
	moves.l	(L1).l,d3
	chkl	d3,$22222222,3
	cnt	4,0,3

	clr.l	(WLO).l
	clr.l	(WHI).l
	move.w	#$600D,(DONEREG).l
	bra.s	*

fail_all:
	clr.l	(WLO).l
	clr.l	(WHI).l
	move.w	d7,(FAILREG).l
	move.w	#$BAD0,(DONEREG).l
	bra.s	*

unexp:
	failt	99
