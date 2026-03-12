module cpu_copy_fsm (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    input  wire [3:0]  src_reg,
    input  wire [3:0]  dst_reg,
    input  wire [3:0]  count_reg,
    output reg  [3:0]  rom_addr,
    input  wire [7:0]  rom_data,
    output reg  [3:0]  ram_addr,
    output reg  [7:0]  ram_data,
    output reg         ram_we,
    output reg         busy,
    output reg         done
);

    reg [3:0] src_cur, dst_cur, rem;
    reg [7:0] data_buf;

    typedef enum reg [2:0] {
        C_IDLE   = 3'd0,
        C_LOAD   = 3'd1,
        C_READ   = 3'd2,
        C_WRITE  = 3'd3,
        C_UPDATE = 3'd4,
        C_DONE   = 3'd5
    } cpu_state_t;

    cpu_state_t state, next;

    // -------------------------
    // Combinational FSM
    // -------------------------
    always @(*) begin
        ram_we = 1'b0;
        busy   = 1'b0;
        done   = 1'b0;

        rom_addr = src_cur;
        ram_addr = dst_cur;
        ram_data = data_buf;

        next = state;

        case (state)
            C_IDLE: begin
                if (start) next = C_LOAD;
            end

            C_LOAD: begin
                busy = 1'b1;
                if (count_reg == 0)
                    next = C_DONE;
                else
                    next = C_READ;
            end

            C_READ: begin
                busy = 1'b1;
                next = C_WRITE;
            end

            C_WRITE: begin
                busy   = 1'b1;
                ram_we = 1'b1;
                next   = C_UPDATE;
            end

            C_UPDATE: begin
                busy = 1'b1;
                if (rem == 1)
                    next = C_DONE;
                else
                    next = C_READ;
            end

            C_DONE: begin
                done = 1'b1;
                if (!start) next = C_IDLE;
            end
        endcase
    end

    // -------------------------
    // Sequential logic
    // -------------------------
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state    <= C_IDLE;
            src_cur  <= 0;
            dst_cur  <= 0;
            rem      <= 0;
            data_buf <= 0;
        end else begin
            state <= next;

            case (state)
                C_LOAD: begin
                    src_cur <= src_reg;
                    dst_cur <= dst_reg;
                    rem     <= count_reg;
                end

                C_READ: begin
                    data_buf <= rom_data;
                end

                C_UPDATE: begin
                    src_cur <= src_cur + 1;
                    dst_cur <= dst_cur + 1;
                    rem     <= rem - 1;
                end
            endcase
        end
    end

endmodule
