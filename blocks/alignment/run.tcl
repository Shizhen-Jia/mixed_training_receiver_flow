# alignment_build.py runs this script in build/, beside vectors.txt.
set src [file dirname [file normalize [info script]]]
set through $::env(ALIGNMENT_THROUGH)
set vectors [list [file normalize vectors.txt]]

open_project alignment_prj
set_top alignment_stream
add_files [file join $src alignment.cpp]
add_files [file join $src .. cordic cordic.cpp]
add_files -tb [file join $src tb_alignment.cpp]
add_files -tb [file join $src .. weighted_combiner combiner.cpp]
open_solution solution1 -flow_target vivado
set_part xc7z020clg400-1
create_clock -period 10

csim_design -argv $vectors
if {$through ne "csim"} { csynth_design }
exit
