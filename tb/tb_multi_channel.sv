`timescale 1ns/1ps
module tb_multi_channel;

    reg clk = 0;
    always #5 clk = ~clk;

    reg rst;
    
    // CPU behavior signals
    wire hrq;
    wire irq;    // New Interrupt
    reg  hlda;

    // Channel 0 Control
    reg        ch0_start;
    reg        ch0_mode;
    reg [7:0]  ch0_src, ch0_dst, ch0_cnt;
    wire [3:0] ch0_status;

    // Channel 1 Control
    reg        ch1_start;
    reg        ch1_mode;
    reg [7:0]  ch1_src, ch1_dst, ch1_cnt;
    wire [3:0] ch1_status;

    // Arbiter
    reg        arb_policy;

    // Bus Probes
    wire [7:0] bus_addr, bus_wdata, bus_rdata;
    wire bus_we, bus_re;

    // DMA TOP
    dma_top DUT (
        .clk(clk), .rst(rst),
        .hlda(hlda), .hrq(hrq), .irq(irq),
        
        .ch0_start(ch0_start), .ch0_mode(ch0_mode),
        .ch0_src(ch0_src), .ch0_dst(ch0_dst), .ch0_cnt(ch0_cnt),
        .ch0_status(ch0_status),

        .ch1_start(ch1_start), .ch1_mode(ch1_mode),
        .ch1_src(ch1_src), .ch1_dst(ch1_dst), .ch1_cnt(ch1_cnt),
        .ch1_status(ch1_status),

        .arb_policy(arb_policy),

        .bus_addr(bus_addr), .bus_wdata(bus_wdata), .bus_rdata(bus_rdata),
        .bus_we(bus_we), .bus_re(bus_re)
    );

    // CPU Grant Logic
    always @(posedge clk) begin
        if (rst) hlda <= 0;
        else hlda <= hrq;
    end

    // Logging Block
    integer file_handle;
    reg irq_prev;
    
    always @(posedge clk) begin
        irq_prev <= irq; // Capture previous state
        
        if (file_handle != 0) begin
            if (bus_we) begin
                // Log Writes
                // Check grants to guess who is writing
                string ch_name;
                ch_name = DUT.gnt0 ? "CH0" : (DUT.gnt1 ? "CH1" : "UNK");
                
                $fwrite(file_handle, "%0t,%s,0x%h,0x%h,%s\n", $time, ch_name, bus_addr, bus_wdata, "WRITE");
            end
            if (bus_re) begin
                // Log Reads
                string ch_name;
                ch_name = DUT.gnt0 ? "CH0" : (DUT.gnt1 ? "CH1" : "UNK");
                // Note: Data might be valid in next cycle or same depending on RAM model.
                // For reporting intent, we just log address and 'READ'. Data might be 'x' or valid.
                $fwrite(file_handle, "%0t,%s,0x%h,0x%h,%s\n", $time, ch_name, bus_addr, bus_rdata, "READ");
            end
            // Log only on RISING edge of IRQ
            if (irq && !irq_prev) begin
                 $fwrite(file_handle, "%0t,IRQ,0x0,0x0,INTERRUPT\n", $time);
            end
        end
    end

    initial begin
        $dumpfile("dump_multi.vcd");
        $dumpvars(0, tb_multi_channel);

        file_handle = 0; // Initialize safe
        file_handle = $fopen("sim_log.csv", "w");
        $fwrite(file_handle, "Time,Channel,Address,Data,Event\n");

        // Init
        rst = 1;
        ch0_start = 0; ch0_mode = 0; ch0_src = 0; ch0_dst = 0; ch0_cnt = 0;
        ch1_start = 0; ch1_mode = 0; ch1_src = 0; ch1_dst = 0; ch1_cnt = 0;
        arb_policy = 1; // ENABLE ROUND ROBIN (Fix for starvation)

        #20 rst = 0;

        // ============================================
        // TEST 1: RAM0 -> RAM1 Copy (0x0F bytes)
        // Memory Map:
        // RAM0: 0x00-0x0F
        // RAM1: 0x10-0x1F
        // ROM:  0x20-0x2F
        // ============================================
        $display("TEST 1: Generic RAM->RAM Copy");
        
        // CH0: Copy from RAM0(0x00) to RAM1(0x10)
        // Count: 4 bytes
        ch0_src = 8'h00; 
        ch0_dst = 8'h10; 
        ch0_cnt = 8'd4;
        ch0_mode = 1; // BURST

        // Note: RAM0 needs to be initialized ideally. 
        // Our RAM model has 0 by default but we can check writes.
        
        #10;
        ch0_start = 1;
        
        // Interrupt Driven Wait
        wait(irq);
        $display("[%0t] IRQ Received! Transfer Done.", $time);
        
        // Check Status
        $display("CH0 Status: %b (Exp: 0001 -> Done)", ch0_status);

        ch0_start = 0;
        #20;

        // ============================================
        // TEST 2: Error Handling (Zero Length)
        // ============================================
        $display("TEST 2: Error Injection");
        ch1_src = 8'h20; // ROM
        ch1_dst = 8'h10; // RAM1
        ch1_mode = 0;
        ch1_cnt = 0;     // ZERO LENGTH ERROR

        ch1_start = 1;
        
        // We expect IRQ (Err bit) or immediate status change
        #20;
        $display("CH1 Status: %b (Exp: 0100 -> ErrZero)", ch1_status);
        
        if (ch1_status[2]) 
            $display("SUCCESS: Zero Length Error Detected.");
        else
            $display("FAILURE: Error bit not set.");
        
        ch1_start = 0; // Reset Start

        // ============================================
        // TEST 3: VALID CH1 Transfer (ROM -> RAM1)
        // ============================================
        #20;
        $display("TEST 3: Valid CH1 Copy (ROM->RAM1)");
        // Copy 4 bytes from ROM(0x20) to RAM1(0x18)
        ch1_src = 8'h20;
        ch1_dst = 8'h18;
        ch1_cnt = 8'd4;
        ch1_mode = 0; // Cycle Steal
        
        ch1_start = 1;
        
        // Wait for IRQ (Done)
        wait(irq);
        $display("[%0t] IRQ Received! CH1 Done.", $time);
        $display("CH1 Status: %b (Exp: 0001 -> Done)", ch1_status);
        ch1_start = 0;

        // ============================================
        // TEST 4: PARALLEL STRESS TEST (Arbiter Check)
        // ============================================
        #50;
        $display("TEST 4: Parallel CH0 & CH1 (ROM->RAM)");
        
        // Setup CH0: ROM(0x20) -> RAM0(0x00) | 8 Bytes
        ch0_src = 8'h20; ch0_dst = 8'h00; ch0_cnt = 8'd8; 
        ch0_mode = 0; // Cycle Steal
        
        // Setup CH1: ROM(0x28) -> RAM1(0x10) | 8 Bytes (Diff offset)
        ch1_src = 8'h28; ch1_dst = 8'h10; ch1_cnt = 8'd8;
        ch1_mode = 0; // Cycle Steal

        #10; // Setup delay to ensure regs are stable before Start

        // START BOTH SIMULTANEOUSLY
        fork 
            ch0_start = 1;
            ch1_start = 1;
        join

        // Wait for both to finish (simple delay for now or robust wait)
        // Since we have IRQ OR logic, we need to be careful.
        // We'll wait for a sufficiently long time and check status.
        #2000;
        
        $display("[%0t] Parallel Test Finished.", $time);
        $display("CH0 Status: %b", ch0_status);
        $display("CH1 Status: %b", ch1_status);
        
        if (ch0_status[0] && ch1_status[0])
            $display("SUCCESS: Both Channels Completed Parallel Transfer.");
        else
             $display("FAILURE: One or both channels failed.");

        $fclose(file_handle);
        file_handle = 0; // Prevent further writes
        $finish;
    end
endmodule
