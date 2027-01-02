//
// board_dependent_top -- root module for the Sipeed Tang Nano 20K
// (Gowin GW2AR-LV18QN88C8/I7).
//
// Pins (see constraints/tangnano20k.cst for provenance):
//   clk_27m    4        27 MHz crystal oscillator
//   uart_tx    69       FPGA -> BL616 debugger (USB-C, second USB interface)
//   uart_rx    70       BL616 -> FPGA
//   led_n[5:0] 15..20   user LEDs, active low
//   key[1:0]   88, 87   user buttons (read by software through GPIO)
//
// The BL616 on the board is both the JTAG programmer and a USB-UART bridge,
// so programming and the shell console share the one USB-C connector.
//
// Contents:
//   neorv32_tangnano20k   NEORV32 RISC-V SoC (VHDL, synthesized with GHDL),
//                         running the shell from software/neorv32 out of IMEM
//   XBUS decoder:
//     0x9000_0000  xbus_ram          16 KB scratch RAM (memtest, crcbench)
//     0xF000_0000  xbus_axil_bridge  -> axil_crc32 (hdl/axil_crc32.sv), 4 KB
//     other        bus error
//
// LEDs:
//   LED0       1 Hz heartbeat in hardware -- proves clock + configuration
//   LED1..5    GPIO output 0..4, driven by the software
// GPIO inputs 0/1 are key[0]/key[1] (synchronised, raw polarity).
//
module board_dependent_top (
    input  logic       clk_27m,
    input  logic       uart_rx,
    output logic       uart_tx,
    input  logic [1:0] key,
    output logic [5:0] led_n
);
    localparam int unsigned CLK_HZ    = 27_000_000;
    localparam int unsigned RAM_BYTES = 16 * 1024;

    wire clk = clk_27m;

    // ------------------------------------------------------------------
    // Power-on reset: hold the SoC in reset for 2^16 clocks (~2.4 ms)
    // after configuration. There is no reset button; reprogramming or
    // power-cycling restarts the design.
    // ------------------------------------------------------------------
    logic [16:0] por_cnt = '0;
    logic        rstn    = 1'b0;

    always_ff @(posedge clk) begin
        if (!por_cnt[16]) begin
            por_cnt <= por_cnt + 1'b1;
        end
        rstn <= por_cnt[16];
    end

    // ------------------------------------------------------------------
    // NEORV32 SoC
    // ------------------------------------------------------------------
    logic [7:0]  gpio_out, gpio_in;

    logic [31:0] xbus_adr, xbus_dat_w, xbus_dat_r;
    logic [3:0]  xbus_sel;
    logic        xbus_we, xbus_stb, xbus_cyc, xbus_ack, xbus_err;

    // GHDL elaborates the wrapper with its default generics, so the SoC
    // configuration lives in neorv32_tangnano20k.vhd and the module has no
    // parameters here. Its CLOCK_FREQUENCY must equal CLK_HZ; IMEM/DMEM sizes
    // must match software/neorv32/apps/shell/Makefile.
    neorv32_tangnano20k u_neorv32 (
        .clk_i       (clk),
        .rstn_i      (rstn),
        .uart0_txd_o (uart_tx),
        .uart0_rxd_i (uart_rx),
        .gpio_o      (gpio_out),
        .gpio_i      (gpio_in),
        .xbus_adr_o  (xbus_adr),
        .xbus_dat_o  (xbus_dat_w),
        .xbus_sel_o  (xbus_sel),
        .xbus_we_o   (xbus_we),
        .xbus_stb_o  (xbus_stb),
        .xbus_cyc_o  (xbus_cyc),
        .xbus_dat_i  (xbus_dat_r),
        .xbus_ack_i  (xbus_ack),
        .xbus_err_i  (xbus_err)
    );

    // ------------------------------------------------------------------
    // XBUS address decoder. Every slave answers one request at a time and
    // drives 0 on its read data outside its answer, so the answers are
    // simply OR-ed together.
    // ------------------------------------------------------------------
    wire sel_ram = (xbus_adr[31:28] == 4'h9);
    wire sel_acc = (xbus_adr[31:12] == 20'hF0000);

    logic [31:0] ram_dat_r, acc_dat_r;
    logic        ram_ack, acc_ack, acc_err;
    logic        none_err;

    // Nothing at this address: answer with a bus error right away instead of
    // letting the NEORV32 wait for its XBUS timeout.
    always_ff @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            none_err <= 1'b0;
        end else begin
            none_err <= xbus_stb && !sel_ram && !sel_acc;
        end
    end

    assign xbus_dat_r = ram_dat_r | acc_dat_r;
    assign xbus_ack   = ram_ack | acc_ack;
    assign xbus_err   = acc_err | none_err;

    // ------------------------------------------------------------------
    // 0x9000_0000: scratch RAM
    // ------------------------------------------------------------------
    xbus_ram #(.SIZE_BYTES(RAM_BYTES)) u_ram (
        .clk        (clk),
        .rstn       (rstn),
        .xbus_adr   (xbus_adr),
        .xbus_dat_w (xbus_dat_w),
        .xbus_sel   (xbus_sel),
        .xbus_we    (xbus_we),
        .xbus_stb   (xbus_stb && sel_ram),
        .xbus_dat_r (ram_dat_r),
        .xbus_ack   (ram_ack)
    );

    // ------------------------------------------------------------------
    // 0xF000_0000: AXI4-Lite accelerators (same RTL as the Zynq target)
    // ------------------------------------------------------------------
    logic [11:0] acc_awaddr, acc_araddr;
    logic        acc_awvalid, acc_awready;
    logic [31:0] acc_wdata;
    logic [3:0]  acc_wstrb;
    logic        acc_wvalid, acc_wready;
    logic [1:0]  acc_bresp;
    logic        acc_bvalid, acc_bready;
    logic        acc_arvalid, acc_arready;
    logic [31:0] acc_rdata;
    logic [1:0]  acc_rresp;
    logic        acc_rvalid, acc_rready;

    xbus_axil_bridge #(.ADDR_W(12)) u_bridge (
        .clk            (clk),
        .rstn           (rstn),
        .xbus_adr       (xbus_adr),
        .xbus_dat_w     (xbus_dat_w),
        .xbus_sel       (xbus_sel),
        .xbus_we        (xbus_we),
        .xbus_stb       (xbus_stb && sel_acc),
        .xbus_dat_r     (acc_dat_r),
        .xbus_ack       (acc_ack),
        .xbus_err       (acc_err),
        .m_axil_awaddr  (acc_awaddr),
        .m_axil_awvalid (acc_awvalid),
        .m_axil_awready (acc_awready),
        .m_axil_wdata   (acc_wdata),
        .m_axil_wstrb   (acc_wstrb),
        .m_axil_wvalid  (acc_wvalid),
        .m_axil_wready  (acc_wready),
        .m_axil_bresp   (acc_bresp),
        .m_axil_bvalid  (acc_bvalid),
        .m_axil_bready  (acc_bready),
        .m_axil_araddr  (acc_araddr),
        .m_axil_arvalid (acc_arvalid),
        .m_axil_arready (acc_arready),
        .m_axil_rdata   (acc_rdata),
        .m_axil_rresp   (acc_rresp),
        .m_axil_rvalid  (acc_rvalid),
        .m_axil_rready  (acc_rready)
    );

    axil_crc32 #(.ADDR_W(12)) u_crc32 (
        .aclk           (clk),
        .aresetn        (rstn),
        .s_axil_awaddr  (acc_awaddr),
        .s_axil_awvalid (acc_awvalid),
        .s_axil_awready (acc_awready),
        .s_axil_wdata   (acc_wdata),
        .s_axil_wstrb   (acc_wstrb),
        .s_axil_wvalid  (acc_wvalid),
        .s_axil_wready  (acc_wready),
        .s_axil_bresp   (acc_bresp),
        .s_axil_bvalid  (acc_bvalid),
        .s_axil_bready  (acc_bready),
        .s_axil_araddr  (acc_araddr),
        .s_axil_arvalid (acc_arvalid),
        .s_axil_arready (acc_arready),
        .s_axil_rdata   (acc_rdata),
        .s_axil_rresp   (acc_rresp),
        .s_axil_rvalid  (acc_rvalid),
        .s_axil_rready  (acc_rready)
    );

    // ------------------------------------------------------------------
    // Keys -> GPIO inputs (two-flop synchroniser)
    // ------------------------------------------------------------------
    logic [1:0] key_meta = '0;
    logic [1:0] key_sync = '0;

    always_ff @(posedge clk) begin
        key_meta <= key;
        key_sync <= key_meta;
    end

    assign gpio_in = {6'b0, key_sync};

    // ------------------------------------------------------------------
    // LEDs (active low), driven straight from flops
    // ------------------------------------------------------------------
    logic blink_1hz;

    blinky #(.CLK_HZ(CLK_HZ), .BLINK_HZ(1)) u_blink_1hz (
        .clk(clk), .enable(1'b1), .blink(blink_1hz)
    );

    logic [5:0] led_q = '0;

    always_ff @(posedge clk) begin
        led_q <= {gpio_out[4:0], blink_1hz};
    end

    assign led_n = ~led_q;

endmodule : board_dependent_top
