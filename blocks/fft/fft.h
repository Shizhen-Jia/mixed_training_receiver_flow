#pragma once

#include <ap_axi_sdata.h>
#include <hls_stream.h>

constexpr int FFT_LENGTH = 4096;
using fft_word_t = ap_axiu<64, 0, 0, 0>;

// One TLAST-terminated packet in, one complete transform out.
void fft_stream(hls::stream<fft_word_t>& input, hls::stream<fft_word_t>& output,
                bool inverse);
