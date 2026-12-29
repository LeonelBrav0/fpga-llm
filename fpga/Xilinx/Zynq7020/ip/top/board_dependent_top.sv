//
// board_dependent_top -- root module for the Puzhi PZ7020-StarLite (PL only).
//
// Pins (see constraints/pinout.xdc for provenance):
//   clk_50m   U18  50 MHz PL oscillator
//   led[0]    R19  LED1, active high
//   led[1]    V13  LED2, active high
//   key_n[0]  G14  KEY1, active low (pressed = 0)
//   key_n[1]  J15  KEY2, active low
//
// Behaviour (bring-up blinky):
//   LED1  1 Hz heartbeat, always running -- proves clock + configuration.
//   LED2  blinks at 1 Hz in antiphase with LED1; while KEY1 is held it blinks
//         at 4 Hz instead. While KEY2 is held both LEDs are on (lamp test).
//
// The PS7 is not instantiated: this is a pure PL design, loaded over JTAG.
//
module board_dependent_top (
    input  logic       clk_50m,
    input  logic [1:0] key_n,
    output logic [1:0] led
);
    localparam int unsigned CLK_HZ = 50_000_000;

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
