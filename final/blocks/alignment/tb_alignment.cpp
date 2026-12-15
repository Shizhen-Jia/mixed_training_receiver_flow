#include "alignment.h"
#include "../weighted_combiner/combiner.h"
#include <array>
#include <fstream>
#include <iostream>
#include <vector>

using aligned_pair = std::array<std::int32_t, 4>;

// Feed the checked AXIS words, including TLAST, into the actual downstream M06 kernel.
static bool check_combiner(hls::stream<combiner_input_t>& input,
                           const std::vector<aligned_pair>& expected,
                           std::uint32_t first, std::uint32_t config_id) {
    hls::stream<combiner_output_t> output;
    hls::stream<combiner_config_t> config;
    hls::stream<combiner_status_t> status;
    combiner_config_t descriptor = 0;
    descriptor.range(31, 0) = 16384;
    descriptor.range(95, 64) = -16384;
    descriptor.range(159, 128) = first;
    descriptor.range(191, 160) = config_id;
    config.write(descriptor);
    weighted_combiner_stream(input, output, config, status);

    for (std::size_t n = 0; n < expected.size(); ++n) {
        if (output.empty()) return false;
        const combiner_output_t word = output.read();
        const ap_int<32> i = word.data.range(31, 0);
        const ap_int<32> q = word.data.range(63, 32);
        const aligned_pair& z = expected[n];
        if (i != (z[0] - z[2]) * 4096 || q != (z[1] - z[3]) * 4096 ||
            word.keep != 0xff || word.strb != 0xff || word.last != (n + 1 == expected.size())) {
            std::cerr << "M06 residual or sideband mismatch at sample " << n << "\n";
            return false;
        }
    }
    combiner_status_t summary = 0;
    summary.range(31, 0) = first;
    summary.range(63, 32) = config_id;
    summary.range(95, 64) = static_cast<std::uint32_t>(expected.size());
    return !status.empty() && status.read() == summary && status.empty() &&
           output.empty() && input.empty() && config.empty();
}

int main(int argc, char** argv) {
    if (argc != 2) {
        std::cerr << "Expected a vector file path\n";
        return 1;
    }
    std::ifstream vectors(argv[1]);
    int frames;
    if (!(vectors >> frames) || frames < 1) return 1;
    hls::stream<alignment_input_t> input;
    hls::stream<alignment_output_t> output;
    std::uint64_t total = 0;
    for (int frame = 0; frame < frames; ++frame) {
        std::uint32_t length, step, phase_zero, epoch, win_first, win_end, id, gap;
        std::uint32_t actual, expected_first, expected_count, flags;
        std::int32_t delay, taps[alignment_taps];
        if (!(vectors >> length >> delay >> step >> phase_zero >> epoch >> win_first >> win_end >>
              id >> gap >> actual >> expected_first >> expected_count >> flags) ||
            actual == 0 || expected_count > alignment_capacity) {
            std::cerr << "Invalid header at frame " << frame << "\n";
            return 1;
        }
        for (auto& tap : taps) if (!(vectors >> tap)) return 1;
        for (std::uint32_t m = 0; m < actual; ++m) {
            int i1, q1, i2, q2, keep, strb;
            if (!(vectors >> i1 >> q1 >> i2 >> q2 >> keep >> strb)) return 1;
            alignment_input_t word;
            word.data.range(15, 0) = i1;
            word.data.range(31, 16) = q1;
            word.data.range(47, 32) = i2;
            word.data.range(63, 48) = q2;
            word.keep = keep;
            word.strb = strb;
            word.last = m + 1 == actual;
            input.write(word);
        }
        ap_uint<128> summary;
        alignment_stream(input, output, length, delay, step, phase_zero, epoch, win_first,
                         win_end, id, gap, taps, summary);
        ap_uint<128> expected_status = 0;
        expected_status.range(31, 0) = expected_first;
        expected_status.range(63, 32) = expected_count;
        expected_status.range(95, 64) = id;
        expected_status.range(127, 96) = flags;
        if (summary != expected_status || !input.empty()) {
            std::cerr << "Frame " << frame << ": expected summary " << expected_status
                      << ", got " << summary << " or unconsumed input\n";
            return 1;
        }

        std::vector<aligned_pair> expected(expected_count);
        hls::stream<combiner_input_t> combiner_input;
        for (std::uint32_t n = 0; n < expected_count; ++n) {
            if (output.empty()) {
                std::cerr << "Missing M03 output for frame " << frame << " at " << n << "\n";
                return 1;
            }
            const alignment_output_t word = output.read();
            for (int lane = 0; lane < 4; ++lane) {
                if (!(vectors >> expected[n][lane])) return 1;
                const ap_int<32> code = word.data.range(32 * lane + 31, 32 * lane);
                if (code != expected[n][lane]) {
                    std::cerr << "Frame " << frame << ", output " << n << ", lane " << lane
                              << ": expected " << expected[n][lane] << ", got " << code << "\n";
                    return 1;
                }
            }
            if (word.keep != 0xffff || word.strb != 0xffff || word.last != (n + 1 == expected_count)) {
                std::cerr << "Invalid M03 sidebands at frame " << frame << ", output " << n << "\n";
                return 1;
            }
            combiner_input.write(word);
        }
        if (!output.empty() || (expected_count && !check_combiner(combiner_input, expected, expected_first, id))) {
            std::cerr << "M03/M06 stream contract failed at frame " << frame << "\n";
            return 1;
        }
        total += expected_count;
    }
    vectors >> std::ws;
    if (!vectors.eof()) return 1;
    std::cout << "PASS: M03 " << frames << " frames, " << total
              << " aligned pairs checked through M06\n";
    return 0;
}
