`timescale 1ns/1ps
// Testbench sink for M03. The ready path and the sample bus feed the actual M06 RTL.
module alignment_chain_check (
    input wire clk, reset_n,
    input wire [127:0] data,
    input wire [15:0] keep, strb,
    input wire last, valid,
    output wire ready,
    input wire sink_ready,
    input wire [31:0] first_index, config_id,
    output wire drained
);
    bit running, ending, start_pending, config_pending;
    bit done_seen, status_seen, residual_last_seen;
    logic [31:0] first, version, accepted;
    wire core_done, core_ready, config_ready, sample_ready, status_valid;
    wire [127:0] status;
    wire residual_valid, residual_last;
    wire [63:0] residual_data;
    wire [7:0] residual_keep, residual_strb;
    int unsigned last_wait;
    // Keep the final residual pending for at least four clocks on every frame.
    wire residual_ready = sink_ready && (!residual_last || last_wait >= 4);
    wire taken = valid && ready;
    wire delivered = residual_valid && residual_ready;
    wire [191:0] descriptor = {version, first, 32'd0, -32'sd16384, 32'd0, 32'd16384};

    assign ready = running && !ending && sample_ready;
    assign drained = !running && !valid;
    weighted_combiner_stream m06 (
        .ap_clk(clk), .ap_rst_n(reset_n), .ap_start(start_pending),
        .ap_done(core_done), .ap_ready(core_ready), .ap_idle(),
        .config_r_TDATA(descriptor), .config_r_TVALID(config_pending), .config_r_TREADY(config_ready),
        .input_r_TDATA(data), .input_r_TKEEP(keep), .input_r_TSTRB(strb),
        .input_r_TLAST(last), .input_r_TVALID(running && !ending && valid), .input_r_TREADY(sample_ready),
        .output_r_TDATA(residual_data), .output_r_TKEEP(residual_keep), .output_r_TSTRB(residual_strb),
        .output_r_TLAST(residual_last), .output_r_TVALID(residual_valid), .output_r_TREADY(residual_ready),
        .status_TDATA(status), .status_TVALID(status_valid), .status_TREADY(1'b1)
    );

    logic [64:0] expected[$];
    logic [64:0] next_word;
    logic signed [31:0] expected_i, expected_q;
    bit held;
    logic [80:0] held_word;
    always @(posedge clk) begin
        if (!reset_n) begin
            running <= 0;
            ending <= 0;
            start_pending <= 0;
            config_pending <= 0;
            accepted <= 0;
            last_wait <= 0;
            done_seen <= 0;
            status_seen <= 0;
            residual_last_seen <= 0;
            held <= 0;
            expected.delete();
        end else begin
            // An empty or rejected M03 frame produces no TLAST transaction for M06.
            if (!running && valid) begin
                first <= first_index;
                version <= config_id;
                running <= 1;
                start_pending <= 1;
                config_pending <= 1;
                ending <= 0;
                done_seen <= 0;
                status_seen <= 0;
                residual_last_seen <= 0;
                last_wait <= 0;
                accepted <= 0;
            end
            if (running && core_ready) start_pending <= 0;
            if (config_pending && config_ready) config_pending <= 0;
            if (running && core_done) done_seen <= 1;
            if (taken) begin
                // Weights (+0.5, -0.5) convert Q15 IQ differences to Q28 residuals.
                expected_i = ($signed(data[31:0]) - $signed(data[95:64])) <<< 12;
                expected_q = ($signed(data[63:32]) - $signed(data[127:96])) <<< 12;
                expected.push_back({last, expected_q, expected_i});
                accepted <= accepted + 1;
                if (last) ending <= 1;
            end
            if (held && (!residual_valid ||
                {residual_data,residual_keep,residual_strb,residual_last} !== held_word))
                $fatal(1, "M06 residual changed during backpressure");
            held <= residual_valid && !residual_ready;
            held_word <= {residual_data,residual_keep,residual_strb,residual_last};
            if (residual_valid && residual_last && last_wait < 4) last_wait <= last_wait + 1;
            if (delivered) begin
                if (!expected.size()) $fatal(1, "Extra M06 residual");
                next_word = expected.pop_front();
                if ({residual_last,residual_data} !== next_word ||
                    residual_keep !== 8'hff || residual_strb !== 8'hff)
                    $fatal(1, "M03/M06 residual or frame mismatch");
                if (residual_last) residual_last_seen <= 1;
            end
            if (status_valid) begin
                if (!running || status !== {32'd0, accepted, version, first})
                    $fatal(1, "M03/M06 first index, count, version or clipping mismatch");
                status_seen <= 1;
            end
            if (running && (done_seen || core_done) && (status_seen || status_valid) &&
                (residual_last_seen || (delivered && residual_last))) begin
                if (!ending || expected.size()) $fatal(1, "M06 incomplete frame");
                running <= 0;
            end
        end
    end
endmodule
