; ammxtest - tests the AMMX instructions (and MACL, DBcc.L) of the CPU it
; runs on, one data file per instruction, the way WinUAE's cputest does:
;
;   ammxtest all            everything the 68080's manual defines
;   ammxtest subset         what holds for the FPGA core only: the 68080's
;                           instructions it must refuse, results the manual
;                           leaves open.  A real 68080 fails these.
;   ammxtest PADDB C2P ...  these instructions (or lists: a file of names in
;                           PROGDIR:data, no suffix)
;
; An instruction stops at its first failure and prints the registers before,
; what was expected and what came out.  Return code 0: all passed, 10: a
; failure, no AMMX unit, or a data file that cannot be read.  A user mode
; program; needs AmigaOS 2.0 and a 68020 or better.
;
; E0-E23 and the upper halves of D0-D7 are not saved by the OS: run nothing
; else that uses AMMX at the same time.
; Build: make (README.md); with EMBED defined the data files are inside.  AMMX is dc.w, any vasm will do.

_LVOFindTask	equ	-294
_LVOCloseLibrary equ	-414
_LVOOpenLibrary	equ	-552
_LVOCacheClearU	equ	-636
_LVOOpen	equ	-30			; dos.library
_LVOClose	equ	-36
_LVORead	equ	-42
_LVOOutput	equ	-60
_LVOFlush	equ	-360
_LVOReadArgs	equ	-798
_LVOFreeArgs	equ	-858
_LVOVPrintf	equ	-954
tc_TrapCode	equ	50
MODE_OLDFILE	equ	1005
FILEMAX		equ	8192			; a data file: 99 cases at most
LISTMAX		equ	1023

prehook	macro
	endm

print	macro					; \1: format string, its arguments in args
	lea	\1,a0
	bsr	prf
	endm

	section	code,code

start:	movem.l	d2-d7/a2-a6,-(sp)
	moveq	#20,d7
	move.l	4.w,a6
	lea	dosname,a1
	moveq	#37,d0
	jsr	_LVOOpenLibrary(a6)
	move.l	d0,dosbase
	beq	.exit
	; exceptions of this task come here
	sub.l	a1,a1
	jsr	_LVOFindTask(a6)
	move.l	d0,task
	move.l	d0,a0
	move.l	tc_TrapCode(a0),oldtrap
	move.l	#trap,tc_TrapCode(a0)
	move.l	#pagebuf+64+4095,d0
	and.w	#$F000,d0
	move.l	d0,membase
	moveq	#10,d7
	; is there a unit at all
	clr.l	stubp
	dc.w	$007C,$0800			; ori #$800,sr: keep E0-E23 over task
						; switches (68080; linef skips it elsewhere)
	clr.w	trapped
	dc.w	$FEC8,$880A			; peor e0,e0,e0
	tst.w	trapped
	beq.s	.unit
	print	msg_none
	bra	.traps
.unit:	move.l	dosbase,a6
	move.l	#template,d1
	move.l	#argv,d2
	moveq	#0,d3
	jsr	_LVOReadArgs(a6)
	move.l	d0,rdargs
	bne.s	.args
	print	msg_usage
	bra	.traps
.args:	moveq	#0,d7
	move.l	argv,a3				; the names
.names:	move.l	(a3)+,d0
	beq.s	.sum
	move.l	d0,a2
	lea	empty,a1			; a list?
	bsr	path
	lea	list,a1
	move.l	#LISTMAX,d3
	bsr	load
	tst.l	d0
	bgt.s	.list
	bsr	test
	bra.s	.names
.list:	move.l	a3,-(sp)
	lea	list,a3
	clr.b	(a3,d0.l)
.al:	tst.b	(a3)
	beq.s	.le
	move.l	a3,a2
.nl:	cmp.b	#10,(a3)+
	bne.s	.nl
	clr.b	-1(a3)
	cmp.b	#';',(a2)			; a remark: print it
	beq.s	.rem
	bsr	test
	bra.s	.al
.rem:	addq.l	#1,a2
	move.l	a2,args
	print	msg_rem
	bra.s	.al
.le:	move.l	(sp)+,a3
	bra.s	.names
.sum:	move.l	ninst,args
	move.l	ncase,args+4
	move.l	nfail,args+8
	print	msg_sum
.free:	move.l	dosbase,a6
	move.l	rdargs,d1
	jsr	_LVOFreeArgs(a6)
.traps:	move.l	task,a0
	move.l	oldtrap,tc_TrapCode(a0)
	move.l	4.w,a6
	move.l	dosbase,a1
	jsr	_LVOCloseLibrary(a6)
.exit:	move.l	d7,d0
	movem.l	(sp)+,d2-d7/a2-a6
	rts

; task exceptions, supervisor mode: the vector's number, then the frame
trap:	cmp.l	#11,(sp)			; line F
	beq.s	.ours
	cmp.l	#4,(sp)				; illegal instruction
	beq.s	.ours
	cmp.l	#8,(sp)				; privilege violation
	beq.s	.ours
	move.l	oldtrap,-(sp)
	rts
.ours:	addq.l	#4,sp
	bra	linef

