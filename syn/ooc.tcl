# SPDX-License-Identifier: GPL-2.0-or-later
# Out-of-context fit of one module on xc7a100tfgg676-2, full flow to routed.
# Started by syn/ooc.sh; copied from study/vm/ooc.tcl.
#   vivado -mode batch -source ooc.tcl -tclargs <out dir> <top> <period ns> <threads> <file list (tcl list)> [NAME=value ...]
# Ports are not pins here: the module must register its inputs and outputs itself, so only register-to-register
# paths are timed.  Writes <out>/result.txt: top, generics, period, WNS, LUTs, FFs, BRAM tiles, DSPs, logic levels of the worst path.
set gen [lassign $argv O TOP PER THR FILES]
file mkdir $O
set_param general.maxThreads $THR
# syn/check_log.sh must see every one of its messages: the default stops at 100 of a kind
set_param messaging.defaultLimit 1000000
foreach f $FILES { if {[string match *.v $f]} { read_verilog $f } else { read_verilog -sv $f } }
set incs {}; foreach f $FILES { lappend incs [file dirname $f] }
if {[info exists ::env(AREA)]} {         ;# these cells are synthesised for area
  set fh [open $O/area.xdc w]
  foreach c $::env(AREA) { puts $fh "set_property BLOCK_SYNTH.STRATEGY {AREA_OPTIMIZED} \[get_cells $c\]" }
  close $fh; read_xdc -unmanaged $O/area.xdc
}
if {[llength $gen]} { synth_design -top $TOP -part xc7a100tfgg676-2 -mode out_of_context -include_dirs [lsort -unique $incs] -generic $gen
} else { synth_design -top $TOP -part xc7a100tfgg676-2 -mode out_of_context -include_dirs [lsort -unique $incs] }
create_clock -name clk -period $PER [get_ports clk]
if {[llength [get_ports -quiet clk2]]} { create_clock -name clk2 -period 17.630 [get_ports clk2]; set_clock_groups -asynchronous -group clk -group clk2 }
if {[info exists ::env(OPT_DIRECTIVE)]} { opt_design -directive $::env(OPT_DIRECTIVE) } else { opt_design }
if {[info exists ::env(DENSE)]} {    ;# squeeze the logic into a region filled to DENSE of its LUTs, as in a full device
  set luts [llength [get_cells -hier -filter {IS_PRIMITIVE && (REF_NAME =~ LUT* || REF_NAME =~ RAM*)}]]
  for {set h 8} {$h < 150} {incr h 2} {
    set r "SLICE_X24Y40:SLICE_X59Y[expr {40 + $h}]"
    if {[llength [get_sites -range $r]] * 4 * $::env(DENSE) >= $luts} break
  }
  create_pblock pb; resize_pblock pb -add $r
  add_cells_to_pblock pb [get_cells -hier -filter {IS_PRIMITIVE && REF_NAME !~ RAMB* && REF_NAME !~ DSP*}]
  puts "DENSE: $luts LUT cells in $r"
}
place_design
phys_opt_design
route_design
phys_opt_design
report_utilization -file $O/util.rpt
report_utilization -hierarchical -hierarchical_depth 5 -file $O/hier.rpt
report_timing_summary -max_paths 5 -file $O/timing.rpt
report_timing -max_paths 20 -nworst 1 -unique_pins -file $O/top20.rpt
set fh [open $O/paths.txt w]             ;# the worst path to each of 400 end points: slack, levels, share of routing, from, to
foreach p [get_timing_paths -max_paths 400 -nworst 1 -setup] {
  puts $fh "[get_property SLACK $p] [get_property LOGIC_LEVELS $p] [get_property DATAPATH_NET_DELAY $p]/[get_property DATAPATH_DELAY $p] [get_property STARTPOINT_PIN $p] [get_property ENDPOINT_PIN $p]"
}
close $fh
set p [lindex [get_timing_paths -max_paths 1 -setup] 0]
set u [report_utilization -return_string]
proc pick {u key} { if {[regexp -line "^\\| $key\\s*\\|\\s*(\[0-9.\]+)" $u -> v]} { return $v } ; return ? }
set fh [open $O/result.txt w]
puts $fh "$TOP {$gen} period $PER WNS [get_property SLACK $p] levels [get_property LOGIC_LEVELS $p] LUT [pick $u {Slice LUTs}] FF [pick $u {Slice Registers}] BRAM [pick $u {Block RAM Tile}] DSP [pick $u {DSPs}] from [get_property STARTPOINT_PIN $p] to [get_property ENDPOINT_PIN $p]"
close $fh
if {[info exists ::env(THROUGH)]} {      ;# the worst path through named cells (calibration of unit against whole core)
  foreach c $::env(THROUGH) { if {[llength [get_cells -quiet -hier -filter "NAME =~ $c"]] == 0} continue
    report_timing -through [get_cells -hier -filter "NAME =~ $c"] -max_paths 3 -file $O/through_[string map {/ _ * x} $c].rpt }
}
puts "FIT DONE"
