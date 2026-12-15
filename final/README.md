# Two-branch interference cancellation on FPGA

**Hardware Design final project · SJ00425 · Zynq-7020 · 100 MHz target**

Two antennas receive copies of the same interfering signal at different times and frequencies. Given a delay, a Doppler correction and complex weights, this hardware aligns the recordings and computes a residual. Matching the two copies allows the weighted sum to cancel the interference.

The connected RTL test took **131,940 clocks (1.3194 ms)** from the first configuration transaction to acceptance of the last residual for a 1,536-pair capture with stalls. The next configuration began **131,970 clocks** after the first, within the **262,144-clock** record period. The test checked all **3,246 residuals** across 26 captures, including 13 that correctly produced no output. [Timing, accuracy and resource budgets](results/README.md) · [Report excerpts](results/evidence.md)

## Hardware and interfaces

The host supplies configuration and streams paired samples. M03 derotates the second branch during capture, interpolates it at the reference times and emits only pairs with full filter support. M06 consumes those pairs as they become available. It computes `conj(w1) × z1 + conj(w2) × z2` and reports the count and clipping status. The [architecture and host sequence](plans/modules.md) show how the stages overlap and where backpressure applies.

| Block | Interface and design | Implementation | Main evidence |
| --- | --- | --- | --- |
| M03 alignment | [AXI4-Lite map, timing and FIR window](blocks/alignment/README.md) | [HLS](blocks/alignment/alignment.cpp) · [Connected RTL test](blocks/alignment/alignment_chain_check.sv) | [Standalone and connected runs](results/evidence.md#alignment-and-connected-residual-path) |
| M06 weighted combiner | [Weights, sample format and status](blocks/weighted_combiner/README.md) | [HLS](blocks/weighted_combiner/combiner.cpp) · [Control RTL](blocks/weighted_combiner/combiner_control.sv) | [Data and control tests](results/evidence.md#weighted-combiner) |
| CORDIC | [Phase convention and 16-step rotation](blocks/cordic/README.md) | [Shared arithmetic and standalone HLS top](blocks/cordic/cordic.cpp) | [C/RTL co-simulation](results/evidence.md#cordic) |
| FFT/IFFT | [Packet format, scaling and lane dataflow](blocks/fft/README.md) | [HLS adapters around the library FFT](blocks/fft/fft.cpp) | [Transform and correlation tests](results/evidence.md#fft-and-ifft) |

## Scope and verification

The four block directories here contain the entire course implementation. The CORDIC also runs inside M03. The FFT/IFFT is tested independently for acquisition. Python supplies the reference models, correlation experiment and a separate weight-training fixture. The connected RTL experiment uses fixed weights. Processor software, a full acquisition and tracking controller, DMA and board deployment are outside this scope.

- [Verification plan](plans/testbench.md) defines the numerical limits, exact word comparisons, packet counts, error cases and timing boundaries.
- [Evaluation](results/README.md) compares measurements with goals. [Evidence](results/evidence.md) preserves the relevant lines from each simulation, synthesis and implementation report.
- [Milestones and scope changes](plans/milestones.md) explain the differences from the [original proposal](plans/initial_plan.md). [References](references.md) identify the algorithm and library sources.

## Reproduce the results

Run `python run.py --through pysim` from this directory after installing the [dependencies](requirements.txt). For the full tool flow, follow [REPRODUCE.md](REPRODUCE.md), then run `python run.py --through impl` and `python collect.py`. The [test runner](run.py) generates vectors and launches the tools. The [report collector](collect.py) checks for required evidence and regenerates the excerpts. No source from the parent project is needed.
