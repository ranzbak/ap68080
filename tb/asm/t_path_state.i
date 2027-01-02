; SPDX-License-Identifier: GPL-2.0-or-later
; What the cache holds of two lines, a1 and a2 = a1 + 64, in front of an access to both, which jmp (a5) makes; only the flags N, Z, V, C and a3 (from TAG(a1)) change.
; 0 none of them; 1 the first; 2 the second; 3 both; 4 both, in other ways; 5 to 7, 10 one is still coming in; 8 none, the sets full; 9 both, the sets full
s1:	tst.l	(a1)
	bra.s	s0
s2:	tst.l	(a2)
	bra.s	s0
s4:	tst.l	(a3)
	tst.l	64+TAG(a3)
s3:	tst.l	(a1)
	tst.l	(a2)
	bra.s	s0
s8:	bsr.s	full
	bra.s	s0
s9:	tst.l	(a1)
	tst.l	(a2)
	tst.l	(a3)
	tst.l	TAG(a3)
s0:	nop
	jmp	(a5)
s5:	tst.l	(a1)
	nop
	tst.b	63(a2)
	jmp	(a5)
s6:	tst.l	(a2)
	nop
	tst.b	63(a1)
	jmp	(a5)
s7:	nop
	tst.b	(a1)
	jmp	(a5)
s10:	nop
	tst.b	(a1)
	tst.b	(a2)
	jmp	(a5)
full:	rept	4
	tst.l	(a3)
	tst.l	64(a3)
	lea	TAG(a3),a3
	endr
	rts
states:	dc.w	s0-states,s1-states,s2-states,s3-states,s4-states,s5-states,s6-states,s7-states,s8-states,s9-states,s10-states
