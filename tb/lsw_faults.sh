#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Planted faults of the core's side of the wide path to the data cache (T087, LSW=16): t_lsw, or the program named, must find each (*two_passes: with TWO_LN=0; *_v128: with AMMX128=1).  Works on copies (build/lsw).
# Not in the list, for no program can show them:
#   ag.wide not cleared under mnt: a push takes the four bytes at mnt_a only, and those come from the same lanes of a wide access;
#   own_am a clock longer (s < 4): at distance 4 the integer file has the late result already, so the store does not wait anyway;
#   STL's b_src not OS_ZERO for E0-E23: the unit gives all 64 bits of such a store, the integer register only costs a wait;
#   wst_f2 a clock early (f2[1]): behind the store comes END of the same FMOVE.D, with the same register fields, so the value is the same.
#   only one of s16 and s_ standing still in the wait for room: the wait ends by the other one.  Both (wait_for_room_holds_itself) is in the list.
# Usage: tb/lsw_faults.sh [name ...]   J=<n>: so many at a time (2).  Last line: FAULTS PASS or FAULTS FAIL.
cd "$(dirname "$0")/.." || exit 1
[ $# = 0 ] || export ONLY=" $* "
one() {
	IFS='@' read -r name prog file sedx <<< "$1"
	[[ -z $ONLY || $ONLY == *" $name "* ]] || return
	d=build/lsw/$name; rm -rf "$d"; mkdir -p "$d"; cp -r rtl tb tools "$d/"; f=$d/rtl/ap68080_$file.sv
	[ -z "$sedx" ] || { sed -i "$sedx" "$f"; ! cmp -s "$f" "rtl/ap68080_$file.sv" || { echo "$name: NO PLACE for the fault"; return; }; }
	[[ $name != *two_passes ]] || sed -i 's/TWO_LN   = 1/TWO_LN   = 0/' "$d/rtl/ap68080_pkg.sv"
	"$d/tb/build_asm.sh" "$prog" > /dev/null 2>&1
	[[ $name != *_v128 ]] || XDEFS="$XDEFS +define+AMMX128=1"
	sim=$(cd "$d" && DEFS="+define+LSW=16 $XDEFS" tb/build_sim.sh 2>&1 | tail -n 1)
	[ -x "$sim" ] || { echo "$name: NOT FOUND (does not build)"; return; }
	for m in "+wait=0" "+wait=rand +noburst +slowack=6" "+wait=0 +irq=rand"; do
		r=$(timeout 300 "$sim" "+prog=$d/tb/build/$prog.hex" +timeout=6000000 $m 2>&1 | grep -a "^FAIL\|^PASS\|Assertion\|%Error" | head -1 | cut -c1-150)
		[[ $r == PASS* ]] || break
	done
	[[ $r == PASS* && $name != none* ]] && r="NOT FOUND"
	[[ $r != PASS* && $name == none* ]] && r="NOT FOUND: must pass: $r"
	echo "$name: ${r:-stopped} ($m)"
}
export -f one
mkdir -p build
tr '\n' '\0' <<'L' | sed -z '/^$/d' | xargs -0 -P "${J:-2}" -I{} bash -c 'one "$1"' _ {} | tee build/lsw_faults.log
none@t_lsw@agen@
none_two_passes@t_lsw@agen@
second_pass_plus_4@t_lsw@agen@s/LSW == 16 ? rr.a.disp + 32'd64 : disp4/disp4/
next_row@t_lsw@agen@s/: rr.a.disp\[13:0\]) + 14'd8;/: rr.a.disp[13:0]) + 14'd4;/
distance_1_not_held@t_lsw@agen@s/|| (rr.a.wb.v && hr\[0\] == rr.a.wb.r)/|| (rr.a.wb.v \&\& !rr.a.wst \&\& hr[0] == rr.a.wb.r)/
none_fwpair@t_fwpair@agen@
no_wait_behind_a_store@t_fwpair@agen@s/rr.bad || d_hold || b_hold/rr.bad || b_hold/
wait_forgotten_at_once@t_fwpair@agen@s/else if (commit && !dep_ov) for/else if (commit) for/
wait_too_short_for_8_bytes@t_fwpair@agen@s/|| sw\[3:0\] != '0/|| sw[1:0] != '0/
none_fpx@t_fpx@agen@
xse_moves_on_though_ex_waits@t_fpx@dcache@s/if (!ex_w) xse <= xs3;/xse <= xs3;/
none_room_v128@t_v128_room@agen@
no_wait_for_room_v128@t_v128_room@agen@s/rr.bad || d_hold || b_hold/rr.bad || d_hold/
second_entry_not_counted_v128@t_v128_room@agen@s/nf = 3'(sx\[6\]);/nf = 3'd0;/
wait_holds_itself@t_fwpair@agen@s/sw  <= {sw/if (!d_hold) sw  <= {sw/
wait_for_room_holds_itself_v128@t_v128_room@agen@s/s16 <= {s16/if (!b_hold) s16 <= {s16/; s/s_  <= {s_/if (!b_hold) s_  <= {s_/
none_path_fw@t_path_fw@agen@
solo3_a_clock_short@t_path_fw@agen@s/SOLO = 3/SOLO = 2/
none_v128@t_v128_mask@agen@
own_am_for_a_mask_v128@t_v128_mask@agen@s/ && (rr.a.wb.r >> 3) == '0//
own_other_maker@t_lsw@agen@s/hv\[s\] && hr\[s\] == rr.a.wb.r) own_am/lv[s] \&\& lr[s][2:0] == rr.a.wb.r[2:0]) own_am/
store_not_from_r@t_lsw@ammx@s/v3 && we3\[low ? 1 : h\] && d3 == st_ra\[4:0\]/1'b0/
store_not_from_wq@t_lsw@ammx@s/: wq_we\[low ? 1 : h\] && wq_d == st_ra\[4:0\]/: 1'b0/
low_from_the_file@t_lsw@ammx@s/: low ? st_lo : fs/: fs/
pack_not_past_q@t_lsw@ammx@s/(v2 && s2 == AM_STH ? {pva, pv} : q)/q/
pack_never_from_q@t_lsw@ammx@s/(v2 && s2 == AM_STH ? {pva, pv} : q)/{pva, pv}/
pack_halves@t_lsw@ammx@s/AM_STH: if (LSW == 16) q <= {pva, pv};/AM_STH: if (LSW == 16) q <= {pv, pva};/
load_from_av@t_lsw@ammx@s/a <= LSW == 16 && a_ldw ?/a <= 1'b0 ?/
load_over_a_held_step@t_ammx@ammx@s/a_ldw <= LSW == 16 && ldw_n/a_ldw <= LSW == 16/
double_second_word@t_lsw@units@s/fp_ldw ? ld_w\[95:64\] : b/b/
double_no_address@t_lsw@units@s/ || fp_ldw);/);/
double_zero@t_lsw@units@s/dz  = LSW == 16 && rd ? ld_w\[95:64\] == 32'd0 :/dz  = 1'b1 ? 1'b1 :/
double_store_from_the_unit@t_fpstore@exec@s/fpx ? ap68080_pkg::WS_FR/fpx ? ap68080_pkg::WS_FU/
double_store_always_register@t_lsw@exec@s/: ap68080_pkg::WS_FU;/: ap68080_pkg::WS_FR;/
pack_bit@t_lsw@exec@s/wst_pk <= ex_x\[0\].alt\[21:17\] == 5'h03/wst_pk <= 1'b0/
L
n=$(grep -c "NOT FOUND\|NO PLACE" build/lsw_faults.log)
[ "$n" = 0 ] && echo "FAULTS PASS" || { echo "FAULTS FAIL: $n"; exit 1; }
