#include "cordic.h"
#include <fstream>
#include <iostream>
#include <vector>

int main(int argc, char** argv) {
    if (argc != 2) {
        std::cerr << "Expected the test-vector file path\n";
        return 1;
    }
    std::ifstream vectors(argv[1]);
    hls::stream<cordic_word_t> input, output;
    int frames = 0, samples = 0, length;

    while (vectors >> length) {
        if (length <= 0) return 1;
        std::vector<int> expected_i(length), expected_q(length);
        for (int n = 0; n < length; ++n) {
            int i, q, phase;
            if (!(vectors >> i >> q >> phase >> expected_i[n] >> expected_q[n])) {
                std::cerr << "Incomplete vector at frame " << frames << ", sample " << n << "\n";
                return 1;
            }
            cordic_word_t word;
            word.data = 0;
            word.data.range(15, 0) = i;
            word.data.range(31, 16) = q;
            word.data.range(55, 32) = phase;
            word.keep = 0xff;
            word.strb = 0xff;
            word.last = (n == length - 1);
            input.write(word);
        }

        cordic_stream(input, output);

        for (int n = 0; n < length; ++n) {
            if (output.empty()) {
                std::cerr << "Missing output at frame " << frames << ", sample " << n << "\n";
                return 1;
            }
            const cordic_word_t word = output.read();
            const ap_int<32> i = word.data.range(31, 0);
            const ap_int<32> q = word.data.range(63, 32);
            if (i != expected_i[n] || q != expected_q[n] || word.last != (n == length - 1)
                || word.keep != 0xff || word.strb != 0xff) {
                std::cerr << "Mismatch at frame " << frames << ", sample " << n
                          << ": expected IQ " << expected_i[n] << " " << expected_q[n]
                          << ", got " << i << " " << q << ", TLAST " << word.last << "\n";
                return 1;
            }
        }
        if (!input.empty() || !output.empty()) {
            std::cerr << "Unexpected stream data after frame " << frames << "\n";
            return 1;
        }
        ++frames;
        samples += length;
    }
    if (!vectors.eof() || frames == 0) {
        std::cerr << "Missing or invalid vector file: " << argv[1] << "\n";
        return 1;
    }
    std::cout << "PASS: " << frames << " frames, " << samples << " samples\n";
    return 0;
}
