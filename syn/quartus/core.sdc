# For information only: Quartus works towards this period, quartus_sta reports the Fmax reached (T051)
create_clock -name clk -period 10.000 [get_ports clk]
derive_clock_uncertainty
