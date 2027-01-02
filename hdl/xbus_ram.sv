//
// xbus_ram -- single-port RAM as a NEORV32 XBUS (Wishbone-style) slave.
//
// SIZE_BYTES bytes (power of two), byte-writable, answers every access one
// clock after `stb` with `ack`. The address is taken modulo SIZE_BYTES; the
// decoder in front decides which addresses reach it.
//
// The memory is four byte-wide arrays with a registered read, the form that
// synthesis tools map to block RAM (Gowin BSRAM, Xilinx RAMB) without help.
//
module xbus_ram #(
    parameter int unsigned SIZE_BYTES = 16 * 1024
) (
    input  logic        clk,
    input  logic        rstn,

    input  logic [31:0] xbus_adr,
    input  logic [31:0] xbus_dat_w,
    input  logic [3:0]  xbus_sel,
    input  logic        xbus_we,
    input  logic        xbus_stb,
    output logic [31:0] xbus_dat_r,
    output logic        xbus_ack
);
    localparam int unsigned WORDS  = SIZE_BYTES / 4;
    localparam int unsigned WADDR_W = $clog2(WORDS);

    wire [WADDR_W-1:0] waddr = xbus_adr[WADDR_W+1:2];

    logic [31:0] rdata;
    logic        rd_q;

    for (genvar lane = 0; lane < 4; lane++) begin : g_lane
        logic [7:0] mem [0:WORDS-1];

        always_ff @(posedge clk) begin
            if (xbus_stb) begin
                if (xbus_we && xbus_sel[lane]) begin
                    mem[waddr] <= xbus_dat_w[8*lane +: 8];
                end
                rdata[8*lane +: 8] <= mem[waddr];
            end
        end
    end

    always_ff @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            xbus_ack <= 1'b0;
            rd_q     <= 1'b0;
        end else begin
            xbus_ack <= xbus_stb;
            rd_q     <= xbus_stb && !xbus_we;
        end
    end

    // Data bus is 0 outside a read answer, so several slaves can be OR-ed.
    assign xbus_dat_r = rd_q ? rdata : '0;

endmodule : xbus_ram
