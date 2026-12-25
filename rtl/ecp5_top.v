// Board top for ECP5 targets (rv-7): SoC + UART TX console + LEDs.
// ULX3S assumptions: 25 MHz clock input, active-low reset button.
// Pin assignment (LPF) is intentionally NOT in RTL — see fpga/README.md;
// until the board is in hand this top is built without an LPF (nextpnr
// auto-places IO) as a build proof. Define RV32_CORE to instantiate the
// custom-core SoC instead of PicoRV32.
`default_nettype none
module ecp5_top #(
    parameter BAUD = 115200
) (
    input  wire       clk,      // 25 MHz
    input  wire       resetn,   // active-low button
    output wire       uart_tx,
    output wire [7:0] led,      // last char written to the IO port
    output wire       done      // firmware wrote the finish value
);
    wire       dbg_valid;
    wire [7:0] dbg_char;
    wire       soc_done;

`ifdef RV32_CORE
    rv32_soc soc (
        .clk(clk), .resetn(resetn), .trap(), .led(led),
        .done(soc_done), .dbg_valid(dbg_valid), .dbg_char(dbg_char)
    );
`else
    picorv32_soc soc (
        .clk(clk), .resetn(resetn), .trap(), .led(led),
        .done(soc_done), .dbg_valid(dbg_valid), .dbg_char(dbg_char)
    );
`endif

    uart_tx #(.CLK_FREQ(25000000), .BAUD(BAUD), .FIFO_DEPTH(4096)) u_serial (
        .clk(clk),
        .resetn(resetn),
        .data_in(dbg_char),
        .data_valid(dbg_valid),
        .tx(uart_tx),
        .fifo_full()
    );

    assign done = soc_done;
endmodule
`default_nettype wire
