module dma_arbiter (
    input  wire        clk,      // Added for RR state
    input  wire        rst,
    input  wire        req0,
    input  wire        req1,
    input  wire        cpu_hlda, 
    input  wire        policy,   // 0 = Fixed (0>1), 1 = Round Robin
    output reg         gnt0,
    output reg         gnt1,
    output reg         cpu_hrq   
);

    // State Machine for robust arbitration (locking)
    typedef enum reg [1:0] {
        IDLE = 2'd0,
        GNT0 = 2'd1,
        GNT1 = 2'd2
    } state_t;

    state_t state, next;
    
    // History for Round Robin
    reg last_gnt0;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state <= IDLE;
            last_gnt0 <= 0;
        end else begin
            state <= next;
            if (state == GNT0) last_gnt0 <= 1;
            if (state == GNT1) last_gnt0 <= 0;
            
            // Registered HRQ to preventing glitches
            cpu_hrq <= req0 | req1;
        end
    end

    always @(*) begin
        // Default Outputs
        gnt0 = 1'b0;
        gnt1 = 1'b0;
        // cpu_hrq registered now
        
        next = state;

        case (state)
            IDLE: begin
                if (cpu_hlda) begin
                    if (policy == 0) begin
                        // Fixed Priority (0 > 1)
                        if (req0) next = GNT0;
                        else if (req1) next = GNT1;
                    end else begin
                        // Round Robin
                        if (last_gnt0) begin 
                            // Last was 0, check 1 first
                            if (req1) next = GNT1;
                            else if (req0) next = GNT0;
                        end else begin
                            // Last was 1 (or reset), check 0 first
                            if (req0) next = GNT0;
                            else if (req1) next = GNT1;
                        end
                    end
                end
            end

            GNT0: begin
                gnt0 = 1'b1;
                if (!req0) next = IDLE; // Release when req drops
                else if (!cpu_hlda) next = IDLE; // Safety
            end

            GNT1: begin
                gnt1 = 1'b1;
                if (!req1) next = IDLE; // Release when req drops
                else if (!cpu_hlda) next = IDLE; // Safety
            end
        endcase
    end

endmodule
