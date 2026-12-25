// Icarus TB for ecp5_top: decodes the UART TX waveform (8N1 @115200 on a
// 25 MHz clock, DIV=217 -> 8680 ns/bit) and prints what the firmware says.
// Run from sim/firmware/ so picorv32_soc's $readmemh finds firmware.hex.
`timescale 1ns/1ps
module tb_ecp5_uart;
    reg clk = 0, resetn = 0;
    wire uart_tx, done;
    wire [7:0] led;
    // BAUD overridden 20x for sim speed (DIV=10 -> 400 ns/bit); RTL default
    // is 115200 (DIV=217). Bit timing below must match the override.
    ecp5_top #(.BAUD(2304000)) dut(.clk(clk), .resetn(resetn), .uart_tx(uart_tx), .led(led), .done(done));
    always #20 clk = !clk;

    localparam BIT_NS = 400;
    reg [7:0] rx_byte;
    integer i;
    initial begin : uart_decode
        forever begin
            @(negedge uart_tx);
            #(BIT_NS * 3 / 2);
            for (i = 0; i < 8; i = i + 1) begin
                rx_byte[i] = uart_tx;
                #BIT_NS;
            end
            if (uart_tx !== 1'b1) $display("\n[UART FRAMING ERROR stop=%b]", uart_tx);
            $write("%c", rx_byte);
            if (rx_byte == 8'h0a) $fflush(1);
        end
    end

    initial begin : watchdog
        #400000000; // 400 ms sim watchdog (10M cycles @25 MHz)
        $display("\n[watchdog timeout]");
        $finish;
    end

    initial begin
        repeat (10) @(posedge clk);
        resetn = 1;
        wait (done === 1'b1);
        repeat (4) @(posedge clk);
        $display("\n[done seen, draining]");
        // let the FIFO drain fully, then confirm tx idle-high
        wait (dut.u_serial.count == 0);
        wait (uart_tx === 1'b1);
        repeat (3) #(BIT_NS);
        $display("[uart idle - PASS]");
        $finish;
    end
endmodule
