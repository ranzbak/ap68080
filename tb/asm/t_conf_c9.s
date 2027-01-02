; SPDX-License-Identifier: GPL-2.0-or-later
; doc/ISA.md C9: SR bit 11, the Apollo bit.  68040: it does not exist, ORI and ANDI to SR are privileged.  68080: a user program sets
; and clears it, exactly with ORI #$0800,SR and ANDI #$F7FF,SR, and it reads back as written.
	include	"asm/conf.i"
start:
	; user mode: SR, instruction, as a 68040, as a 68080
	run	$0015,<ori.w #$0800,sr>,$20,0,$15,RAN,6,$815
	run	$0815,<ori.w #$0800,sr>,$20,0,$15,RAN,6,$815
	run	$081F,<andi.w #$F7FF,sr>,$20,0,$1F,RAN,6,$1F
	run	$000A,<andi.w #$F7FF,sr>,$20,0,$A,RAN,6,$A
	run	$8000,<ori.w #$0800,sr>,$20,0,$8000,$2024,4,$8800
	; every other value, EORI and MOVE to SR stay privileged
	run	$0015,<ori.w #$0801,sr>,$20,0,$15,$20,0,$15
	run	$0015,<ori.w #0,sr>,$20,0,$15,$20,0,$15
	run	$0015,<ori.w #$0C00,sr>,$20,0,$15,$20,0,$15
	run	$0015,<ori.w #$2800,sr>,$20,0,$15,$20,0,$15
	run	$0815,<andi.w #$FFFF,sr>,$20,0,$15,$20,0,$815
	run	$0815,<andi.w #$F7FE,sr>,$20,0,$15,$20,0,$815
	run	$0815,<andi.w #$F000,sr>,$20,0,$15,$20,0,$815
	run	$0015,<eori.w #$0800,sr>,$20,0,$15,$20,0,$15
	move.w	#$0800,d0
	run	$0015,<move.w d0,sr>,$20,0,$15,$20,0,$15
	run	$0815,<rte>,$20,0,$15,$20,0,$815
	; it does nothing to the flags' instructions, and they nothing to it
	run	$0800,<ori.b #$1F,ccr>,RAN,6,$1F,RAN,6,$81F
	run	$081F,<andi.b #0,ccr>,RAN,6,$0,RAN,6,$800
	run	$0800,<move.w #$FFFF,ccr>,RAN,6,$1F,RAN,6,$81F
	moveq	#0,d0
	run	$081F,<move.w ccr,d0>,RAN,4,$1F,RAN,4,$81F
	want	regs,$1F,$1F
	; supervisor mode writes and reads it
	move.w	#$2F15,d0
	run	$2700,<move.w d0,sr>,RAN,4,$2715,RAN,4,$2F15
	run	$2700,<ori.w #$0800,sr>,RAN,6,$2700,RAN,6,$2F00
	run	$2F00,<eori.w #$0801,sr>,RAN,6,$2701,RAN,6,$2701
	run	$2F00,<andi.w #$FFFF,sr>,RAN,6,$2700,RAN,6,$2F00
	moveq	#0,d0
	run	$2F0A,<move.w sr,d0>,RAN,4,$270A,RAN,4,$2F0A
	want	regs,$270A,$2F0A
	; an exception keeps it for its handler, as every bit but T1, T0 and S
	run	$0800,<illegal>,$10,0,0,$10,0,$800
	bra	pass
