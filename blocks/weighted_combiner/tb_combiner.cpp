#include "combiner.h"
#include <cstdint>
#include <fstream>
#include <iostream>
#include <vector>

struct expected_iq {
    std::int32_t i, q;
};

int main(int argc, char** argv) {
    if (argc != 2) {
        std::cerr << "Expected the test-vector file path\n";
        return 1;
    }
    std::ifstream vectors(argv[1]);
    int frames;
    if (!(vectors >> frames) || frames < 1) {
        std::cerr << "Missing or invalid frame count in " << argv[1] << "\n";
        return 1;
    }

    hls::stream<combiner_input_t> input;
    hls::stream<combiner_output_t> output;
    hls::stream<combiner_config_t> config;
    hls::stream<combiner_status_t> status;
    std::uint64_t total_samples = 0;
    for (int frame = 0; frame < frames; ++frame) {
        std::uint32_t first_index, config_id, length;
        int wr1, wi1, wr2, wi2;
        if (!(vectors >> first_index >> config_id >> wr1 >> wi1 >> wr2 >> wi2 >> length)
            || length == 0) {
            std::cerr << "Invalid frame header at frame " << frame << "\n";
            return 1;
        }
        combiner_config_t descriptor = 0;
        descriptor.range(31, 0) = wr1;
        descriptor.range(63, 32) = wi1;
        descriptor.range(95, 64) = wr2;
        descriptor.range(127, 96) = wi2;
        descriptor.range(159, 128) = first_index;
        descriptor.range(191, 160) = config_id;
        config.write(descriptor);

        std::vector<expected_iq> expected(length);
        bool frame_clipped = false;
        for (std::uint32_t n = 0; n < length; ++n) {
            int i1, q1, i2, q2, clipped;
            if (!(vectors >> i1 >> q1 >> i2 >> q2 >> expected[n].i >> expected[n].q >> clipped)
                || (clipped != 0 && clipped != 1)) {
                std::cerr << "Invalid vector at frame " << frame << ", sample " << n << "\n";
                return 1;
            }
            combiner_input_t word;
            word.data.range(31, 0) = i1;
            word.data.range(63, 32) = q1;
            word.data.range(95, 64) = i2;
            word.data.range(127, 96) = q2;
            word.keep = 0xffff;
            word.strb = 0xffff;
            word.last = (n == length - 1);
            input.write(word);
            frame_clipped |= clipped != 0;
        }

        weighted_combiner_stream(input, output, config, status);

        for (std::uint32_t n = 0; n < length; ++n) {
            if (output.empty()) {
                std::cerr << "Missing output at frame " << frame << ", sample " << n << "\n";
                return 1;
            }
            const combiner_output_t word = output.read();
            const ap_int<32> i = word.data.range(31, 0);
            const ap_int<32> q = word.data.range(63, 32);
            if (i != expected[n].i || q != expected[n].q || word.last != (n == length - 1)
                || word.keep != 0xff || word.strb != 0xff) {
                std::cerr << "Frame " << frame << ", sample " << n << ": expected IQ "
                          << expected[n].i << " " << expected[n].q << ", got " << i << " "
                          << q << ", last/keep/strb " << word.last << "/" << word.keep
                          << "/" << word.strb << "\n";
                return 1;
            }
        }
        combiner_status_t expected_status = 0;
        expected_status.range(31, 0) = first_index;
        expected_status.range(63, 32) = config_id;
        expected_status.range(95, 64) = length;
        expected_status[96] = frame_clipped;
        if (status.empty()) {
            std::cerr << "Missing status at frame " << frame << "\n";
            return 1;
        }
        const combiner_status_t summary = status.read();
        if (summary != expected_status || !input.empty() || !output.empty() ||
            !config.empty() || !status.empty()) {
            std::cerr << "Frame " << frame << ": expected status " << expected_status
                      << ", got " << summary << ". Check frame metadata and stream counts.\n";
            return 1;
        }
        total_samples += length;
    }
    vectors >> std::ws;
    if (!vectors.eof()) {
        std::cerr << "Unexpected data after the final frame\n";
        return 1;
    }
    std::cout << "PASS: " << frames << " frames, " << total_samples << " samples\n";
    return 0;
}
