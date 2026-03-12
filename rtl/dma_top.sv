module dma_top (
    input  wire        clk,
    input  wire        rst,
    
    // CPU Interface
    input  wire        hlda,
    output wire        hrq,
    output wire        irq,      // Interrupt Request

    // Channel 0 Control
    input  wire        ch0_start,
    input  wire        ch0_mode,
    input  wire [7:0]  ch0_src,
    input  wire [7:0]  ch0_dst,
    input  wire [7:0]  ch0_cnt,
    output wire [3:0]  ch0_status,

    // Channel 1 Control
    input  wire        ch1_start,
    input  wire        ch1_mode,
    input  wire [7:0]  ch1_src,
    input  wire [7:0]  ch1_dst,
    input  wire [7:0]  ch1_cnt,
    output wire [3:0]  ch1_status,

    // Arbiter Control
    input  wire        arb_policy,

    // External Memory Ports (for observation)
    output wire [7:0]  bus_addr,
    output wire [7:0]  bus_wdata,
    output wire [7:0]  bus_rdata,
    output wire        bus_we,
    output wire        bus_re,

    // CPU Bus Interface (Slave/Direct Access)
    input  wire [7:0]  cpu_addr,
    input  wire [7:0]  cpu_wdata,
    input  wire        cpu_we,
    input  wire        cpu_re
);

    // ----------------------------------------------------
    // Internal Signals
    // ----------------------------------------------------
    wire req0, req1;
    wire gnt0, gnt1;

    // Channel Bus Masters
    wire [7:0] addr0, addr1;
    wire [7:0] wdata0, wdata1;
    wire       we0, we1;
    wire       re0, re1;

    // System Bus
    reg  [7:0] sys_addr;
    reg  [7:0] sys_wdata;
    reg        sys_we;
    reg        sys_re;
    reg  [7:0] sys_rdata;

    // Memory Outputs
    wire [7:0] rdata_rom;
    wire [7:0] rdata_ram0;
    wire [7:0] rdata_ram1;

    // ----------------------------------------------------
    // Arbiter
    // ----------------------------------------------------
    dma_arbiter ARBITER (
        .clk(clk), .rst(rst),
        .req0(req0),
        .req1(req1),
        .cpu_hlda(hlda),
        .policy(arb_policy),
        .gnt0(gnt0),
        .gnt1(gnt1),
        .cpu_hrq(hrq)
    );

    // ----------------------------------------------------
    // Channel 0
    // ----------------------------------------------------
    dma_channel CH0 (
        .clk(clk), .rst(rst),
        .start(ch0_start), .dir(1'b0), .mode(ch0_mode), .gnt(gnt0),
        .src_reg(ch0_src), .dst_reg(ch0_dst), .count_reg(ch0_cnt),
        .req(req0), .status(ch0_status),
        .mem_addr(addr0), .mem_rdata(sys_rdata),
        .mem_wdata(wdata0), .mem_we(we0), .mem_re(re0)
    );

    // ----------------------------------------------------
    // Channel 1
    // ----------------------------------------------------
    dma_channel CH1 (
        .clk(clk), .rst(rst),
        .start(ch1_start), .dir(1'b0), .mode(ch1_mode), .gnt(gnt1),
        .src_reg(ch1_src), .dst_reg(ch1_dst), .count_reg(ch1_cnt),
        .req(req1), .status(ch1_status),
        .mem_addr(addr1), .mem_rdata(sys_rdata), 
        .mem_wdata(wdata1), .mem_we(we1), .mem_re(re1)
    );

    // ----------------------------------------------------
    // Bus Mux (Master Select)
    // ----------------------------------------------------
    always @(*) begin
        // Default: CPU Access (when no DMA is active)
        sys_addr  = cpu_addr;
        sys_wdata = cpu_wdata;
        sys_we    = cpu_we;
        sys_re    = cpu_re;

        if (gnt0) begin
            sys_addr  = addr0;
            sys_wdata = wdata0;
            sys_we    = we0;
            sys_re    = re0;
        end else if (gnt1) begin
            sys_addr  = addr1;
            sys_wdata = wdata1;
            sys_we    = we1;
            sys_re    = re1;
        end
    end

    // Expose Bus to Top POrts
    assign bus_addr = sys_addr;
    assign bus_wdata = sys_wdata;
    assign bus_we = sys_we;
    assign bus_re = sys_re;
    
    // ----------------------------------------------------
    // Memory Map Decoder (Slave Select)
    // ----------------------------------------------------
    // 0x00 - 0x0F: RAM0
    // 0x10 - 0x1F: RAM1
    // 0x20 - 0x2F: ROM

    wire sel_ram0 = (sys_addr >= 8'h00 && sys_addr <= 8'h0F);
    wire sel_ram1 = (sys_addr >= 8'h10 && sys_addr <= 8'h1F);
    wire sel_rom  = (sys_addr >= 8'h20 && sys_addr <= 8'h2F);

    // ----------------------------------------------------
    // Memory Instantiation
    // ----------------------------------------------------
    // Note: main_ram is 16 bytes. io_rom is 16 bytes (assumed).
    // We map lower 4 bits of address to them.
    
    main_ram #(.INIT_PATTERN(1)) RAM0 (
        .clk(clk),
        .we(sys_we && sel_ram0),
        .addr(sys_addr[3:0]),
        .din(sys_wdata),
        .dout(rdata_ram0)
    );

    main_ram #(.INIT_PATTERN(0)) RAM1 ( // Reusing main_ram module for target RAM
        .clk(clk),
        .we(sys_we && sel_ram1),
        .addr(sys_addr[3:0]),
        .din(sys_wdata),
        .dout(rdata_ram1)
    );

    io_rom ROM (
        .addr(sys_addr[3:0]),
        .data(rdata_rom)
    );

    // Read Data Mux
    always @(*) begin
        sys_rdata = 8'h00;
        if (sel_ram0) sys_rdata = rdata_ram0;
        if (sel_ram1) sys_rdata = rdata_ram1;
        if (sel_rom)  sys_rdata = rdata_rom;
    end
    
    assign bus_rdata = sys_rdata;

    // ----------------------------------------------------
    // Interrupt Logic
    // ----------------------------------------------------
    // IRQ if any channel has DONE(bit 0) or ERROR(bit 2/3) high
    // Status = {ERR_OOB, ERR_ZERO, BUSY, DONE}
    // IRQ Trigger = DONE | ERR_ZERO | ERR_OOB
    
    wire irq0 = ch0_status[0] | ch0_status[2] | ch0_status[3];
    wire irq1 = ch1_status[0] | ch1_status[2] | ch1_status[3];

    assign irq = irq0 | irq1;

endmodule
