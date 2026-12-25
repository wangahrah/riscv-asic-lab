// Port-identical wrapper for rv32_core, mirroring picorv32_top's interface
// so rv32_soc.v is a drop-in comparison vehicle (look-ahead/PCPI/trace are
// tied off; this core has no IRQ or coprocessor interface in v1).
`default_nettype none
module rv32_top (
    input  wire        clk,
    input  wire        resetn,
    output wire        trap,
    input  wire [31:0] irq,
    output wire [31:0] eoi,
    output wire        mem_valid,
    output wire        mem_instr,
    output wire        mem_la_read,
    output wire        mem_la_write,
    output wire [31:0] mem_la_addr,
    output wire [31:0] mem_la_wdata,
    output wire [3:0]  mem_la_wstrb,
    input  wire        mem_ready,
    output wire [31:0] mem_addr,
    output wire [31:0] mem_wdata,
    output wire [3:0]  mem_wstrb,
    input  wire [31:0] mem_rdata
);
    rv32_core core (
        .clk       (clk),
        .resetn    (resetn),
        .trap      (trap),
        .mem_valid (mem_valid),
        .mem_instr (mem_instr),
        .mem_ready (mem_ready),
        .mem_addr  (mem_addr),
        .mem_wdata (mem_wdata),
        .mem_wstrb (mem_wstrb),
        .mem_rdata (mem_rdata)
    );
    assign eoi          = 32'b0;
    assign mem_la_read  = 1'b0;
    assign mem_la_write = 1'b0;
    assign mem_la_addr  = 32'b0;
    assign mem_la_wdata = 32'b0;
    assign mem_la_wstrb = 4'b0;
endmodule
`default_nettype wire
