# SPDX-License-Identifier: GPL-2.0-or-later
# The core as Vivado builds it, as a functional netlist: started by syn/netlist_regress.sh
#   vivado -mode batch -source netlist.tcl -tclargs <out dir> <threads> <file list> [NAME=value ...]
# As in the image: the default strategy, the image's clock as a constraint.  Every module and the top get the prefix n_, so that
# the netlist and the RTL fit into one simulation.
set gen [lassign $argv O THR FILES]
set_param general.maxThreads $THR
set_param messaging.defaultLimit 1000000   ;# check_log.sh must see every message
foreach f $FILES { if {[string match *.v $f]} { read_verilog $f } else { read_verilog -sv $f } }
set incs {}; foreach f $FILES { lappend incs [file dirname $f] }
set fh [open $O/clk.xdc w]; puts $fh "create_clock -name clk -period 8.815 \[get_ports clk\]"; close $fh
read_xdc $O/clk.xdc
set g {}; if {[llength $gen]} { set g [list -generic $gen] }
synth_design -top ap68080 -part xc7a100tfgg676-2 -mode out_of_context -include_dirs [lsort -unique $incs] {*}$g
report_utilization -file $O/util.rpt
set fh [open $O/cells.txt w]
foreach t [lsort -unique [get_property REF_NAME [get_cells -hier -filter IS_PRIMITIVE]]] {
  puts $fh "$t [llength [get_cells -hier -filter "IS_PRIMITIVE && REF_NAME == $t"]]"
}
close $fh
rename_ref -prefix_all n_
write_verilog -mode funcsim -force -rename_top n_ap68080 $O/net.v
puts "NETLIST DONE"
