


# CORDIC Reading Notes

## [cordic.h](../blocks/cordic/cordic.h)

### I/Q input and output widths

```cpp
using cordic_input_t  = ap_int<16>;
using cordic_output_t = ap_int<17>;
```

Both the input and output use 15 fractional bits.

| Type                | Signed width (bits) | Value range          |
| ------------------- | ------------------: | -------------------- |
| `cordic_input_t`  |                  16 | $[-1,\,1-2^{-15}]$ |
| `cordic_output_t` |                  17 | $[-2,\,2-2^{-15}]$ |

**Why does the output need an extra bit?** Rotating $s = 0.75 + j0.75$ clockwise by $45^\circ$ gives

$$
s' = \sqrt{0.75^2 + 0.75^2} + j0 \approx 1.06066 + j0
$$

After rotation, the real part exceeds the maximum 16-bit input value but fits within the 17-bit output range.

### Phase ticks

`cordic_phase_t` uses `ap_uint<24>` to represent one full turn in $2^{24}$ equal ticks.

### AXI4-Stream data width

`ap_axiu<64, 0, 0, 0>` carries 64 data bits per transfer. The last three parameters set the widths of `TUSER`, `TID`, and `TDEST` to zero.

**What goes into the 64-bit word?** The I and Q inputs each take 16 bits, and the phase takes 24 bits, for a total of $16 + 16 + 24 = 56$ bits.

## [cordic.cpp](../blocks/cordic/cordic.cpp)

```c++
    static const int angle[16] = {
        2097152, 1238021, 654136, 332050, 166669, 83416, 41718, 20860,
        10430, 5215, 2608, 1304, 652, 326, 163, 81
    };
```

**What is the smallest angle the `phase` input can specify?** One tick is $360^\circ / 2^{24} \approx 0.00002146^\circ$. The final rotation angle is the sum of the signed rotations across all 16 stages.

|  Stage $s$ | Shift factor $2^{-s}$ | Theoretical rotation $\arctan(2^{-s})$ (°) | `angle[stage]` (ticks) | Angle from ticks (°) |
| -----------: | ----------------------: | --------------------------------------------: | -----------------------: | --------------------: |
|            0 |           $2^{0} = 1$ |                                   45.00000000 |                  2097152 |           45.00000000 |
|            1 |        $2^{-1} = 1/2$ |                                   26.56505118 |                  1238021 |           26.56504869 |
|            2 |        $2^{-2} = 1/4$ |                                   14.03624347 |                   654136 |           14.03623581 |
|            3 |        $2^{-3} = 1/8$ |                                    7.12501635 |                   332050 |            7.12502003 |
|            4 |       $2^{-4} = 1/16$ |                                    3.57633437 |                   166669 |            3.57632875 |
|            5 |       $2^{-5} = 1/32$ |                                    1.78991061 |                    83416 |            1.78991318 |
|            6 |       $2^{-6} = 1/64$ |                                    0.89517371 |                    41718 |            0.89517117 |
|            7 |      $2^{-7} = 1/128$ |                                    0.44761417 |                    20860 |            0.44760704 |
|            8 |      $2^{-8} = 1/256$ |                                    0.22381050 |                    10430 |            0.22380352 |
|            9 |      $2^{-9} = 1/512$ |                                    0.11190568 |                     5215 |            0.11190176 |
|           10 |    $2^{-10} = 1/1024$ |                                    0.05595289 |                     2608 |            0.05596161 |
|           11 |    $2^{-11} = 1/2048$ |                                    0.02797645 |                     1304 |            0.02798080 |
|           12 |    $2^{-12} = 1/4096$ |                                    0.01398823 |                      652 |            0.01399040 |
|           13 |    $2^{-13} = 1/8192$ |                                    0.00699411 |                      326 |            0.00699520 |
|           14 |   $2^{-14} = 1/16384$ |                                    0.00349706 |                      163 |            0.00349760 |
| **15** |   $2^{-15} = 1/32768$ |                          **0.00174853** |             **81** |  **0.00173807** |

**Why 16 stages and 24 phase bits?** The loop runs 16 times, once for each shift from $s=0$ to $s=15$. In the table, $2^{-s}$ is the factor applied to a coordinate by that shift in ideal arithmetic. The corresponding rotation angle is $\arctan(2^{-s})$. Separately, the 24-bit phase format divides a full turn into $2^{24}$ ticks. To store an angle $\theta$ expressed in degrees, the code uses $\mathrm{round}((\theta/360^\circ)\,2^{24})$ ticks.

**Why does stage 0 use $2^{21}$ ticks?** The shift factor is $2^0=1$, so the rotation is $\arctan(1)=45^\circ$. Since $45^\circ$ is one eighth of a turn, its exact tick count is $(45/360)\,2^{24}=2^{24}/2^3=2^{21}=2{,}097{,}152$. At stage 1 the shift factor halves to $1/2$, but $\arctan(1/2)\approx26.565^\circ$, which rounds to $1{,}238{,}021$ ticks. The power of two in every row describes the shift factor. The tick count depends on the angle.

### Why does `prescale()` multiply both I and Q by 0.607253?

**Start with stage 0.** Take the input $(x,y)=(0.5,0)$ and choose a positive rotation. A shift by zero leaves each coordinate as it is, so the loop gives $(x-y,\;y+x)=(0.5,0.5)$. The vector now points at $45^\circ$. Its length grew from $0.5$ to $\sqrt{0.5^2+0.5^2}=0.5\sqrt{2}$. The first stage alone therefore multiplies the length by $\sqrt{2}$.

