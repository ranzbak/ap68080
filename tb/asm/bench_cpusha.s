; how long CPUSHA DC takes with 960 dirty lines, 960 lines with one dirty long word, clean; and an interrupt raised inside it
; (t_cpushirq checks what this measures)
 org 0
 dc.l $8000,start
 rept 24
 dc.l bad
 endr
 dc.l irq,irq,irq,irq,irq,irq
 rept 222
 dc.l bad
 endr
 org $400
start:
 move.w #$2700,sr
 move.l #$80008000,d0
 movec d0,cacr
 cinva bc
 bsr full
 move.w #1,($F108).l
 cpusha dc
 move.w #2,($F108).l      ; all dirty
 bsr one
 move.w #3,($F108).l
 cpusha dc
 move.w #4,($F108).l      ; one long word a line
 move.w #5,($F108).l
 cpusha dc
 move.w #6,($F108).l      ; clean
 bsr full
 move.w #$2000,sr
 move.w #7,($F108).l
 move.w #200,($F148).l    ; IPL 2 in 200 clocks
 cpusha dc
 nop
 move.w #9,($F108).l
 move.w #$600D,($F102).l
 bra.s *
irq:
 move.w #8,($F108).l      ; the handler's first instruction
 move.w #0,($F110).l
 rte
full:
 lea $10000,a0
 move.w #960*4-1,d1
.a:
 move.l d1,(a0)+
 move.l d1,(a0)+
 move.l d1,(a0)+
 move.l d1,(a0)+
 dbra d1,.a
 nop
 rts
one:
 lea $10000,a0
 move.w #960-1,d1
.b:
 move.l d1,(a0)
 lea 64(a0),a0
 dbra d1,.b
 nop
 rts
bad:
 move.w #$BAD0,($F102).l
 bra.s *
