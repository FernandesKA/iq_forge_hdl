`timescale 1ns/1ns

// Small asynchronous FIFO used to cross RX samples from the AD9361 RX_CLK
// domain into the AXI/FCLK domain. The storage is a register/LUTRAM array
// with a combinational read port, so no clock-domain-crossing RAM primitive
// is required for the shallow buffer. Depth must be a power of two.
module async_fifo #(
    parameter int DW = 32,
    parameter int AW = 6
) (
    input  logic          i_wr_clk,
    input  logic          i_wr_rst_n,
    input  logic          i_wr_en,
    input  logic [DW-1:0] i_wr_data,
    output logic          o_wr_full,

    input  logic          i_rd_clk,
    input  logic          i_rd_rst_n,
    input  logic          i_rd_en,
    output logic [DW-1:0] o_rd_data,
    output logic          o_rd_empty
);

    localparam int DEPTH = 1 << AW;

    (* ram_style = "distributed" *)
    logic [DW-1:0] mem [0:DEPTH-1];

    logic [AW:0] wbin, wgray;
    logic [AW:0] rbin, rgray;

    logic [AW:0] wbin_next, wgray_next;
    logic [AW:0] rbin_next, rgray_next;
    logic        wfull_r;

    // Read pointer synchronized into the write clock domain.
    logic [AW:0] rgray_wq1, rgray_wq2;
    // Write pointer synchronized into the read clock domain.
    logic [AW:0] wgray_rq1, wgray_rq2;

    assign wbin_next  = wbin + (i_wr_en && !wfull_r);
    assign wgray_next = (wbin_next >> 1) ^ wbin_next;

    assign rbin_next  = rbin + (i_rd_en && !o_rd_empty);
    assign rgray_next = (rbin_next >> 1) ^ rbin_next;

    // Registered full flag: wgray_next depends on the write enable, so a
    // combinational full feeding back into i_wr_en creates a delta-cycle
    // loop. Registering it also keeps the write pointer from passing the
    // read pointer when the FIFO is full.
    assign o_wr_full  = wfull_r;
    assign o_rd_empty = (rgray == wgray_rq2);

    assign o_rd_data  = mem[rbin[AW-1:0]];

    always_ff @(posedge i_wr_clk or negedge i_wr_rst_n) begin
        if (!i_wr_rst_n) begin
            wbin    <= '0;
            wgray   <= '0;
            wfull_r <= 1'b0;
        end else begin
            if (i_wr_en && !wfull_r)
                mem[wbin[AW-1:0]] <= i_wr_data;
            wbin    <= wbin_next;
            wgray   <= wgray_next;
            wfull_r <= (wgray_next == {~rgray_wq2[AW:AW-1], rgray_wq2[AW-2:0]});
        end
    end

    always_ff @(posedge i_wr_clk or negedge i_wr_rst_n) begin
        if (!i_wr_rst_n) begin
            rgray_wq1 <= '0;
            rgray_wq2 <= '0;
        end else begin
            rgray_wq1 <= rgray;
            rgray_wq2 <= rgray_wq1;
        end
    end

    always_ff @(posedge i_rd_clk or negedge i_rd_rst_n) begin
        if (!i_rd_rst_n) begin
            rbin  <= '0;
            rgray <= '0;
        end else begin
            rbin  <= rbin_next;
            rgray <= rgray_next;
        end
    end

    always_ff @(posedge i_rd_clk or negedge i_rd_rst_n) begin
        if (!i_rd_rst_n) begin
            wgray_rq1 <= '0;
            wgray_rq2 <= '0;
        end else begin
            wgray_rq1 <= wgray;
            wgray_rq2 <= wgray_rq1;
        end
    end

endmodule
