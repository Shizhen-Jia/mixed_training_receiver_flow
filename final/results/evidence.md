# Simulation and synthesis excerpts

These are selected lines from the named local reports. The paths start at the project directory. [collect.py](../collect.py) strips outer whitespace and omits build chatter. The [evaluation](README.md) interprets the results.

## CORDIC

### `blocks/cordic/build/cordic_prj/solution1/csim/report/cordic_stream_csim.log`

```text
PASS: 6 frames, 1156 samples
INFO: [SIM 1] CSim done with 0 errors.
```

### `blocks/cordic/build/cordic_prj/solution1/syn/report/cordic_stream_csynth.rpt`

```text
* Date:           Tue Dec 15 17:06:29 2026
* Version:        2025.1.1 (Build 6214317 on Sep 11 2025)
* Target device:  xc7z020-clg400-1
|  Clock |  Target  | Estimated| Uncertainty|
|ap_clk  |  10.00 ns|  7.047 ns|     2.70 ns|
|       Name      | BRAM_18K| DSP |   FF   |  LUT  | URAM|
|Total            |        0|    2|    1695|   4257|    0|
|Available        |      280|  220|  106400|  53200|    0|
```

### `blocks/cordic/build/cordic_prj/solution1/syn/report/csynth.rpt`

```text
|     Modules     | Issue|      |    Latency    | Iteration|         | Trip |          |      |         |           |           |     |
|     & Loops     | Type | Slack| (cycles)| (ns)|  Latency | Interval| Count| Pipelined| BRAM |   DSP   |     FF    |    LUT    | URAM|
| o samples       |     -|  7.30|        -|    -|        14|        1|     -|       yes|     -|        -|          -|          -|    -|
```

### `blocks/cordic/build/cosim.log`

```text
1156 samples, max complex error 1.5692 output LSB
PASS: 6 frames, 1156 samples
INFO: [COSIM 212-1000] *** C/RTL co-simulation finished: PASS ***
```

### `blocks/cordic/build/cosim/cordic_stream_cosim.rpt`

```text
|          |          |             Latency(Clock Cycles)             |              Interval(Clock Cycles)           | Total Execution Time |
+   RTL    +  Status  +-----------------------------------------------+-----------------------------------------------+    (Clock Cycles)    +
|          |          |      min      |      avg      |      max      |      min      |      avg      |      max      |                      |
|   Verilog|      Pass|             16|            207|           1037|              1|             27|            121|                  1173|
```

### `blocks/cordic/build/cosim/result.transaction.rpt`

```text
latency        interval
transaction       0:              17               1
transaction       1:              17               2
transaction       2:              23               9
transaction       3:              16               3
transaction       4:             134             121
transaction       5:            1037               x
```

### `blocks/cordic/build/cosim_stall.log`

```text
1156 samples, max complex error 1.5692 output LSB
PASS: 6 frames, 1156 samples
INFO: [COSIM 212-1000] *** C/RTL co-simulation finished: PASS ***
```

### `blocks/cordic/build/cosim_stall/cordic_stream_cosim.rpt`

```text
|          |          |             Latency(Clock Cycles)             |              Interval(Clock Cycles)           | Total Execution Time |
+   RTL    +  Status  +-----------------------------------------------+-----------------------------------------------+    (Clock Cycles)    +
|          |          |      min      |      avg      |      max      |      min      |      avg      |      max      |                      |
|   Verilog|      Pass|             16|            261|           1324|              2|             33|            149|                  1490|
```

### `blocks/cordic/build/cosim_stall/result.transaction.rpt`

```text
latency        interval
transaction       0:              16               2
transaction       1:              17               2
transaction       2:              25               9
transaction       3:              20               4
transaction       4:             165             149
transaction       5:            1324               x
```

## FFT and IFFT

### `blocks/fft/build/fft_prj/solution1/csim/report/fft_stream_csim.log`

```text
PASS: 16 frames, all IQ codes and sidebands matched
INFO: [SIM 1] CSim done with 0 errors.
```

### `blocks/fft/build/fft_prj/solution1/syn/report/fft_stream_csynth.rpt`

