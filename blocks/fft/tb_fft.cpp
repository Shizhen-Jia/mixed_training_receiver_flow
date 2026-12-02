#include "fft.h"
#include <fstream>
#include <iostream>

int main(int argc, char** argv) {
    if (argc != 2) return 1;
    std::ifstream vectors(argv[1]);
    hls::stream<fft_word_t> input, output;
    int mode, length, frames = 0;
    while (vectors >> mode) {
        if (!(vectors >> length) || length < 1 || length > FFT_LENGTH || (mode != 0 && mode != 1))
            return 1;
        for (int n = 0; n < length; ++n) {
            int i, q;
            if (!(vectors >> i >> q)) return 1;
            fft_word_t word;
            word.data.range(31, 0) = i;
            word.data.range(63, 32) = q;
            word.keep = 0xff;
            word.strb = 0xff;
            word.last = (n == length - 1);
            input.write(word);
        }
        fft_stream(input, output, mode != 0);
        for (int k = 0; k < FFT_LENGTH; ++k) {
            int expected_i, expected_q;
            if (!(vectors >> expected_i >> expected_q) || output.empty()) return 1;
            const fft_word_t word = output.read();
            const ap_int<32> i = word.data.range(31, 0);
            const ap_int<32> q = word.data.range(63, 32);
            if (i != expected_i || q != expected_q || word.last != (k == FFT_LENGTH - 1)
                || word.keep != 0xff || word.strb != 0xff) {
                std::cerr << "Frame " << frames << ", output " << k << ": expected "
                          << expected_i << " " << expected_q << ", got " << i << " " << q
                          << ", TLAST " << word.last << "\n";
                return 1;
            }
        }
        if (!input.empty() || !output.empty()) return 1;
        ++frames;
    }
    if (!vectors.eof() || frames == 0) return 1;
    std::cout << "PASS: " << frames << " frames, all IQ codes and sidebands matched\n";
    return 0;
}