**Gain of one stage.** At stage $s$, the code saves both shifted coordinates before updating either one. To derive the ideal gain, treat each right shift by $s$ as multiplication by $t=2^{-s}$ and set $d=+1$ for `z >= 0` or $d=-1$ otherwise. The new coordinates are $x'=x-dty$ and $y'=y+dtx$. Their squared length is

$$
\begin{aligned}
(x')^2+(y')^2
&=(x-dty)^2+(y+dtx)^2 \\
&=x^2-2dtxy+t^2y^2+y^2+2dtxy+t^2x^2 \\
&=(1+t^2)(x^2+y^2).
\end{aligned}
$$

The cross terms cancel for either rotation direction. Taking the square root gives the length multiplier $g_s=\sqrt{1+2^{-2s}}$.

**Gain of 16 stages.** Each stage acts on the previous stage's output, so the length multipliers accumulate by multiplication. Stages 0, 1, and 2 contribute $\sqrt{2}$, $\sqrt{1+1/4}$, and $\sqrt{1+1/16}$ respectively. Continuing through stage 15 gives

$$
G_{16}=\prod_{s=0}^{15}\sqrt{1+2^{-2s}}\approx 1.6467602579,
\qquad
\frac{1}{G_{16}}\approx 0.6072529351.
$$

Multiplying both I and Q by the same positive factor $1/G_{16}$ preserves their direction and divides their length by $G_{16}$. For the input $(0.5,0)$, `prescale()` reduces the length to about $0.30362647$. In ideal arithmetic the 16 stages bring it back to $(0.5/G_{16})G_{16}=0.5$, regardless of the chosen rotation directions. The fixed-point implementation approximates this result because it rounds the coefficient and discards fractional bits during shifts.

**How the factor becomes `10188014` in `cordic.cpp`.** The coefficient has 24 fractional bits, so the stored integer is $\mathrm{round}(2^{24}/G_{16})=\mathrm{round}(10188013.65886)=10188014$. Its represented value is $10188014/2^{24}\approx 0.6072529554$.

```cpp
const ap_int<25> inverse_gain = 10188014;
const ap_int<42> product = value * inverse_gain;
return (product + (1 << 15)) >> 16;
```

The input `value` has 15 fractional bits. Multiplying by a coefficient with 24 fractional bits gives a product with $15+24=39$ fractional bits. The internal coordinate type `coord_t` uses 23 fractional bits, so `>> 16` removes the extra $39-23=16$ bits. Adding `1 << 15` before that shift rounds to the nearest representable coordinate, with exact ties rounded toward positive infinity.

16 steps total 99.8812degree, why we need to add 45, 100+45 biggger then 90 smaller then 180 then first rotation to 90degree, 150+45, then first rotate to 180 degree

z >= 0， conter colck wise; z < 0, clockwise; 一圈有 \(2^{24}\) 个刻度，90° 恰好有 \(2^{22}\) 个刻度。因此，每凑满一个 90°，低 22 位就向高位进 1。195° 里有两个完整的 90°，所以读出二进制 10，即 quadrant = 2。后面的 switch 据此先转 180°。低 22 位用来算粗转后还差多少。

#pragma HLS PIPELINE II=1 流水线
`#pragma HLS ARRAY_PARTITION variable=angle complete`
`#pragma HLS UNROLL`

### How the three HLS directives work together

One iteration of the outer `samples` loop reads one 64-bit AXI word, extracts I, Q, and phase, calls `cordic_rotate()`, and writes the rotated I and Q with the same frame-end flag. Inside that call, the `micro_rotate` loop performs 16 successive rotations on the same sample.

| Directive and location                                                                                         | What it does in this design                                                                                                                                                                           |
| -------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ARRAY_PARTITION variable=angle complete`, after the angle table ([line 21](../blocks/cordic/cordic.cpp#L21)) | Makes all 16 angle entries independently accessible. Stage 0 uses `angle[0]`, stage 1 uses `angle[1]`, and so on. Each stage can obtain its angle without competing for a shared table port.      |
| `UNROLL`, inside `micro_rotate` ([line 39](../blocks/cordic/cordic.cpp#L39))                                | Expands the 16 iterations into a chain of rotation stages. For one sample, each stage consumes the `x`, `y`, and `z` produced by its predecessor. HLS schedules that chain across clock cycles. |
| `PIPELINE II=1`, inside `samples` ([line 65](../blocks/cordic/cordic.cpp#L65))                              | Requests a new sample iteration every clock cycle. Sample B can enter while sample A is still moving through the rotation stages.                                                                     |

**How fast is the result?** The recorded synthesis achieved an initiation interval of **1 cycle** and a sample iteration latency of **14 cycles**. With continuous input and a ready receiver, A, B, and C can enter on consecutive cycles. Once the pipeline fills, their results can leave on consecutive cycles too. [Synthesis results](../blocks/cordic/spec.md#L71)

The angle table is constant, and unrolling gives each stage a fixed index. HLS may therefore wire those constants directly even without `ARRAY_PARTITION`. Measuring the throughput benefit of that directive alone requires comparing synthesis runs with and without it under the same clock constraint.

E:\advHDW\mixed_training_receiver_flow\blocks\fft\fft.cpp

need  to verify the define of 1536 point fft
