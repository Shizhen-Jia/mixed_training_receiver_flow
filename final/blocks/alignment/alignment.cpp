#include "alignment.h"
#include "../cordic/cordic.h"

using tap_t = ap_int<18>;
using fir_sum_t = ap_int<42>;  // Signed 17 x 18 product, plus 7 bits for 96 taps.

static ap_int<18> round_fir(fir_sum_t sum, bool& clipped) {
#pragma HLS INLINE
    // Q31 -> Q15. The round is applied once after summing all taps.
    const fir_sum_t rounded = (sum + 32768) >> 16;
    clipped = rounded < -131072 || rounded > 131071;
    if (rounded < -131072) return -131072;
    if (rounded > 131071) return 131071;
    return ap_int<18>(rounded);
}

void alignment_stream(hls::stream<alignment_input_t>& input,
                      hls::stream<alignment_output_t>& output,
                      std::uint32_t length, std::int32_t integer_delay,
                      std::uint32_t phase_step, std::uint32_t phase_zero,
                      std::uint32_t record_epoch, std::uint32_t window_first,
                      std::uint32_t window_end, std::uint32_t config_id,
                      std::uint32_t source_gap, const std::int32_t taps[alignment_taps],
                      ap_uint<128>& result) {
#pragma HLS INTERFACE axis port=input
#pragma HLS INTERFACE axis port=output
#pragma HLS INTERFACE s_axilite port=length bundle=control
#pragma HLS INTERFACE s_axilite port=integer_delay bundle=control
#pragma HLS INTERFACE s_axilite port=phase_step bundle=control
#pragma HLS INTERFACE s_axilite port=phase_zero bundle=control
#pragma HLS INTERFACE s_axilite port=record_epoch bundle=control
#pragma HLS INTERFACE s_axilite port=window_first bundle=control
#pragma HLS INTERFACE s_axilite port=window_end bundle=control
#pragma HLS INTERFACE s_axilite port=config_id bundle=control
#pragma HLS INTERFACE s_axilite port=source_gap bundle=control
#pragma HLS INTERFACE s_axilite port=taps bundle=control
#pragma HLS INTERFACE s_axilite port=result bundle=control
#pragma HLS INTERFACE s_axilite port=return bundle=control
    ap_uint<32> reference[alignment_capacity];
    ap_uint<34> derotated[alignment_capacity];
#pragma HLS BIND_STORAGE variable=reference type=ram_1p impl=bram
#pragma HLS BIND_STORAGE variable=derotated type=ram_1p impl=bram
    tap_t coefficients[alignment_taps];
    const bool full_window = window_first == 0 && window_end == 0;
    bool bad_config = length == 0 || length > alignment_capacity ||
                      integer_delay < -600 || integer_delay > 600 ||
                      record_epoch > 0xffffffffu - (length - 1u) ||
                      (!full_window && (window_first >= window_end || window_end > length));
    load_taps: for (int t = 0; t < alignment_taps; ++t) {
#pragma HLS PIPELINE II=1
        const std::int32_t value = taps[t];
        coefficients[t] = value;
        bad_config |= value < -131072 || value > 131071;
    }

    // Phase ticks wrap at 2^24; replaying a crop preserves the original sample time.
    const cordic_phase_t step = phase_step;
    cordic_phase_t phase = cordic_phase_t(phase_zero) + step * cordic_phase_t(record_epoch);
    ap_uint<13> received = 0;
    bool bad_capture = source_gap != 0;
    bool last;
    capture: do {
#pragma HLS PIPELINE II=1
        const alignment_input_t word = input.read();
        last = word.last;
        bad_capture |= word.keep != 0xff || word.strb != 0xff;
        if (received < alignment_capacity) {
            const cordic_input_t i2 = word.data.range(47, 32);
            const cordic_input_t q2 = word.data.range(63, 48);
            const cordic_iq rotated = cordic_rotate(i2, q2, phase);
            ap_uint<34> packed;
            packed.range(16, 0) = rotated.i;
            packed.range(33, 17) = rotated.q;
            derotated[received] = packed;
            reference[received] = word.data.range(31, 0);
        }
        phase += step;
        if (received < alignment_capacity + 1) ++received;
    } while (!last);
    bad_capture |= received != length || received > alignment_capacity;

    ap_uint<128> summary = 0;
    summary.range(95, 64) = config_id;
    summary[96] = bad_config;
    summary[97] = bad_capture;
    if (!bad_config && !bad_capture) {
        // Read branch 2 at n+d+t-47, including both endpoints of its finite support.
        const int support_first = 47 - integer_delay;
        const int support_end = static_cast<int>(length) - 48 - integer_delay;
        const int requested_first = static_cast<int>(window_first);
        const int requested_end = full_window ? static_cast<int>(length) : static_cast<int>(window_end);
        const int first = support_first > requested_first ? support_first : requested_first;
        const int end = support_end < requested_end ? support_end : requested_end;
        if (first >= end) {
            summary[98] = true;
        } else {
            bool frame_clipped = false;
            emit: for (int n = first; n < end; ++n) {
#pragma HLS LOOP_TRIPCOUNT min=1 max=4001
                fir_sum_t sum_i = 0, sum_q = 0;
                const int base = n + integer_delay - 47;
                fir: for (int t = 0; t < alignment_taps; ++t) {
#pragma HLS PIPELINE II=1
                    const ap_uint<34> pair = derotated[base + t];
                    const cordic_output_t i = pair.range(16, 0);
                    const cordic_output_t q = pair.range(33, 17);
                    const tap_t coefficient = coefficients[t];
                    sum_i += i * coefficient;
                    sum_q += q * coefficient;
                }
                const ap_uint<32> reference_pair = reference[n];
                const ap_int<16> i1 = reference_pair.range(15, 0);
                const ap_int<16> q1 = reference_pair.range(31, 16);
                bool clipped_i, clipped_q;
                alignment_output_t word;
                word.data.range(31, 0) = ap_int<32>(i1);
                word.data.range(63, 32) = ap_int<32>(q1);
                word.data.range(95, 64) = ap_int<32>(round_fir(sum_i, clipped_i));
                word.data.range(127, 96) = ap_int<32>(round_fir(sum_q, clipped_q));
                word.keep = 0xffff;
                word.strb = 0xffff;
                word.last = n == end - 1;
                output.write(word);
                frame_clipped |= clipped_i || clipped_q;
            }
            summary.range(31, 0) = record_epoch + first;
            summary.range(63, 32) = end - first;
            summary[99] = frame_clipped;
        }
    }
    result = summary;
}
