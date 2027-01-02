module blinky #(
    parameter int unsigned CLK_HZ   = 50_000_000,
    parameter int unsigned BLINK_HZ = 1
) (
    input  logic clk,
    input  logic enable,
    output logic blink
);
    localparam int unsigned HALF_PERIOD = CLK_HZ / (2 * BLINK_HZ);
    localparam int unsigned CNT_W       = (HALF_PERIOD > 1) ? $clog2(HALF_PERIOD) : 1;

    // Yosys' SystemVerilog front end cannot parse `assert ... else`.
`ifndef YOSYS
    initial begin
        assert (BLINK_HZ > 0 && HALF_PERIOD > 0)
            else $fatal(1, "blinky: BLINK_HZ must be in 1..CLK_HZ/2");
    end
`endif

    logic [CNT_W-1:0] count = '0;
    logic             state = 1'b0;

    always_ff @(posedge clk) begin
        if (enable) begin
            if (count == CNT_W'(HALF_PERIOD - 1)) begin
                count <= '0;
                state <= ~state;
            end else begin
                count <= count + 1'b1;
            end
        end
    end

    assign blink = state;

endmodule : blinky
