# Receiver measurements

[Project](../README.md) · [Report excerpts](evidence.md) · [Verification plan](../plans/testbench.md) · [Reproduce](../REPRODUCE.md)

The connected M03 → M06 design processed a nominal capture in roughly half the available record period. The 96-tap interpolation loop sets the output rate. The combiner can accept a pair every clock, so it adds only 12 clocks after the last aligned pair in the stalled replay test.

## Targets and their sources

| Goal | Basis | Outcome |
| --- | --- | --- |
| Accept a 1,536-pair record every 2.62144 ms | The [original plan](../plans/initial_plan.md) specifies 585,937.5 pairs/s. At 100 MHz this allows 512/3 clocks per input pair, or **262,144 clocks** per record. The [RTL bench](../blocks/alignment/tb_alignment.sv) checks that bound. | The next configuration started after **131,970 clocks** with stalls. This leaves 130,174 clocks for the nominal case. |
| Meet a 10 ns clock | The 100 MHz PL target in the plan drives the [M03](../blocks/alignment/run.tcl), [M06](../blocks/weighted_combiner/run.tcl), [CORDIC](../blocks/cordic/run.tcl) and [FFT](../blocks/fft/run.tcl) constraints. | All four HLS period estimates fit with 2.70 ns uncertainty. Both independently routed replay blocks have positive setup and hold slack. |
| Start one iteration per clock on the streaming and tap loops | The `PIPELINE II=1` requests in the [architecture table](../plans/modules.md) match the one-word stream ports and the single sample read per FIR tap. | All requested loops achieved II = 1. Producing an aligned pair still takes 96 taps plus overhead. |
| Fit the replay kernels within half of each device resource | The `Available` rows in the [HLS reports](evidence.md) give the device capacity. For this evaluation, reserve half for acquisition, control and interconnect. The original plan left the numerical allocation open. | Combined HLS estimates for M03 and M06 fit all four allocations. The separate FFT dominates total LUT use. |

## Replay timing

