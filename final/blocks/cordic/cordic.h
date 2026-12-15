#pragma once

#include <ap_axi_sdata.h>
#include <ap_int.h>
#include <hls_stream.h>

// IQ codes use 15 fractional bits. One full turn is 2^24 phase ticks.
using cordic_input_t = ap_int<16>;
using cordic_output_t = ap_int<17>;
using cordic_phase_t = ap_uint<24>;
using cordic_word_t = ap_axiu<64, 0, 0, 0>;

struct cordic_iq {
    cordic_output_t i;
    cordic_output_t q;
};

cordic_iq cordic_rotate(cordic_input_t i, cordic_input_t q, cordic_phase_t phase);

// One call consumes one TLAST-terminated frame.
void cordic_stream(hls::stream<cordic_word_t>& input, hls::stream<cordic_word_t>& output);
