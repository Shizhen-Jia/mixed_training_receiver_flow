# M03 · Delay and Doppler alignment

[Project](../../README.md) / [Architecture](../../plans/modules.md) / [Bench](../../plans/testbench.md)

[alignment_stream](alignment.cpp) accepts a synchronous two-receiver capture. It preserves branch 1, removes the configured Doppler shift on branch 2, and interpolates branch 2 at the desired sample times. The host supplies the delay and Doppler. A frame returns zero or more aligned pairs plus a result register even if the input is invalid.

## Exact indexing

For length L, absolute starting index e, delay δ = d + μ with d = floor(δ), and frequency f in cycles per sample, the ideal operation is

```text
u[m]  = R2[m] exp(j(φ0 − 2π f (e + m)))
z1[n] = R1[n]
z2[n] = sum(t = 0..95) hμ[t] u[n + d + t − 47]
```

Positive delay advances branch 2. A delay of −0.25 gives d = −1 and μ = 0.75. [make_config](alignment_golden.py) samples sinc(t − 47 − μ) with a 96-point Kaiser window (β = 9), divides by the tap sum and rounds to signed 18-bit codes with 16 fractional bits. The absolute epoch keeps phase continuous across overlapping replays.

Intersect `[max(0,47−d), min(L,L−48−d))` with the requested local window. Every retained n has all 96 operands, even for integer delays. For L = 1,536, e = 913 and δ = 266.4696 the range is `[0,1222)`. The first FIR reads indices 219–314, the last reads 1,440–1,535. Output indices are 913 through 2,134 inclusive.

## Host contract

[Port types](alignment.h) and [generated register extraction](alignment_rtl.py) define a single control target and two AXI4-Streams. Bit and byte ranges below use the low end first. All data bytes must be valid and only the last word has TLAST.

| Port | Fields |
| --- | --- |
| 64-bit input | I1 [15:0], Q1 [31:16], I2 [47:32], Q2 [63:48]. Signed 16-bit codes divided by 32,768. |
| 128-bit output | I1, Q1, I2, Q2 in successive 32-bit slots. Branch 1 sign-extends 16 bits, branch 2 sign-extends 18 bits. Both have 15 fractional bits. One word per retained n. |
| AXI4-Lite | 32-bit accesses at the byte offsets below. The [RTL test](tb_alignment.sv) programs the generated port directly. |

| Offset | Direction | Meaning |
| --- | --- | --- |
| 0x000 | R/W | Write bit 0 to start once. Read bit 1 for done (clear on read) and bit 2 for idle. Leave auto-restart off. |
| 0x010, 0x018 | W | L in 1–4,096, signed integer delay d in −600…600. |
| 0x020, 0x028, 0x030 | W | Phase step, phase at index zero (low 24 bits in turns of 2⁻²⁴), unsigned 32-bit epoch. e + L − 1 must fit. |
| 0x038, 0x040 | W | First and exclusive end of the local window. (0,0) selects full support. Otherwise require 0 ≤ first < end ≤ L. |
| 0x048, 0x050 | W | Unsigned configuration ID, source gap (any nonzero value rejects the capture). |
| 0x058, 0x05C, 0x060, 0x064 | R | Absolute first output index, count, configuration ID and flags. 0x068 is the HLS result-valid control. |
| 0x200 + 4t | W | Sign-extended coefficient t, 0 ≤ t < 96. |

Write all settings while idle. Arm the sink before START and keep the settings stable until done. The capture loop consumes through the actual TLAST, including rejected frames. A missing TLAST needs host timeout and reset. Read status after completion and separately observe the last output handshake for nonempty frames.

| Flag bit | Meaning | Output |
| --- | --- | --- |
| 0 | Invalid length, delay, epoch, window or tap | None |
| 1 | Bad count, byte mask, overflow of capture capacity or reported gap | None |
| 2 | Valid capture with empty support | None |
| 3 | At least one interpolated component saturated | Normal count with clipped values |

An empty result sets first and count to zero. The ID still identifies the request. The [chain test](alignment_chain_check.sv) starts M06 only when data appears. A controller that prearms M06 must abort it on an empty result.

## Schedule and arithmetic

1. `load_taps` caches the 96 coefficients. `capture` reads each raw pair once and calls [cordic_rotate](../cordic/cordic.cpp). The step is floor(−f × 2²⁴ + 0.5) modulo 2²⁴. The first phase is phase_zero + e × step. A stalled stream does not advance the sample index.
2. Separate single-port BRAMs hold 4,096 × 32 reference bits and 4,096 × 34 derotated bits. The capture must finish before emission to validate length and to make future samples available for positive advances. There is one bank per branch, so the next capture waits.
3. For each `emit` iteration, `fir` reads one packed I/Q word and one coefficient per tap. Two multipliers share that coefficient. Each signed 42-bit accumulator carries the sum across 96 taps. The full product has 31 fractional bits. Adding 32,768 and shifting right 16 rounds ties toward positive infinity, then the kernel saturates to 18 bits.
4. The two MACs reuse the same ports for the next tap. Unrolling all taps would demand up to 96 sample reads and 192 products per output clock. The existing schedule meets the nominal replay budget with far fewer ports. A blocked output delays the next write. [Measurements](../../results/README.md) distinguish tap II from pair spacing.