; one instruction, a2 = its name.  d7 = 10 if it fails.  Keeps a3.
test:	addq.l	#1,ninst
	lea	suffix,a1
	bsr	path
	bsr	filep
	move.l	a5,a1
	move.l	#FILEMAX,d3
	bsr	load
	; the header, and at least as long as it says
	bsr	filep
	cmp.l	#H_LEN,d0
	blt.s	.bad
	cmp.l	#'AMXT',(a5)
	bne.s	.bad
	cmp.w	#1,4(a5)
	bne.s	.bad
	cmp.w	#C_LEN,H_CNT+2(a5)
	bne.s	.bad
	move.w	H_CNT(a5),d1
	beq.s	.bad
	mulu.w	#C_LEN,d1
	add.l	#H_LEN,d1
	cmp.l	d1,d0				; (8 more to a multiple of 16)
	bge.s	.good
.bad:	move.l	#filename,args
	print	msg_file
	addq.l	#1,nfail
	moveq	#10,d7
	rts
.good:	bsr	fixup
	move.l	4.w,a6
	jsr	_LVOCacheClearU(a6)
	move.l	a2,args
	print	msg_name
	movem.l	d7/a3,-(sp)
	bsr	runfile
	move.l	d7,d5				; the case
	movem.l	(sp)+,d7/a3
	add.l	d6,ncase
	tst.l	d0
	bne.s	.fail
	move.l	d6,args
	print	msg_ok
	bra.s	.out
.fail:	addq.l	#1,nfail
	moveq	#10,d7
	bsr	report
.out:	move.l	dosbase,a6			; into the log before the next one starts
	jsr	_LVOOutput(a6)
	move.l	d0,d1
	jsr	_LVOFlush(a6)
	rts

; d0 = what is wrong (K_), d5 = the case, a4 = its data
report:	move.l	d0,d4
	moveq	#0,d0
	move.w	H_NUM(a5),d0
	mulu.w	#100,d0
	add.l	d5,d0
	lea	args,a1
	move.l	d5,(a1)+
	move.l	d0,(a1)+			; the bench's number of it
	print	msg_fail
	lea	args,a1
	moveq	#11,d1
	move.l	a4,a0
.w:	moveq	#0,d0
	move.w	(a0)+,d0
	move.l	d0,(a1)+
	dbra	d1,.w
	print	msg_code
	moveq	#0,d3
.r:	lea	args,a1
	move.l	(.abd,pc,d3.w*4),(a1)+
	move.b	C_RA(a4,d3.w),d0
	bpl.s	.n
	tst.w	d3				; b, d: not used
	beq.s	.n
	moveq	#-2,d0
.n:	bsr	regname
	move.l	d0,(a1)+
	move.l	C_A(a4,d3.w*8),(a1)+
	move.l	C_A+4(a4,d3.w*8),(a1)+
	print	msg_reg
	addq.w	#1,d3
	cmp.w	#3,d3
	bne.s	.r
	lea	args,a1
	move.l	(.kind-4,pc,d4.l*4),(a1)+
	move.b	fwhat+1,d0
	cmp.w	#K_REG,d4
	beq.s	.rn
	moveq	#-2,d0
	cmp.w	#K_AN,d4
	bne.s	.rn
	moveq	#0,d0
	move.w	fwhat,d0
	lea	(anames,d0.w*4),a0
	move.l	a0,d0
	bra.s	.st
.rn:	bsr	regname
.st:	move.l	d0,(a1)+
	print	msg_wrong
	cmp.w	#K_LINEF,d4
	beq.s	.x
	cmp.w	#K_NOLF,d4
	beq.s	.x
	lea	args,a1
	move.l	fexp,(a1)+
	move.l	fexp+4,(a1)+
	move.l	fgot,(a1)+
	move.l	fgot+4,(a1)+
	print	msg_exp
.x:	rts
.abd:	dc.l	s_a,s_b,s_d
.kind:	dc.l	k_reg,k_mem,k_an,k_ccr,k_linef,k_nolf,k_frame

; d0.b = a register's number, -1 the operand, -2 nothing: d0 = its name
regname:
	extb.l	d0
	lea	(names,d0.l*4),a0
	move.l	a0,d0
	rts

; a0 = filename = PROGDIR:data/<a2><a1>
path:	move.l	a1,-(sp)
	lea	filename,a0
	lea	datadir,a1
.c1:	move.b	(a1)+,(a0)+
	bne.s	.c1
	subq.l	#1,a0
	move.l	a2,a1
	moveq	#24,d0				; (a longer name is no file of ours)
.c2:	move.b	(a1)+,(a0)+
	dbeq	d0,.c2
	subq.l	#1,a0
	move.l	(sp)+,a1
.c3:	move.b	(a1)+,(a0)+
	bne.s	.c3
	lea	filename,a0
	rts

; a5 = the data file, at a multiple of 16 (MOVE16)
filep:	move.l	#file+15,d1
	and.w	#-16,d1
	move.l	d1,a5
	rts

