# CORDIC · Complex rotation

[Project](../../README.md) / [Kernel](cordic.cpp) / [Types](cordic.h) / [Evidence](../../results/README.md)

`cordic_rotate(i,q,phase)` approximates (I + jQ) exp(jθ), with θ = 2π × phase / 2²⁴. Positive angles rotate counterclockwise. [M03](../alignment/alignment.cpp) calls this arithmetic directly during capture. The standalone `cordic_stream` top exercises the same function with a packet interface.

## Packet contract

Start one nonempty frame using `ap_ctrl_hs`. Both AXI4-Streams have 64-bit TDATA, eight valid bytes (TKEEP and TSTRB = 0xFF), and TLAST on the final word. For each accepted input, emit exactly one output in order with the same TLAST. The source holds the word stable while ready is low. A missing TLAST leaves the kernel waiting. Observe downstream acceptance separately from ap_done.

| Field | Encoding |
| --- | --- |
| Input [15:0], [31:16] | Signed I and Q with 15 fractional bits. |
| Input [55:32], [63:56] | Unsigned phase ticks, then eight reserved bits set to zero. A quarter turn is 0x400000. |
| Output [31:0], [63:32] | Signed 17-bit I and Q sign-extended to 32 bits, retaining 15 fractional bits. |

The extra output bit allows diagonal full-scale inputs to rotate onto an axis. For example (16384, 0) rotated by 0x400000 gives (0, 16384).

## Pipeline

- `prescale` multiplies each input by 10,188,014, the rounded 24-fractional-bit inverse gain. Adding 2¹⁵ before shifting by 16 leaves 23 fractional bits in each signed 26-bit coordinate.
- Nearest-quarter-turn swaps and sign changes leave a residual in [−45°, 45°). At step k, save both old coordinates shifted right by k. For a nonnegative residual, subtract shifted y from x, add shifted x to y and subtract the angle. Reverse the signs otherwise. Each angle represents atan(2⁻ᵏ) in phase ticks.
- `UNROLL` expands the 16 dependent steps. `ARRAY_PARTITION complete` gives each step its own angle. Within one step the x, y and phase updates share the old direction. The next step needs the updated state. Registers can split that path between decisions. The final add of 128 and arithmetic right shift by eight round ties toward positive infinity.
- The outer `samples` loop pipelines independent words at II = 1. The 14-cycle iteration latency includes scheduled operations and does not imply a 14-cycle interval. One ordered stream pass suffices because no sample needs a neighbor.

[Python](cordic_golden.py) compares the integer rotation to a complex exponential. The [C++ testbench](tb_cordic.cpp) uses the integer outputs for exact checks in C simulation and both [Vitis co-simulations](run.tcl).
