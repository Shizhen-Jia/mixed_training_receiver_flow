# Vivado non-project implementation of the standalone M06 control and arithmetic.
set src [file dirname [file normalize [info script]]]
set rtl [file join $src build combiner_prj solution1 syn verilog]
set out [file join $src build impl]
if {![file exists [file join $rtl weighted_combiner_stream.v]]} {
    error "Missing synthesized RTL in $rtl. Run combiner_build.py --through csynth first."
}
file mkdir $out
read_verilog [lsort [glob -directory $rtl *.v]]
read_verilog -sv [file join $src combiner_control.sv]

# Supply the clock to synthesis and implementation. The BUFG site models the
# enclosing design's clock origin for OOC analysis. Data ports have no I/O delays.
set constraints [file join $out clock.xdc]
set channel [open $constraints w]
puts $channel {create_clock -name aclk -period 10.000 [get_ports aclk]}
puts $channel {set_property HD.CLK_SRC BUFGCTRL_X0Y0 [get_ports aclk]}
close $channel
read_xdc $constraints

synth_design -top combiner_control -part xc7z020clg400-1 -mode out_of_context
opt_design
place_design
route_design

report_route_status -file [file join $out route_status.rpt]
report_utilization -file [file join $out utilization.rpt]
report_timing_summary -delay_type min_max -report_unconstrained -file [file join $out timing.rpt]

set clock [get_clocks aclk]
foreach {check delay} {setup max hold min} {
    set path [get_timing_paths -from $clock -to $clock -delay_type $delay -max_paths 1]
    if {[llength $path] == 0} { error "No internal $check path timed on aclk." }
    set slack [get_property SLACK $path]
    puts "M06 OOC $check slack: $slack ns"
    if {![string is double -strict $slack] || $slack < 0.0} {
        error "Internal $check timing failed. See [file join $out timing.rpt]."
    }
}
puts "PASS: M06 routed internal setup and hold timing at 100 MHz."
