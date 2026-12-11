#include "fft.h"
#include "vitis_fft_task.h"

    // Two signed components per core word: 17 input bits or 30 output bits each.
    using core_in_t = ap_uint<34>;
    using core_out_t = ap_uint<60>;

static void read_frame(hls::stream<fft_word_t>& input, hls::stream<core_in_t> lanes[4],
                       bool inverse) {
    bool ended = false;
    for (int n = 0; n < FFT_LENGTH; ++n) {
#pragma HLS PIPELINE II=1
        core_in_t sample = 0;
        if (!ended) {
            const fft_word_t word = input.read();
            const ap_int<17> i = word.data.range(16, 0);
            const ap_int<17> q = word.data.range(48, 32);
            // Swapping I and Q before and after the forward FFT reverses its sign convention.
            sample.range(16, 0) = inverse ? q : i;
            sample.range(33, 17) = inverse ? i : q;
            ended = word.last;
        }
        lanes[n % 4].write(sample);
    }
}

static void write_frame(hls::stream<core_out_t> lanes[4], hls::stream<fft_word_t>& output,
                        bool inverse) {
    for (int k = 0; k < FFT_LENGTH; ++k) {
#pragma HLS PIPELINE II=1
        const core_out_t sample = lanes[k % 4].read();
        const ap_int<30> i = sample.range(29, 0);
        const ap_int<30> q = sample.range(59, 30);
        fft_word_t word;
        // Read inverse codes with 27 fractional bits to include the exact factor 1/4096.
        word.data.range(31, 0) = ap_int<32>(inverse ? q : i);
        word.data.range(63, 32) = ap_int<32>(inverse ? i : q);
        word.keep = 0xff;
        word.strb = 0xff;
        word.last = (k == FFT_LENGTH - 1);
        output.write(word);
    }
}

void fft_stream(hls::stream<fft_word_t>& input, hls::stream<fft_word_t>& output,
                bool inverse) {
#pragma HLS INTERFACE axis port=input
#pragma HLS INTERFACE axis port=output
#pragma HLS INTERFACE ap_none port=inverse
#pragma HLS INTERFACE ap_ctrl_hs port=return
#pragma HLS DATAFLOW
    hls::stream<core_in_t> in_lanes[4];
    hls::stream<core_out_t> out_lanes[4];
#pragma HLS ARRAY_PARTITION variable=in_lanes complete
#pragma HLS ARRAY_PARTITION variable=out_lanes complete

    read_frame(input, in_lanes, inverse);
    vitis_fft_task<FFT_LENGTH, 17, 2, 18, 2, xf::dsp::fft::SSR_FFT_NO_SCALING,
                   xf::dsp::fft::SSR_FFT_NATURAL, 30>(
        in_lanes[0], in_lanes[1], in_lanes[2], in_lanes[3],
        out_lanes[0], out_lanes[1], out_lanes[2], out_lanes[3]);
    write_frame(out_lanes, output, inverse);
}