```text
* Date:           Tue Dec 15 17:23:34 2026
* Version:        2025.1.1 (Build 6214317 on Sep 11 2025)
* Target device:  xc7z020-clg400-1
|  Clock |  Target  | Estimated| Uncertainty|
|ap_clk  |  10.00 ns|  7.219 ns|     2.70 ns|
|  Latency (cycles) |  Latency (absolute) |  Interval | Pipeline |
|        ?|        ?|         ?|         ?|    ?|    ?|  dataflow|
|read_frame_U0                            |read_frame                              |     4098|     4098|  40.980 us|  40.980 us|  4096|  4096|  loop auto-rewind stp (delay=0 clock cycles(s))|
|vitis_fft_task_4096_17_2_18_2_0_0_30_U0  |vitis_fft_task_4096_17_2_18_2_0_0_30_s  |        ?|        ?|          ?|          ?|     ?|     ?|                                        dataflow|
|write_frame_U0                           |write_frame                             |     4100|     4100|  41.000 us|  41.000 us|  4096|  4096|  loop auto-rewind stp (delay=0 clock cycles(s))|
|       Name      | BRAM_18K| DSP |   FF   |  LUT  | URAM|
|Total            |       55|   72|   24079|  29764|    0|
|Available        |      280|  220|  106400|  53200|    0|
|      Name     | BRAM_18K| FF | LUT| URAM| Depth| Bits| Size:D*B|
|in_lanes_1_U   |        0|  99|   0|    -|     2|   34|       68|
|in_lanes_2_U   |        0|  99|   0|    -|     2|   34|       68|
|in_lanes_3_U   |        0|  99|   0|    -|     2|   34|       68|
|in_lanes_U     |        0|  99|   0|    -|     2|   34|       68|
|out_lanes_1_U  |        0|  99|   0|    -|     2|   60|      120|
|out_lanes_2_U  |        0|  99|   0|    -|     2|   60|      120|
|out_lanes_3_U  |        0|  99|   0|    -|     2|   60|      120|
|out_lanes_U    |        0|  99|   0|    -|     2|   60|      120|
```

### `blocks/fft/build/fft_prj/solution1/syn/report/read_frame_csynth.rpt`

```text
|                   |  Latency (cycles) | Iteration|  Initiation Interval  | Trip |          |
|     Loop Name     |   min   |   max   |  Latency |  achieved |   target  | Count| Pipelined|
|- VITIS_LOOP_11_1  |     4096|     4096|         2|          1|          1|  4096|       yes|
```

### `blocks/fft/build/fft_prj/solution1/syn/report/write_frame_csynth.rpt`

```text
|                   |  Latency (cycles) | Iteration|  Initiation Interval  | Trip |          |
|     Loop Name     |   min   |   max   |  Latency |  achieved |   target  | Count| Pipelined|
|- VITIS_LOOP_29_1  |     4098|     4098|         4|          1|          1|  4096|       yes|
```

### `blocks/fft/build/cosim.log`

```text
M01 PASS: delay +29, Doppler -17 record-bins
M01 PASS: delay -41, Doppler +13 record-bins
PASS: 16 frames, 65536 expected outputs
WARNING: [HLS 200-471] Dataflow form checks found 9 issue(s) in file ../fft.cpp
```

### `blocks/fft/build/rtl/fft_sim.log`

```text
Frame 0: 1 input, 4096 output, 12767 cycles
Frame 1: 3 input, 4096 output, 13875 cycles
Frame 2: 4096 input, 4096 output, 14451 cycles
Frame 3: 1536 input, 4096 output, 13709 cycles
Frame 4: 1536 input, 4096 output, 14451 cycles
Frame 5: 4096 input, 4096 output, 13709 cycles
Frame 6: 1536 input, 4096 output, 14451 cycles
Frame 7: 4096 input, 4096 output, 13709 cycles
Frame 8: 1536 input, 4096 output, 14451 cycles
Frame 9: 4096 input, 4096 output, 13709 cycles
Frame 10: 1536 input, 4096 output, 14451 cycles
Frame 11: 4096 input, 4096 output, 13709 cycles
Frame 12: 1536 input, 4096 output, 14451 cycles
Frame 13: 4096 input, 4096 output, 13709 cycles
Frame 14: 1536 input, 4096 output, 14451 cycles
Frame 15: 4096 input, 4096 output, 13709 cycles
PASS: RTL matched 16 frames
```

Derived from the 16 rows above, 65,536 outputs in 223,762 counted cycles. Range 12,767 to 14,451 cycles per transform.

### `blocks/fft/build/rtl/fft_stall.log`

