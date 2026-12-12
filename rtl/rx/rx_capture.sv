`timescale 1ns/1ns

// RX capture block for the AD9361 LVDS receiver.
//
// - packs each 12-bit I/Q sample into {I[15:0], Q[15:0]} (sign-extended),
// - crosses samples from the AD9361 RX_CLK domain into the AXI clock domain
//   through a shallow asynchronous FIFO,
// - captures a finite window (up to 16384 samples) into a sample buffer,
// - exposes control/status/IRQ registers and the buffer through one
//   AXI4-Lite slave.
//
// Memory map (byte offsets from the block base):
//   0x0000 ID           RO   "RXCP"
//   0x0004 VERSION      RO
//   0x0008 CTRL         RW/WO [0] start (self-clear), [1] abort (self-clear),
//                              [2] reset (level)
//   0x000C STATUS       RO   [0] busy, [1] done, [2] overflow, [3] fifo_empty,
//                              [4] fifo_full, [5] armed, [6] rx_rst_n
//   0x0010 LEN          RW   samples to capture (1..16384, reset 16384)
//   0x0014 COUNT        RO   samples captured
//   0x0018 OVF_COUNT    RO   FIFO overflow counter (free-running)
//   0x001C IRQ_STATUS   RW1C [0] done, [1] overflow
//   0x0020 IRQ_ENABLE   RW   [0] done, [1] overflow
//   0x0024 IRQ_FORCE    WO   [0] done, [1] overflow
//   0x10000..0x1FFFF    RO   sample buffer, 32-bit words, I in [31:16],
//                              Q in [15:0]
module rx_capture #(
    parameter int          BUF_AW  = 14,             // 16384 samples
    parameter int          FIFO_AW = 6,              // 64 samples
    parameter logic [31:0] ID      = 32'h5258_4350,  // "RXCP"
    parameter logic [31:0] VERSION = 32'h0001_0000
) (
    // AXI4-Lite slave
    input  logic                    s_axi_aclk,
    input  logic                    s_axi_aresetn,
    input  logic [BUF_AW+2:0]       s_axi_awaddr,
    input  logic [2:0]              s_axi_awprot,
    input  logic                    s_axi_awvalid,
    output logic                    s_axi_awready,
    input  logic [31:0]             s_axi_wdata,
    input  logic [3:0]              s_axi_wstrb,
    input  logic                    s_axi_wvalid,
    output logic                    s_axi_wready,
    output logic [1:0]              s_axi_bresp,
    output logic                    s_axi_bvalid,
    input  logic                    s_axi_bready,
    input  logic [BUF_AW+2:0]       s_axi_araddr,
    input  logic [2:0]              s_axi_arprot,
    input  logic                    s_axi_arvalid,
    output logic                    s_axi_arready,
    output logic [31:0]             s_axi_rdata,
    output logic [1:0]              s_axi_rresp,
    output logic                    s_axi_rvalid,
    input  logic                    s_axi_rready,

    // RX LVDS deserializer
    input  logic                    i_rx_clk,
    input  logic [11:0]             i_rx_data_i,
    input  logic [11:0]             i_rx_data_q,
    input  logic                    i_rx_valid,
    output logic                    o_rx_rst_n,

    // to PS interrupt controller (level, registered)
    output logic                    o_irq
);

    localparam int ADDR_W   = BUF_AW + 3;
    localparam int BUF_DEPTH = 1 << BUF_AW;
    localparam int BUF_BIT   = BUF_AW + 2;      // 0x10000 for BUF_AW=14
    localparam int BUF_ADDR_W = BUF_AW;

    localparam logic [ADDR_W-3:0] A_ID         = 8'h00 >> 2;
    localparam logic [ADDR_W-3:0] A_VERSION    = 8'h04 >> 2;
    localparam logic [ADDR_W-3:0] A_CTRL       = 8'h08 >> 2;
    localparam logic [ADDR_W-3:0] A_STATUS     = 8'h0C >> 2;
    localparam logic [ADDR_W-3:0] A_LEN        = 8'h10 >> 2;
    localparam logic [ADDR_W-3:0] A_COUNT      = 8'h14 >> 2;
    localparam logic [ADDR_W-3:0] A_OVF_COUNT  = 8'h18 >> 2;
    localparam logic [ADDR_W-3:0] A_IRQ_STATUS = 8'h1C >> 2;
    localparam logic [ADDR_W-3:0] A_IRQ_ENABLE = 8'h20 >> 2;
    localparam logic [ADDR_W-3:0] A_IRQ_FORCE  = 8'h24 >> 2;

    // AXI write channel
    logic                     wr_en;
    logic [ADDR_W-1:0]        wr_addr;
    logic [31:0]              wr_data;
    logic [3:0]               wr_strb;
    logic [31:0]              wmask;

    // Control/status
    logic                     ctrl_reset;
    logic [14:0]              len_reg;
    logic [14:0]              cap_len;
    logic [14:0]              cap_count;
    logic [BUF_ADDR_W-1:0]    cap_addr;
    logic                     busy;
    logic                     armed;
    logic                     done;
    logic                     flush;
    logic                     done_q;
    logic                     done_pulse;
    logic                     overflow_sticky;

    // Interrupts
    logic [1:0]               irq_en;
    logic [1:0]               irq_clr;
    logic [1:0]               irq_force;
    logic [1:0]               irq_status;

    // RX domain / CDC
    logic                     rx_rst_src_n;
    logic [1:0]               rx_rst_sync;
    logic [31:0]              rx_sample;
    logic                     fifo_wr_en;
    logic                     fifo_full;
    logic                     fifo_rd_en;
    logic                     fifo_empty;
    logic [31:0]              fifo_rd_data;

    logic [31:0]              ovf_bin;
    logic [31:0]              ovf_bin_next;
    logic [31:0]              ovf_gray;
    logic [31:0]              ovf_gray_s1;
    logic [31:0]              ovf_gray_s2;
    logic [31:0]              ovf_count;
    logic [31:0]              ovf_count_q;
    logic                     ovf_event;

    // Capture buffer: written by the capture engine and read by AXI. Keep
    // the write and the registered read in one always_ff -- this is the
    // simple-dual-port template Vivado maps to block RAM. Force block RAM;
    // without the attribute the 16Kx32 buffer becomes ~11k distributed LUTs.
    (* ram_style = "block" *)
    logic [31:0]              sample_buf [0:BUF_DEPTH-1];
    logic                     cap_we;
    logic                     buf_rd_en;
    logic [BUF_ADDR_W-1:0]    buf_rd_addr;
    logic [31:0]              buf_rd_data;
    logic                     buf_pending;

    logic                     capture_rst_n;

    function automatic logic [31:0] bin2gray(input logic [31:0] b);
        return (b >> 1) ^ b;
    endfunction

    function automatic logic [31:0] gray2bin(input logic [31:0] g);
        logic [31:0] b;
        b[31] = g[31];
        for (int i = 30; i >= 0; i--)
            b[i] = b[i+1] ^ g[i];
        return b;
    endfunction

    assign capture_rst_n = s_axi_aresetn & ~ctrl_reset;
    assign rx_rst_src_n  = capture_rst_n;

    // RX reset: asynchronous assert, synchronous deassert in the RX domain.
    always_ff @(posedge i_rx_clk or negedge rx_rst_src_n) begin
        if (!rx_rst_src_n)
            rx_rst_sync <= 2'b00;
        else
            rx_rst_sync <= {rx_rst_sync[0], 1'b1};
    end
    assign o_rx_rst_n = rx_rst_sync[1];

    // 12-bit two's complement -> 16-bit signed, I in the upper half.
    assign rx_sample = {{4{i_rx_data_i[11]}}, i_rx_data_i,
                        {4{i_rx_data_q[11]}}, i_rx_data_q};

    assign fifo_wr_en = i_rx_valid && !fifo_full;

    async_fifo #(
        .DW(32),
        .AW(FIFO_AW)
    ) u_fifo (
        .i_wr_clk (i_rx_clk),
        .i_wr_rst_n(o_rx_rst_n),
        .i_wr_en  (fifo_wr_en),
        .i_wr_data(rx_sample),
        .o_wr_full(fifo_full),

        .i_rd_clk (s_axi_aclk),
        .i_rd_rst_n(capture_rst_n),
        .i_rd_en  (fifo_rd_en),
        .o_rd_data(fifo_rd_data),
        .o_rd_empty(fifo_empty)
    );

    // FIFO overflow counter, gray-coded across to the AXI clock domain.
    assign ovf_bin_next = ovf_bin + (i_rx_valid && fifo_full);

    always_ff @(posedge i_rx_clk or negedge o_rx_rst_n) begin
        if (!o_rx_rst_n) begin
            ovf_bin  <= '0;
            ovf_gray <= '0;
        end else begin
            ovf_bin  <= ovf_bin_next;
            ovf_gray <= bin2gray(ovf_bin_next);
        end
    end

    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            ovf_gray_s1 <= '0;
            ovf_gray_s2 <= '0;
            ovf_count   <= '0;
            ovf_count_q <= '0;
        end else begin
            ovf_gray_s1 <= ovf_gray;
            ovf_gray_s2 <= ovf_gray_s1;
            ovf_count   <= gray2bin(ovf_gray_s2);
            ovf_count_q <= ovf_count;
        end
    end

    assign ovf_event = (ovf_count != ovf_count_q);

    // AXI write address/data handshake. One write in flight, AW and W may
    // arrive in any order (same scheme as iq_forge_regs).
    always_comb begin
        s_axi_awready = s_axi_awvalid && s_axi_wvalid && !s_axi_bvalid;
        s_axi_wready  = s_axi_awready;

        wr_en   = s_axi_awvalid && s_axi_awready && s_axi_wvalid && s_axi_wready;
        wr_addr = s_axi_awaddr;
        wr_data = s_axi_wdata;
        wr_strb = s_axi_wstrb;
    end

    always_comb
        wmask = {{8{wr_strb[3]}}, {8{wr_strb[2]}}, {8{wr_strb[1]}}, {8{wr_strb[0]}}};

    always_ff @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            s_axi_bvalid <= 1'b0;
            s_axi_bresp  <= 2'b00;
        end else if (wr_en) begin
            s_axi_bvalid <= 1'b1;
            s_axi_bresp  <= 2'b00;
        end else if (s_axi_bready) begin
            s_axi_bvalid <= 1'b0;
        end
    end

    // Register file.
    always_ff @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            ctrl_reset <= 1'b0;
            len_reg    <= 15'(BUF_DEPTH);
            irq_en     <= 2'b00;
        end else if (wr_en) begin
            case (wr_addr[ADDR_W-1:2])
                A_CTRL: begin
                    if (wr_strb[0])
                        ctrl_reset <= wr_data[2];
                end
                A_LEN: begin
                    len_reg <= (len_reg & ~wmask[14:0]) | (wr_data[14:0] & wmask[14:0]);
                end
                A_IRQ_ENABLE: begin
                    if (wr_strb[0])
                        irq_en <= (irq_en & ~wmask[1:0]) | (wr_data[1:0] & wmask[1:0]);
                end
                default: ;
            endcase
        end
    end

    // One-cycle strobes from write transactions.
    logic start_pulse, abort_pulse;
    assign start_pulse = wr_en && (wr_addr[ADDR_W-1:2] == A_CTRL) &&
                         wr_strb[0] && wr_data[0];
    assign abort_pulse = wr_en && (wr_addr[ADDR_W-1:2] == A_CTRL) &&
                         wr_strb[0] && wr_data[1];

    logic [14:0] len_eff;
    always_comb begin
        if (len_reg == 15'd0)
            len_eff = 15'd1;
        else if (len_reg > 15'(BUF_DEPTH))
            len_eff = 15'(BUF_DEPTH);
        else
            len_eff = len_reg;
    end

    // Capture engine, all in the AXI clock domain. It drains stale FIFO
    // entries first, then pops samples into the buffer for cap_len samples.
    // While idle it keeps draining (and discarding) so the RX stream does
    // not overflow the shallow FIFO between captures.
    assign fifo_rd_en = (busy || flush || !armed) && !fifo_empty;
    assign cap_we     = busy && !fifo_empty;

    always_ff @(posedge s_axi_aclk) begin
        if (!capture_rst_n) begin
            busy            <= 1'b0;
            armed           <= 1'b0;
            done            <= 1'b0;
            flush           <= 1'b0;
            cap_count       <= 15'd0;
            cap_addr        <= '0;
            cap_len         <= 15'd1;
            overflow_sticky <= 1'b0;
        end else if (start_pulse) begin
            busy            <= 1'b0;
            armed           <= 1'b1;
            done            <= 1'b0;
            flush           <= 1'b1;
            cap_count       <= 15'd0;
            cap_addr        <= '0;
            cap_len         <= len_eff;
            overflow_sticky <= 1'b0;
        end else if (abort_pulse) begin
            busy            <= 1'b0;
            armed           <= 1'b0;
            done            <= 1'b0;
            flush           <= 1'b1;
        end else begin
            if (flush) begin
                if (fifo_empty) begin
                    flush <= 1'b0;
                    if (armed) begin
                        armed <= 1'b0;
                        busy  <= 1'b1;
                    end
                end
            end

            if (busy && !fifo_empty) begin
                if (cap_addr == (BUF_DEPTH - 1))
                    cap_addr <= '0;
                else
                    cap_addr <= cap_addr + 1'b1;

                cap_count <= cap_count + 15'd1;

                if (cap_count + 15'd1 >= cap_len) begin
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    flush <= 1'b1;
                end
            end

            if (ovf_event)
                overflow_sticky <= 1'b1;
        end
    end

    assign buf_rd_en   = s_axi_arvalid && s_axi_arready && s_axi_araddr[BUF_BIT];
    assign buf_rd_addr = s_axi_araddr[BUF_AW+1:2];

    // Simple dual-port RAM: one write port (capture) and one registered read
    // port (AXI). Keeping both in the same always_ff is what lets Vivado map
    // this array to RAMB36/RAMB18 instead of distributed LUTRAM.
    always_ff @(posedge s_axi_aclk) begin
        if (cap_we)
            sample_buf[cap_addr] <= fifo_rd_data;
        if (buf_rd_en)
            buf_rd_data <= sample_buf[buf_rd_addr];
    end

    // done edge -> IRQ event
    always_ff @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn)
            done_q <= 1'b0;
        else
            done_q <= done;
    end
    assign done_pulse = done & ~done_q;

    // IRQ status/enable/force. The same block is used by iq_forge_regs.
    assign irq_clr   = (wr_en && (wr_addr[ADDR_W-1:2] == A_IRQ_STATUS) &&
                        wr_strb[0]) ? wr_data[1:0] : 2'b00;
    assign irq_force = (wr_en && (wr_addr[ADDR_W-1:2] == A_IRQ_FORCE) &&
                        wr_strb[0]) ? wr_data[1:0] : 2'b00;

    irq_ctrl #(
        .N(2)
    ) u_irq_ctrl (
        .i_clk    (s_axi_aclk),
        .i_rst_n  (s_axi_aresetn),
        .i_event  ({ovf_event, done_pulse}),
        .i_enable (irq_en),
        .i_clr    (irq_clr),
        .i_force  (irq_force),
        .o_status (irq_status),
        .o_irq    (o_irq)
    );

    // AXI read channel. Register reads answer on the next cycle; buffer reads
    // take one extra cycle because the BRAM read data is registered.
    assign s_axi_arready = !s_axi_rvalid && !buf_pending;
    assign s_axi_rresp   = 2'b00;

    always_ff @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            s_axi_rvalid <= 1'b0;
            s_axi_rdata  <= '0;
            buf_pending  <= 1'b0;
        end else if (s_axi_arvalid && s_axi_arready) begin
            if (s_axi_araddr[BUF_BIT]) begin
                buf_pending  <= 1'b1;
                s_axi_rvalid <= 1'b0;
            end else begin
                s_axi_rvalid <= 1'b1;
                case (s_axi_araddr[ADDR_W-1:2])
                    A_ID:         s_axi_rdata <= ID;
                    A_VERSION:    s_axi_rdata <= VERSION;
                    A_CTRL:       s_axi_rdata <= {29'b0, ctrl_reset, 2'b00};
                    A_STATUS:     s_axi_rdata <= {25'b0, o_rx_rst_n, armed, fifo_full,
                                                  fifo_empty, overflow_sticky, done, busy};
                    A_LEN:        s_axi_rdata <= {17'b0, len_reg};
                    A_COUNT:      s_axi_rdata <= {17'b0, cap_count};
                    A_OVF_COUNT:  s_axi_rdata <= ovf_count;
                    A_IRQ_STATUS: s_axi_rdata <= {30'b0, irq_status};
                    A_IRQ_ENABLE: s_axi_rdata <= {30'b0, irq_en};
                    default:      s_axi_rdata <= '0;
                endcase
            end
        end else if (buf_pending) begin
            buf_pending  <= 1'b0;
            s_axi_rvalid <= 1'b1;
            s_axi_rdata  <= buf_rd_data;
        end else if (s_axi_rready) begin
            s_axi_rvalid <= 1'b0;
        end
    end

endmodule
