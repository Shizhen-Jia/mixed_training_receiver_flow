# fft_build.py starts Vitis in build/ and resolves both installed header paths.
set src [file dirname [file normalize [info script]]]
set through $::env(FFT_THROUGH)
set includes [list -I[file normalize $::env(FFT_WAVEFLOW_INCLUDE)] -I[file normalize $::env(FFT_VENDOR_INCLUDE)]]
set vectors [list [file normalize vectors.txt]]

open_project fft_prj
set_top fft_stream
add_files [file join $src fft.cpp] -cflags $includes
add_files -tb [file join $src tb_fft.cpp]
open_solution solution1 -flow_target vivado
set_part xc7z020clg400-1
create_clock -period 10

csim_design -argv $vectors
if {$through ne "csim"} { csynth_design }
exit
