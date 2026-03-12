module dma_cycle_steal_v2 (
    input  wire        clk,
    input  wire        rst,

    input  wire        start,
    input  wire        dir,      // 0 = ROM → RAM, 1 = RAM → ROM
    input  wire        hlda,

    input  wire [3:0]  src_reg,
    input  wire [3:0]  dst_reg,
    input  wire [3:0]  count_reg,

    output reg         hrq,
    output reg         done,

    // ROM interface
    output reg  [3:0]  rom_addr,
    input  wire [7:0]  rom_data,

    // RAM interface
    output reg  [3:0]  ram_addr,
    output reg  [7:0]  ram_data,
    output reg         ram_we
);

    reg [3:0] src_cur, dst_cur, rem;
    reg [7:0] data_buf;

    typedef enum reg [2:0] {
        IDLE    = 3'd0,
        LOAD    = 3'd1,
        REQ     = 3'd2,
        XFER    = 3'd3,
        RELEASE = 3'd4,
        DONE_S  = 3'd5
    } state_t;

    state_t state, next;

    // -------------------------
    // Combinational logic
    // -------------------------
    always @(*) begin
        hrq     = 1'b0;
        ram_we  = 1'b0;
        done    = 1'b0;

        // Default addressing
        rom_addr = src_cur;
        ram_addr = dst_cur;
        ram_data = data_buf;

        next = state;

        case (state)
            IDLE: begin
                if (start) next = LOAD;
            end

            LOAD: begin
                if (count_reg == 0)
                    next = DONE_S;
                else
                    next = REQ;
            end

            REQ: begin
                hrq = 1'b1;
                if (hlda) next = XFER;
            end

            XFER: begin
                hrq = 1'b1;

                // Write only in ROM → RAM direction
                if (dir == 1'b0)
                    ram_we = 1'b1;

                next = RELEASE;
            end

            RELEASE: begin
                if (rem == 1)
                    next = DONE_S;
                else
                    next = REQ;
            end

            DONE_S: begin
                done = 1'b1;
                if (!start) next = IDLE;
            end
        endcase
    end

    // -------------------------
    // Sequential logic
    // -------------------------
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state    <= IDLE;
            src_cur  <= 0;
            dst_cur  <= 0;
            rem      <= 0;
            data_buf <= 0;
        end else begin
            state <= next;

            case (state)
                LOAD: begin
                    src_cur <= src_reg;
                    dst_cur <= dst_reg;
                    rem     <= count_reg;
                end

                XFER: begin
                    // Latch data from selected source
                    if (dir == 1'b0)
                        data_buf <= rom_data;   // ROM → RAM
                    else
                        data_buf <= ram_data;   // RAM → ROM (modeled)

                    src_cur <= src_cur + 1;
                    dst_cur <= dst_cur + 1;
                    rem     <= rem - 1;
                end
            endcase
        end
    end

endmodule
