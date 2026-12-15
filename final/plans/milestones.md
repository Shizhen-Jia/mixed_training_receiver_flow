# Implementation milestones and scope changes

[Final scope](../README.md) · [Historical proposal](initial_plan.md) · [Detailed test plan](testbench.md)

This is the dependency order for rebuilding the submitted hardware. The original plan described six algorithm stages and a larger processor-controlled system. The final project covers the four blocks below, including the connection of two synthesized kernels.

| Step | Smallest testable result | Exit check |
| --- | --- | --- |
| 1. Rotate one word | [CORDIC](../blocks/cordic/cordic.cpp) and a Python integer reference | Test one-word frames and all angle sectors before using the rotation in capture. |
| 2. Transform one packet | [FFT/IFFT](../blocks/fft/fft.cpp) around a library SSR FFT | Compare all bins in both directions and recover the signed correlation lags. This branch is independent of replay. |
| 3. Combine aligned pairs | [M06 arithmetic](../blocks/weighted_combiner/combiner.cpp) and [control](../blocks/weighted_combiner/combiner_control.sv) | Check signs with exact cancellation, then stress clipping, pending results and weight changes. |
| 4. Replay a capture | [M03](../blocks/alignment/alignment.cpp) with the same CORDIC function as step 1 | Check FIR support, absolute sample times, bad captures and bit-exact output. |
| 5. Connect the kernels | [M03–M06 RTL test](../blocks/alignment/alignment_chain_check.sv) | Count accepted residuals and completed frames, check status and time the final handshake under backpressure. |
| 6. Check physical feasibility | Independent Vivado runs for M03 and the controlled M06 top | Check routing, internal setup/hold and device utilization. |

## Changes from the proposal

- **Known settings at the replay boundary.** Supplying phase, delay and weights separates numerical and transport errors from estimation errors. The FFT test exercises coarse-search primitives. It does not implement a full search controller. Gradient refinement, covariance hardware and a deployed weight solver remain part of the larger research project. A two-by-two Python solver generates one M06 test fixture.
- **One capture bank per branch.** Buffering the whole frame in M03 permits signed lookahead and lets the kernel reject malformed captures before emitting any data. The replay interval leaves room for this serial capture phase. There is no separate ping-pong capture engine.
- **Frame metadata outside the sample payload.** The original interface sketch included an index and configuration ID with each pair. The implemented link carries only aligned I/Q with TLAST. A contiguous output interval lets the host reconstruct index k as first_index + k using the result and descriptor.
- **Direct replay link.** The bench connects M03 directly to M06 instead of routing to a training consumer. Standalone control tests and internal timing checks bound what was validated. Board integration, memory traffic and acquisition-to-cancellation latency remain unmeasured.
