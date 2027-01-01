#!/bin/bash
# Critic: faults planted in the FPU's state frame; each must be found by fpu.sh
cd "$(dirname "$0")"; rc=0
m() { r=$(MUT="$2" ./fpu.sh 1 ${SEEDS:-6} 2>&1 | grep -v "^SIM\|perl:\|LANG\|LC_\|are supported"); n=$(grep -c "DIFF" <<< "$r"); [ $n -gt 0 ] || rc=1; echo "$1: $n of ${SEEDS:-6} seeds; $(head -1 <<< "$r" | cut -c1-120)"; }
m stale  "s/^\t\t\tw_x         <= 8'd0;//"
m short  "s/sh_stag == 3'd5\) sh_src\[80\] <= 1'b0;/sh_stag == 3'd5) ;/"
m snan   "s/ sh_src\[62\] <= 1'b1;/ ;/"
m wbt0   "s/w_m <= 53'd0; w_g <= 3'd0; w_up <= 1'b0; w_x <= 8'd0;/w_g <= 3'd0; w_up <= 1'b0; w_x <= 8'd0;/"
m bits   "s/w_x <= \{frestore_wd\[9\], frestore_wd\[7:1\]\};/w_x <= {frestore_wd[9], frestore_wd[7:2], 1'b0};/"
m image  "s/\? w_img : 96'd0;/? 96'd0 : 96'd0;/"
m dst0   "s/^\t\t\t\telse sh_dst <= 96'd0;//"
m resume "s/sh_src\[79:64\] <= 16'd0; sh_dst\[79:64\] <= 16'd0;/;/"
m shift  "s/if \(rs_nb != 7'd0\) sh_dst\[94:80\] <= 15'd0;/;/"
exit $rc
