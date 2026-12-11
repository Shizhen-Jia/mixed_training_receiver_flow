`timescale 1ns/1ps
module tb_combiner_control;
    bit aclk, aresetn;
    always #5 aclk = !aclk;

    logic [5:0] s_axi_awaddr, s_axi_araddr;
    bit s_axi_awvalid, s_axi_wvalid, s_axi_bready, s_axi_arvalid, s_axi_rready;
    wire s_axi_awready, s_axi_wready, s_axi_bvalid, s_axi_arready, s_axi_rvalid;
    logic [31:0] s_axi_wdata;
    logic [3:0] s_axi_wstrb;
    wire [1:0] s_axi_bresp, s_axi_rresp;
    wire [31:0] s_axi_rdata;
    logic [127:0] s_axis_tdata;
    wire [15:0] s_axis_tkeep = 16'hffff, s_axis_tstrb = 16'hffff;
    bit s_axis_tvalid, s_axis_tlast, m_axis_tready;
    wire s_axis_tready, m_axis_tvalid, m_axis_tlast;
    wire [63:0] m_axis_tdata;
    wire [7:0] m_axis_tkeep, m_axis_tstrb;
    combiner_control dut (.*);

    localparam [5:0] CMD = 0, WR1 = 4, WI1 = 8, WR2 = 12, WI2 = 16,
                     FIRST = 20, CFG_ID = 24, DONE_FIRST = 32, DONE_ID = 36,
                     DONE_COUNT = 40, DONE_FLAGS = 44;
    localparam [1:0] OKAY = 0, SLVERR = 2;
    int writes = 0, delivered = 0;
    bit stalled;
    logic [80:0] held_output;

    always @(posedge aclk) begin
        if (!aresetn) stalled = 0;
        else begin
            if (stalled && (m_axis_tvalid !== 1'b1 ||
                {m_axis_tdata, m_axis_tkeep, m_axis_tstrb, m_axis_tlast} !== held_output))
                $fatal(1, "Residual packet changed while stalled");
            stalled = m_axis_tvalid && !m_axis_tready;
            held_output = {m_axis_tdata, m_axis_tkeep, m_axis_tstrb, m_axis_tlast};
            if (m_axis_tvalid && m_axis_tready) delivered++;
        end
    end

    task automatic send_address(input logic [5:0] addr);
        @(negedge aclk);
        s_axi_awaddr = addr;
        s_axi_awvalid = 1;
        do @(posedge aclk); while (s_axi_awready !== 1'b1);
        @(negedge aclk);
        s_axi_awvalid = 0;
    endtask

    task automatic send_data(input logic [31:0] data, input logic [3:0] strobe);
        @(negedge aclk);
        s_axi_wdata = data;
        s_axi_wstrb = strobe;
        s_axi_wvalid = 1;
        do @(posedge aclk); while (s_axi_wready !== 1'b1);
        @(negedge aclk);
        s_axi_wvalid = 0;
    endtask

    task automatic write_reg(input logic [5:0] addr, input logic [31:0] data,
                             input logic [3:0] strobe = 4'hf,
                             input logic [1:0] response = OKAY);
        // Skew the two write channels in alternating directions.
        if (writes % 2 == 0) begin
            send_address(addr);
            repeat (2) @(negedge aclk);
            send_data(data, strobe);
        end else begin
            send_data(data, strobe);
            repeat (2) @(negedge aclk);
            send_address(addr);
        end
        writes++;
        while (s_axi_bvalid !== 1'b1) @(negedge aclk);
        repeat (3) begin
            @(posedge aclk);
            if (s_axi_bvalid !== 1'b1 || s_axi_bresp !== response)
                $fatal(1, "Write %h to %h expected BRESP %h, got %h", data, addr, response, s_axi_bresp);
        end
        @(negedge aclk);
        s_axi_bready = 1;
        @(negedge aclk);
        s_axi_bready = 0;
    endtask

    task automatic read_reg(input logic [5:0] addr, output logic [31:0] data,
                            input logic [1:0] response = OKAY, input int hold_cycles = 3);
        @(negedge aclk);
        s_axi_araddr = addr;
        s_axi_arvalid = 1;
        do @(posedge aclk); while (s_axi_arready !== 1'b1);
        @(negedge aclk);
        s_axi_arvalid = 0;
        while (s_axi_rvalid !== 1'b1) @(negedge aclk);
        data = s_axi_rdata;
        repeat (hold_cycles) begin
            @(posedge aclk);
            if (s_axi_rvalid !== 1'b1 || s_axi_rresp !== response || s_axi_rdata !== data)
                $fatal(1, "Read %h returned unstable data or wrong RRESP", addr);
        end
        @(negedge aclk);
        s_axi_rready = 1;
        @(negedge aclk);
        s_axi_rready = 0;
    endtask

    task automatic expect_reg(input logic [5:0] addr, input logic [31:0] expected,
                              input logic [1:0] response = OKAY, input int hold_cycles = 3);
        logic [31:0] actual;
        read_reg(addr, actual, response, hold_cycles);
        if (actual !== expected)
            $fatal(1, "Read %h expected %h, got %h", addr, expected, actual);
    endtask

    task automatic send_sample(input int i1, q1, i2, q2, input bit last);
        @(negedge aclk);
        s_axis_tdata = {q2, i2, q1, i1};
        s_axis_tlast = last;
        s_axis_tvalid = 1;
        do @(posedge aclk); while (s_axis_tready !== 1'b1);
        @(negedge aclk);
        s_axis_tvalid = 0;
    endtask

    task automatic expect_sample(input logic [31:0] i, q, input bit last);
        while (m_axis_tvalid !== 1'b1) @(negedge aclk);
        if (m_axis_tdata !== {q,i} || m_axis_tkeep !== 8'hff ||
            m_axis_tstrb !== 8'hff || m_axis_tlast !== last)
            $fatal(1, "Expected IQ %h, last %b; got %h, last %b", {q,i}, last, m_axis_tdata, m_axis_tlast);
        @(negedge aclk);
        m_axis_tready = 1;
        @(negedge aclk);
        m_axis_tready = 0;
    endtask

    task automatic expect_result(input logic [31:0] first, cfg, count, flags);
        logic [31:0] state;
        do begin
            read_reg(CMD, state);
            if (state !== 1 && state !== 2) $fatal(1, "Unexpected completion state %h", state);
        end while (state != 2);
        expect_reg(DONE_FIRST, first);
        expect_reg(DONE_ID, cfg);
        expect_reg(DONE_COUNT, count);
        expect_reg(DONE_FLAGS, flags);
    endtask

    task automatic reset_design;
        @(negedge aclk);
        aresetn = 0;
        s_axis_tvalid = 0;
        repeat (6) @(negedge aclk);
        aresetn = 1;
        @(negedge aclk);
    endtask

    initial begin
        reset_design();
        expect_reg(CMD, 0);
        expect_reg(6'h1c, 0, SLVERR);
        write_reg(DONE_COUNT, 1, 4'hf, SLVERR);
        write_reg(CMD, 1, 4'b1110);
        expect_reg(CMD, 0);
        write_reg(CMD, 2, 4'hf, SLVERR);

        write_reg(WR1, 98304);  // w1 = 3, w2 = 0
        write_reg(FIRST, 32'h11223344);
        write_reg(FIRST, 32'haabbccdd, 4'b0101);
        expect_reg(FIRST, 32'h11bb33dd);
        write_reg(CFG_ID, 32'h89abcdef);
        write_reg(CMD, 1);
        send_sample(98304, 32768, -4096, 12288, 0);
        write_reg(CMD, 1, 4'hf, SLVERR);
        write_reg(CMD, 2, 4'hf, SLVERR);

        // Prepare a new descriptor during a gap before this frame's TLAST. An outstanding
        // read must preserve the old shadow value until its response transfers.
        fork
            expect_reg(WR1, 98304, OKAY, 32);
            begin
                wait (s_axi_rvalid === 1'b1);
                write_reg(WR1, 0);
            end
        join
        write_reg(WI2, 32768);  // New frame: w1 = 0, w2 = j
        write_reg(FIRST, 901);
        send_sample(32768, -16384, -4096, 12288, 1);
        while (m_axis_tvalid !== 1'b1) @(negedge aclk);
        write_reg(CFG_ID, 42);  // Output is held throughout this shadow edit.
        expect_sample(32'h7fffffff, 32'h30000000, 0);
        while (m_axis_tvalid !== 1'b1) @(negedge aclk);
        // Completion must wait for the final output handshake, even when
        // the HLS computation and its summary are already available.
        repeat (12) @(negedge aclk);
        expect_reg(CMD, 1);
        expect_sample(32'h30000000, 32'he8000000, 1);
        expect_result(32'h11bb33dd, 32'h89abcdef, 2, 1);
        write_reg(CMD, 1, 4'hf, SLVERR);
        expect_result(32'h11bb33dd, 32'h89abcdef, 2, 1);
        write_reg(CMD, 2);
        expect_reg(CMD, 0);

        write_reg(CMD, 1);
        send_sample(32768, -16384, -4096, 12288, 1);
        expect_sample(32'h06000000, 32'h02000000, 1);
        expect_result(901, 42, 1, 0);
        write_reg(CMD, 2);

        // Abort a partial frame and a partial AXI-Lite write at the same reset.
        write_reg(CMD, 1);
        @(negedge aclk);
        s_axis_tdata = {-32'sd34, 32'd170, 32'd84, 32'd127};
        s_axis_tlast = 0;
        s_axis_tvalid = 1;
        do @(negedge aclk); while (m_axis_tvalid !== 1'b1);
        send_address(WR2);
        reset_design();
        expect_reg(CMD, 0);
        expect_reg(DONE_COUNT, 0);
        expect_reg(WI2, 0);
        if (m_axis_tvalid !== 1'b0) $fatal(1, "Stale residual after reset");
        write_reg(WR1, 16384);
        write_reg(WI1, 8192);
        write_reg(FIRST, 7);
        write_reg(CFG_ID, 233);
        write_reg(CMD, 1);
        send_sample(32768, 16384, -4096, 12288, 1);
        expect_sample(32'h0a000000, 0, 1);
        expect_result(7, 233, 1, 0);
        write_reg(CMD, 2);
        expect_reg(CMD, 0);
        if (delivered != 4) $fatal(1, "Delivered %0d outputs, expected four", delivered);
        $display("PASS: AXI-Lite shadow commit, stalls, frame status and reset recovery");
        $finish;
    end

    initial begin
        repeat (5000) @(posedge aclk);
        $fatal(1, "AXI-Lite timeout, writes=%0d delivered=%0d", writes, delivered);
    end
endmodule
