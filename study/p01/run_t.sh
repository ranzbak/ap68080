# run_p.sh first; both run in sim/ap080_port of the MinimigAGA_TC64 tree, beside t_pat.s and inst.py
${VASM:-vasmm68k_mot} -quiet -Fbin -m68040 -no-opt -o build/t_pat.bin t_pat.s; python3 ../../lib/AP68080/tb/bin2hex.py build/t_pat.bin build/t_pat.hex
for sc in "" "+scan +scandiv=4" "+scan"; do for v in 0 1 2 3; do echo "pat s$v '$sc': $(build/obj_s$v/tb +prog=build/t_pat.hex +turbo=1 $sc | awk '/^mark/ {k=$2+0; if (k % 2 && k > 17) printf "%7.1f", $3 / 1024} /PORT:/ {print " ", $3}')"; done; done
