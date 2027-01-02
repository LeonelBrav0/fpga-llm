//
// xbus_axil_bridge -- NEORV32 XBUS (Wishbone-style) slave to AXI4-Lite master.
//
// Lets the NEORV32 reach the AXI4-Lite peripherals in hdl/ (e.g. axil_crc32)
// the same way the Zynq PS reaches them through M_AXI_GP0.
//
// XBUS side (see the NEORV32 data sheet, "Processor-External Bus Interface"):
// `stb` is a single-cycle request strobe; address, write data, byte enables
// and direction are sampled in that cycle. `cyc` stays high until the access
// is answered. The answer is a single-cycle `ack` (or `err`), with the read
// data valid in the same cycle. One access is in flight at a time.
//
// AXI side: one transaction per XBUS access. AW and W are presented together
// and may be accepted in either order; the access completes on B (write) or R
// (read). SLVERR/DECERR are answered as XBUS `err`. The transaction always
// runs to completion, even if the NEORV32 times the access out in between
// (the late `ack` is then ignored by the NEORV32's response gating).
//
module xbus_axil_bridge #(
    parameter int unsigned ADDR_W = 12
) (
    input  logic              clk,
    input  logic              rstn,

    // XBUS slave
    input  logic [31:0]       xbus_adr,
    input  logic [31:0]       xbus_dat_w,
    input  logic [3:0]        xbus_sel,
    input  logic              xbus_we,
    input  logic              xbus_stb,
    output logic [31:0]       xbus_dat_r,
    output logic              xbus_ack,
    output logic              xbus_err,

    // AXI4-Lite master
    output logic [ADDR_W-1:0] m_axil_awaddr,
    output logic              m_axil_awvalid,
    input  logic              m_axil_awready,
    output logic [31:0]       m_axil_wdata,
    output logic [3:0]        m_axil_wstrb,
    output logic              m_axil_wvalid,
    input  logic              m_axil_wready,
    input  logic [1:0]        m_axil_bresp,
    input  logic              m_axil_bvalid,
    output logic              m_axil_bready,

    output logic [ADDR_W-1:0] m_axil_araddr,
    output logic              m_axil_arvalid,
    input  logic              m_axil_arready,
    input  logic [31:0]       m_axil_rdata,
    input  logic [1:0]        m_axil_rresp,
    input  logic              m_axil_rvalid,
    output logic              m_axil_rready
);
    typedef enum logic [1:0] {S_IDLE, S_WRITE, S_READ} state_t;
    state_t state;

    logic [ADDR_W-1:0] addr_q;

    assign m_axil_awaddr = addr_q;
    assign m_axil_araddr = addr_q;
    assign m_axil_bready = (state == S_WRITE);
    assign m_axil_rready = (state == S_READ);

    always_ff @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            state          <= S_IDLE;
            addr_q         <= '0;
            m_axil_awvalid <= 1'b0;
            m_axil_wvalid  <= 1'b0;
            m_axil_wdata   <= '0;
            m_axil_wstrb   <= '0;
            m_axil_arvalid <= 1'b0;
            xbus_ack       <= 1'b0;
            xbus_err       <= 1'b0;
            xbus_dat_r     <= '0;
        end else begin
            xbus_ack   <= 1'b0;
            xbus_err   <= 1'b0;
            xbus_dat_r <= '0;

            unique case (state)
                S_IDLE: begin
                    if (xbus_stb) begin
                        addr_q <= xbus_adr[ADDR_W-1:0];
                        if (xbus_we) begin
                            m_axil_awvalid <= 1'b1;
                            m_axil_wvalid  <= 1'b1;
                            m_axil_wdata   <= xbus_dat_w;
                            m_axil_wstrb   <= xbus_sel;
                            state          <= S_WRITE;
                        end else begin
                            m_axil_arvalid <= 1'b1;
                            state          <= S_READ;
                        end
                    end
                end

                S_WRITE: begin
                    if (m_axil_awready) m_axil_awvalid <= 1'b0;
                    if (m_axil_wready)  m_axil_wvalid  <= 1'b0;
                    if (m_axil_bvalid) begin
                        xbus_ack <= ~m_axil_bresp[1];
                        xbus_err <=  m_axil_bresp[1];
                        state    <= S_IDLE;
                    end
                end

                S_READ: begin
                    if (m_axil_arready) m_axil_arvalid <= 1'b0;
                    if (m_axil_rvalid) begin
                        xbus_ack   <= ~m_axil_rresp[1];
                        xbus_err   <=  m_axil_rresp[1];
                        xbus_dat_r <= m_axil_rdata;
                        state      <= S_IDLE;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule : xbus_axil_bridge
