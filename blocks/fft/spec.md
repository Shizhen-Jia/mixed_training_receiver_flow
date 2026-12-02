# Receiver FFT / IFFT

`fft_stream` is a single-frame transform for the M01 linear correlation in §4.1 of the [receiver design](../../mixed_training_receiver_flow.md). It instantiates the installed WaveFlow `VitisFft` C++ task (`waveflow/build/vitis_fft_task.h`), which calls AMD's Vitis DSP L1 radix-4 SSR FFT. The same core handles both transform directions. The wrapper owns packet boundaries, zero padding, lane order and numeric representation.

## Packet contract

| Item | Contract |
| --- | --- |
| Control | `ap_ctrl_hs`, one transaction per frame. Set `inverse` before start and hold it through completion. |
| Input | 1–4096 complex samples in increasing index order. Assert `TLAST` exactly on the last sample. For an M01 record send 1536 samples. For an inverse cross-spectrum send all 4096 bins. |
| Padding | After input `TLAST`, supply complex zeros internally up to 4096. A record with zero energy still has at least one input beat. The caller guarantees the length bound and valid framing. |
| AXI4-Stream | One 64-bit word per complex value. Bits 31:0 contain signed I and 63:32 contain signed Q. Both fields are sign-extended to 32 bits. All eight bytes are valid (`TKEEP=TSTRB=0xff`). A transfer requires both `TVALID` and `TREADY`. |
| Input codes | Signed 17-bit per component, physical value = code / 32768. Compatible with the output of `cordic_stream`. Raw signed 16-bit acquisition samples must be sign-extended into their slots. |
| Output | Exactly 4096 words, natural index order 0 through 4095, with `TLAST` on index 4095. Signed 30-bit component codes, sign-extended into the same slots. |
| Forward | Negative exponent, no normalization. Divide output codes by $2^{15}$ to get the spectrum. |
| Inverse | Positive exponent, normalized by $1/4096$. Divide output codes by $2^{27}$ to get time-domain values. The binary point implements normalization without discarding the low 12 bits. |

The core uses four lanes, input `ap_fixed<17,2>`, twiddles `ap_fixed<18,2>`, `SSR_FFT_NO_SCALING`, and natural output order. It widens the results and truncates intermediate products according to WaveFlow's fixed-point model. The wrapper distributes sample $n$ to lane $n\bmod 4$ and reassembles bins in the same order.

## M01 integration

For $N=1536$, the $2N-1=3071$ linear correlation samples fit in $L=4096$. With Doppler $f$ in cycles/sample and index $m$ measured from the common record epoch, the caller forms $b[m]=R_2[m]e^{-j2\pi f m}$. Compute and cache $A=\operatorname{FFT}(R_1)$, then for each hypothesis compute $B=\operatorname{FFT}(b)$ and $P=A\overline B$. The receiver's complex correlation at delay $d$ is $\operatorname{IFFT}(P)[(-d)\bmod L]$. Score it as $|C|^2$. One record-bin is $F_s/N$ Hz.

The caller must fit $P$ into the 17-bit input. The reference uses one shared factor $2^e$ per spectrum, rounds real and imaginary components of $P/2^e$ to 15 fractional bits, then restores $2^e$ after the IFFT. Restore scale before comparing scores across hypotheses. Candidate selection, spectral multiplication, phase generation and descriptor storage belong to M01. The transform can also serve a frequency-domain experiment in M02. The matched final M02/M03 delay operator remains the FIR specified in the design.

## Run

From this directory in the `advhdw` environment, run `python fft_build.py --through pysim` for the WaveFlow arithmetic and direct-correlation tests. Use `csim` for Vitis C simulation or `csynth` for HLS synthesis. The `cosim` and `cosim_stall` modes also run the synthesized Verilog in Vivado XSim with the same reference vectors and an AXI SystemVerilog testbench. The latter adds deterministic pseudo-random input gaps and output backpressure. The logs are `build/rtl/fft_sim.log` and `build/rtl/fft_stall.log`, respectively.

On `xc7z020clg400-1` at a requested 10 ns, Vitis HLS 2025.1.1 estimates 7.219 ns, 55 BRAM_18K, 72 DSPs, 24,079 FFs and 29,764 LUTs. The input and output adapter loops each achieve II=1. These estimates precede place and route.
