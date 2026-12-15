#pragma once

#include <ap_axi_sdata.h>
#include <ap_int.h>
#include <cstdint>
#include <hls_stream.h>

constexpr int alignment_taps = 96;
constexpr int alignment_capacity = 4096;
using alignment_input_t = ap_axiu<64, 0, 0, 0>;
using alignment_output_t = ap_axiu<128, 0, 0, 0>;

// Every call consumes one TLAST-terminated capture, including rejected captures.
// Control scalars and the signed Q16 tap table remain stable until ap_done.
void alignment_stream(hls::stream<alignment_input_t>& input,
                      hls::stream<alignment_output_t>& output,
                      std::uint32_t length, std::int32_t integer_delay,
                      std::uint32_t phase_step, std::uint32_t phase_zero,
                      std::uint32_t record_epoch, std::uint32_t window_first,
                      std::uint32_t window_end, std::uint32_t config_id,
                      std::uint32_t source_gap, const std::int32_t taps[alignment_taps],
                      ap_uint<128>& result);
