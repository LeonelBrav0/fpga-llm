//
// gowin_prims_sim.v -- simulation-only behavioural models of the Gowin
// primitives that yosys ships only as empty stubs, for the post-synthesis
// netlist simulation (`make sim-netlist`). Use together with
// share/yosys/gowin/cells_sim.v, which models everything else (LUT, ALU,
// DFF*, RAM16SDP4, ...), but not cells_xtra_*.v.
//
//   SP         single-port block RAM, as yosys' brams_map.v uses it
//              (BIT_WIDTH 1..32, SYNC or ASYNC reset, no parity bits)
//   MULT36X36  DSP multiplier, combinational only -- yosys' dsp_map.v ties
//              CLK/CE/RESET low and sets no register parameter
//
// Written from Gowin UG285 semantics and the yosys mapping files; they check
// that the netlist (address wiring, INIT_RAM layout, byte enables) does what
// the RTL does, not the silicon.
//

module SP (DO, DI, BLKSEL, AD, WRE, CLK, CE, OCE, RESET);
    output [31:0] DO;
    input  [31:0] DI;
    input  [2:0]  BLKSEL;
    input  [13:0] AD;
    input         WRE;
    input         CLK;
    input         CE;
    input         OCE;
    input         RESET;

    parameter READ_MODE  = 1'b0;    // 0: bypass, 1: output pipeline register
    parameter WRITE_MODE = 2'b00;   // 0: normal (no read on write), 1: write-through, 2: read-before-write
    parameter BIT_WIDTH  = 32;      // 1, 2, 4, 8, 16, 32
    parameter BLK_SEL    = 3'b000;
    parameter RESET_MODE = "SYNC";
    parameter [255:0] INIT_RAM_00 = 256'h0;
    parameter [255:0] INIT_RAM_01 = 256'h0;
    parameter [255:0] INIT_RAM_02 = 256'h0;
    parameter [255:0] INIT_RAM_03 = 256'h0;
    parameter [255:0] INIT_RAM_04 = 256'h0;
    parameter [255:0] INIT_RAM_05 = 256'h0;
    parameter [255:0] INIT_RAM_06 = 256'h0;
    parameter [255:0] INIT_RAM_07 = 256'h0;
    parameter [255:0] INIT_RAM_08 = 256'h0;
    parameter [255:0] INIT_RAM_09 = 256'h0;
    parameter [255:0] INIT_RAM_0A = 256'h0;
    parameter [255:0] INIT_RAM_0B = 256'h0;
    parameter [255:0] INIT_RAM_0C = 256'h0;
    parameter [255:0] INIT_RAM_0D = 256'h0;
    parameter [255:0] INIT_RAM_0E = 256'h0;
    parameter [255:0] INIT_RAM_0F = 256'h0;
    parameter [255:0] INIT_RAM_10 = 256'h0;
    parameter [255:0] INIT_RAM_11 = 256'h0;
    parameter [255:0] INIT_RAM_12 = 256'h0;
    parameter [255:0] INIT_RAM_13 = 256'h0;
    parameter [255:0] INIT_RAM_14 = 256'h0;
    parameter [255:0] INIT_RAM_15 = 256'h0;
    parameter [255:0] INIT_RAM_16 = 256'h0;
    parameter [255:0] INIT_RAM_17 = 256'h0;
    parameter [255:0] INIT_RAM_18 = 256'h0;
    parameter [255:0] INIT_RAM_19 = 256'h0;
    parameter [255:0] INIT_RAM_1A = 256'h0;
    parameter [255:0] INIT_RAM_1B = 256'h0;
    parameter [255:0] INIT_RAM_1C = 256'h0;
    parameter [255:0] INIT_RAM_1D = 256'h0;
    parameter [255:0] INIT_RAM_1E = 256'h0;
    parameter [255:0] INIT_RAM_1F = 256'h0;
    parameter [255:0] INIT_RAM_20 = 256'h0;
    parameter [255:0] INIT_RAM_21 = 256'h0;
    parameter [255:0] INIT_RAM_22 = 256'h0;
    parameter [255:0] INIT_RAM_23 = 256'h0;
    parameter [255:0] INIT_RAM_24 = 256'h0;
    parameter [255:0] INIT_RAM_25 = 256'h0;
    parameter [255:0] INIT_RAM_26 = 256'h0;
    parameter [255:0] INIT_RAM_27 = 256'h0;
    parameter [255:0] INIT_RAM_28 = 256'h0;
    parameter [255:0] INIT_RAM_29 = 256'h0;
    parameter [255:0] INIT_RAM_2A = 256'h0;
    parameter [255:0] INIT_RAM_2B = 256'h0;
    parameter [255:0] INIT_RAM_2C = 256'h0;
    parameter [255:0] INIT_RAM_2D = 256'h0;
    parameter [255:0] INIT_RAM_2E = 256'h0;
    parameter [255:0] INIT_RAM_2F = 256'h0;
    parameter [255:0] INIT_RAM_30 = 256'h0;
    parameter [255:0] INIT_RAM_31 = 256'h0;
    parameter [255:0] INIT_RAM_32 = 256'h0;
    parameter [255:0] INIT_RAM_33 = 256'h0;
    parameter [255:0] INIT_RAM_34 = 256'h0;
    parameter [255:0] INIT_RAM_35 = 256'h0;
    parameter [255:0] INIT_RAM_36 = 256'h0;
    parameter [255:0] INIT_RAM_37 = 256'h0;
    parameter [255:0] INIT_RAM_38 = 256'h0;
    parameter [255:0] INIT_RAM_39 = 256'h0;
    parameter [255:0] INIT_RAM_3A = 256'h0;
    parameter [255:0] INIT_RAM_3B = 256'h0;
    parameter [255:0] INIT_RAM_3C = 256'h0;
    parameter [255:0] INIT_RAM_3D = 256'h0;
    parameter [255:0] INIT_RAM_3E = 256'h0;
    parameter [255:0] INIT_RAM_3F = 256'h0;

    localparam integer AW = (BIT_WIDTH == 1)  ? 0 : (BIT_WIDTH == 2)  ? 1 :
                            (BIT_WIDTH == 4)  ? 2 : (BIT_WIDTH == 8)  ? 3 :
                            (BIT_WIDTH == 16) ? 4 : 5;

    // 16 kbit, INIT_RAM_00 holds bits 255:0; a BIT_WIDTH-wide element n
    // occupies bits [n*BIT_WIDTH +: BIT_WIDTH].
    reg [16383:0] mem = {INIT_RAM_3F, INIT_RAM_3E, INIT_RAM_3D, INIT_RAM_3C, INIT_RAM_3B, INIT_RAM_3A, INIT_RAM_39, INIT_RAM_38, INIT_RAM_37, INIT_RAM_36, INIT_RAM_35, INIT_RAM_34, INIT_RAM_33, INIT_RAM_32, INIT_RAM_31, INIT_RAM_30, INIT_RAM_2F, INIT_RAM_2E, INIT_RAM_2D, INIT_RAM_2C, INIT_RAM_2B, INIT_RAM_2A, INIT_RAM_29, INIT_RAM_28, INIT_RAM_27, INIT_RAM_26, INIT_RAM_25, INIT_RAM_24, INIT_RAM_23, INIT_RAM_22, INIT_RAM_21, INIT_RAM_20, INIT_RAM_1F, INIT_RAM_1E, INIT_RAM_1D, INIT_RAM_1C, INIT_RAM_1B, INIT_RAM_1A, INIT_RAM_19, INIT_RAM_18, INIT_RAM_17, INIT_RAM_16, INIT_RAM_15, INIT_RAM_14, INIT_RAM_13, INIT_RAM_12, INIT_RAM_11, INIT_RAM_10, INIT_RAM_0F, INIT_RAM_0E, INIT_RAM_0D, INIT_RAM_0C, INIT_RAM_0B, INIT_RAM_0A, INIT_RAM_09, INIT_RAM_08, INIT_RAM_07, INIT_RAM_06, INIT_RAM_05, INIT_RAM_04, INIT_RAM_03, INIT_RAM_02, INIT_RAM_01, INIT_RAM_00};
    reg [31:0]    dout_bypass = 32'h0;
    reg [31:0]    dout_pipe   = 32'h0;

    wire [13:0] idx  = AD >> AW;
    wire        load = CE && (BLKSEL == BLK_SEL);

    // Element before the access, and after a write. For the 16/32-bit widths
    // the byte enables are in the low address bits (see yosys brams_map.v).
    wire [31:0] rd_old = mem[idx*BIT_WIDTH +: BIT_WIDTH];   // zero-extended
    wire [3:0]  be     = (BIT_WIDTH == 32) ? AD[3:0] : (BIT_WIDTH == 16) ? {2'b00, AD[1:0]} : 4'b1111;
    wire [31:0] wr_new;

    genvar g;
    for (g = 0; g < 4; g = g + 1) begin : g_be
        assign wr_new[8*g +: 8] = (BIT_WIDTH < 16 || be[g]) ? DI[8*g +: 8] : rd_old[8*g +: 8];
    end

    // WRITE_MODE on a write: 0 keeps the output, 1 shows the new data,
    // 2 shows the old data.
    wire [31:0] next_out = !WRE              ? rd_old :
                           (WRITE_MODE == 1) ? (wr_new & (32'hFFFFFFFF >> (32 - BIT_WIDTH))) :
                           (WRITE_MODE == 2) ? rd_old : dout_bypass;

    always @(posedge CLK) begin
        if (load && WRE) begin
            mem[idx*BIT_WIDTH +: BIT_WIDTH] <= wr_new[BIT_WIDTH-1:0];
        end
    end

    if (RESET_MODE == "ASYNC") begin : g_async
        always @(posedge CLK or posedge RESET) begin
            if (RESET)     dout_bypass <= 32'h0;
            else if (load) dout_bypass <= next_out;
        end
        always @(posedge CLK or posedge RESET) begin
            if (RESET)     dout_pipe <= 32'h0;
            else if (OCE)  dout_pipe <= dout_bypass;
        end
    end else begin : g_sync
        always @(posedge CLK) begin
            if (RESET)     dout_bypass <= 32'h0;
            else if (load) dout_bypass <= next_out;
        end
        always @(posedge CLK) begin
            if (RESET)     dout_pipe <= 32'h0;
            else if (OCE)  dout_pipe <= dout_bypass;
        end
    end

    assign DO = READ_MODE ? dout_pipe : dout_bypass;
endmodule


module MULT36X36 (A, B, ASIGN, BSIGN, CE, CLK, RESET, DOUT);
    input  [35:0] A;
    input  [35:0] B;
    input         ASIGN, BSIGN;
    input         CE;
    input         CLK;
    input         RESET;
    output [71:0] DOUT;

    parameter AREG            = 1'b0;
    parameter BREG            = 1'b0;
    parameter OUT0_REG        = 1'b0;
    parameter OUT1_REG        = 1'b0;
    parameter PIPE_REG        = 1'b0;
    parameter ASIGN_REG       = 1'b0;
    parameter BSIGN_REG       = 1'b0;
    parameter MULT_RESET_MODE = "SYNC";

    initial begin
        if (AREG || BREG || OUT0_REG || OUT1_REG || PIPE_REG || ASIGN_REG || BSIGN_REG) begin
            $display("gowin_dsp_sim.v: MULT36X36 %m uses registers, which this model does not implement");
            $finish;
        end
    end

    wire [71:0] a_ext = {{36{ASIGN & A[35]}}, A};
    wire [71:0] b_ext = {{36{BSIGN & B[35]}}, B};

    assign DOUT = a_ext * b_ext;
endmodule
