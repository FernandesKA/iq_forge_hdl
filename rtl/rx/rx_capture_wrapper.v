`timescale 1ns/1ns

module rx_capture_wrapper #(
    parameter BUF_AW  = 14,
    parameter FIFO_AW = 6
) (
    input  wire                     s_axi_aclk,
    input  wire                     s_axi_aresetn,
    input  wire [BUF_AW+2:0]        s_axi_awaddr,
    input  wire [2:0]               s_axi_awprot,
    input  wire                     s_axi_awvalid,
    output wire                     s_axi_awready,
    input  wire [31:0]              s_axi_wdata,
    input  wire [3:0]               s_axi_wstrb,
    input  wire                     s_axi_wvalid,
    output wire                     s_axi_wready,
    output wire [1:0]               s_axi_bresp,
    output wire                     s_axi_bvalid,
    input  wire                     s_axi_bready,
    input  wire [BUF_AW+2:0]        s_axi_araddr,
    input  wire [2:0]               s_axi_arprot,
    input  wire                     s_axi_arvalid,
    output wire                     s_axi_arready,
    output wire [31:0]              s_axi_rdata,
    output wire [1:0]               s_axi_rresp,
    output wire                     s_axi_rvalid,
    input  wire                     s_axi_rready,

    input  wire                     i_rx_clk,
    input  wire [11:0]              i_rx_data_i,
    input  wire [11:0]              i_rx_data_q,
    input  wire                     i_rx_valid,
    output wire                     o_rx_rst_n,
    output wire                     o_irq
);

    rx_capture #(
        .BUF_AW(BUF_AW),
        .FIFO_AW(FIFO_AW)
    ) rx_capture_inst (
        .s_axi_aclk(s_axi_aclk),
        .s_axi_aresetn(s_axi_aresetn),
        .s_axi_awaddr(s_axi_awaddr),
        .s_axi_awprot(s_axi_awprot),
        .s_axi_awvalid(s_axi_awvalid),
        .s_axi_awready(s_axi_awready),
        .s_axi_wdata(s_axi_wdata),
        .s_axi_wstrb(s_axi_wstrb),
        .s_axi_wvalid(s_axi_wvalid),
        .s_axi_wready(s_axi_wready),
        .s_axi_bresp(s_axi_bresp),
        .s_axi_bvalid(s_axi_bvalid),
        .s_axi_bready(s_axi_bready),
        .s_axi_araddr(s_axi_araddr),
        .s_axi_arprot(s_axi_arprot),
        .s_axi_arvalid(s_axi_arvalid),
        .s_axi_arready(s_axi_arready),
        .s_axi_rdata(s_axi_rdata),
        .s_axi_rresp(s_axi_rresp),
        .s_axi_rvalid(s_axi_rvalid),
        .s_axi_rready(s_axi_rready),

        .i_rx_clk(i_rx_clk),
        .i_rx_data_i(i_rx_data_i),
        .i_rx_data_q(i_rx_data_q),
        .i_rx_valid(i_rx_valid),
        .o_rx_rst_n(o_rx_rst_n),
        .o_irq(o_irq)
    );

endmodule