; the file a0 to a1, at most d3 bytes: d0 = how many, <0: cannot open it
load:
	ifd	EMBED				; ... of those in the program itself
	movem.l	d2/d4/a0-a3,-(sp)
	lea	datadir_end-datadir-1(a0),a0	; the name behind PROGDIR:data/
	lea	embed,a2
.next:	move.l	(a2)+,d0			; name, start, length
	beq.s	.none
	move.l	d0,a3
	movem.l	(a2)+,d0/d1
	move.l	a0,a1
.cmp:	move.b	(a1)+,d2
	move.b	(a3)+,d4
	eor.b	d2,d4
	and.b	#$DF,d4				; either case
	bne.s	.next
	tst.b	d2
	bne.s	.cmp
	move.l	d0,a0
	move.l	12(sp),a1
	move.l	d1,d0
	cmp.l	d3,d0
	ble.s	.fits
	move.l	d3,d0
.fits:	move.l	d0,d1
.copy:	move.b	(a0)+,(a1)+
	subq.l	#1,d1
	bne.s	.copy
	bra.s	.done
.none:	moveq	#-1,d0
.done:	movem.l	(sp)+,d2/d4/a0-a3
	rts
	else
	movem.l	d2/d4/d5,-(sp)
	move.l	a1,d5
	move.l	a0,d1
	move.l	#MODE_OLDFILE,d2
	move.l	dosbase,a6
	jsr	_LVOOpen(a6)
	move.l	d0,d4
	beq.s	.no
	move.l	d0,d1
	move.l	d5,d2
	jsr	_LVORead(a6)
	move.l	d0,d5
	move.l	d4,d1
	jsr	_LVOClose(a6)
	move.l	d5,d0
	bra.s	.x
.no:	moveq	#-1,d0
.x:	movem.l	(sp)+,d2/d4/d5
	rts
	endc

; prints a0 with args
prf:	movem.l	d2/a6,-(sp)
	move.l	a0,d1
	move.l	#args,d2
	move.l	dosbase,a6
	jsr	_LVOVPrintf(a6)
	movem.l	(sp)+,d2/a6
	rts

	include	"ammxrun.i"

	cnop	0,4
	dc.b	'-',0,0,0,'ea',0,0		; -2, -1
names:
R	set	0
	rept	8
	dc.b	'D','0'+R,0,0
R	set	R+1
	endr
R	set	0
	rept	10
	dc.b	'E','0'+R,0,0
R	set	R+1
	endr
	rept	14
	dc.b	'E','0'+R/10,'0'+R-(R/10)*10,0
R	set	R+1
	endr
anames:	dc.b	'A0',0,0,'A1',0,0,'A2',0,0,'A3',0,0,'A4',0,0,'A5',0,0,'??',0,0,'A7',0,0
dosname:	dc.b	'dos.library',0
template:	dc.b	'NAME/M/A',0
datadir:	dc.b	'PROGDIR:data/',0
datadir_end:
suffix:		dc.b	'.dat',0
empty:		dc.b	0
msg_none:	dc.b	'no AMMX unit: PEOR E0,E0,E0 takes the line F exception',10,0
msg_usage:	dc.b	'usage: ammxtest all | subset | <instruction> ...  (the files in PROGDIR:data)',10,0
msg_file:	dc.b	'%s: cannot read it, or not a data file of this version',10,0
msg_rem:	dc.b	'%s',10,0
msg_name:	dc.b	'%-9s ',0
msg_ok:		dc.b	'%4ld cases ok',10,0
msg_fail:	dc.b	'FAILED at case %ld (gen.py explain %ld)',10,0
msg_code:	dc.b	'  code    %04lx %04lx %04lx %04lx %04lx %04lx %04lx %04lx %04lx %04lx %04lx %04lx',10,0
msg_reg:	dc.b	'  %s %-3s %08lx %08lx',10,0
msg_wrong:	dc.b	'  wrong:  %s %s',10,0
msg_exp:	dc.b	'  expected  %08lx %08lx',10,'  got       %08lx %08lx',10,0
msg_sum:	dc.b	'%ld instructions, %ld cases passed, %ld instructions failed',10,0
s_a:		dc.b	'<vea>',0
s_b:		dc.b	'b    ',0
s_d:		dc.b	'd    ',0
k_reg:		dc.b	'register',0
k_mem:		dc.b	'memory at the operand (or 8 bytes beside it)',0
k_an:		dc.b	'address register',0
k_ccr:		dc.b	'the condition codes',0
k_linef:	dc.b	'an exception (line F, illegal instruction or privilege)',0
k_nolf:		dc.b	'no exception, vector 11 or 4 expected',0
k_frame:	dc.b	'the exception frame: PC, vector offset',0

	ifd	EMBED
	section	embedded,data
	include	"embed.i"
	endc

	section	vars,bss
dosbase:	ds.l	1
task:		ds.l	1
oldtrap:	ds.l	1
rdargs:		ds.l	1
argv:		ds.l	1
ninst:		ds.l	1
ncase:		ds.l	1
nfail:		ds.l	1
args:		ds.l	12
	ammxbss
filename:	ds.b	64
list:		ds.b	LISTMAX+1
	cnop	0,4
file:		ds.b	FILEMAX+16
pagebuf:	ds.b	8192+64
