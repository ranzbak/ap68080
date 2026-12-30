#!/bin/bash
# H02 EXPERIMENT (T045): directed programs (hex files, h02hex/t) with the long requests, and the core without H02_EXP.  For a machine without an assembler.
# J=<jobs>  T="<programs>"
cd "$(dirname "$0")"
A=$(VJ=${J:-4} DEFS="+define+H02_EXP" ./build_sim.sh) || exit 1; B=$(VJ=${J:-4} DEFS="" ./build_sim.sh) || exit 1
export A B
T=${T:-t_cache t_cache2 t_cacr_off t_cas t_cbsplit t_cmodes t_cpushcode t_cpushirq t_cpushpatch t_dcway t_ec040 t_extw t_icway t_irq_fuzz t_m16u t_mix t_move16 t_move16u t_movem t_overlap
	t_region t_s1evict t_sbcnt t_sbuf t_sbyoung t_skel t_smc_near t_stld t_ttmode t_berr t_berr_two t_x080_ammx t_x080_rnd t_ammx t_xinv audit_push_0 bench_cpusha bench_miss bench_kern bench_nocache}
for n in $T; do
	echo "$n|B|+wait=rand"
	for h in "+h02rd" "+h02wr=1" "+h02rd +h02wr=2" "+h02gw=1" "+h02gw=2 +h02rd +h02wr=2"; do for m in "+wait=rand" "+slowack=28 +wrack=7" "+slowack=0 +wrack=0"; do echo "$n|A|$m $h"; done; done
done | xargs -d '\n' -P "${J:-4}" -I{} bash -c 'IFS="|" read -r n s m <<< "$1"
	r=$(${!s} +prog=h02hex/t/$n.hex +timeout=2500000 $m 2>&1 | grep -aE "^(PASS|FAIL)" | tail -1); printf "%-16s %s %-50s %s\n" $n $s "$m" "${r:-FAIL (no result)}"' _ {} > build/r_func.raw; sort build/r_func.raw > build/r_func.txt
echo "$(grep -c " PASS" build/r_func.txt) pass"; grep -v " PASS" build/r_func.txt | cut -c1-160 | head -80
