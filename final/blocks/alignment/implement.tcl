# Run from build/impl after HLS synthesis; constrain the standalone block's clock.
set src [file dirname [file normalize [info script]]]
set rtl [file join $src build alignment_prj solution1 syn verilog]
set out [file join $src build impl]
file mkdir $out
read_verilog [lsort [glob -directory $rtl *.v]]
foreach data_file [glob -nocomplain -directory $rtl *.dat] {
    file copy -force $data_file $out
}
set xdc [file join $out clock.xdc]
set fd [open $xdc w]
puts $fd {create_clock -name ap_clk -period 10.000 [get_ports ap_clk]}
puts $fd {set_property HD.CLK_SRC BUFGCTRL_X0Y0 [get_ports ap_clk]}
close $fd
read_xdc $xdc
synth_design -top alignment_stream -part xc7z020clg400-1 -mode out_of_context
opt_design
place_design
route_design
report_route_status -file [file join $out route_status.rpt]
report_utilization -file [file join $out utilization.rpt]
report_timing_summary -delay_type min_max -report_unconstrained -file [file join $out timing.rpt]
foreach {kind delay} {setup max hold min} {
    set clock [get_clocks ap_clk]
    set path [get_timing_paths -from $clock -to $clock -delay_type $delay -max_paths 1]
    if {![llength $path]} {error "No internal $kind path found"}
    set slack [get_property SLACK $path]
    puts "M03 routed $kind slack: $slack ns"
    if {![string is double -strict $slack] || $slack < 0} {error "M03 $kind timing failed"}
}
puts "PASS: M03 internal timing at 100 MHz"