```text
Frame 0: 1 input, 4096 output, 14155 cycles
Frame 1: 3 input, 4096 output, 15797 cycles
Frame 2: 4096 input, 4096 output, 15773 cycles
Frame 3: 1536 input, 4096 output, 15699 cycles
Frame 4: 1536 input, 4096 output, 15208 cycles
Frame 5: 4096 input, 4096 output, 15378 cycles
Frame 6: 1536 input, 4096 output, 15365 cycles
Frame 7: 4096 input, 4096 output, 15515 cycles
Frame 8: 1536 input, 4096 output, 15171 cycles
Frame 9: 4096 input, 4096 output, 15374 cycles
Frame 10: 1536 input, 4096 output, 15339 cycles
Frame 11: 4096 input, 4096 output, 15403 cycles
Frame 12: 1536 input, 4096 output, 15376 cycles
Frame 13: 4096 input, 4096 output, 15327 cycles
Frame 14: 1536 input, 4096 output, 15332 cycles
Frame 15: 4096 input, 4096 output, 15344 cycles
PASS: RTL matched 16 frames
```

Derived from the 16 rows above, 65,536 outputs in 245,556 counted cycles. Range 14,155 to 15,797 cycles per transform.

## Weighted combiner

### `blocks/weighted_combiner/build/combiner_prj/solution1/csim/report/weighted_combiner_stream_csim.log`

```text
PASS: 14 frames, 5315 samples
INFO: [SIM 1] CSim done with 0 errors.
```

### `blocks/weighted_combiner/build/combiner_prj/solution1/syn/report/weighted_combiner_stream_csynth.rpt`

```text
* Date:           Tue Dec 15 17:07:03 2026
* Version:        2025.1.1 (Build 6214317 on Sep 11 2025)
* Target device:  xc7z020-clg400-1
|  Clock |  Target  | Estimated| Uncertainty|
|ap_clk  |  10.00 ns|  6.646 ns|     2.70 ns|
|       Name      | BRAM_18K| DSP |   FF   |  LUT  | URAM|
|Total            |        0|    8|     844|    652|    0|
|Available        |      280|  220|  106400|  53200|    0|
```

### `blocks/weighted_combiner/build/combiner_prj/solution1/syn/report/csynth.rpt`

```text
|                    Modules                   | Issue|      |    Latency    | Iteration|         | Trip |          |      |        |           |          |     |
|                    & Loops                   | Type | Slack| (cycles)| (ns)|  Latency | Interval| Count| Pipelined| BRAM |   DSP  |     FF    |    LUT   | URAM|
|  o samples                                   |     -|  7.30|        -|    -|         5|        1|     -|       yes|     -|       -|          -|         -|    -|
```

### `blocks/weighted_combiner/build/cosim_stall.log`

```text
Independent test: predicted noise 1.000007, measured 0.983862, residual INR -25.27 dB (limits: predicted noise within 1e-4 of unity, measured within 8%, INR < -20 dB)
PASS: 14 frames, 5315 bit-exact samples, 432 clipped samples
```

### `blocks/weighted_combiner/build/rtl/tb_combiner.log`

```text
First input-to-output handshake 8 clocks; maximum within-frame output interval 1 clocks
PASS: RTL 14 frames, 5315 samples, 5428 cycles, 0 data stalls, 0 status stalls
```

### `blocks/weighted_combiner/build/rtl_stall/tb_combiner.log`

```text
First input-to-output handshake 8 clocks; maximum within-frame output interval 13 clocks
PASS: RTL 14 frames, 5315 samples, 7676 cycles, 942 data stalls, 55 status stalls
```

### `blocks/weighted_combiner/build/rtl/tb_combiner_control.log`

```text
PASS: AXI-Lite shadow commit, stalls, frame status and reset recovery
```

### `blocks/weighted_combiner/build/impl/timing.rpt`

```text
There are 0 register/latch pins with no clock.
There are 129 input ports with no input delay specified. (HIGH)
There are 122 ports with no output delay specified. (HIGH)
WNS(ns)      TNS(ns)  TNS Failing Endpoints  TNS Total Endpoints      WHS(ns)      THS(ns)  THS Failing Endpoints  THS Total Endpoints     WPWS(ns)     TPWS(ns)  TPWS Failing Endpoints  TPWS Total Endpoints
3.255        0.000                      0                 3456        0.104        0.000                      0                 3456        4.020        0.000                       0                  1540
Source:                 kernel/regslice_both_config_r_U/FSM_sequential_state_reg[0]/C
Destination:            kernel/regslice_both_config_r_U/data_p1_reg[41]/D
Data Path Delay:        6.673ns  (logic 0.715ns (10.715%)  route 5.958ns (89.285%))
```

### `blocks/weighted_combiner/build/impl/utilization.rpt`

