VASM ?= vasmm68k_mot

all: ammxtest

# -no-opt: the code must stay 68020 code whatever the vasm
# data/ is committed; `make data` writes it again after a change of gen.py
ammxtest: ammxtest.s ammxrun.i
	$(VASM) -quiet -no-opt -m68040 -Fhunkexe -kick1hunks -nosym -o $@ $<

# the same with the data files inside: one file to send over a serial line
ammxtest1: ammxtest.s ammxrun.i $(wildcard data/*)
	python3 -c "import os; n = sorted(os.listdir('data')); print('embed:'); \
	[print(f'\tdc.l\tn{i},f{i},{os.path.getsize(\"data/\" + x)}') for i, x in enumerate(n)]; print('\tdc.l\t0'); \
	[print(f'n{i}:\tdc.b\t\'{x}\',0\n\tcnop\t0,4\nf{i}:\tincbin\t\"data/{x}\"\n\tcnop\t0,4') for i, x in enumerate(n)]" >embed.i
	$(VASM) -quiet -no-opt -m68040 -DEMBED -Fhunkexe -kick1hunks -nosym -o $@ $<

data:
	python3 gen.py data

clean:
	rm -f ammxtest ammxtest1 embed.i

.PHONY: all data clean
