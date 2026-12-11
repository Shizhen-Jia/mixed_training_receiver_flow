`timescale 1ns/1ps
// PS-facing M06 top. One accepted START snapshots all six shadow words.
module combiner_control (
    input  logic         aclk,
    input  logic         aresetn,
    input  logic [5:0]   s_axi_awaddr,
    input  logic         s_axi_awvalid,
    output logic         s_axi_awready,
    input  logic [31:0]  s_axi_wdata,
    input  logic [3:0]   s_axi_wstrb,
    input  logic         s_axi_wvalid,
    output logic         s_axi_wready,
    output logic [1:0]   s_axi_bresp,
    output logic         s_axi_bvalid,
    input  logic         s_axi_bready,
    input  logic [5:0]   s_axi_araddr,
    input  logic         s_axi_arvalid,
    output logic         s_axi_arready,
    output logic [31:0]  s_axi_rdata,
    output logic [1:0]   s_axi_rresp,
    output logic         s_axi_rvalid,
    input  logic         s_axi_rready,
    input  logic [127:0] s_axis_tdata,
    input  logic [15:0]  s_axis_tkeep, s_axis_tstrb,
    input  logic         s_axis_tvalid, s_axis_tlast,
    output logic         s_axis_tready,
    output logic [63:0]  m_axis_tdata,
    output logic [7:0]   m_axis_tkeep, m_axis_tstrb,
    output logic         m_axis_tvalid, m_axis_tlast,
    input  logic         m_axis_tready
);
    localparam logic [1:0] OKAY = 2'b00, SLVERR = 2'b10;
    logic aw_saved, w_saved;
    logic [5:0] write_addr;
    logic [31:0] write_data;
    logic [3:0] write_strobe;
    logic [191:0] shadow, descriptor;
    logic [127:0] core_status, result;
    logic busy, result_valid, start_pending, config_pending;
    logic core_ready, core_done, config_ready, status_valid, status_ready;
    logic done_seen, status_seen, last_seen;
    wire last_transfer = m_axis_tvalid && m_axis_tready && m_axis_tlast;

    assign s_axi_awready = aresetn && !aw_saved && !s_axi_bvalid;
    assign s_axi_wready  = aresetn && !w_saved && !s_axi_bvalid;
    assign s_axi_arready = aresetn && !s_axi_rvalid;
    assign status_ready = busy && !status_seen;

    weighted_combiner_stream kernel (
        .ap_clk(aclk), .ap_rst_n(aresetn), .ap_start(start_pending),
        .ap_done(core_done), .ap_ready(core_ready), .ap_idle(),
        .config_r_TDATA(descriptor), .config_r_TVALID(config_pending), .config_r_TREADY(config_ready),
        .status_TDATA(core_status), .status_TVALID(status_valid), .status_TREADY(status_ready),
        .input_r_TDATA(s_axis_tdata), .input_r_TKEEP(s_axis_tkeep), .input_r_TSTRB(s_axis_tstrb),
        .input_r_TLAST(s_axis_tlast), .input_r_TVALID(s_axis_tvalid), .input_r_TREADY(s_axis_tready),
        .output_r_TDATA(m_axis_tdata), .output_r_TKEEP(m_axis_tkeep), .output_r_TSTRB(m_axis_tstrb),
        .output_r_TLAST(m_axis_tlast), .output_r_TVALID(m_axis_tvalid), .output_r_TREADY(m_axis_tready)
    );

    always_ff @(posedge aclk) begin
        if (!aresetn) begin
            aw_saved <= 0;
            w_saved <= 0;
            s_axi_bvalid <= 0;
            s_axi_rvalid <= 0;
            s_axi_bresp <= OKAY;
            s_axi_rresp <= OKAY;
            s_axi_rdata <= 0;
            shadow <= 0;
            descriptor <= 0;
            result <= 0;
            busy <= 0;
            result_valid <= 0;
            start_pending <= 0;
            config_pending <= 0;
            done_seen <= 0;
            status_seen <= 0;
            last_seen <= 0;
        end else begin
            // A write address and its data may arrive in either order.
            if (s_axi_awvalid && s_axi_awready) begin
                write_addr <= s_axi_awaddr;
                aw_saved <= 1;
            end
            if (s_axi_wvalid && s_axi_wready) begin
                write_data <= s_axi_wdata;
                write_strobe <= s_axi_wstrb;
                w_saved <= 1;
            end
            if (s_axi_bvalid && s_axi_bready) s_axi_bvalid <= 0;
            if (aw_saved && w_saved) begin
                aw_saved <= 0;
                w_saved <= 0;
                s_axi_bvalid <= 1;
                s_axi_bresp <= OKAY;
                if (write_addr == 0) begin
                    if (write_strobe[0]) begin
                        case (write_data[7:0])
                            0: ;
                            1: if (!busy && !result_valid) begin
                                descriptor <= shadow;
                                config_pending <= 1;
                                start_pending <= 1;
                                busy <= 1;
                                done_seen <= 0;
                                status_seen <= 0;
                                last_seen <= 0;
                            end else s_axi_bresp <= SLVERR;
                            2: if (result_valid) result_valid <= 0;
                               else s_axi_bresp <= SLVERR;
                            default: s_axi_bresp <= SLVERR;
                        endcase
                    end
                end else if (write_addr[1:0] == 0 && write_addr <= 6'h18) begin
                    for (int b = 0; b < 4; b++)
                        if (write_strobe[b])
                            shadow[(write_addr[4:2]-1)*32+b*8 +: 8] <= write_data[b*8 +: 8];
                end else s_axi_bresp <= SLVERR;
            end

            if (s_axi_rvalid && s_axi_rready) s_axi_rvalid <= 0;
            if (s_axi_arvalid && s_axi_arready) begin
                s_axi_rvalid <= 1;
                s_axi_rresp <= OKAY;
                if (s_axi_araddr == 0)
                    s_axi_rdata <= {30'b0, result_valid, busy};
                else if (s_axi_araddr[1:0] == 0 && s_axi_araddr <= 6'h18)
                    s_axi_rdata <= shadow[(s_axi_araddr[4:2]-1)*32 +: 32];
                else if (s_axi_araddr[1:0] == 0 && s_axi_araddr >= 6'h20 && s_axi_araddr <= 6'h2c)
                    s_axi_rdata <= result[s_axi_araddr[3:2]*32 +: 32];
                else begin
                    s_axi_rdata <= 0;
                    s_axi_rresp <= SLVERR;
                end
            end

            if (busy) begin
                if (core_ready) start_pending <= 0;
                if (config_ready) config_pending <= 0;
                if (core_done) done_seen <= 1;
                if (last_transfer) last_seen <= 1;
                if (status_valid && status_ready) begin
                    result <= core_status;
                    status_seen <= 1;
                end
                // Registered AXIS ports may deliver TLAST after the HLS task finishes.
                if ((core_done || done_seen) && (last_transfer || last_seen) &&
                    (status_seen || (status_valid && status_ready))) begin
                    busy <= 0;
                    result_valid <= 1;
                end
            end
        end
    end
endmodule
