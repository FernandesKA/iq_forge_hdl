`timescale 1ns/1ns

module rx_capture_tb;

    localparam int ADDR_W = 17;

    logic aclk, aresetn;
    logic rx_clk;

    logic [ADDR_W-1:0] awaddr;
    logic [2:0]        awprot;
    logic              awvalid, awready;
    logic [31:0]       wdata;
    logic [3:0]        wstrb;
    logic              wvalid, wready;
    logic [1:0]        bresp;
    logic              bvalid, bready;
    logic [ADDR_W-1:0] araddr;
    logic [2:0]        arprot;
    logic              arvalid, arready;
    logic [31:0]       rdata;
    logic [1:0]        rresp;
    logic              rvalid, rready;

    logic [11:0] rx_i, rx_q;
    logic        rx_valid;
    logic        rx_rst_n;
    logic        irq;

    int errors = 0;

    localparam logic [ADDR_W-1:0] A_CTRL       = 17'h00008;
    localparam logic [ADDR_W-1:0] A_STATUS     = 17'h0000C;
    localparam logic [ADDR_W-1:0] A_LEN        = 17'h00010;
    localparam logic [ADDR_W-1:0] A_COUNT      = 17'h00014;
    localparam logic [ADDR_W-1:0] A_OVF_COUNT  = 17'h00018;
    localparam logic [ADDR_W-1:0] A_IRQ_STATUS = 17'h0001C;
    localparam logic [ADDR_W-1:0] A_IRQ_ENABLE = 17'h00020;
    localparam logic [ADDR_W-1:0] A_BUF        = 17'h10000;

    initial aclk = 0;
    always #10 aclk = ~aclk;           // 50 MHz FCLK

    initial rx_clk = 0;
    always #8.138 rx_clk = ~rx_clk;    // 61.44 MHz RX_CLK

    initial begin
        #200000;
        $display("TIMEOUT at %0t", $time);
        $stop;
    end

    rx_capture #(
        .BUF_AW(14),
        .FIFO_AW(6)
    ) dut (
        .s_axi_aclk(aclk),
        .s_axi_aresetn(aresetn),
        .s_axi_awaddr(awaddr),
        .s_axi_awprot(awprot),
        .s_axi_awvalid(awvalid),
        .s_axi_awready(awready),
        .s_axi_wdata(wdata),
        .s_axi_wstrb(wstrb),
        .s_axi_wvalid(wvalid),
        .s_axi_wready(wready),
        .s_axi_bresp(bresp),
        .s_axi_bvalid(bvalid),
        .s_axi_bready(bready),
        .s_axi_araddr(araddr),
        .s_axi_arprot(arprot),
        .s_axi_arvalid(arvalid),
        .s_axi_arready(arready),
        .s_axi_rdata(rdata),
        .s_axi_rresp(rresp),
        .s_axi_rvalid(rvalid),
        .s_axi_rready(rready),
        .i_rx_clk(rx_clk),
        .i_rx_data_i(rx_i),
        .i_rx_data_q(rx_q),
        .i_rx_valid(rx_valid),
        .o_rx_rst_n(rx_rst_n),
        .o_irq(irq)
    );

    task automatic axil_write(input logic [ADDR_W-1:0] addr, input logic [31:0] data,
                              input logic [3:0] strb = 4'hF);
        @(negedge aclk);
        awaddr  = addr;
        awprot  = 3'b0;
        awvalid = 1'b1;
        wdata   = data;
        wstrb   = strb;
        wvalid  = 1'b1;
        bready  = 1'b1;

        @(negedge aclk);
        awvalid = 1'b0;
        wvalid  = 1'b0;

        begin : wait_b
            int n;
            n = 0;
            while (!bvalid && n < 100) begin
                @(negedge aclk);
                n++;
            end
            if (!bvalid) begin
                $display("FAIL: AXI write timed out addr=0x%05x", addr);
                errors++;
            end
        end
        @(negedge aclk);
        bready = 1'b0;
    endtask

    task automatic axil_read(input logic [ADDR_W-1:0] addr, output logic [31:0] data);
        @(negedge aclk);
        araddr  = addr;
        arprot  = 3'b0;
        arvalid = 1'b1;
        rready  = 1'b0;

        @(negedge aclk);
        arvalid = 1'b0;

        begin : wait_r
            int n;
            n = 0;
            while (!rvalid && n < 100) begin
                @(negedge aclk);
                n++;
            end
            if (!rvalid) begin
                $display("FAIL: AXI read timed out addr=0x%05x", addr);
                errors++;
            end
        end
        data = rdata;
        rready = 1'b1;
        @(negedge aclk);
        rready = 1'b0;
    endtask

    task automatic rx_sample(input logic [11:0] i, input logic [11:0] q);
        @(negedge rx_clk);
        rx_i = i;
        rx_q = q;
        rx_valid = 1'b1;
        @(negedge rx_clk);
        rx_valid = 1'b0;
        @(negedge rx_clk);
    endtask

    task automatic wait_status_bit(input logic [31:0] mask, input string what);
        logic [31:0] v;
        int n;
        n = 0;
        do begin
            axil_read(A_STATUS, v);
            n++;
        end while ((v & mask) == 0 && n < 100);
        if ((v & mask) == 0) begin
            $display("FAIL: timeout waiting for %s, STATUS=0x%08x", what, v);
            errors++;
        end
    endtask

    task automatic check_word(input logic [ADDR_W-1:0] addr, input logic [31:0] exp,
                              input string what);
        logic [31:0] got;
        axil_read(addr, got);
        if (got !== exp) begin
            $display("FAIL: %s @0x%05x: expected 0x%08x, got 0x%08x", what, addr, exp, got);
            errors++;
        end else begin
            $display("ok: %s = 0x%08x", what, got);
        end
    endtask

    logic [11:0] t_i [0:7];
    logic [11:0] t_q [0:7];
    logic [31:0] v;
    int k;

    initial begin
        $dumpfile("rx_capture_tb.vcd");
        $dumpvars(0, rx_capture_tb);

        aresetn = 0;
        awaddr = '0; awprot = '0; awvalid = 0;
        wdata = '0; wstrb = '0; wvalid = 0; bready = 0;
        araddr = '0; arprot = '0; arvalid = 0; rready = 0;
        rx_i = '0; rx_q = '0; rx_valid = 0;

        repeat (5) @(negedge aclk);
        aresetn = 1;
        repeat (5) @(negedge aclk);

        // ID / VERSION
        axil_read(17'h00000, v);
        if (v !== 32'h5258_4350) begin
            $display("FAIL: ID expected 0x52584350, got 0x%08x", v);
            errors++;
        end
        axil_read(17'h00004, v);
        if (v !== 32'h0001_0000) begin
            $display("FAIL: VERSION expected 0x00010000, got 0x%08x", v);
            errors++;
        end

        // Finite capture of 8 known samples.
        t_i[0] = 12'h800; t_q[0] = 12'h7FF; // -2048, +2047
        t_i[1] = 12'h123; t_q[1] = 12'hEDC; // +291, -292
        t_i[2] = 12'h000; t_q[2] = 12'hFFF; // 0, -1
        t_i[3] = 12'h7FF; t_q[3] = 12'h800; // +2047, -2048
        t_i[4] = 12'hAAA; t_q[4] = 12'h555;
        t_i[5] = 12'h001; t_q[5] = 12'h002;
        t_i[6] = 12'hFFF; t_q[6] = 12'h000;
        t_i[7] = 12'h400; t_q[7] = 12'hC00; // +1024, -1024

        axil_write(A_LEN, 32'd8);
        axil_write(A_CTRL, 32'h1); // start
        wait_status_bit(32'h1, "busy");

        for (k = 0; k < 8; k++)
            rx_sample(t_i[k], t_q[k]);

        wait_status_bit(32'h2, "done");

        axil_read(A_COUNT, v);
        if (v !== 32'd8) begin
            $display("FAIL: COUNT expected 8, got %0d", v);
            errors++;
        end

        check_word(A_BUF + 0*4, 32'hF800_07FF, "sample 0");
        check_word(A_BUF + 1*4, 32'h0123_FEDC, "sample 1");
        check_word(A_BUF + 2*4, 32'h0000_FFFF, "sample 2");
        check_word(A_BUF + 3*4, 32'h07FF_F800, "sample 3");
        check_word(A_BUF + 4*4, 32'hFAAA_0555, "sample 4");
        check_word(A_BUF + 5*4, 32'h0001_0002, "sample 5");
        check_word(A_BUF + 6*4, 32'hFFFF_0000, "sample 6");
        check_word(A_BUF + 7*4, 32'h0400_FC00, "sample 7");

        // IRQ on done: clear, enable, run a 1-sample capture.
        axil_write(A_IRQ_STATUS, 32'h3);
        axil_write(A_IRQ_ENABLE, 32'h1);
        axil_write(A_LEN, 32'd1);
        axil_write(A_CTRL, 32'h1);
        wait_status_bit(32'h1, "busy(irq)");
        rx_sample(12'h010, 12'h020);
        wait_status_bit(32'h2, "done(irq)");
        repeat (3) @(negedge aclk);
        if (irq !== 1'b1) begin
            $display("FAIL: IRQ not asserted after done");
            errors++;
        end
        axil_read(A_IRQ_STATUS, v);
        if (v[0] !== 1'b1) begin
            $display("FAIL: IRQ_STATUS.done not set, got 0x%08x", v);
            errors++;
        end
        axil_write(A_IRQ_STATUS, 32'h1);
        repeat (3) @(negedge aclk);
        if (irq !== 1'b0) begin
            $display("FAIL: IRQ still asserted after W1C");
            errors++;
        end
        axil_write(A_IRQ_ENABLE, 32'h0);

        // Overflow: keep RX_VALID high so the 61.44 MHz stream outruns the
        // 50 MHz drain, and check the sticky/counter.
        axil_write(A_LEN, 32'd16384);
        axil_write(A_CTRL, 32'h1);
        wait_status_bit(32'h1, "busy(ovf)");
        for (k = 0; k < 512; k++) begin
            @(negedge rx_clk);
            rx_i = k[11:0];
            rx_q = ~k[11:0];
            rx_valid = 1'b1;
        end
        @(negedge rx_clk);
        rx_valid = 1'b0;
        repeat (10) @(negedge aclk);
        axil_read(A_OVF_COUNT, v);
        if (v == 0) begin
            $display("FAIL: OVF_COUNT stayed zero under overload");
            errors++;
        end else begin
            $display("ok: overflow count = %0d", v);
        end
        axil_read(A_STATUS, v);
        if (v[2] !== 1'b1) begin
            $display("FAIL: STATUS.overflow not set, got 0x%08x", v);
            errors++;
        end
        axil_write(A_CTRL, 32'h2); // abort
        repeat (5) @(negedge aclk);

        if (errors == 0) $display("ALL TESTS PASSED");
        else $display("%0d CHECK(S) FAILED", errors);
        $finish;
    end

endmodule
