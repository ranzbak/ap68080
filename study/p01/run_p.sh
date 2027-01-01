# the four cores (A+B always): s0 none, s1 STORE_B2B, s2 LINE_WB, s3 both
n=$(grep -n '^leg() {' run.sh | cut -d: -f1); head -n $((n - 1)) run.sh > build_p.sh; . ./build_p.sh
BOARDS="-gz3ram3_size_log2=27 -gddr3_extra_boards=3 -ghonig=1 -gddr_post=1 -gddr_line64=1"; W=$R/rtl/soc/ap68080_minimig.sv
synth "$R/rtl/soc/TG68K.vhd" build/tg68k_p3.v "$BOARDS"; synth "$R/rtl/soc/TG68K.vhd" build/tg68k_p7.v "$BOARDS -gddr_linew=1"
python3 inst.py tb_ap080_port.sv
export POST=1 LINE64=1
B2B=0 LINEW=0 build s0 build/tg68k_p3.v "$W"; B2B=1 LINEW=0 build s1 build/tg68k_p3.v "$W"; B2B=0 LINEW=1 build s2 build/tg68k_p7.v "$W"; B2B=1 LINEW=1 build s3 build/tg68k_p7.v "$W"
ls -l build/obj_s?/tb
