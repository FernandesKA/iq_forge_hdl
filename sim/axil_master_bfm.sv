task automatic axil_write(input logic [ADDR_W-1:0] addr, input logic [31:0] data,
                          input logic [3:0] strb = 4'hF, output logic [1:0] resp);
                          
task automatic axil_read (input logic [ADDR_W-1:0] addr,
                          output logic [31:0] data, output logic [1:0] resp);