The [M03 and chain logs](evidence.md#alignment-and-connected-residual-path) show frame ID 1. Its 1,536 raw pairs begin at index 913. Advancing branch 2 by 266.4696 samples and requiring full FIR support leaves 1,222 aligned outputs. See the [index calculation](../blocks/alignment/README.md).

| RTL experiment | First input to first aligned pair | Mean / max aligned spacing | Configuration to last accepted output, inclusive | Next configuration starts after |
| --- | ---: | ---: | ---: | ---: |
| M03, continuous | 1,656 | 106 / 106 | 131,508 | 131,550 |
| M03, source gaps and sink stalls | 2,076 | 106.00 / 115 | 131,932 | 131,970 |
| M03 → M06, source gaps and residual stalls | 2,077 | 106 / 106 | **131,940** | **131,970** |

All entries are clock cycles. The first two rows end at aligned TLAST. The third ends at residual TLAST. Configuration takes 422 clocks to reach START. In the third row, START to the last aligned pair takes 131,505 clocks, followed by 12 more clocks to the residual. The inclusive count is 422 + 131,505 + 12 + 1. The next launch also includes host polling and draining.

The first-to-second start interval uses **50.34%** of the record period. Its equivalent rate is 1,536 × 100 MHz / 131,970 = **1.164 million raw pairs/s**, or 1,222 × 100 MHz / 131,970 = **0.926 million residuals/s**. This measures one configuration interval with a buffered source. A live system would need upstream storage during emission. The test excludes capture from an ADC, DMA, processor execution, new coefficient computation and the acquisition search. Longer stalls or other frame sizes can change the rate.

## Functional evidence

The [test plan](../plans/testbench.md) lists the checks and tolerances. Python tests the numerical models. C++ and RTL compare against integer reference codes, verify the expected number of words and check framing. Counts below refer to one pass through each test set.

| Test and source | Expected behavior | Observed result |
| --- | --- | --- |
| [CORDIC](evidence.md#cordic) | Complex error ≤ 3 output LSB versus ideal rotation. Preserve every packet. | Maximum 1.5692 LSB. All 1,156 words across six frames passed C and both RTL modes. |
| [FFT and IFFT](evidence.md#fft-and-ifft) | Emit 4,096 words for each of 16 transforms, including padded inputs. Recover both planted delay/Doppler peaks. | All 65,536 complex words matched in each RTL mode. Python recovered (+29, −17) and (−41, +13) in samples and record bins. |
| [M03](evidence.md#alignment-and-connected-residual-path) | Check 26 captures including rejected, empty and clipped cases. On three multitone fixtures require ≤ 5 LSB and ≥ 65 dB power reduction. | 18,000 raw pairs gave 3,246 aligned pairs. Worst analytic error 2.236 LSB, worst finite-FIR float/fixed error 2.193 LSB. Reduction 81.54, 85.20 and 82.82 dB. Half-sample white-noise gain 0.977133 vs predicted 0.977817, within 2%. |
| [Connected RTL](evidence.md#alignment-and-connected-residual-path) | One residual per accepted aligned pair and no residual on empty frames. Check status and stalled final words. | 13 nonempty frames produced 3,246 exact residuals. The other 13 produced none. Across the suite, 4,929 input gap clocks and 13 M03 output stall clocks exercised the link. |
| [M06 data and control](evidence.md#weighted-combiner) | Match both output components, clipping, metadata and counts. Preserve pending results under backpressure. | All 5,315 samples across 14 frames passed, including 432 intentionally clipped samples. AXI4-Lite shadow writes, completion and reset recovery passed. |
| [M06 independent fixture](evidence.md#weighted-combiner) | Predicted noise within 0.0001 of unity, measured noise within 8% of prediction and residual interference-to-noise ratio (INR) below −20 dB. | Predicted 1.000007, measured 0.983862, residual INR **−25.27 dB**. No clipping on this fixture. |

The multitone power reduction measures noiseless cancellation with fixed weights (+0.5, −0.5). The INR comes from a different [Python experiment](../blocks/weighted_combiner/combiner_golden.py) that trains weights on 1,222 prealigned noisy pairs, freezes them and tests independent signal, noise and mixed frames of 1,536 pairs each. The hardware checks those quantized fixtures. Neither measurement evaluates a hardware training engine.

## Loop and frame performance

The iteration latencies and initiation intervals come from `csynth.rpt` or the FFT adapter reports. Effective rates divide the total output count by the measured clocks at 100 MHz. They include gaps in the corresponding test. Peak rates assume a ready downstream interface.

| Block and reports | HLS iteration latency / achieved II, clocks | Continuous RTL | Stalled RTL |
| --- | --- | --- | --- |
| [CORDIC](evidence.md#cordic) | `samples` 14 / 1, peak 100 M rotations/s | 1,156 words in 1,173 clocks, 98.55 M/s | 1,490 clocks, 77.58 M/s |
| [FFT/IFFT](evidence.md#fft-and-ifft) | Read 2 / 1, write 4 / 1 | 12,767–14,451 clocks per transform, 29.29 M output words/s | 14,155–15,797 clocks, 26.69 M/s |
| [M03](evidence.md#alignment-and-connected-residual-path) | Tap load 2 / 1, capture 13 / 1, FIR 6 / 1. Outer `emit` 108 clocks, unpipelined. | One aligned pair per 106 clocks during emission | Up to 115 clocks between nominal outputs with direct sink stalls |
| [M06](evidence.md#weighted-combiner) | `samples` 5 / 1, peak 100 M pairs/s | 5,315 words in 5,428 clocks, 97.92 M/s | 7,676 clocks, 69.24 M/s |

- The CORDIC transaction report shows 1,037 clocks for the continuous 1,024-word frame. Vitis overlaps transactions, so the total uses `Total Execution Time` rather than the sum of individual latencies.
- The FFT adapters use four depth-two input FIFOs and four depth-two output FIFOs. Vitis reports dataflow form warnings and an unknown top-level frame interval. The bench waits for both done and the last output before issuing another start. The 16 frames took 223,762 and 245,556 counted clocks respectively. A single transform fits one record interval. These measurements do not establish a full search rate or overlap between successive jobs.
- In M03 each FIR tap can start every clock, but the outer loop waits for the dot product and output write. The RTL spacing is the observed interval. The HLS iteration latency is a schedule estimate.
- M06 needed eight clocks from the first input handshake to the first output in both runs. The maximum within-frame output gap grew from one to 13 clocks with 942 data stall clocks and 55 status stall clocks across the run.

## HLS resource estimates

Each linked `*_csynth.rpt` reports the target part `xc7z020clg400-1`, estimated period and resources. Each estimate below plus 2.70 ns uncertainty fits the 10 ns period.

| Top or budget | Period (ns) | LUT | FF | DSP | BRAM_18K |
| --- | ---: | ---: | ---: | ---: | ---: |
| [CORDIC standalone](evidence.md#cordic) | 7.047 | 4,257 | 1,695 | 2 | 0 |
| [FFT/IFFT](evidence.md#fft-and-ifft) | 7.219 | 29,764 | 24,079 | 72 | 55 |
| [M03 including CORDIC](evidence.md#alignment-and-connected-residual-path) | 7.205 | 7,308 | 3,401 | 6 | 19 |
| [M06 stream core](evidence.md#weighted-combiner) | 6.646 | 652 | 844 | 8 | 0 |
| **M03 + M06 estimate** | — | **7,960** | **4,245** | **14** | **19** |
| Replay allocation | — | 26,600 | 53,200 | 110 | 140 |
| Replay plus one FFT | — | 37,724 | 28,324 | 86 | 74 |
| Device capacity | — | 53,200 | 106,400 | 220 | 280 |

The standalone rotation test top adds no separate hardware to M03. One FFT needs 56% of the LUTs, so a half-device replay allocation alone cannot guarantee room for the FFT. The actual replay estimate needs only 15%. Adding one FFT brings that to 71%, leaving 15,476 LUTs before the M06 processor wrapper, DMA and interconnect. Only a combined implementation could establish placement and timing for the full system.

## Routed timing and area

Independent Vivado out-of-context runs constrained the internal clock to 10 ns. Each row links to the extracted `timing.rpt`, `route_status.rpt`, `utilization.rpt` and Tcl timing checks. The acceptance criteria were complete routing, zero routing errors and nonnegative worst setup and hold slack.

| Implemented top | Setup slack | Hold slack | Fully routed nets | LUT | FF | DSP | RAM tiles |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| [M03 alignment_stream](evidence.md#alignment-and-connected-residual-path) | +1.475 ns | +0.032 ns | 4,430 / 4,430 | 2,825 | 2,400 | 5 | 9.5 |
| [M06 combiner_control](evidence.md#weighted-combiner) | +3.255 ns | +0.104 ns | 2,108 / 2,108 | 773 | 1,530 | 8 | 0 |

Both runs passed. The tightest M03 setup path lies inside capture and ends at the rotated y coordinate. Its 8.459 ns data delay includes 4.955 ns of logic and 3.504 ns of routing. The serial FIR sets replay throughput even though the capture path limits the clock. In M06 the worst path runs from the configuration register slice's state to its data register. Routing accounts for 5.958 ns of its 6.673 ns delay.

Vivado counts 36 Kb RAM tiles, so 9.5 tiles equal 19 BRAM_18K units. Logic optimization changes the HLS estimates. The M06 implementation also includes the [AXI4-Lite control wrapper](../blocks/weighted_combiner/combiner_control.sv). These two runs cover internal register paths only. Input and output delays are unspecified in the standalone constraints. The FFT and standalone CORDIC have HLS estimates only. The connected design was simulated in RTL, with no board timing or integrated routing claim.
