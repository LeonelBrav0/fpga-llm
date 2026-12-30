//
// tb_axil_crc32 -- self-checking testbench for axil_crc32.
//
// Run: `make sim` (or `make docker-sim`). Prints "TB PASS" or "TB FAIL".
//
// Checks the CRC-32 check value, word/byte/mixed-strobe writes, INIT, the
// ID/COUNT registers, AW-before-W and W-before-AW ordering, and B/R
// back-pressure, against a software model of the same CRC.
//

module tb_axil_crc32;
    localparam int ADDR_W = 12;

    localparam logic [11:0] A_ID = 12'h000, A_CTRL = 12'h004, A_DATA = 12'h008,
                            A_CRC = 12'h00C, A_COUNT = 12'h010;

    logic aclk = 1'b0;
    logic aresetn = 1'b0;
    always #5 aclk = ~aclk;

    logic [ADDR_W-1:0] awaddr;  logic awvalid, awready;
    logic [31:0]       wdata;   logic [3:0] wstrb; logic wvalid, wready;
    logic [1:0]        bresp;   logic bvalid, bready;
    logic [ADDR_W-1:0] araddr;  logic arvalid, arready;
    logic [31:0]       rdata;   logic [1:0] rresp; logic rvalid, rready;

    axil_crc32 #(.ADDR_W(ADDR_W)) dut (
        .aclk, .aresetn,
        .s_axil_awaddr(awaddr), .s_axil_awvalid(awvalid), .s_axil_awready(awready),
        .s_axil_wdata(wdata), .s_axil_wstrb(wstrb), .s_axil_wvalid(wvalid),
        .s_axil_wready(wready),
        .s_axil_bresp(bresp), .s_axil_bvalid(bvalid), .s_axil_bready(bready),
        .s_axil_araddr(araddr), .s_axil_arvalid(arvalid), .s_axil_arready(arready),
        .s_axil_rdata(rdata), .s_axil_rresp(rresp), .s_axil_rvalid(rvalid),
        .s_axil_rready(rready)
    );

    int errors = 0;

    // ---------------- reference model ----------------
    function automatic logic [31:0] ref_byte(input logic [31:0] c, input logic [7:0] d);
        c ^= {24'h0, d};
        for (int i = 0; i < 8; i++) c = c[0] ? ((c >> 1) ^ 32'hEDB88320) : (c >> 1);
        return c;
    endfunction

    logic [31:0] model_crc;
    int unsigned model_cnt;

    // ---------------- AXI4-Lite master ----------------
    // order: 0 = AW and W together, 1 = AW first, 2 = W first
    task automatic axi_write(input logic [11:0] addr, input logic [31:0] data,
                             input logic [3:0] strb, input int order = 0,
                             input int bdelay = 0);
        fork
            begin
                if (order == 2) repeat (3) @(posedge aclk);
                awaddr <= addr; awvalid <= 1'b1;
                do @(posedge aclk); while (!awready);
                awvalid <= 1'b0;
            end
            begin
                if (order == 1) repeat (3) @(posedge aclk);
                wdata <= data; wstrb <= strb; wvalid <= 1'b1;
                do @(posedge aclk); while (!wready);
                wvalid <= 1'b0;
            end
        join
        repeat (bdelay) @(posedge aclk);
        bready <= 1'b1;
        do @(posedge aclk); while (!bvalid);
        if (bresp != 2'b00) begin
            $display("ERROR: BRESP %0d on write to 0x%03h", bresp, addr);
            errors++;
        end
        bready <= 1'b0;
    endtask

    task automatic axi_read(input logic [11:0] addr, output logic [31:0] data,
                            input int rdelay = 0);
        araddr <= addr; arvalid <= 1'b1;
        do @(posedge aclk); while (!arready);
        arvalid <= 1'b0;
        repeat (rdelay) @(posedge aclk);
        rready <= 1'b1;
        do @(posedge aclk); while (!rvalid);
        data = rdata;
        rready <= 1'b0;
    endtask

    task automatic check_reg(input logic [11:0] addr, input logic [31:0] exp_val,
                             input string what);
        logic [31:0] got;
        axi_read(addr, got, 2);
        if (got !== exp_val) begin
            $display("ERROR: %s: read 0x%08h, expected 0x%08h", what, got, exp_val);
            errors++;
        end else begin
            $display("ok    %s = 0x%08h", what, got);
        end
    endtask

    task automatic crc_init();
        axi_write(A_CTRL, 32'h1, 4'hF);
        model_crc = 32'hFFFF_FFFF;
        model_cnt = 0;
    endtask

    task automatic crc_feed(input logic [31:0] data, input logic [3:0] strb,
                            input int order = 0, input int bdelay = 0);
        axi_write(A_DATA, data, strb, order, bdelay);
        for (int lane = 0; lane < 4; lane++) begin
            if (strb[lane]) begin
                model_crc = ref_byte(model_crc, data[8*lane +: 8]);
                model_cnt++;
            end
        end
    endtask

    task automatic check_crc(input string what);
        check_reg(A_CRC,   ~model_crc, {what, " CRC"});
        check_reg(A_COUNT, model_cnt,  {what, " COUNT"});
    endtask

    // Feed a byte string in 32-bit words, tail with partial strobes.
    task automatic crc_feed_string(input string s);
        int n = s.len();
        for (int i = 0; i < n; i += 4) begin
            logic [31:0] w = '0;
            logic [3:0]  st = '0;
            for (int k = 0; k < 4 && i + k < n; k++) begin
                w[8*k +: 8] = s[i + k];
                st[k] = 1'b1;
            end
            crc_feed(w, st, i % 3, i % 2);
        end
    endtask

    initial begin
        awvalid = 0; wvalid = 0; bready = 0; arvalid = 0; rready = 0;
        awaddr = '0; wdata = '0; wstrb = '0; araddr = '0;
        repeat (5) @(posedge aclk);
        aresetn <= 1'b1;
        repeat (2) @(posedge aclk);

        check_reg(A_ID, 32'h4352_3332, "ID");
        check_reg(A_CRC, 32'h0000_0000, "CRC after reset (empty)");
        check_reg(12'h020, 32'h0, "unmapped offset");

        // Standard check value.
        crc_init();
        crc_feed_string("123456789");
        check_crc("\"123456789\"");
        if (~model_crc !== 32'hCBF4_3926) begin
            $display("ERROR: model disagrees with CRC-32 check value");
            errors++;
        end

        // INIT clears state.
        crc_init();
        check_crc("after INIT");

        // Byte writes in each lane (as Xil_Out8 to DATA+k would do).
        crc_init();
        for (int k = 0; k < 16; k++) begin
            logic [31:0] w = '0;
            w[8*(k % 4) +: 8] = 8'(8'hA5 ^ k);
            crc_feed(w, 4'b1 << (k % 4), k % 3, 0);
        end
        check_crc("byte writes");

        // Non-contiguous strobes, back-pressure, writes to RO registers.
        crc_init();
        crc_feed(32'hDEAD_BEEF, 4'b1010, 1, 3);
        crc_feed(32'h0123_4567, 4'b0101, 2, 1);
        axi_write(A_CRC, 32'hFFFF_FFFF, 4'hF);
        axi_write(A_ID,  32'hFFFF_FFFF, 4'hF);
        crc_feed(32'h89AB_CDEF, 4'b1111, 0, 0);
        check_crc("mixed strobes");

        // Longer random stream.
        crc_init();
        for (int k = 0; k < 200; k++) begin
            crc_feed($urandom, 4'hF, k % 3, k % 4);
        end
        check_crc("random 800 bytes");

        if (errors == 0) $display("TB PASS");
        else             $display("TB FAIL (%0d errors)", errors);
        $finish;
    end

    initial begin
        #1ms;
        $display("TB FAIL (timeout)");
        $finish;
    end
endmodule : tb_axil_crc32
