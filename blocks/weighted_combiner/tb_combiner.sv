`timescale 1ns/1ps
module tb_combiner;
    bit clk, reset_n, start;
    always #5 clk = !clk;
    wire ap_ready;
    bit cfg_valid, in_valid, in_last, out_ready, status_ready;
    logic [191:0] cfg_data;
    logic [127:0] in_data;
    wire cfg_ready, in_ready, out_valid, out_last, status_valid;
    wire [63:0] out_data;
    wire [7:0] out_keep, out_strb;
    wire [127:0] status_data;

    weighted_combiner_stream dut (
        .ap_clk(clk), .ap_rst_n(reset_n), .ap_start(start), .ap_ready(ap_ready),
        .ap_done(), .ap_idle(),
        .config_r_TDATA(cfg_data), .config_r_TVALID(cfg_valid), .config_r_TREADY(cfg_ready),
        .input_r_TDATA(in_data), .input_r_TKEEP(16'hffff), .input_r_TSTRB(16'hffff),
        .input_r_TLAST(in_last), .input_r_TVALID(in_valid), .input_r_TREADY(in_ready),
        .output_r_TDATA(out_data), .output_r_TKEEP(out_keep), .output_r_TSTRB(out_strb),
        .output_r_TLAST(out_last), .output_r_TVALID(out_valid), .output_r_TREADY(out_ready),
        .status_TDATA(status_data), .status_TVALID(status_valid), .status_TREADY(status_ready)
    );

`ifdef COMBINER_STALLS
    localparam bit STALLS = 1;
