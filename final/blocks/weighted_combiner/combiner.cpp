#include "combiner.h"

using branch_sum_t = ap_int<37>;
using full_sum_t = ap_int<38>;

static ap_int<32> round_and_saturate(full_sum_t value, bool& clipped) {
#pragma HLS INLINE
    // Exact products are Q30. One rounding after both branches preserves cancellation.
    const full_sum_t rounded = (value + 2) >> 2;  // Halfway cases round toward +infinity.
    const ap_int<32> maximum = 2147483647;
    const ap_int<32> minimum = -2147483647 - 1;
    clipped = rounded > maximum || rounded < minimum;
    if (rounded > maximum) return maximum;
    if (rounded < minimum) return minimum;
    return ap_int<32>(rounded);
}

combiner_sample weighted_sum(combiner_pair z, combiner_pair w) {
#pragma HLS INLINE
    // conj(w) * z, without negating a minimum-width signed weight.
    const branch_sum_t re1 = branch_sum_t(w.i1 * z.i1) + w.q1 * z.q1;
    const branch_sum_t im1 = branch_sum_t(w.i1 * z.q1) - w.q1 * z.i1;
    const branch_sum_t re2 = branch_sum_t(w.i2 * z.i2) + w.q2 * z.q2;
    const branch_sum_t im2 = branch_sum_t(w.i2 * z.q2) - w.q2 * z.i2;

    combiner_sample result;
    bool clipped_i, clipped_q;
    result.i = round_and_saturate(full_sum_t(re1) + re2, clipped_i);
    result.q = round_and_saturate(full_sum_t(im1) + im2, clipped_q);
    result.clipped = clipped_i || clipped_q;
    return result;
}

static combiner_pair unpack_pair(ap_uint<128> slots) {
#pragma HLS INLINE
    // Each 32-bit slot carries one sign-extended 18-bit code.
    combiner_pair pair;
    pair.i1 = slots.range(17, 0);
    pair.q1 = slots.range(49, 32);
    pair.i2 = slots.range(81, 64);
    pair.q2 = slots.range(113, 96);
    return pair;
}

void weighted_combiner_stream(hls::stream<combiner_input_t>& input,
                              hls::stream<combiner_output_t>& output,
                              hls::stream<combiner_config_t>& config,
                              hls::stream<combiner_status_t>& status) {
#pragma HLS INTERFACE axis port=input
#pragma HLS INTERFACE axis port=output
#pragma HLS INTERFACE axis port=config
#pragma HLS INTERFACE axis port=status
#pragma HLS INTERFACE ap_ctrl_hs port=return
    const combiner_config_t descriptor = config.read();
    const combiner_pair weights = unpack_pair(descriptor.range(127, 0));
    ap_uint<32> count = 0;
    bool frame_clipped = false;
    bool last;
    samples: do {
#pragma HLS PIPELINE II=1
        const combiner_input_t word = input.read();
        const combiner_sample sample = weighted_sum(unpack_pair(word.data), weights);
        combiner_output_t residual;
        residual.data.range(31, 0) = sample.i;
        residual.data.range(63, 32) = sample.q;
        residual.keep = 0xff;
        residual.strb = 0xff;
        residual.last = word.last;
        output.write(residual);
        ++count;
        frame_clipped |= sample.clipped;
        last = word.last;
    } while (!last);

    combiner_status_t summary = 0;
    summary.range(63, 0) = descriptor.range(191, 128);  // First index, then config ID.
    summary.range(95, 64) = count;
    summary[96] = frame_clipped;
    status.write(summary);
}
