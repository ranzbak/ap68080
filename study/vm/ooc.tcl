# Out-of-context fit of one trial module on xc7a100tfgg676-2, full flow to routed.
#   vivado -mode batch -source ooc.tcl -tclargs <out dir> <top> <period ns> <threads> <file list (tcl list)> [NAME=value ...]
# Ports are not pins here: every trial module registers its inputs and outputs itself, so only register-to-register
# paths are timed.  Writes <out>/result.txt: top, generics, period, WNS, LUTs, FFs, BRAM tiles, DSPs, logic levels of the worst path.
set gen [lassign $argv O TOP PER THR FILES]
file mkdir $O
set_param general.maxThreads $THR
foreach f $FILES { if {[string match *.v $f]} { read_verilog $f } else { read_verilog -sv $f } }
set incs {}; foreach f $FILES { lappend incs [file dirname $f] }
if {[llength $gen]} { synth_design -top $TOP -part xc7a100tfgg676-2 -mode out_of_context -include_dirs [lsort -unique $incs] -generic $gen
} else { synth_design -top $TOP -part xc7a100tfgg676-2 -mode out_of_context -include_dirs [lsort -unique $incs] }
create_clock -name clk -period $PER [get_ports clk]
opt_design
place_design
phys_opt_design
route_design
phys_opt_design
report_utilization -file $O/util.rpt
report_utilization -hierarchical -hierarchical_depth 3 -file $O/hier.rpt
report_timing_summary -max_paths 5 -file $O/timing.rpt
report_timing -max_paths 20 -nworst 1 -unique_pins -file $O/top20.rpt
set p [lindex [get_timing_paths -max_paths 1 -setup] 0]
set u [report_utilization -return_string]
proc pick {u key} { if {[regexp -line "^\\| $key\\s*\\|\\s*(\[0-9.\]+)" $u -> v]} { return $v } ; return ? }
set fh [open $O/result.txt w]
puts $fh "$TOP {$gen} period $PER WNS [get_property SLACK $p] levels [get_property LOGIC_LEVELS $p] LUT [pick $u {Slice LUTs}] FF [pick $u {Slice Registers}] BRAM [pick $u {Block RAM Tile}] DSP [pick $u {DSPs}] from [get_property STARTPOINT_PIN $p] to [get_property ENDPOINT_PIN $p]"
close $fh
if {[info exists ::env(THROUGH)]} {      ;# the worst path through named cells (calibration of unit against whole core)
  foreach c $::env(THROUGH) { report_timing -through [get_cells -hier -filter "NAME =~ $c"] -max_paths 3 -file $O/through_[string map {/ _ * x} $c].rpt }
}
puts "FIT DONE"
