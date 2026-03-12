`timescale 1ns/1ps
module tb_dma_vs_cpu;

    reg clk = 0;
    always #5 clk = ~clk;

    reg rst;
    
    // CPU behavior signals (Host Interface)
    wire hrq;
    wire irq;
    reg  hlda;

    // Direct CPU Bus Access (New!)
    reg [7:0] cpu_addr;
    reg [7:0] cpu_wdata;
    reg       cpu_we;
    reg       cpu_re;

    // Channel 0 Control
    reg        ch0_start, ch0_mode;
    reg [7:0]  ch0_src, ch0_dst, ch0_cnt;
    wire [3:0] ch0_status;

    // Channel 1 Control
    reg        ch1_start, ch1_mode;
    reg [7:0]  ch1_src, ch1_dst, ch1_cnt;
    wire [3:0] ch1_status;

    reg arb_policy;

    // DUT Instantiation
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
        
        // CPU Bus Driving
        .cpu_addr(cpu_addr), .cpu_wdata(cpu_wdata), .cpu_we(cpu_we), .cpu_re(cpu_re),
        
        // Observation
        .bus_addr(), .bus_wdata(), .bus_rdata(), .bus_we(), .bus_re()
    );

    // -------------------------------------------------------------------------
    // CPU BEHAVIORAL TASK
    // -------------------------------------------------------------------------
    // Simulates a CPU copying memory byte-by-byte:
    // LOAD (Read) -> STORE (Write) loop
    task cpu_copy(input [7:0] src_start, input [7:0] dst_start, input int count);
        int i;
        reg [7:0] temp_data;
        begin
            $display("[%0t] CPU: Starting Copy (0x%h -> 0x%h, %0d bytes)...", $time, src_start, dst_start, count);
            for(i=0; i<count; i=i+1) begin
                // 1. READ CYCLE
                @(posedge clk);
                cpu_addr = src_start + i;
                cpu_re   = 1;
                cpu_we   = 0;
                @(posedge clk); // Data valid on next
                #1; // Hold time
                temp_data = DUT.bus_rdata; // Capture from bus
                cpu_re = 0;

                // 2. PROCESSING DELAY (Simplified 1 cycle)
                @(posedge clk);

                // 3. WRITE CYCLE
                cpu_addr  = dst_start + i;
                cpu_wdata = temp_data;
                cpu_we    = 1;
                cpu_re    = 0;
                @(posedge clk);
                cpu_we    = 0;
                
                $display("[%0t] CPU: Copied Byte 0x%h -> Addr 0x%h", $time, temp_data, dst_start + i);
            end
            $display("[%0t] CPU: Copy Completed.", $time);
        end
    endtask

    // -------------------------------------------------------------------------
    // TEST START
    // -------------------------------------------------------------------------
    
    integer t_start_dma, t_end_dma, cycles_dma;
    integer t_start_cpu, t_end_cpu, cycles_cpu;
    reg [7:0] dma_result [15:0]; // Capture RAM1
    reg [7:0] cpu_result [15:0]; // Capture RAM1
    integer i;

    initial begin
        $dumpfile("dump_compare.vcd");
        $dumpvars(0, tb_dma_vs_cpu);
        
        // Init
        clk = 0; rst = 1; hlda = 0; 
        ch0_start = 0; ch1_start = 0;
        ch0_mode = 0; ch1_mode = 0;
        cpu_addr = 0; cpu_wdata = 0; cpu_we = 0; cpu_re = 0;
        
        #20 rst = 0;
        
        // Simple HLDA Responder (Grant Bus immediately when requested)
        fork
            forever @(posedge hrq) begin
                #20 hlda = 1; // CPU releases bus after 2 cycles
                // Wait for HRQ to drop
                wait(!hrq);
                #10 hlda = 0; // CPU takes bus back
            end
        join_none
        
        // ------------------------------------------------------
        // PHASE 1: DMA TRANSFER (ROM 0x20 -> RAM1 0x10)
        // ------------------------------------------------------
        $display("\n==================================");
        $display(" PHASE 1: DMA HARDWARE TRANSFER");
        $display("==================================");
        
        t_start_dma = $time;
        
        // Configure CH0: 0x20 -> 0x10, 8 bytes
        ch0_src = 8'h20;
        ch0_dst = 8'h10;
        ch0_cnt = 8'd8; 
        ch0_mode = 1; // Burst Mode for max speed
        
        @(posedge clk);
        ch0_start = 1;
        @(posedge clk);
        ch0_start = 0;
        
        // Wait for IRQ
        wait(irq);
        t_end_dma = $time;
        cycles_dma = (t_end_dma - t_start_dma) / 10;
        
        // Wait for Bus Release (Arbiter logic takes a cycle to drop GNT)
        wait(!DUT.gnt0 && !DUT.gnt1);
        
        $display("DMA FINISHED. Time: %0t ns (%0d cycles)", t_end_dma - t_start_dma, cycles_dma);
        
        // Capture DMA Result
        for(i=0; i<8; i=i+1) begin
             // Backdoor read simulation
             if (i==0) dma_result[i] = DUT.RAM1.mem[0]; // Need to access internal memory or just do a bus read?
             // Let's use CPU Read to verify!
             cpu_addr = 8'h10 + i; cpu_re = 1;
             @(posedge clk); #1;
             dma_result[i] = DUT.bus_rdata;
             cpu_re = 0;
        end
        
        // ------------------------------------------------------
        // RESET MEMORY FOR PHASE 2
        // ------------------------------------------------------
        rst = 1;
        #20 rst = 0;
        
        // ------------------------------------------------------
        // PHASE 2: CPU SOFTWARE TRANSFER (ROM 0x20 -> RAM1 0x10)
        // ------------------------------------------------------
        $display("\n==================================");
        $display(" PHASE 2: CPU SOFTWARE TRANSFER");
        $display("==================================");
        
        t_start_cpu = $time;
        
        // Use our CPU task
        cpu_copy(8'h20, 8'h10, 8);
        
        t_end_cpu = $time;
        cycles_cpu = (t_end_cpu - t_start_cpu) / 10;
        $display("CPU FINISHED. Time: %0t ns (%0d cycles)", t_end_cpu - t_start_cpu, cycles_cpu);

        // Capture CPU Result
        for(i=0; i<8; i=i+1) begin
             cpu_addr = 8'h10 + i; cpu_re = 1;
             @(posedge clk); #1;
             cpu_result[i] = DUT.bus_rdata;
             cpu_re = 0;
        end

        // ------------------------------------------------------
        // PHASE 3: COMPARISON
        // ------------------------------------------------------
        $display("\n==================================");
        $display(" COMPARISON REPORT");
        $display("==================================");
        
        // 1. Data Integrity Correctness
        // DMA Result vs CPU Result
        $write("Verification: ");
        for(i=0; i<8; i=i+1) begin
            if(dma_result[i] !== cpu_result[i]) begin
                $display("MISMATCH at Offset %0d! DMA=0x%h, CPU=0x%h", i, dma_result[i], cpu_result[i]);
                $finish;
            end
        end
        $display("PASS! (Short 'DMA Output matches CPU Output')");

        // 2. Performance
        $display("Performance Metric:");
        $display("  - DMA Cycles: %0d", cycles_dma);
        $display("  - CPU Cycles: %0d", cycles_cpu);
        if (cycles_dma < cycles_cpu) 
            $display("  -> CONCLUSION: DMA is %0.1fx Faster than Generic CPU Copy!", $itor(cycles_cpu)/$itor(cycles_dma));
        else
            $display("  -> CONCLUSION: DMA is Slower (Overhead Dominates for Short Transfer?)");
            
        $finish;
    end

    // -------------------------------------------------------------------------
    // WATCHDOG & DEBUG
    // -------------------------------------------------------------------------
    initial begin
        #100000; // 100 us timeout
        $display("\n[TIMEOUT] Simulation ran too long!");
        $display("DEBUG INFO:");
        $display("  CH0 Status: %b", ch0_status);
        $display("  CH0 State: %d", DUT.CH0.state);
        $display("  IRQ Line: %b", irq);
        $display("  Bus Grant0: %b", DUT.gnt0);
        $display("  Bus Grant1: %b", DUT.gnt1);
        $finish;
    end
    
    // Debug monitor
    initial begin
        $monitor("Time=%0t | State=%d | Gnt=%b | IRQ=%b", $time, DUT.CH0.state, DUT.gnt0, irq);
    end

endmodule
