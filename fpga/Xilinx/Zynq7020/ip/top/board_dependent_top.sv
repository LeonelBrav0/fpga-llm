//
// board_dependent_top -- root module for the Puzhi PZ7020-StarLite.
//
// PL pins (see constraints/pinout.xdc for provenance):
//   clk_50m   U18  50 MHz PL oscillator
//   led[0]    R19  LED1, active high
//   led[1]    V13  LED2, active high
//   key_n[0]  G14  KEY1, active low (pressed = 0)
//   key_n[1]  J15  KEY2, active low
//
// PS pins: the MIO, DDR and PS_CLK/PS_PORB/PS_SRSTB pins are dedicated
// pins of the PS7. They only have to reach the zynq_ps instance through top
// level ports; their location and I/O standard come from the PS7 IP's own
// XDC. zynq_ps is the Verilog module generated from the block design created
// by fpga/Xilinx/scripts/create_ps7_ip.tcl: the processing_system7 IP (one
// 16-bit MT41K256M16 DDR3 at 533 MHz, UART0, QSPI, SD0, ENET0, USB0 on MIO)
// plus the glue that turns M_AXI_GP0 into an AXI4-Lite port.
//
// PL accelerators, on FCLK_CLK0 (100 MHz), registers at M_AXI_ACC:
//   0x43C0_0000  axil_crc32  CRC-32 engine (hdl/axil_crc32.sv)
//
// Behaviour (bring-up blinky):
//   LED1  1 Hz heartbeat, always running -- proves clock + configuration.
//   LED2  blinks at 1 Hz in antiphase with LED1; while KEY1 is held it blinks
//         at 4 Hz instead. While KEY2 is held both LEDs are on (lamp test).
//
module board_dependent_top (
    // ---------------- PL ----------------
    input  logic        clk_50m,
    input  logic [1:0]  key_n,
    output logic [1:0]  led,

    // ---------------- PS: MIO, clock, resets ----------------
    inout  wire  [53:0] mio,
    inout  wire         ps_clk,
    inout  wire         ps_porb,
    inout  wire         ps_srstb,

    // ---------------- PS: DDR3 (bank 502) ----------------
    // Bus is 32 bits wide on the package; the board only uses DQ[15:0],
    // DQS[1:0], DM[1:0]. The upper lanes are left unconnected on the PCB.
    inout  wire  [14:0] ddr_addr,
    inout  wire  [2:0]  ddr_ba,
    inout  wire         ddr_cas_n,
    inout  wire         ddr_cke,
    inout  wire         ddr_ck_p,
    inout  wire         ddr_ck_n,
    inout  wire         ddr_cs_n,
    inout  wire  [3:0]  ddr_dm,
    inout  wire  [31:0] ddr_dq,
    inout  wire  [3:0]  ddr_dqs_p,
    inout  wire  [3:0]  ddr_dqs_n,
    inout  wire         ddr_odt,
    inout  wire         ddr_ras_n,
    inout  wire         ddr_reset_n,
    inout  wire         ddr_we_n,
    inout  wire         ddr_vrn,
    inout  wire         ddr_vrp
);
    localparam int unsigned CLK_HZ = 50_000_000;

    // ------------------------------------------------------------------
    // Zynq-7000 processing system
    // ------------------------------------------------------------------
    logic        fclk_clk0;      // 100 MHz from the PS
    logic        fclk0_aresetn;  // synchronous to fclk_clk0, active low

    // AXI4-Lite from M_AXI_GP0 (0x43C0_0000, 4 KB window)
    logic [31:0] acc_awaddr;
    logic [2:0]  acc_awprot;
    logic        acc_awvalid, acc_awready;
    logic [31:0] acc_wdata;
    logic [3:0]  acc_wstrb;
    logic        acc_wvalid,  acc_wready;
    logic [1:0]  acc_bresp;
    logic        acc_bvalid,  acc_bready;
    logic [31:0] acc_araddr;
    logic [2:0]  acc_arprot;
    logic        acc_arvalid, acc_arready;
    logic [31:0] acc_rdata;
    logic [1:0]  acc_rresp;
    logic        acc_rvalid,  acc_rready;

    zynq_ps u_zynq_ps (
        // MIO, PS clock and resets, DDR DCI reference resistors
        .FIXED_IO_mio      (mio),
        .FIXED_IO_ps_clk   (ps_clk),
        .FIXED_IO_ps_porb  (ps_porb),
        .FIXED_IO_ps_srstb (ps_srstb),
        .FIXED_IO_ddr_vrn  (ddr_vrn),
        .FIXED_IO_ddr_vrp  (ddr_vrp),

        // DDR3
        .DDR_addr          (ddr_addr),
        .DDR_ba            (ddr_ba),
        .DDR_cas_n         (ddr_cas_n),
        .DDR_cke           (ddr_cke),
        .DDR_ck_p          (ddr_ck_p),
        .DDR_ck_n          (ddr_ck_n),
        .DDR_cs_n          (ddr_cs_n),
        .DDR_dm            (ddr_dm),
        .DDR_dq            (ddr_dq),
        .DDR_dqs_p         (ddr_dqs_p),
        .DDR_dqs_n         (ddr_dqs_n),
        .DDR_odt           (ddr_odt),
        .DDR_ras_n         (ddr_ras_n),
        .DDR_reset_n       (ddr_reset_n),
        .DDR_we_n          (ddr_we_n),

        // PL clock and reset
        .FCLK_CLK0         (fclk_clk0),
        .FCLK0_ARESETN     (fclk0_aresetn),

        // AXI4-Lite master towards the PL accelerators
        .M_AXI_ACC_awaddr  (acc_awaddr),
        .M_AXI_ACC_awprot  (acc_awprot),
        .M_AXI_ACC_awvalid (acc_awvalid),
        .M_AXI_ACC_awready (acc_awready),
        .M_AXI_ACC_wdata   (acc_wdata),
        .M_AXI_ACC_wstrb   (acc_wstrb),
        .M_AXI_ACC_wvalid  (acc_wvalid),
        .M_AXI_ACC_wready  (acc_wready),
        .M_AXI_ACC_bresp   (acc_bresp),
        .M_AXI_ACC_bvalid  (acc_bvalid),
        .M_AXI_ACC_bready  (acc_bready),
        .M_AXI_ACC_araddr  (acc_araddr),
        .M_AXI_ACC_arprot  (acc_arprot),
        .M_AXI_ACC_arvalid (acc_arvalid),
        .M_AXI_ACC_arready (acc_arready),
        .M_AXI_ACC_rdata   (acc_rdata),
        .M_AXI_ACC_rresp   (acc_rresp),
        .M_AXI_ACC_rvalid  (acc_rvalid),
        .M_AXI_ACC_rready  (acc_rready)
    );

    // ------------------------------------------------------------------
    // CRC-32 accelerator. The 4 KB window is decoded by the block design,
    // so only the low 12 address bits reach the slave.
    // ------------------------------------------------------------------
    axil_crc32 #(.ADDR_W(12)) u_crc32 (
        .aclk           (fclk_clk0),
        .aresetn        (fclk0_aresetn),
        .s_axil_awaddr  (acc_awaddr[11:0]),
        .s_axil_awvalid (acc_awvalid),
        .s_axil_awready (acc_awready),
        .s_axil_wdata   (acc_wdata),
        .s_axil_wstrb   (acc_wstrb),
        .s_axil_wvalid  (acc_wvalid),
        .s_axil_wready  (acc_wready),
        .s_axil_bresp   (acc_bresp),
        .s_axil_bvalid  (acc_bvalid),
        .s_axil_bready  (acc_bready),
        .s_axil_araddr  (acc_araddr[11:0]),
        .s_axil_arvalid (acc_arvalid),
        .s_axil_arready (acc_arready),
        .s_axil_rdata   (acc_rdata),
        .s_axil_rresp   (acc_rresp),
        .s_axil_rvalid  (acc_rvalid),
        .s_axil_rready  (acc_rready)
    );

    // ------------------------------------------------------------------
    // Keys: asynchronous, active low -> two-flop synchroniser, active high.
    // Mechanical bounce is irrelevant here: the keys only select a mode.
    // ------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) logic [1:0] key_meta = '0;
    (* ASYNC_REG = "TRUE" *) logic [1:0] key_sync = '0;

    always_ff @(posedge clk_50m) begin
        key_meta <= ~key_n;
        key_sync <= key_meta;
    end

    wire key1_pressed = key_sync[0];
    wire key2_pressed = key_sync[1];

    // ------------------------------------------------------------------
    // Blink generators
    // ------------------------------------------------------------------
    logic blink_1hz, blink_4hz;

    blinky #(.CLK_HZ(CLK_HZ), .BLINK_HZ(1)) u_blink_1hz (
        .clk(clk_50m), .enable(1'b1), .blink(blink_1hz)
    );

    blinky #(.CLK_HZ(CLK_HZ), .BLINK_HZ(4)) u_blink_4hz (
        .clk(clk_50m), .enable(1'b1), .blink(blink_4hz)
    );

    // ------------------------------------------------------------------
    // Outputs, registered so the pads are driven straight from flops.
    // ------------------------------------------------------------------
    logic [1:0] led_q = '0;

    always_ff @(posedge clk_50m) begin
        if (key2_pressed) begin
            led_q <= 2'b11;
        end else begin
            led_q[0] <= blink_1hz;
            led_q[1] <= key1_pressed ? blink_4hz : ~blink_1hz;
        end
    end

    assign led = led_q;

endmodule : board_dependent_top
