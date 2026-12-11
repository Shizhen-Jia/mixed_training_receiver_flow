#pragma once

#include <ap_axi_sdata.h>
#include <ap_int.h>
#include <hls_stream.h>

// Aligned samples and stored weights use 15 fractional bits.
using combiner_component_t = ap_int<18>;
using combiner_input_t = ap_axiu<128, 0, 0, 0>;
using combiner_output_t = ap_axiu<64, 0, 0, 0>;
using combiner_config_t = ap_uint<192>;
using combiner_status_t = ap_uint<128>;

struct combiner_pair {
    combiner_component_t i1, q1, i2, q2;
};

struct combiner_sample {
    ap_int<32> i, q;  // Saturated residual, with 28 fractional bits.
    bool clipped;
};

combiner_sample weighted_sum(combiner_pair z, combiner_pair w);

// One configuration token and one nonempty TLAST-terminated aligned frame per call.
void weighted_combiner_stream(hls::stream<combiner_input_t>& input,
                              hls::stream<combiner_output_t>& output,
                              hls::stream<combiner_config_t>& config,
                              hls::stream<combiner_status_t>& status);
