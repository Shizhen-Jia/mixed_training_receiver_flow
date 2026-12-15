# Architecture and host integration

[Project overview](../README.md) · [Verification plan](testbench.md) · [Measurements](../results/README.md)

## What runs together

The validated connection is a two-stage hardware data path. The host supplies one fixed alignment and one matching weight set. For a common waveform with different delays and complex gains, alignment first makes the samples comparable. The weighted sum can then suppress their common component. The diagram uses the same connections as the [SystemVerilog chain bench](../blocks/alignment/alignment_chain_check.sv).

```text
             AXI4-Lite writes: epoch, delay, phase, 96 coefficients
                                      |
64-bit paired capture                 v
  R1, R2 ----> M03  capture R1 and derotate R2 with CORDIC
                    |                              |
                 4096 x 32 RAM                4096 x 34 RAM
                    |                              |
                 read R1[n]                96-tap interpolator
                    |                              |
                    +-------- pack z1, z2 ---------+
                                      |
                          128-bit AXI4-Stream
                                      v
192-bit configuration ---> M06  conjugate multiply and add ---> 64-bit residual
                                      |
                               128-bit status

Independent acquisition test
  64-bit samples ---> read/pad ---> 4-lane FFT ---> interleave ---> 64-bit bins
```

The CORDIC arithmetic is part of M03. Its standalone AXI top only exists for independent use and verification. The FFT can be invoked for either transform direction. The Python correlation experiment supplies test inputs and scores the results. No direct FFT-to-M03 hardware connection is required for replay.

## Interface index

The data links use a common 100 MHz clock in simulation. Each rising edge with TVALID and TREADY high transfers one beat. The producer must hold payload and qualifiers while TVALID is high and TREADY is low. Full-width TKEEP and TSTRB apply on all sample links. TLAST accompanies exactly the last sample. Configuration and status tokens use separate ready/valid channels.

| Block and interface detail | Work per invocation | Startup and completion |
| --- | --- | --- |
| [CORDIC](../blocks/cordic/README.md) | Rotate one complex sample per word using its own 24-bit phase. 64 bits in, 64 bits out. | Start once, read through TLAST and forward it on the matching sample. |
| [FFT/IFFT](../blocks/fft/README.md) | Transform a 1–4,096-word packet into 4,096 bins or time samples. Both sides are 64 bits. | Hold inverse stable, start once, pad after input TLAST, drain through bin 4,095. |
| [M03](../blocks/alignment/README.md) | One 64-bit paired capture produces zero or more 128-bit aligned words and one four-word result. | Load AXI4-Lite configuration, start, capture through TLAST, check support and emit. Check done and read the result even for empty frames. |
| [M06](../blocks/weighted_combiner/README.md) | One 192-bit descriptor and K aligned pairs produce K residuals and one 128-bit status. K must be positive. | Start, accept descriptor, consume through TLAST, return count and flags. The optional AXI4-Lite wrapper also waits for the last residual handshake. |

There is no external memory master on these kernels. A host or DMA can supply and drain streams. The XSim benches play those roles. The measured boundary excludes DDR arbitration, host software and external I/O timing.

## Replay sequence and backpressure

1. Use [make_config](../blocks/alignment/alignment_golden.py) to calculate the phase increment, integer advance and coefficient codes. Compute the retained interval before starting. Reserve an output sink for that interval. A nominal 1,536-pair input occupies 12,288 bytes. Its 1,222 aligned words carry 19,552 bytes internally and its final residual uses 9,776 bytes.
2. The host writes M03 while idle. It keeps the descriptor stable through completion. M03 captures the reference and corrected samples into separate memories. On each accepted input the phase advances once. No accumulation occurs for idle clock cycles.
3. M03 time-shares a pair of MACs over 96 taps. Its single-bank storage serializes capture and emission. A second bank could overlap different captures with computation but would duplicate the sample storage. The measured single-bank replay already finishes inside one nominal record interval. Rejecting incomplete records before the first output is also useful.
4. M06 consumes each aligned pair as M03 emits it. The modules overlap within that frame. The test harness supplies the expected absolute first index and ID as host metadata, starts M06 on the first valid output, and supplies weights (+0.5, −0.5). A rejected or empty capture cannot trigger an orphan M06 call. M03 does not send a metadata word on the sample stream.
5. M06 can accept one pair per cycle while M03 delivers about one every 106 cycles. If residual delivery blocks long enough to fill the M06 pipeline, M06 deasserts ready and M03 holds its current transfer. The bench waits for residual TLAST, status acceptance and done. It independently verifies both frame counts before moving on.

The [processor wrapper](../blocks/weighted_combiner/combiner_control.sv) is a separate tested way to control M06. It replaces the descriptor and status drivers with shadow registers and a result acknowledgment. Its register transactions are outside the connected test. A host using that wrapper must coordinate its start with a nonempty M03 result and reset pending downstream work if a capture fails.

## Parallelism and limits

| Design decision | Why this schedule works | Evidence in source |
| --- | --- | --- |
| Cut the CORDIC dependence chain across clocks | Each direction depends on the previous residual. The coordinate updates use the old values in parallel. Full unrolling fixes shifts and complete partitioning supplies all angles without an arbitrated ROM. | [micro_rotate and samples](../blocks/cordic/cordic.cpp) |
| Overlap transform tasks | Eight independent lane FIFOs let the read adapter, transform and write adapter exchange samples under DATAFLOW. The external links each transfer one word per beat. A lane count of four does not imply four AXI beats per clock. | [fft_stream](../blocks/fft/fft.cpp) |
| Bank by branch and reuse each coefficient | A single tap consumes one packed branch-2 read and one local coefficient shared across I and Q. Branch 1 needs one read per output. Only the inner tap loop requests II = 1 in the emission stage. | [BIND_STORAGE and fir](../blocks/alignment/alignment.cpp) |
| Broadcast weights across the frame | All components arrive together. Independent branch products feed a balanced sum and final round/saturate step. A single stream loop avoids a second frame buffer. | [weighted_sum and samples](../blocks/weighted_combiner/combiner.cpp) |

The [report rows](../results/evidence.md) distinguish latency of a loop iteration, interval between starts and externally observed completion time.
