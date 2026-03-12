module dma_channel (
    input  wire        clk,
    input  wire        rst,

    input  wire        start,
    input  wire        dir,      // 0 = ROM -> RAM, 1 = RAM -> ROM (Legacy, unused in generic copy)
    input  wire        mode,     // 0 = Cycle Steal, 1 = Burst
    input  wire        gnt,      // Grant from Arbiter

    input  wire [7:0]  src_reg,
    input  wire [7:0]  dst_reg,
    input  wire [7:0]  count_reg,

    output wire        req,
    output wire [3:0]  status,   // {ERR_OOB, ERR_ZERO, BUSY, DONE}

    // Memory Interface (Generic)
    output wire [7:0]  mem_addr, // Muxed address based on State (Read vs Write phase)
    input  wire [7:0]  mem_rdata,
    output wire [7:0]  mem_wdata,
    output wire        mem_we,
    output wire        mem_re    // Read Enable (new for Generic)
);

    reg [7:0] src_cur, dst_cur, rem;
    reg [7:0] data_buf;

    typedef enum reg [2:0] {
        IDLE    = 3'd0,
        LOAD    = 3'd1,
        REQ     = 3'd2,
        READ    = 3'd3, // New: Explicit Read
        WRITE   = 3'd4, // New: Explicit Write
        RELEASE = 3'd5,
        DONE_S  = 3'd6,
        ERROR_S = 3'd7
    } state_t;

    state_t state, next;

    // Status Bits
    wire is_done  = (state == DONE_S);
    wire is_error = (state == ERROR_S);
    wire is_busy  = (state != IDLE && state != DONE_S && state != ERROR_S);
    wire err_zero = (state == ERROR_S) && (count_reg == 0); // Latch cause ideally, simplifed here
    wire err_oob  = 0; // Placeholder for future OOB logic

    assign status = {err_oob, err_zero, is_busy, is_done};

    // Outputs
    assign req       = (state == REQ || state == READ || state == WRITE);
    assign mem_we    = (state == WRITE);
    assign mem_re    = (state == READ);
    
    // Address Mux
    assign mem_addr  = (state == WRITE) ? dst_cur : src_cur;
    assign mem_wdata = data_buf;

    // Next State Logic
    always @(*) begin
        next = state;
        case (state)
            IDLE: begin
                if (start) next = LOAD;
            end

            LOAD: begin
                if (count_reg == 0)
                    next = ERROR_S;
                else
                    next = REQ;
            end

            REQ: begin
                if (gnt) next = READ;
            end

            READ: begin
                // Assume 1 cycle read latency or async.
                // If async, data is ready at end of cycle.
                next = WRITE; 
            end

            WRITE: begin
                if (rem == 1) begin
                    next = DONE_S;
                end else begin
                    if (mode == 1'b1) begin
                        // BURST: Read next byte imm if we can? 
                        // Simplified: Go back to READ, holding Req?
                        // Actually, to burst properly we stay in REQ-loop.
                        // Let's go to PRE-READ (update internal ptrs first)
                         next = READ; // Need to update ptrs! See sequential block
                    end else begin
                        next = RELEASE;
                    end
                end
            end

            RELEASE: begin
                if (rem == 0) next = DONE_S;
                else next = REQ;
            end

            DONE_S: begin
                // Wait for clear or just Done
                if (!start) next = IDLE;
            end

            ERROR_S: begin
                if (!start) next = IDLE;
            end
        endcase
    end

    // Sequential Logic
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

                READ: begin
                    // Latch data at end of READ cycle
                     // Assuming synchronous RAM read
                end
                
                WRITE: begin
                    // Latch read data here?? No, latency.
                    // If memory is Async: mem_rdata is valid during READ. Latch it?
                    // Simplified: Assume Async Mem for this cycle-level sim
                    // Latch data_buf from mem_rdata at end of READ
                end

            endcase
            
            // Data path updates
            if (state == READ) begin
                data_buf <= mem_rdata; 
            end
            
            if (state == WRITE) begin
                src_cur <= src_cur + 1;
                dst_cur <= dst_cur + 1;
                rem     <= rem - 1;
            end
        end
    end

endmodule
