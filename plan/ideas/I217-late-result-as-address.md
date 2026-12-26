# I217 A unit's late result directly as an address

From T060b (26 December 2026). `I217-late-result-as-address.patch` (against ad11333: `ap68080_agen.sv`, `ap68080_backend.sv`) lets the next address take a unit's late result in the
clock in which it arrives. Two more 5-bit compares.

- Measured with two pipes: Dhrystone 819.5 -> 811.5 clocks a pass (1.0 %), loop 9 of `t_overlap` 32 -> 28.3 clocks. Only `tb_backend` and those two programs have run.
- Risk: it lands on `agen/ag_o`, 0.24 ns from the limit in the core's fit of ad11333. After T062, and only with a fit.
