VASM ?= vasmm68k_mot

all: FixFPSP

FixFPSP: FixFPSP.asm Makefile
	$(VASM) -quiet -m68040 -no-opt -Fhunkexe -kick1hunks -nosym -o $@ $<

clean:
	rm -f FixFPSP

.PHONY: all clean
