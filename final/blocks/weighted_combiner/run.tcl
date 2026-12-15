# combiner_build.py runs this script in build/, beside the Python test vectors.
set src [file dirname [file normalize [info script]]]
set through $::env(COMBINER_THROUGH)
set vectors [list [file normalize vectors.txt]]

open_project combiner_prj
set_top weighted_combiner_stream
add_files [file join $src combiner.cpp]
add_files -tb [file join $src tb_combiner.cpp]
open_solution solution1 -flow_target vivado
set_part xc7z020clg400-1
create_clock -period 10

csim_design -argv $vectors
if {$through ne "csim"} { csynth_design }
exit