`else
    localparam bit STALLS = 0;
`endif
    logic [191:0] descriptors[$];
    logic [127:0] inputs[$], statuses[$];
    logic [63:0] expected[$];
    bit last_flags[$];
    int frame_ends[$];

    task automatic load_vectors;
        int file_id, nframes, count, i1, q1, i2, q2, oi, oq, clip;
        int wr1, wi1, wr2, wi2;
        logic [31:0] first_index, config_id, flags;
        file_id = $fopen("../vectors.txt", "r");
        if (!file_id || $fscanf(file_id, "%d", nframes) != 1 || nframes < 2)
            $fatal(1, "Need vectors for at least two configurations");
        repeat (nframes) begin
            if ($fscanf(file_id, "%d %d %d %d %d %d %d", first_index, config_id,
                        wr1, wi1, wr2, wi2, count) != 7 || count < 1)
                $fatal(1, "Bad frame header");
            descriptors.push_back({config_id, first_index, wi2, wr2, wi1, wr1});
            flags = 0;
            for (int n = 0; n < count; n++) begin
                if ($fscanf(file_id, "%d %d %d %d %d %d %d", i1, q1, i2, q2,
                            oi, oq, clip) != 7) $fatal(1, "Bad sample row");
                inputs.push_back({q2, i2, q1, i1});
                expected.push_back({oq, oi});
                last_flags.push_back(n == count - 1);
                flags[0] |= (clip != 0);
            end
            statuses.push_back({flags, count, config_id, first_index});
            frame_ends.push_back(inputs.size());
        end
        $fclose(file_id);
    endtask

    // Interrupt a real frame with a stalled output and no TLAST. Its pending
    // sample, active parameters and partial status must disappear on reset.
    task automatic reset_during_frame;
        bit config_accepted, output_pending;
        int input_count;
        input_count = 0;
        @(negedge clk);
        start = 1; cfg_valid = 1;
        cfg_data = {32'hface, 32'h7654, 32'd0, 32'd0, 32'd0, 32'd32768};
        in_valid = 1; in_last = 0; in_data = 128'hf;
        out_ready = 0; status_ready = 1;
        for (int n = 0; n < 128 && !output_pending; n++) begin
            @(posedge clk);
            if (cfg_valid && cfg_ready) config_accepted = 1;
            if (in_valid && in_ready) input_count++;
            if (status_valid) $fatal(1, "Status issued before aborted frame ended");
            output_pending = out_valid;
            @(negedge clk);
            if (config_accepted) cfg_valid = 0;
        end
        if (!config_accepted || input_count == 0 || !output_pending)
            $fatal(1, "Reset stimulus did not reach a pending output");
        reset_n = 0; start = 0; in_valid = 0;
        repeat (4) @(negedge clk);
        reset_n = 1; out_ready = 1;
        repeat (10) begin
            @(posedge clk);
            if (out_valid !== 1'b0 || status_valid !== 1'b0)
                $fatal(1, "Aborted frame leaked data/status after reset");
        end
    endtask

    initial begin
        int cfg_sent, sent, received, complete_frames, reports, starts, cycles;
        int output_stalls, status_stalls, status_wait, gaps;
        int first_input_cycle, first_output_latency, previous_output_cycle, max_output_gap;
        bit cfg_taken, input_taken, held_output, held_status, next_descriptor_offered;
        logic [80:0] held_word;
        logic [127:0] held_report;
        logic [15:0] random_bits;

        cfg_sent = 0; sent = 0; received = 0; complete_frames = 0;
        reports = 0; starts = 0; cycles = 0;
        output_stalls = 0; status_stalls = 0; status_wait = 0; gaps = 0;
        first_input_cycle = 0; first_output_latency = 0; previous_output_cycle = 0; max_output_gap = 0;
        load_vectors();
        repeat (4) @(negedge clk);
        reset_n = 1;
        reset_during_frame();
        random_bits = 16'hb531;
        while (received < expected.size() || reports < statuses.size()) begin
            @(negedge clk);
            random_bits = {random_bits[14:0], ^(random_bits & 16'hb400)};
            start = starts < descriptors.size();
            if (!cfg_valid || cfg_taken) begin
                cfg_valid = cfg_sent < descriptors.size();
                if (cfg_valid) cfg_data = descriptors[cfg_sent];
            end
            if (!in_valid || input_taken) begin
                in_valid = sent < inputs.size() && (!STALLS || |random_bits[1:0]);
                if (in_valid) begin
                    in_data = inputs[sent];
                    in_last = last_flags[sent];
                end
            end
            out_ready = !STALLS || |random_bits[4:3];
            status_ready = !STALLS || (status_wait >= 3 && random_bits[5]);

            @(posedge clk);
            if (++cycles > 1000 + inputs.size() * 30)
                $fatal(1, "Timed out, inputs %0d outputs %0d reports %0d", sent, received, reports);
            if (start && ap_ready) starts++;
            if (cfg_valid && cfg_sent > complete_frames) next_descriptor_offered = 1;
            cfg_taken = cfg_valid && cfg_ready;
            if (cfg_taken) cfg_sent++;
            input_taken = in_valid && in_ready;
            if (input_taken && sent == 0) first_input_cycle = cycles;
            if (input_taken) sent++;
            if (!in_valid && sent < inputs.size()) gaps++;

            if (held_output && (out_valid !== 1'b1 ||
                {out_data, out_keep, out_strb, out_last} !== held_word))
                $fatal(1, "Output changed under backpressure at sample %0d", received);
            held_output = out_valid && !out_ready;
            held_word = {out_data, out_keep, out_strb, out_last};
            if (held_output) output_stalls++;
            if (out_valid && out_ready) begin
                if (received >= sent || out_data !== expected[received] ||
                    out_last !== last_flags[received] || out_keep !== 8'hff || out_strb !== 8'hff)
                    $fatal(1, "Sample %0d expected %h got %h, last %b", received,
                           expected[received], out_data, out_last);
                if (out_last) complete_frames++;
                if (received == 0) first_output_latency = cycles - first_input_cycle;
                else if (!last_flags[received-1] && cycles - previous_output_cycle > max_output_gap)
                    max_output_gap = cycles - previous_output_cycle;
                previous_output_cycle = cycles;
                received++;
            end

            if (held_status && (status_valid !== 1'b1 || status_data !== held_report))
                $fatal(1, "Status changed under backpressure for frame %0d", reports);
            held_status = status_valid && !status_ready;
            held_report = status_data;
            if (held_status) begin
                status_wait++;
                status_stalls++;
            end
            if (status_valid && status_ready) begin
                if (reports >= cfg_sent || sent < frame_ends[reports] ||
                    status_data !== statuses[reports])
                    $fatal(1, "Frame %0d expected status %h got %h", reports, statuses[reports], status_data);
                reports++;
                status_wait = 0;
            end
        end
        @(negedge clk);
        start = 0; cfg_valid = 0; in_valid = 0; out_ready = 1; status_ready = 1;
        repeat (12) begin
            @(posedge clk);
            if (out_valid || status_valid) $fatal(1, "Extra output after final frame");
        end
        if (sent != inputs.size() || cfg_sent != descriptors.size() ||
            complete_frames != descriptors.size() || !next_descriptor_offered)
            $fatal(1, "Frame count or configuration overlap coverage failed");
        if (STALLS && (output_stalls == 0 || status_stalls == 0 || gaps == 0))
            $fatal(1, "Missing backpressure or gap coverage");
        if (!STALLS && max_output_gap != 1)
            $fatal(1, "Continuous input produced an output interval of %0d clocks", max_output_gap);
        $display("First input-to-output handshake %0d clocks; maximum within-frame output interval %0d clocks",
                 first_output_latency, max_output_gap);
        $display("PASS: RTL %0d frames, %0d samples, %0d cycles, %0d data stalls, %0d status stalls",
                 complete_frames, received, cycles, output_stalls, status_stalls);
        $finish;
    end
endmodule
