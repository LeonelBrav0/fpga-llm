//
// axil_crc32 -- CRC-32 accelerator with an AXI4-Lite register interface.
//
// CRC-32 as used by Ethernet, zip, PNG (reflected polynomial 0xEDB88320,
// initial value 0xFFFFFFFF, final XOR 0xFFFFFFFF). CRC("123456789") = 0xCBF43926.
//
// Up to four bytes are absorbed per write to DATA, in a single clock cycle;
// there is no busy state, so a read of CRC always returns the up-to-date value.
//
// Register map (byte offsets, 32-bit registers):
//   0x00  ID     RO  0x4352_3332 (ASCII "CR32")
//   0x04  CTRL   WO  bit 0 INIT: restart (CRC state = 0xFFFFFFFF, COUNT = 0)
//   0x08  DATA   WO  bytes to absorb: every lane enabled in WSTRB, lane 0
//                    (bits 7:0) first. A 32-bit write absorbs 4 bytes in
//                    memory order; byte writes (WSTRB one-hot) absorb one.
//   0x0C  CRC    RO  CRC of the bytes absorbed since INIT (final XOR applied)
//   0x10  COUNT  RO  number of bytes absorbed since INIT
// Other offsets read as 0 and ignore writes. Every access answers OKAY.
//
module axil_crc32 #(
    parameter int unsigned ADDR_W = 12
) (
    input  logic              aclk,
    input  logic              aresetn,

    input  logic [ADDR_W-1:0] s_axil_awaddr,
    input  logic              s_axil_awvalid,
    output logic              s_axil_awready,
    input  logic [31:0]       s_axil_wdata,
    input  logic [3:0]        s_axil_wstrb,
    input  logic              s_axil_wvalid,
    output logic              s_axil_wready,
    output logic [1:0]        s_axil_bresp,
    output logic              s_axil_bvalid,
    input  logic              s_axil_bready,

    input  logic [ADDR_W-1:0] s_axil_araddr,
    input  logic              s_axil_arvalid,
    output logic              s_axil_arready,
    output logic [31:0]       s_axil_rdata,
    output logic [1:0]        s_axil_rresp,
    output logic              s_axil_rvalid,
    input  logic              s_axil_rready
);
    localparam logic [31:0] ID_VALUE = 32'h4352_3332;   // "CR32"
    localparam logic [31:0] POLY     = 32'hEDB8_8320;   // reflected 0x04C11DB7
    localparam logic [31:0] CRC_INIT = 32'hFFFF_FFFF;

    localparam logic [2:0] REG_ID    = 3'd0;
    localparam logic [2:0] REG_CTRL  = 3'd1;
    localparam logic [2:0] REG_DATA  = 3'd2;
    localparam logic [2:0] REG_CRC   = 3'd3;
    localparam logic [2:0] REG_COUNT = 3'd4;

    // ------------------------------------------------------------------
    // CRC datapath
    // ------------------------------------------------------------------
    function automatic logic [31:0] crc32_byte(input logic [31:0] crc,
                                               input logic [7:0]  data);
        logic [31:0] c;
        c = crc ^ {24'h0, data};
        for (int i = 0; i < 8; i = i + 1) begin
            c = c[0] ? ((c >> 1) ^ POLY) : (c >> 1);
        end
        crc32_byte = c;
    endfunction

    function automatic logic [31:0] crc32_word(input logic [31:0] crc,
                                               input logic [31:0] data,
                                               input logic [3:0]  strb);
        logic [31:0] c;
        c = crc;
        for (int lane = 0; lane < 4; lane = lane + 1) begin
            if (strb[lane]) begin
                c = crc32_byte(c, data[8*lane +: 8]);
            end
        end
        crc32_word = c;
    endfunction

    function automatic logic [2:0] popcount4(input logic [3:0] v);
        popcount4 = 3'(v[0]) + 3'(v[1]) + 3'(v[2]) + 3'(v[3]);
    endfunction

    logic [31:0] crc_q;
    logic [31:0] count_q;

    // ------------------------------------------------------------------
    // AXI4-Lite write channel: accept AW and W independently, act when both
    // are held, then answer on B. One write in flight at a time.
    // ------------------------------------------------------------------
    logic              aw_full, w_full;
    logic [ADDR_W-1:0] aw_addr;
    logic [31:0]       w_data;
    logic [3:0]        w_strb;

    assign s_axil_awready = ~aw_full;
    assign s_axil_wready  = ~w_full;
    assign s_axil_bresp   = 2'b00;

    wire do_write = aw_full && w_full && !s_axil_bvalid;
    wire [2:0] w_reg = aw_addr[4:2];
    wire       w_in_range = (aw_addr[ADDR_W-1:5] == '0);

    always_ff @(posedge aclk) begin
        if (!aresetn) begin
            aw_full       <= 1'b0;
            w_full        <= 1'b0;
            s_axil_bvalid <= 1'b0;
            crc_q         <= CRC_INIT;
            count_q       <= '0;
        end else begin
            if (s_axil_awvalid && s_axil_awready) begin
                aw_full <= 1'b1;
                aw_addr <= s_axil_awaddr;
            end
            if (s_axil_wvalid && s_axil_wready) begin
                w_full <= 1'b1;
                w_data <= s_axil_wdata;
                w_strb <= s_axil_wstrb;
            end

            if (do_write) begin
                aw_full       <= 1'b0;
                w_full        <= 1'b0;
                s_axil_bvalid <= 1'b1;

                if (w_in_range && w_reg == REG_CTRL && w_strb[0] && w_data[0]) begin
                    crc_q   <= CRC_INIT;
                    count_q <= '0;
                end else if (w_in_range && w_reg == REG_DATA) begin
                    crc_q   <= crc32_word(crc_q, w_data, w_strb);
                    count_q <= count_q + 32'(popcount4(w_strb));
                end
            end else if (s_axil_bvalid && s_axil_bready) begin
                s_axil_bvalid <= 1'b0;
            end
        end
    end

    // ------------------------------------------------------------------
    // AXI4-Lite read channel
    // ------------------------------------------------------------------
    assign s_axil_arready = ~s_axil_rvalid;
    assign s_axil_rresp   = 2'b00;

    always_ff @(posedge aclk) begin
        if (!aresetn) begin
            s_axil_rvalid <= 1'b0;
            s_axil_rdata  <= '0;
        end else if (s_axil_arvalid && s_axil_arready) begin
            s_axil_rvalid <= 1'b1;
            s_axil_rdata  <= '0;
            if (s_axil_araddr[ADDR_W-1:5] == '0) begin
                unique case (s_axil_araddr[4:2])
                    REG_ID:    s_axil_rdata <= ID_VALUE;
                    REG_CRC:   s_axil_rdata <= ~crc_q;
                    REG_COUNT: s_axil_rdata <= count_q;
                    default:   s_axil_rdata <= '0;
                endcase
            end
        end else if (s_axil_rvalid && s_axil_rready) begin
            s_axil_rvalid <= 1'b0;
        end
    end

endmodule : axil_crc32