```text
|          Site Type         | Used | Fixed | Prohibited | Available | Util% |
| Slice LUTs                 |  773 |     0 |          0 |     53200 |  1.45 |
| Slice Registers            | 1530 |     0 |          0 |    106400 |  1.44 |
| Block RAM Tile |    0 |     0 |          0 |       140 |  0.00 |
| DSPs           |    8 |     0 |          0 |       220 |  3.64 |
```

### `blocks/weighted_combiner/build/impl/route_status.rpt`

```text
# of routable nets..................... :        2108 :
# of fully routed nets............. :        2108 :
# of nets with routing errors.......... :           0 :
```

### `blocks/weighted_combiner/build/impl/route.log`

```text
M06 OOC setup slack: 3.255 ns
M06 OOC hold slack: 0.104 ns
PASS: M06 routed internal setup and hold timing at 100 MHz.
```

## Alignment and connected residual path

### `blocks/alignment/build/alignment_prj/solution1/csim/report/alignment_stream_csim.log`

```text
PASS: M03 26 frames, 3246 aligned pairs checked through M06
INFO: [SIM 1] CSim done with 0 errors.
```

### `blocks/alignment/build/alignment_prj/solution1/syn/report/alignment_stream_csynth.rpt`

```text
* Date:           Tue Dec 15 17:00:46 2026
* Version:        2025.1.1 (Build 6214317 on Sep 11 2025)
* Target device:  xc7z020-clg400-1
|  Clock |  Target  | Estimated| Uncertainty|
|ap_clk  |  10.00 ns|  7.205 ns|     2.70 ns|
|       Name      | BRAM_18K| DSP |   FF   |  LUT  | URAM|
|Total            |       19|    6|    3401|   7308|    0|
|Available        |      280|  220|  106400|  53200|    0|
|     Memory     |           Module           | BRAM_18K| FF| LUT| URAM| Words| Bits| Banks| W*Bits*Banks|
|coefficients_U  |coefficients_RAM_AUTO_1R1W  |        1|  0|   0|    0|    96|   18|     1|         1728|
|derotated_U     |derotated_RAM_1P_BRAM_1R1W  |        8|  0|   0|    0|  4096|   34|     1|       139264|
|reference_U     |reference_RAM_1P_BRAM_1R1W  |        8|  0|   0|    0|  4096|   32|     1|       131072|
```

### `blocks/alignment/build/alignment_prj/solution1/syn/report/csynth.rpt`

```text
|                 Modules                | Issue|      |       Latency       | Iteration|         | Trip |          |         |         |           |            |     |
|                 & Loops                | Type | Slack| (cycles)|    (ns)   |  Latency | Interval| Count| Pipelined|  BRAM   |   DSP   |     FF    |     LUT    | URAM|
|  o load_taps                           |     -|  7.30|       97|    970.000|         2|        1|    96|       yes|        -|        -|          -|           -|    -|
|  o capture                             |     -|  7.30|        -|          -|        13|        1|     -|       yes|        -|        -|          -|           -|    -|
| o emit                                 |     -|  7.30|   432108|  4.321e+06|       108|        -|  4001|        no|        -|        -|          -|           -|    -|
|   o fir                                |     -|  7.30|      100|  1.000e+03|         6|        1|    96|       yes|        -|        -|          -|           -|    -|
```

### `blocks/alignment/build/chain.log`

```text
White-noise FIR gain: predicted 0.977817, measured 0.977133 on 32008 retained samples
Multitone cfg 1: 2.236 max analytic error, 2.193 max float/fixed error (complex IQ LSB), 81.54 dB M06 residual power improvement
Multitone cfg 4: 1.414 max analytic error, 1.531 max float/fixed error (complex IQ LSB), 85.20 dB M06 residual power improvement
Multitone cfg 5: 1.414 max analytic error, 1.363 max float/fixed error (complex IQ LSB), 82.82 dB M06 residual power improvement
PASS: 26 frames, 18000 captured pairs, 3246 aligned pairs
```

### `blocks/alignment/build/rtl/alignment_regs.svh`

```text
localparam int REG_ADDR_WIDTH = 10;
localparam int REG_CONTROL = 'h0;
localparam int REG_LENGTH = 'h10;
localparam int REG_DELAY = 'h18;
localparam int REG_STEP = 'h20;
localparam int REG_ZERO = 'h28;
localparam int REG_EPOCH = 'h30;
localparam int REG_FIRST = 'h38;
localparam int REG_END = 'h40;
localparam int REG_VERSION = 'h48;
localparam int REG_GAP = 'h50;
localparam int REG_TAPS = 'h200;
localparam int REG_RESULT0 = 'h58;
localparam int REG_RESULT1 = 'h5c;
localparam int REG_RESULT2 = 'h60;
localparam int REG_RESULT3 = 'h64;
```

