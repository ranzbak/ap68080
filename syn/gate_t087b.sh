#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# T087 B: the media unit alone, out of context: as it ships (LSW=4), with the wide data path (LSW=16), and with the 128-bit form.
# The figures with DENSE are the ones to judge the timing by: in the full device the unit has no room around it.
cd "$(dirname "$0")/.."
P=${P:-8.8}
syn/ooc.sh ammx_fit_lsw4  ammx_fit "$P" LSW=4
syn/ooc.sh ammx_fit_lsw16 ammx_fit "$P"
syn/ooc.sh ammx_fit_v128  ammx_fit "$P" "AMMX128=1'b1"
DENSE=0.85 syn/ooc.sh ammx_fit_v128_dense ammx_fit "$P" "AMMX128=1'b1"
