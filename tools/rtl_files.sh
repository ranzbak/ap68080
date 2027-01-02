#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Prints the RTL sources, packages first, relative to the repository root (used by tb/ and syn/).
cd "$(dirname "$0")/.." || exit 1
shopt -s nullglob
pkg=(rtl/ap68040_pkg*.sv rtl/gen/*_upkg.sv rtl/ap68080_*pkg.sv)
echo "${pkg[@]}"
for f in rtl/*.sv rtl/fpu/*.v; do [[ $f == *_pkg.sv ]] || echo "$f"; done
