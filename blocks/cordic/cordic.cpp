#include "cordic.h"

using coord_t = ap_int<26>;  // Internal IQ has 23 fractional bits.

static coord_t prescale(cordic_input_t value) {
    // 10188014 = round(2^24 / G16). Round the product from 39 to 23 fraction bits.
    const ap_int<25> inverse_gain = 10188014;
    const ap_int<42> product = value * inverse_gain;
    return (product + (1 << 15)) >> 16;
}

cordic_iq cordic_rotate(cordic_input_t i, cordic_input_t q, cordic_phase_t phase) {
#pragma HLS INLINE
    // atan(2^-stage), in units of one turn / 2^24.
    static const int angle[16] = {
        2097152, 1238021, 654136, 332050, 166669, 83416, 41718, 20860,
        10430, 5215, 2608, 1304, 652, 326, 163, 81
    };
    // ARRAY_PARTITION tells HLS to partition the angle array.
    // The complete option makes all 16 entries independently accessible.
#pragma HLS ARRAY_PARTITION variable=angle complete
    const coord_t in_x = prescale(i);
    const coord_t in_y = prescale(q);

    // Round to the nearest quarter turn. The 24-bit addition wraps at one turn.
    const int eighth_turn = 1 << 21;
    const cordic_phase_t shifted = phase + eighth_turn;
    const ap_uint<2> quadrant = shifted.range(23, 22);
    ap_int<24> z = int(shifted.range(21, 0)) - eighth_turn;
    coord_t x, y;
    switch (quadrant) {
        case 0: x =  in_x; y =  in_y; break;
        case 1: x = -in_y; y =  in_x; break;
        case 2: x = -in_x; y = -in_y; break;
        default: x = in_y; y = -in_x; break;
    }

    micro_rotate: for (int stage = 0; stage < 16; ++stage) {
#pragma HLS UNROLL
        const coord_t x_shift = x >> stage;
        const coord_t y_shift = y >> stage;
        if (z >= 0) {
            x -= y_shift;
            y += x_shift;
            z -= angle[stage];
        } else {
            x += y_shift;
            y -= x_shift;
            z += angle[stage];
        }
    }

    cordic_iq result;
    result.i = (x + 128) >> 8;  // Round back to 15 fraction bits, ties toward +infinity.
    result.q = (y + 128) >> 8;
    return result;
}

void cordic_stream(hls::stream<cordic_word_t>& input, hls::stream<cordic_word_t>& output) {
#pragma HLS INTERFACE axis port=input
#pragma HLS INTERFACE axis port=output
#pragma HLS INTERFACE ap_ctrl_hs port=return
    bool last;
    samples: do {
#pragma HLS PIPELINE II=1
        const cordic_word_t word = input.read();
        const cordic_input_t i = word.data.range(15, 0);
        const cordic_input_t q = word.data.range(31, 16);
        const cordic_phase_t phase = word.data.range(55, 32);
        const cordic_iq rotated = cordic_rotate(i, q, phase);

        cordic_word_t out;
        out.data.range(31, 0) = ap_int<32>(rotated.i);
        out.data.range(63, 32) = ap_int<32>(rotated.q);
        out.keep = 0xff;
        out.strb = 0xff;
        out.last = word.last;
        output.write(out);
        last = word.last;
    } while (!last);
}
