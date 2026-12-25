; AP68080 (T072): t_fpu_dep.s with FSIN, FCOS, FSINCOS and FTAN as the producers: every reader, 0 to 8 instructions behind, and chains.
; Without them in the core each one traps, and the test is of that.
FTRANS	equ	1
	include	"t_fpu_dep.s"
