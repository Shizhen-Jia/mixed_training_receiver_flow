# Verification plan and pass criteria

[Project](../README.md) · [Execution](../REPRODUCE.md) · [Results](../results/README.md)

## What constitutes a pass

Each Python model writes deterministic input and expected output codes. Compare real-valued algorithms with a numerical tolerance because quantization changes the result. Once Python fixes those integer codes, C++ and RTL have **zero** tolerance for a different code, count, order, TLAST, output byte mask or checked status field. The input values include boundary cases that exercise signs, saturation and binary points. A partial matching prefix cannot pass.

| Block | Numerical check and scenarios | Digital checks |
| --- | --- | --- |
| [Rotation reference](../blocks/cordic/cordic_golden.py) | Complex Euclidean distance from ideal rotation ≤ 3 output LSB. Two one-word calls, an eight-point derotation, ±1/16-turn shifts, 120 boundary cases and 1,024 pseudorandom words. | [C++ bench](../blocks/cordic/tb_cordic.cpp) checks full sign extension, masks, frame boundaries and exhausted streams. Vitis reuses it for continuous and random-stall RTL co-simulation. |
| [Transform reference](../blocks/fft/fft_golden.py) | Compare with NumPy in unnormalized output codes, absolute tolerance 2,048 plus relative tolerance 0.0002. Check two tone peaks. Each lag of a scaled FFT correlation must agree with direct correlation within 0.003 times branch-1 energy and recover the planted winner. | [C++](../blocks/fft/tb_fft.cpp) and [RTL](../blocks/fft/tb_fft.sv) check all 4,096 outputs per burst, including a single zero, a three-sample inverse, full transforms and padded records. The RTL bench checks stability under stalls and times out after 100,000 cycles per frame. |
| [Alignment reference](../blocks/alignment/alignment_golden.py) | Compare against both known multitone alignment and a floating finite FIR within 5 complex LSB. Require ≥65 dB improvement for the noiseless fixed-weight test, identical overlapping replay and FIR white-noise gain within 2% of the coefficient prediction. | [C++](../blocks/alignment/tb_alignment.cpp) also feeds M06. [RTL](../blocks/alignment/tb_alignment.sv) writes the generated AXI4-Lite map and checks each aligned transfer and all four result fields. Cases include both ±600 delays, one-word output, invalid windows, short/long frames, bad masks, epoch overflow, clipping, source gaps and reset during capture. |
| [Combiner reference](../blocks/weighted_combiner/combiner_golden.py) | Independent complex arithmetic checks the integer implementation. Exercise conjugation, zero weights, half-LSB ties and both rails. Require predicted noise within 0.0001 of unity, measured noise within 8% of prediction and residual INR below −20 dB on the held-out fixture. | [C++](../blocks/weighted_combiner/tb_combiner.cpp) and [RTL](../blocks/weighted_combiner/tb_combiner.sv) check samples and one status per frame. [AXI4-Lite tests](../blocks/weighted_combiner/tb_combiner_control.sv) cover separate address/data arrival, byte enables, shadow writes, start rejection, ACK and mid-frame reset. |

### CORDIC negative control

After C simulation, the generated `cordic_prj/solution1/csim/build/csim.exe` returned 0 with the original 1,156-word vector file. In a temporary copy, changing the first data row from `0 0 0 0 0` to `0 0 0 1 0` raises only the expected I output by one LSB. Passing the copy as the executable's sole argument returned 1. The [C++ comparator](../blocks/cordic/tb_cordic.cpp) located the injected error immediately.

```text
Mismatch at frame 0, sample 0: expected IQ 1 0, got 0 0, TLAST 1
```

This was a separate diagnostic run. The automated regression uses the original vectors throughout.

### Independent checks at the handoff

The [connected test](../blocks/alignment/alignment_chain_check.sv) instantiates the actual synthesized M06 core. The M03 bench independently checks each of the four aligned slots against Python. The chain checker queues an expected residual from the actual accepted pair. With weights (+0.5, −0.5) the expected integer residual is (branch1 − branch2) × 2¹² for each component, because 28 − 15 − 1 = 12. This check bypasses the HLS multiplier implementation.

The sink stalls the final residual for at least four clocks. The bench checks stability, order, TLAST, the returned first index, configuration ID, count and clipping status. It waits for the queue to drain and compares actual residual and frame counts to M03's counts. A watchdog fails a stalled alignment simulation. The two unit benches separately exercise AXI4-Lite control. The connected test does not instantiate a processor or DMA.

### Measurement boundaries

- Timing target and device come from each `run.tcl`. The loop rows of `csynth.rpt` and the FFT adapter reports give II and iteration latency. The top `*_csynth.rpt` gives estimated clock and resources. A question mark is an unknown bound.
- CORDIC uses transaction latencies from Vitis. FFT counts driven clock cycles until both done and the final output. M06 counts cycles through completion of its stream tests, including status stalls.
- M03 timestamps the start of register loading, START write, first accepted input, first and last accepted aligned pair, and start of the next configuration. The chain also timestamps the final residual handshake. Endpoint differences give intervals. Inclusive durations add one clock.
- The [M03](../blocks/alignment/implement.tcl) and [M06](../blocks/weighted_combiner/implement.tcl) out-of-context runs check internal setup and hold after routing. Within each run the design must have a timed path in each direction and nonnegative slack. The [evaluation](../results/README.md) gives the target derivations, counts and boundaries.
