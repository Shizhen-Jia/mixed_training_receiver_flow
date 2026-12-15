# FFT/IFFT · 4,096-point transform

[Project](../../README.md) / [Wrapper](fft.cpp) / [Interface](fft.h) / [Reference](fft_golden.py)

`fft_stream` provides the complex transform needed for linear correlation. The wrapper handles padding, direction, numerical scaling and packet boundaries around WaveFlow's `vitis_fft_task`, which instantiates the AMD Vitis DSP L1 four-lane SSR FFT. The project uses that library for the butterfly network. The search and spectral products below run in the Python test.

## Packet and numeric contract

| Item | Contract |
| --- | --- |
| Control | Set the one-bit `ap_none` inverse input before `ap_start` and hold it until `ap_done`. One `ap_ctrl_hs` transaction per frame. |
| Input | 1–4,096 complex words in increasing index order. Only the last word asserts TLAST. The caller guarantees valid lengths, masks and framing. The wrapper locally appends zeros up to 4,096. |
| Output | Always 4,096 words in natural order. Only index 4,095 asserts TLAST. Count the final output handshake even if the kernel already reports done. |
| AXI4-Stream | Both ports use 64-bit TDATA, I in [31:0] and Q in [63:32], sign-extended in each slot. TKEEP and TSTRB are 0xFF. Stall by lowering TREADY. Hold the pending sample unchanged. |
| Input format | Signed 17-bit codes with 15 fractional bits. CORDIC output fits directly. Acquired 16-bit samples need sign extension into each slot. |
| Forward | Negative exponent, unscaled DFT. Divide signed 30-bit output codes by 2¹⁵. |
| Inverse | Positive exponent. Divide signed 30-bit output codes by 2²⁷ for 1/4,096 normalization. |

For x = I + jQ the swap S(x) = Q + jI = j conj(x). Swapping before and after a forward transform gives the positive-exponent sum. Interpreting the same output codes with 12 more fractional bits applies the inverse normalization without another shift or loss of precision. The core uses `ap_fixed<17,2>` inputs, `ap_fixed<18,2>` twiddles and `SSR_FFT_NO_SCALING`.

## Dataflow

`read_frame` distributes index n to lane n mod 4. `vitis_fft_task` consumes four separate streams and writes four others. `write_frame` interleaves the output lanes. Complete partitioning of both stream arrays makes the lane ports independent. `DATAFLOW` allows a task to proceed when its input and output FIFOs permit it. The adapters each request one transfer per cycle. The single 64-bit output still carries at most one complex sample per cycle. These FIFOs absorb short bursts only. A stalled consumer may eventually stop upstream production.

The top-level synthesis report leaves the frame interval unspecified. The [XSim bench](tb_fft.sv) waits for completion and the last accepted bin before starting the next frame. [Frame times](../../results/README.md) measure serialized invocations and include fill, drain and any stalls.

## Correlation test

A 1,536-point record needs at least 3,071 points for linear correlation. At 4,096 points the test computes A = FFT(R1), B = FFT(R2 × exp(−j2πfn)) and P = A × conj(B). Delay d uses inverse bin (−d) mod 4,096. The test scales P by a shared power of two before quantization and restores the factor before scoring. It compares all 1,201 lags from −600 to +600 with direct correlation at each of three Doppler hypotheses per case. The two planted winners are (+29, −17) and (−41, +13), in samples and record bins. A record bin is Fs/1,536. The test exercises the transform independently of the M03–M06 path.
