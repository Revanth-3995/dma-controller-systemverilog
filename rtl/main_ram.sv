module main_ram #(
    parameter INIT_PATTERN = 0 // 0 = Zeros (Dest), 1 = Incremental (Source)
)(
    input  wire        clk,
    input  wire        we,
    input  wire [3:0]  addr,
    input  wire [7:0]  din,
    output reg  [7:0]  dout
);
    reg [7:0] mem [0:15];
    integer i;

    initial begin
        for (i = 0; i < 16; i = i + 1) begin
            if (INIT_PATTERN == 1)
                mem[i] = i[7:0]; // Pattern: 0x00, 0x01, 0x02...
            else
                mem[i] = 8'h00;  // Clean zero
        end
    end

    always @(posedge clk) begin
        if (we) mem[addr] <= din;
        dout <= mem[addr];
    end
endmodule