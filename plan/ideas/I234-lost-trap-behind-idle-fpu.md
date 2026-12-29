# I234: an FPU operation behind an idle FPU can miss vector 55

Found by T082 (random seed 336 with `--bank 2`), but main has it too: 3425314, `X080=1 FINT_HW=1`, no BANK prefix, every memory timing tried.

An FSADD leaves a denormal single in FP5 (`3f81.0000010000000000`). The FMUL.B right behind has FP5 as its second operand and must take vector 55. If the FPU was idle before the FSADD (here a MOVE to SR
empties the pipe), the core commits the FMUL as one that cannot trap. Lock step: core no exception, model 55. Without lock step the core's check stops: `fpif: an operation that has left EX traps`. On the FPGA
nothing checks it: the trap is lost, what follows was not looked at. With a load of an FP register right in front of the FSADD the same pair is right.

Where to look, not proven: `rej` in `ap68080_units.sv` needs `jam` for an operand that is still being worked out, for `ns` (`fr_ns`) knows finished results only. `jam` is a flip-flop and is not set by `fsq` when the
request goes into the empty request register instead of the queue (`push`). A fix may lengthen the way into EX, so it needs a gate.

Test: as `tb/asm/t_fpu_lateden.s`, `tb/run_lock.sh t_fpu_lateden +wait=0`.

```
FAILREG	equ	$F100
DONEREG	equ	$F102
	org	0
	dc.l	$3400,start
	rept	254
	dc.l	exc
	endr
	org	$400
start:	move.l	#$80008000,d0
	movec	d0,cacr
	moveq	#5,d6
	moveq	#0,d5
loop:	fmove.l	#$B0,fpcr
	fmove.x	(small).l,fp5
	fmove.x	(small2).l,fp2
	lea	(byte+1).l,a3
	moveq	#19,d7
	move	#$2400,sr
	moveq	#6,d7
	fsadd.x	fp2,fp5
	fmul.b	-(a3),fp5
	fnop
	fmove.l	#0,fpcr
	fmove.l	#1,fp5
	dbf	d6,loop
	cmp.l	#6,d5
	bne.s	.bad
	move.w	#$600D,(DONEREG).l
.w:	bra.s	.w
.bad:	move.w	d5,(FAILREG).l
	bra.s	.w
exc:	addq.l	#1,d5
	add.l	#0,d0
	frestore (null).l
	rte
	cnop	0,4
null:	dc.l	0
small:	dc.l	$3c020000,$8ca3881f,$91ca5800
small2:	dc.l	$80000000,0,0
byte:	dc.b	3,3
```
