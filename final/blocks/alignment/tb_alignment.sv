`timescale 1ns/1ps
module tb_alignment;
    `include "alignment_regs.svh"
    bit clk, reset_n;
    always #5 clk = !clk;

    logic [REG_ADDR_WIDTH-1:0] awaddr, araddr;
    logic [31:0] wdata;
    bit awvalid, wvalid, bready, arvalid, rready;
    wire awready, wready, bvalid, arready, rvalid;
    wire [1:0] bresp, rresp;
    wire [31:0] rdata;
    logic [63:0] in_data;
    logic [7:0] in_keep, in_strb;
    bit in_valid, in_last, sink_ready;
    wire in_ready, out_valid, out_last, out_ready, chain_drained;
    wire [127:0] out_data;
    wire [15:0] out_keep, out_strb;
    alignment_stream dut (
        .ap_clk(clk), .ap_rst_n(reset_n),
        .s_axi_control_AWADDR(awaddr), .s_axi_control_AWVALID(awvalid), .s_axi_control_AWREADY(awready),
        .s_axi_control_WDATA(wdata), .s_axi_control_WSTRB(4'hf),
        .s_axi_control_WVALID(wvalid), .s_axi_control_WREADY(wready),
        .s_axi_control_BRESP(bresp), .s_axi_control_BVALID(bvalid), .s_axi_control_BREADY(bready),
        .s_axi_control_ARADDR(araddr), .s_axi_control_ARVALID(arvalid), .s_axi_control_ARREADY(arready),
        .s_axi_control_RDATA(rdata), .s_axi_control_RRESP(rresp),
        .s_axi_control_RVALID(rvalid), .s_axi_control_RREADY(rready),
        .input_r_TDATA(in_data), .input_r_TKEEP(in_keep), .input_r_TSTRB(in_strb),
        .input_r_TLAST(in_last), .input_r_TVALID(in_valid), .input_r_TREADY(in_ready),
        .output_r_TDATA(out_data), .output_r_TKEEP(out_keep), .output_r_TSTRB(out_strb),
        .output_r_TLAST(out_last), .output_r_TVALID(out_valid), .output_r_TREADY(out_ready)
    );

    integer file_id, frames, frame, delay_integer, actual_length, expected_count;
    logic [31:0] length, phase_step, phase_zero, epoch, window_first, window_end;
    logic [31:0] frame_id, gap, expected_first, expected_flags;
    integer taps[96];
    logic [63:0] samples[$];
    logic [15:0] byte_masks[$];
    logic [127:0] expected[$];

`ifdef ALIGNMENT_CHAIN
    // Observe M06 output handshakes independently of the M03 scoreboard.
    int residuals = 0, residual_frames = 0, last_residual_cycle = -1;
    int expected_residual_frames = 0;
    alignment_chain_check chain(.clk(clk), .reset_n(reset_n), .data(out_data),
        .keep(out_keep), .strb(out_strb), .last(out_last), .valid(out_valid), .ready(out_ready),
        .sink_ready(sink_ready), .first_index(expected_first), .config_id(frame_id), .drained(chain_drained));
`else
    assign out_ready = sink_ready;
    assign chain_drained = 1;
`endif
`ifdef ALIGNMENT_STALLS
    localparam bit STALLS = 1;
`else
    localparam bit STALLS = 0;
`endif

    logic [15:0] lfsr = 16'hb531;
    always @(negedge clk) begin
        lfsr = {lfsr[14:0], ^(lfsr & 16'hb400)};
        sink_ready = !STALLS || |lfsr[4:3];
    end

    function automatic int tick();
        return int'($time / 10);
    endfunction

`ifdef ALIGNMENT_CHAIN
    always @(posedge clk) begin
        if (reset_n && chain.delivered) begin
            residuals++;
            if (chain.residual_last) begin
                residual_frames++;
                last_residual_cycle = tick();
            end
        end
    end
`endif

    // All AXI masters drive on the falling edge, then sample handshakes on the rising edge.
    int start_cycle;
    task automatic write_reg(input int address, input logic [31:0] value);
        @(negedge clk); awaddr = address; awvalid = 1;
        do @(posedge clk); while (awready !== 1);
        @(negedge clk); awvalid = 0; wdata = value; wvalid = 1;
        do @(posedge clk); while (wready !== 1);
        if (address == REG_CONTROL && value == 1) start_cycle = tick();
        @(negedge clk); wvalid = 0; bready = 1;
        do @(posedge clk); while (bvalid !== 1);
        if (bresp !== 0) $fatal(1, "Frame %0d: write %h returned %h", frame, address, bresp);
        @(negedge clk); bready = 0;
    endtask

    task automatic read_reg(input int address, output logic [31:0] value);
        @(negedge clk); araddr = address; arvalid = 1;
        do @(posedge clk); while (arready !== 1);
        @(negedge clk); arvalid = 0; rready = 1;
        do @(posedge clk); while (rvalid !== 1);
        value = rdata;
        if (rresp !== 0) $fatal(1, "Frame %0d: read %h returned %h", frame, address, rresp);
        @(negedge clk); rready = 0;
    endtask

    task automatic load_frame;
        int i1, q1, i2, q2, keep_code, strb_code;
        samples.delete(); byte_masks.delete(); expected.delete();
        if ($fscanf(file_id, "%d %d %d %d %d %d %d %d %d %d %d %d %d",
                    length, delay_integer, phase_step, phase_zero, epoch, window_first, window_end,
                    frame_id, gap, actual_length, expected_first, expected_count, expected_flags) != 13)
            $fatal(1, "Malformed vector header at frame %0d", frame);
        if (actual_length <= 0 || expected_count < 0) $fatal(1, "Invalid vector counts");
        for (int t = 0; t < 96; t++)
            if ($fscanf(file_id, "%d", taps[t]) != 1) $fatal(1, "Missing tap %0d", t);
        repeat (actual_length) begin
            if ($fscanf(file_id, "%d %d %d %d %d %d", i1, q1, i2, q2, keep_code, strb_code) != 6)
                $fatal(1, "Missing raw sample");
            samples.push_back({q2[15:0], i2[15:0], q1[15:0], i1[15:0]});
            byte_masks.push_back({strb_code[7:0], keep_code[7:0]});
        end
        repeat (expected_count) begin
            if ($fscanf(file_id, "%d %d %d %d", i1, q1, i2, q2) != 4) $fatal(1, "Missing aligned sample");
            expected.push_back({q2, i2, q1, i1});
        end
    endtask

    task automatic start_frame;
        write_reg(REG_LENGTH, length); write_reg(REG_DELAY, delay_integer);
        write_reg(REG_STEP, phase_step); write_reg(REG_ZERO, phase_zero); write_reg(REG_EPOCH, epoch);
        write_reg(REG_FIRST, window_first); write_reg(REG_END, window_end);
        write_reg(REG_VERSION, frame_id); write_reg(REG_GAP, gap);
        for (int t = 0; t < 96; t++) write_reg(REG_TAPS + 4*t, taps[t]);
        write_reg(REG_CONTROL, 1);
    endtask

    bit active, held;
    logic [160:0] held_word;
    int received, first_in_cycle, first_out_cycle, last_out_cycle, max_interval;
    int total_samples = 0, stalls_seen = 0, input_gaps = 0;
    always @(posedge clk) begin
        if (!reset_n) held = 0;
        else begin
            if (held && (out_valid !== 1 || {out_data, out_keep, out_strb, out_last} !== held_word))
                $fatal(1, "Frame %0d sample %0d changed under backpressure", frame, received);
            held = out_valid && !out_ready;
            held_word = {out_data, out_keep, out_strb, out_last};
            if (held) stalls_seen++;
            if (out_valid && (!active || received >= expected_count))
                $fatal(1, "Unexpected aligned sample in frame %0d", frame);
            if (active && in_valid && in_ready && first_in_cycle < 0) first_in_cycle = tick();
            if (out_valid && out_ready) begin
                if (out_data !== expected[received] || out_last !== (received == expected_count - 1)
                    || out_keep !== 16'hffff || out_strb !== 16'hffff)
                    $fatal(1, "Frame %0d sample %0d expected %h got %h TLAST=%b",
                           frame, received, expected[received], out_data, out_last);
                if (received == 0) first_out_cycle = tick();
                else if (tick() - last_out_cycle > max_interval) max_interval = tick() - last_out_cycle;
                last_out_cycle = tick(); received++; total_samples++;
            end
        end
    end

    task automatic drive_samples(input int count, input bit terminate_frame);
        for (int n = 0; n < count; n++) begin
            @(negedge clk);
            // Decide gaps from the sample index so concurrent ready generation is independent.
            if (STALLS && n % 11 == 3) begin
                in_valid = 0; input_gaps += 3;
                repeat (3) @(negedge clk);
            end
            in_data = samples[n]; {in_strb, in_keep} = byte_masks[n];
            in_last = terminate_frame && n == count - 1;
            in_valid = 1;
            do @(posedge clk); while (in_ready !== 1);
        end
        @(negedge clk); in_valid = 0; in_last = 0;
    endtask

    task automatic reset_dut;
        @(negedge clk); reset_n = 0; in_valid = 0;
        repeat (5) @(negedge clk);
        reset_n = 1;
        repeat (5) @(negedge clk);
    endtask

    task automatic check_result_word(input int address, input logic [31:0] want);
        logic [31:0] got;
        read_reg(address, got);
        if (got !== want) $fatal(1, "Frame %0d register %h expected %h got %h", frame, address, want, got);
    endtask

    initial begin
        logic [31:0] control;
        int config_start, previous_start;
        file_id = $fopen("../vectors.txt", "r");
        if (!file_id || $fscanf(file_id, "%d", frames) != 1 || frames < 1) $fatal(1, "Missing test vectors");
        reset_dut();

        // Abort an actual capture before TLAST. The first following complete frame
        // must acquire fresh configuration, samples and phase from its descriptor.
        length = 128; delay_integer = 0; phase_step = 0; phase_zero = 0; epoch = 0;
        window_first = 0; window_end = 0; frame_id = 'hdead; gap = 0;
        for (int t = 0; t < 96; t++) taps[t] = (t == 47) ? 65536 : 0;
        repeat (8) begin samples.push_back(64'h1234fedcaa558000); byte_masks.push_back(16'hffff); end
        start_frame(); drive_samples(8, 0); reset_dut();
        read_reg(REG_CONTROL, control);
        if (control[2:0] !== 3'b100) $fatal(1, "Stale control status after reset: %h", control);

        for (frame = 0; frame < frames; frame++) begin
            load_frame();
            received = 0; first_in_cycle = -1; first_out_cycle = -1; max_interval = 0;
            active = 1;
            config_start = tick();
            if (frame == 1)
                $display("First-to-second configuration start interval %0d clocks", config_start - previous_start);
            previous_start = config_start;
            start_frame();
            drive_samples(actual_length, 1);
            do begin
                read_reg(REG_CONTROL, control);
                if (!control[1]) repeat (24) @(negedge clk);
            end while (control[1] !== 1'b1);
            check_result_word(REG_RESULT0, expected_first); check_result_word(REG_RESULT1, expected_count);
            check_result_word(REG_RESULT2, frame_id); check_result_word(REG_RESULT3, expected_flags);
            wait (received == expected_count);
            @(negedge clk); active = 0;
`ifdef ALIGNMENT_CHAIN
            if (expected_count > 0) expected_residual_frames++;
            wait (chain_drained === 1);
            if (residuals != total_samples || residual_frames != expected_residual_frames)
                $fatal(1, "M06 output count or frame count mismatch after frame %0d", frame);
            if (frame_id == 1 && expected_count == 1222) begin
                $display("CHAIN nominal config-to-residual-last inclusive %0d clocks, M06 tail %0d clocks",
                         last_residual_cycle - config_start + 1, last_residual_cycle - last_out_cycle);
                if (3 * (last_residual_cycle - config_start + 1) > 512 * length)
                    $fatal(1, "Nominal chain exceeded one observation interval");
            end
`endif
            if (length == 1536 && window_first == 0 && window_end == 0 && expected_count > 1) begin
                $display("Nominal frame id %0d outputs %0d config-to-start %0d start-to-last %0d first-input-to-last %0d first-input-to-first-output %0d mean-output-interval %.2f max-interval %0d clocks",
                    frame_id, expected_count, start_cycle - config_start, last_out_cycle - start_cycle,
                    last_out_cycle - first_in_cycle, first_out_cycle - first_in_cycle,
                    real'(last_out_cycle - first_out_cycle) / (received - 1), max_interval);
                // At 100 MHz the 585,937.5-pair/s capture rate allows 512/3 clocks per raw pair.
                if (!STALLS && 3 * (last_out_cycle - config_start + 1) > 512 * length)
                    $fatal(1, "Nominal configuration and replay exceed one observation interval");
            end
        end
        $fclose(file_id);
        repeat (12) @(negedge clk); wait (chain_drained === 1);
`ifdef ALIGNMENT_CHAIN
        $display("PASS: CHAIN %0d residual frames, %0d residual words, %0d empty frames",
                 residual_frames, residuals, frames - residual_frames);
`endif
        if (STALLS && (!input_gaps || !stalls_seen)) $fatal(1, "Missing AXIS gap or output stall coverage");
        $display("PASS: RTL %0d frames, %0d aligned pairs, %0d input gap clocks, %0d output stall clocks",
                 frames, total_samples, input_gaps, stalls_seen);
        $finish;
    end
    initial begin
        repeat (8000000) @(posedge clk);
        $fatal(1, "Alignment RTL timeout at frame %0d, received %0d/%0d", frame, received, expected_count);
    end
endmodule