### `blocks/alignment/build/rtl/tb_alignment.log`

```text
Nominal frame id 1 outputs 1222 config-to-start 422 start-to-last 131085 first-input-to-last 131082 first-input-to-first-output 1656 mean-output-interval 106.00 max-interval 106 clocks
First-to-second configuration start interval 131550 clocks
PASS: RTL 26 frames, 3246 aligned pairs, 0 input gap clocks, 0 output stall clocks
```

### `blocks/alignment/build/rtl_stall/tb_alignment.log`

```text
Nominal frame id 1 outputs 1222 config-to-start 422 start-to-last 131509 first-input-to-last 131506 first-input-to-first-output 2076 mean-output-interval 106.00 max-interval 115 clocks
First-to-second configuration start interval 131970 clocks
PASS: RTL 26 frames, 3246 aligned pairs, 4929 input gap clocks, 1722 output stall clocks
```

### `blocks/alignment/build/rtl_chain_stall/tb_alignment.log`

```text
CHAIN nominal config-to-residual-last inclusive 131940 clocks, M06 tail 12 clocks
Nominal frame id 1 outputs 1222 config-to-start 422 start-to-last 131505 first-input-to-last 131502 first-input-to-first-output 2077 mean-output-interval 106.00 max-interval 106 clocks
First-to-second configuration start interval 131970 clocks
PASS: CHAIN 13 residual frames, 3246 residual words, 13 empty frames
PASS: RTL 26 frames, 3246 aligned pairs, 4929 input gap clocks, 13 output stall clocks
```

### `blocks/alignment/build/impl/timing.rpt`

```text
There are 0 register/latch pins with no clock.
There are 143 input ports with no input delay specified. (HIGH)
There are 201 ports with no output delay specified. (HIGH)
WNS(ns)      TNS(ns)  TNS Failing Endpoints  TNS Total Endpoints      WHS(ns)      THS(ns)  THS Failing Endpoints  THS Total Endpoints     WPWS(ns)     TPWS(ns)  TPWS Failing Endpoints  TPWS Total Endpoints
1.475        0.000                      0                 5372        0.032        0.000                      0                 5372        4.020        0.000                       0                  2446
Source:                 grp_alignment_stream_Pipeline_capture_fu_349/empty_56_reg_2824_reg[8]/C
Destination:            grp_alignment_stream_Pipeline_capture_fu_349/y_82_reg_2872_reg[24]/D
Data Path Delay:        8.459ns  (logic 4.955ns (58.578%)  route 3.504ns (41.422%))
```

### `blocks/alignment/build/impl/utilization.rpt`

```text
|          Site Type         | Used | Fixed | Prohibited | Available | Util% |
| Slice LUTs                 | 2825 |     0 |          0 |     53200 |  5.31 |
| Slice Registers            | 2400 |     0 |          0 |    106400 |  2.26 |
| Block RAM Tile    |  9.5 |     0 |          0 |       140 |  6.79 |
| DSPs           |    5 |     0 |          0 |       220 |  2.27 |
```

### `blocks/alignment/build/impl/route_status.rpt`

```text
# of routable nets..................... :        4430 :
# of fully routed nets............. :        4430 :
# of nets with routing errors.......... :           0 :
```

### `blocks/alignment/build/impl/route.log`

```text
M03 routed setup slack: 1.475 ns
M03 routed hold slack: 0.032 ns
PASS: M03 internal timing at 100 MHz
```

## Test vectors

SHA-256 of each generated file after normalizing CRLF to LF.

| File | SHA-256 |
| --- | --- |
| blocks/cordic/build/vectors.txt | fd3485c6b5ec03f17586549628ad2a837b492e6703d3b658200ea445a2280255 |
| blocks/fft/build/vectors.txt | 3aec4a047edba67beb9d1291054c95a8a4d94d3d52701e39363763355bb14ce7 |
| blocks/weighted_combiner/build/vectors.txt | 3a98f9ada42ad0e6517b17ed20cffe32860f5772d16e4496be7727fe9ebbacf3 |
| blocks/alignment/build/vectors.txt | 637d4429d023def8a0537698d636c1a38028c3417855c9c7001eb0c55271f7f6 |
