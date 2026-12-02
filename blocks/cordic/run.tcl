# cordic_build.py starts Vitis in build/, beside vectors.txt.
set src [file dirname [file normalize [info script]]]
set through $::env(CORDIC_THROUGH)
set vectors [list [file normalize vectors.txt]]

open_project cordic_prj
set_top cordic_stream
add_files [file join $src cordic.cpp]
add_files -tb [file join $src tb_cordic.cpp]
open_solution solution1 -flow_target vivado
set_part xc7z020clg400-1
create_clock -period 10

csim_design -argv $vectors
if {$through ne "csim"} {
    csynth_design
}
if {$through in {cosim cosim_stall}} {
    set options {}
    if {$through eq "cosim_stall"} { lappend options -random_stall }
    cosim_design -rtl verilog -tool xsim -trace_level port -argv $vectors {*}$options
}
exit
