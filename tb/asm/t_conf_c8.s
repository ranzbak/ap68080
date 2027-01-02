; SPDX-License-Identifier: GPL-2.0-or-later
; doc/ISA.md C8: MOVE SR,<ea> in user mode.  68040: privilege violation, nothing written, no address register changed.  68080: it runs.
	include	"asm/conf.i"
setup	macro
	move.l	#$12345678,d0
	move.l	d0,(BUF).l
	move.l	d0,(BUF+4).l
	lea	(BUF+4).l,a1
	endm
start:
	; user mode: SR, instruction, as a 68040, as a 68080
	setup
	run	$0015,<move.w sr,d0>,$20,0,$15,RAN,4,$15
	want	regs,$12345678,$12340015
	setup
	run	$001F,<move.w sr,(a1)>,$20,0,$1F,RAN,4,$1F
	want	BUF+4,$12345678,$001F5678
	setup
	run	$0000,<move.w sr,(a1)+>,$20,0,0,RAN,4,0
	want	BUF+4,$12345678,$00005678
	want	regs+9*4,BUF+4,BUF+6
	setup
	run	$000A,<move.w sr,-(a1)>,$20,0,$A,RAN,4,$A
	want	BUF,$12345678,$1234000A
	want	regs+9*4,BUF+4,BUF+2
	setup
	run	$0011,<move.w sr,2(a1)>,$20,0,$11,RAN,6,$11
	want	BUF+4,$12345678,$12340011
	setup
	run	$0004,<move.w sr,(BUF).l>,$20,0,$4,RAN,8,$4
	want	BUF,$12345678,$00045678
	setup
	run	$0008,<move.w sr,-(sp)>,$20,0,$8,RAN,4,$8
	want	rusp,USTK,USTK-2
	; traced in user mode: the violation is not traced, the 68080's instruction is
	setup
	run	$8003,<move.w sr,d0>,$20,0,$8003,$2024,2,$8003
	want	regs,$12345678,$12348003
	; the same on both: supervisor mode, MOVE from CCR, and what is no destination
	setup
	run	$2715,<move.w sr,d0>,RAN,4,$2715,RAN,4,$2715
	want	regs,$12342715,$12342715
	setup
	run	$0015,<move.w ccr,d0>,RAN,4,$15,RAN,4,$15
	want	regs,$12340015,$12340015
	setup
	run	$0015,<dc.w $40C9>,$10,0,$15,$10,0,$15		; An
	run	$0015,<dc.w $40FA>,$10,0,$15,$10,0,$15		; (d16,PC)
	run	$0015,<dc.w $40FC>,$10,0,$15,$10,0,$15		; #
	run	$0015,<move.w d0,sr>,$20,0,$15,$20,0,$15
	run	$0015,<move.l usp,a1>,$20,0,$15,$20,0,$15
	bra	pass
