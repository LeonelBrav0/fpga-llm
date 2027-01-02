//
// tb_tangnano20k -- system simulation of the Tang Nano 20K design.
//
// Runs board_dependent_top with the real NEORV32 (converted to Verilog by
// GHDL) and the shell baked into IMEM, and plays the serial terminal:
// a UART receiver prints everything the FPGA sends, and a UART transmitter
// types one command each time the shell prompt appears. After the last
// command the testbench prints "TB DONE" and stops; the Makefile then greps
// the transcript for the expected answers.
//
// Used by `make DEVICE=tangnano20k sim` (Verilator, --timing).
//
`timescale 1ns / 1ps

module tb_tangnano20k;
    localparam real CLK_PERIOD_NS = 1.0e9 / 27.0e6;   // 27 MHz
    localparam int  BAUD          = 115200;
    localparam real BIT_NS        = 1.0e9 / BAUD;
    localparam int  N_CMDS        = 6;

    // Commands typed at successive prompts.
    string cmds [N_CMDS] = '{
        "info",
        "crc 123456789",
        "crc The quick brown fox jumps over the lazy dog",
        "memtest 2",
        "crcbench 2",
        "led 0x15"
    };

    logic       clk = 1'b0;
    logic       uart_rx = 1'b1;     // into the FPGA
    wire        uart_tx;            // out of the FPGA
    logic [1:0] key = 2'b00;
    wire  [5:0] led_n;

    always #(CLK_PERIOD_NS / 2.0) clk = ~clk;

    board_dependent_top dut (
        .clk_27m (clk),
        .uart_rx (uart_rx),
        .uart_tx (uart_tx),
        .key     (key),
        .led_n   (led_n)
    );

    // ------------------------------------------------------------------
    // UART receiver: FPGA -> terminal
    // ------------------------------------------------------------------
    string tail = "";       // last characters received, for prompt detection
    int    prompts = 0;

    initial begin
        logic [7:0] ch;
        forever begin
            @(negedge uart_tx);
            #(BIT_NS * 1.5);
            for (int i = 0; i < 8; i++) begin
                ch[i] = uart_tx;
                #(BIT_NS);
            end
            $write("%c", ch);
            $fflush();
            tail = {tail, string'(ch)};
            if (tail.len() > 16) tail = tail.substr(tail.len() - 16, tail.len() - 1);
            if (tail.len() >= 7 && tail.substr(tail.len() - 7, tail.len() - 1) == "tn20k> ") begin
                prompts++;
            end
        end
    end

    // ------------------------------------------------------------------
    // UART transmitter: terminal -> FPGA
    // ------------------------------------------------------------------
    task automatic send_byte(input logic [7:0] b);
        uart_rx = 1'b0;
        #(BIT_NS);
        for (int i = 0; i < 8; i++) begin
            uart_rx = b[i];
            #(BIT_NS);
        end
        uart_rx = 1'b1;
        #(BIT_NS);
    endtask

    task automatic send_line(input string s);
        for (int i = 0; i < s.len(); i++) begin
            send_byte(s[i]);
        end
        send_byte(8'h0D);
    endtask

    initial begin
        for (int c = 0; c < N_CMDS; c++) begin
            wait (prompts == c + 1);
            #(BIT_NS * 20);
            send_line(cmds[c]);
        end
        wait (prompts == N_CMDS + 1);
        $display("\nTB led_n[5:1] = %b", led_n[5:1]);   // LED0 is the heartbeat
        $display("TB DONE");
        $finish;
    end

    // Watchdog: 3 s of simulated time is far more than the script needs.
    initial begin
        #(3.0e9);
        $display("\nTB TIMEOUT (prompts seen: %0d)", prompts);
        $finish;
    end

endmodule : tb_tangnano20k
