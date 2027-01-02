# SPDX-License-Identifier: GPL-2.0-or-later
# from the repository's root: make -f ref/Makefile; or make -C ref
ifeq ($(wildcard ref/Makefile),)
all test:
	$(MAKE) -C .. -f ref/Makefile $@
else
CXXFLAGS ?= -std=c++20 -O2 -Wall -Wextra
HDR = ref/ap68080_ref.h ref/ref_bench.h ref/ftrans_rom.h ref/gen_v128.h
OBJ = build/ref/ap68080_ref.o build/ref/ref_fpu.o
all: build/ref/ref_main build/ref/ref_cputest build/ref/ref_decode build/ref/lock_self build/ref/ref_fpu53 build/ref/test_x080
build/ref/ref_%: build/ref/ref_%.o $(OBJ)
	$(CXX) -o $@ $^
build/ref/%.o: ref/%.cpp $(HDR)
	@mkdir -p build/ref
	$(CXX) $(CXXFLAGS) -c -o $@ $<
build/ref/lock_self: tb/lockstep.cpp $(OBJ) $(HDR)
	$(CXX) $(CXXFLAGS) -DLOCK_SELF -o $@ $< $(OBJ)
build/ref/test_x080: build/ref/test_x080.o $(OBJ)
	$(CXX) -o $@ $^
test: build/ref/test_x080
	build/ref/test_x080
.PRECIOUS: build/ref/%.o
endif
.PHONY: all test
