`timescale 1ns/1ps
module tb_fft;
    bit clk, reset_n, start, inverse, in_valid, out_ready, in_last;
    always #5 clk = !clk;
    wire done, ready, in_ready, out_valid, out_last;
    logic [63:0] in_data;
    wire [63:0] out_data;
    wire [7:0] out_keep, out_strb;

    fft_stream dut (
        .ap_clk(clk), .ap_rst_n(reset_n), .ap_start(start), .ap_done(done),
        .ap_ready(ready), .ap_idle(), .inverse(inverse),
        .input_r_TDATA(in_data), .input_r_TKEEP(8'hff), .input_r_TSTRB(8'hff),
        .input_r_TLAST(in_last), .input_r_TVALID(in_valid), .input_r_TREADY(in_ready),
        .output_r_TDATA(out_data), .output_r_TKEEP(out_keep), .output_r_TSTRB(out_strb),
        .output_r_TLAST(out_last), .output_r_TVALID(out_valid), .output_r_TREADY(out_ready)
    );

    localparam LENGTH = 4096;
    logic [63:0] samples[LENGTH], expected[LENGTH];
    int vectors, mode, count, i, q, frames, cycles, sent, received, status;
    bit input_taken, start_taken, finished, output_held;
    logic [80:0] held_word;
    logic [15:0] random_bits = 16'hb531;
    wire allow_input, allow_output;
`ifdef FFT_RANDOM_STALL
    assign allow_input = random_bits[0] | random_bits[1];
    assign allow_output = random_bits[3] | random_bits[4];
`else
    assign allow_input = 1;
    assign allow_output = 1;
`endif

    initial begin
        vectors = $fopen("../vectors.txt", "r");
        if (!vectors) $fatal(1, "Cannot open vectors.txt");
        repeat (4) @(negedge clk);
        reset_n = 1;
        status = $fscanf(vectors, "%d %d", mode, count);
        while (status == 2) begin
            // Load one packet and its entire reference transform before driving the DUT.
            if (count < 1 || count > LENGTH) $fatal(1, "Invalid input length");
            for (int n = 0; n < count; ++n) begin
                if ($fscanf(vectors, "%d %d", i, q) != 2) $fatal(1, "Missing input");
                samples[n] = {q, i};
            end
            for (int k = 0; k < LENGTH; ++k) begin
                if ($fscanf(vectors, "%d %d", i, q) != 2) $fatal(1, "Missing expected output");
                expected[k] = {q, i};
            end
            sent = 0; received = 0; cycles = 0;
            start_taken = 0; input_taken = 0; finished = 0; output_held = 0;
            inverse = mode;
            while (!finished || received < LENGTH) begin
                // Drive on the falling edge; hold an unaccepted input word unchanged.
                @(negedge clk);
                random_bits = {random_bits[14:0], ^(random_bits & 16'hb400)};
                start = !start_taken;
                out_ready = allow_output;
                if (!in_valid || input_taken) begin
                    in_valid = sent < count && allow_input;
                    if (in_valid) begin
                        in_data = samples[sent];
                        in_last = sent == count - 1;
                    end
                end

                @(posedge clk);
                if (++cycles > 100000) $fatal(1, "Timeout in frame %0d", frames);
                if (start && ready) start_taken = 1;
                if (done) finished = 1;
                input_taken = in_valid && in_ready;
                if (input_taken) ++sent;
                // An output that was stalled must still be valid and bit-for-bit stable.
                if (output_held && (out_valid !== 1'b1 ||
                    {out_data, out_keep, out_strb, out_last} !== held_word))
                    $fatal(1, "Output changed during backpressure");
                output_held = out_valid && !out_ready;
                held_word = {out_data, out_keep, out_strb, out_last};
                if (out_valid && out_ready) begin
                    if (received >= LENGTH || out_data !== expected[received] ||
                        out_last !== (received == LENGTH - 1) ||
                        out_keep !== 8'hff || out_strb !== 8'hff)
                        $fatal(1, "Frame %0d, bin %0d: expected %h, got %h, last=%b",
                               frames, received, expected[received], out_data, out_last);
                    ++received;
                end
            end
            if (sent != count) $fatal(1, "Incorrect input count");
            $display("Frame %0d: %0d input, %0d output, %0d cycles", frames, sent, received, cycles);
            ++frames;
            status = $fscanf(vectors, "%d %d", mode, count);
        end
        if (!$feof(vectors) || frames == 0) $fatal(1, "Incomplete vector file");
        $display("PASS: RTL matched %0d frames", frames);
        $finish;
    end
endmodule
