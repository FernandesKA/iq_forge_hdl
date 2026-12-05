interface axil_if #(parameter int ADDR_W = 12)(input logic aclk, input logic aresetn);
    logic [ADDR_W-1:0] awaddr;  logic [2:0] awprot; logic awvalid, awready;
    logic [31:0] wdata;  logic [3:0] wstrb;  logic wvalid, wready;
    logic [1:0] bresp;   logic bvalid, bready;
    logic [ADDR_W-1:0] araddr;  logic [2:0] arprot; logic arvalid, arready;
    logic [31:0] rdata;  logic [1:0] rresp;  logic rvalid, rready;
endinterface
