`timescale 1ns/1ps
module tb_dma_compare;

    // ---------------- Clock ----------------
    reg clk = 0;
    always #5 clk = ~clk;

    // ---------------- Reset ----------------
    reg rst;

    // ---------------- DMA / CPU registers ----------------
    reg [3:0] SRC, DST, COUNT;

    // Direction control
    // 0 = ROM -> RAM
    // 1 = RAM -> ROM (architectural support)
    reg dir;

    // ---------------- ROMs ----------------
    wire [7:0] rom_data_cpu, rom_data_dma;
    wire [3:0] rom_addr_cpu, rom_addr_dma;

    io_rom ROM_CPU (
        .addr(rom_addr_cpu),
        .data(rom_data_cpu)
    );

    io_rom ROM_DMA (
        .addr(rom_addr_dma),
        .data(rom_data_dma)
    );

    // ---------------- RAM for CPU ----------------
    wire [3:0] ram_addr_cpu;
    wire [7:0] ram_data_cpu;
    wire       ram_we_cpu;
    wire [7:0] ram_dout_cpu;

    main_ram RAM_CPU (
        .clk(clk),
        .we(ram_we_cpu),
        .addr(ram_addr_cpu),
        .din(ram_data_cpu),
        .dout(ram_dout_cpu)
    );

    // ---------------- RAM for DMA ----------------
    wire [3:0] ram_addr_dma;
    wire [7:0] ram_data_dma;
    wire       ram_we_dma;
    wire [7:0] ram_dout_dma;

    main_ram RAM_DMA (
        .clk(clk),
        .we(ram_we_dma),
        .addr(ram_addr_dma),
        .din(ram_data_dma),
        .dout(ram_dout_dma)
    );

    // ---------------- CPU COPY FSM ----------------
    reg  cpu_start;
    wire cpu_busy;
    wire cpu_done;

    cpu_copy_fsm CPU_COPY (
        .clk(clk),
        .rst(rst),
        .start(cpu_start),
        .src_reg(SRC),
        .dst_reg(DST),
        .count_reg(COUNT),
        .rom_addr(rom_addr_cpu),
        .rom_data(rom_data_cpu),
        .ram_addr(ram_addr_cpu),
        .ram_data(ram_data_cpu),
        .ram_we(ram_we_cpu),
        .busy(cpu_busy),
        .done(cpu_done)
    );

    // ---------------- DMA ----------------
    reg  dma_start;
    wire hrq;
    wire dma_done;
    reg  hlda;

    dma_cycle_steal_v2 DMA (
        .clk(clk),
        .rst(rst),
        .start(dma_start),
        .dir(dir),
        .hlda(hlda),
        .src_reg(SRC),
        .dst_reg(DST),
        .count_reg(COUNT),
        .hrq(hrq),
        .done(dma_done),
        .rom_addr(rom_addr_dma),
        .rom_data(rom_data_dma),
        .ram_addr(ram_addr_dma),
        .ram_data(ram_data_dma),
        .ram_we(ram_we_dma)
    );

    // ---------------- Cycle stealing grant ----------------
    always @(*) begin
        hlda = hrq;   // CPU always grants DMA request
    end

    // ---------------- Global cycle counter ----------------
    integer cycles;
    always @(posedge clk) begin
        if (rst)
            cycles <= 0;
        else
            cycles <= cycles + 1;
    end

    // ---------------- CPU work counter ----------------
    integer cpu_work_counter;
    reg cpu_free_to_work;

    always @(posedge clk) begin
        if (rst)
            cpu_work_counter <= 0;
        else if (cpu_free_to_work)
            cpu_work_counter <= cpu_work_counter + 1;
    end

    integer cpu_start_cycle, cpu_done_cycle, cpu_total_cycles;
    integer dma_start_cycle, dma_done_cycle, dma_total_cycles;

    // ---------------- TEST SEQUENCE ----------------
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_dma_compare);

        // Init
        rst = 1;
        cpu_start = 0;
        dma_start = 0;
        dir = 0;

        SRC   = 4'd0;
        DST   = 4'd8;
        COUNT = 4'd6;

        cpu_free_to_work = 0;
        cpu_work_counter = 0;

        #20 rst = 0;

        // ==================================================
        // TEST 1: CPU COPY
        // ==================================================
        $display("\n=========== TEST 1: CPU COPY ===========");

        cpu_free_to_work = 0;
        cpu_start_cycle = cycles;
        cpu_start = 1;

        wait (cpu_done);

        cpu_done_cycle = cycles;
        cpu_total_cycles = cpu_done_cycle - cpu_start_cycle;

        cpu_start = 0;
        #10;

        $display("CPU COPY cycles = %0d", cpu_total_cycles);

        // ==================================================
        // TEST 2: DMA ROM -> RAM
        // ==================================================
        $display("\n=========== TEST 2: DMA ROM -> RAM ==========");

        dir = 0;                 // ROM -> RAM
        cpu_free_to_work = 1;
        cpu_work_counter = 0;

        dma_start_cycle = cycles;
        dma_start = 1;

        wait (dma_done);

        dma_done_cycle = cycles;
        dma_total_cycles = dma_done_cycle - dma_start_cycle;

        dma_start = 0;
        #10;

        $display("DMA ROM->RAM cycles = %0d", dma_total_cycles);
        $display("CPU work during DMA = %0d", cpu_work_counter);

        // ==================================================
        // FINAL COMPARISON
        // ==================================================
        $display("\n=========== FINAL COMPARISON ===========");
        $display("CPU COPY cycles      = %0d", cpu_total_cycles);
        $display("DMA COPY cycles      = %0d", dma_total_cycles);
        $display("CPU work during DMA  = %0d", cpu_work_counter);
        $display("=======================================\n");

        #50 $finish;
    end

endmodule
