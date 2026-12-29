# I233 The path that spoils images: units -> exec/own_q

Three of the six Maggie images of tonight (m1b -0.075, m2a -0.008, m3c -0.141 ns, 2026-12-29) miss timing on it: `backend/g_units.units/u_reg[op]` or `ub_reg` to
`backend/exec/own_q_reg[0][*]`, 17 levels with 2 CARRY4 in m3c (6 LUT6, 2 MUXF7). Alone (syn/gate_t082.sh, gate_t083.sh) the core has +0.3 ns and more there, so it is the full
chip's routing (97 % of the slices).

To do: which operation of the units needs all 17 levels, and whether its result can come a clock later or from a register, without costing a clock in the yardsticks.
Gain: placement no longer decides whether an image can be used.
