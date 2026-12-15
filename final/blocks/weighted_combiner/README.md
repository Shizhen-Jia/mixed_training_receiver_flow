# M06 · Two-branch weighted combiner

[Project](../../README.md) / [Arithmetic and HLS top](combiner.cpp) / [Port types](combiner.h) / [AXI4-Lite wrapper](combiner_control.sv)

The host supplies two complex weights for a nonempty interval of aligned I/Q pairs. M06 computes one residual per pair, y[n] = conj(w1) z1[n] + conj(w2) z2[n]. Supply weights in their original form. For z1 = 1, z2 = j, w1 = 0.5 and w2 = −0.5j, both components cancel to zero. Omitting conjugation would yield +1.

## Messages and sequencing

One `ap_ctrl_hs` start of `weighted_combiner_stream` consumes one descriptor, then one TLAST-delimited frame, and produces one status word. All four AXI4-Streams use ready/valid transfers. Each entry below lists successive 32-bit slots starting at bit 0. Configuration and status are single TDATA messages without TLAST.

| Stream | Bits | Contents |
| --- | ---: | --- |
| config | 192 | Re(w1), Im(w1), Re(w2), Im(w2), first_index, config_id |
| input | 128 | I1, Q1, I2, Q2 for a common index |
| output | 64 | Residual I, Q as signed 32-bit codes divided by 2²⁸ |
| status | 128 | first_index, config_id, valid_count, flags. Bit 0 of flags means at least one component clipped. Other bits are zero. |

Weights and aligned inputs are sign-extended 18-bit codes divided by 2¹⁵. Their range is [−4,4). M06 uses the low 18 bits of each slot. The sender guarantees valid sign extension, a matched configuration, 1 to 2³²−1 pairs, full byte masks and one final TLAST. M06 repeats TLAST and marks all eight output bytes valid. Word k corresponds to first_index + k. The caller keeps the index in range. Output and status can stall independently.

## Processor-facing alternative

[combiner_control.sv](combiner_control.sv) wraps the same HLS top with a 32-bit AXI4-Lite slave using 6-bit byte addresses. It accepts AW and W independently, honors WSTRB and holds responses until accepted. All interfaces share a clock and synchronous active-low reset.

| Offset | Read | Write |
| --- | --- | --- |
| 0x00 | bit 0 busy, bit 1 result_valid | Low byte 1 starts, 2 acknowledges the result. |
| 0x04, 0x08, 0x0C, 0x10 | Shadow weights | Re(w1), Im(w1), Re(w2), Im(w2) |
| 0x14, 0x18 | Shadow metadata | first_index, config_id |
| 0x20, 0x24, 0x28, 0x2C | First index, ID, count, flags | Read only |

1. Load the shadow registers, prepare the output consumer, then issue START when both control bits read zero. The wrapper snapshots all six words at once. Writes to shadow registers during that frame affect the next start.
2. A START while busy or before ACK returns SLVERR. The wrapper waits for core completion, the status handshake and acceptance of the final residual before asserting result_valid. Read the four result words and write ACK. An ACK with no pending result returns SLVERR.
3. Reset cancels an incomplete transaction, including pending responses, configuration and status. Replay the entire frame after reset. A missing TLAST or an indefinitely stalled receiver requires a host timeout.

## Datapath

Eight signed 18 × 18 products form two independent complex products. Per branch they compute `wr × I + wi × Q` and `wr × Q − wi × I`. This also avoids negating a minimum-width negative weight. Products have 36 bits, each branch sum 37, and the final sum 38, all with 30 fractional bits. The kernel rounds once with `(sum + 2) >> 2`, then clips to the signed 32-bit rails. Branches can cancel before any clipping.

The kernel broadcasts one latched weight set across a frame. The packed input supplies all four operands in one transfer. Only the count and sticky clipping bit depend on prior samples. The streaming loop needs no frame RAM. [The stream bench](tb_combiner.sv) checks the data path and independent stalls. [The control bench](tb_combiner_control.sv) checks register access, shadow updates, completion and reset. The [M03 chain](../alignment/alignment_chain_check.sv) uses the descriptor port directly.
