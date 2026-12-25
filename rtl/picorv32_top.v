// Block-level top for the PicoRV32 demo core (rv-4 ASIC, later rv-3 FPGA).
//
// Thin parameterization wrapper around upstream picorv32: same ISA config
// as the rv-2 Verilator testbench (RV32IMC, hardware mul/div, IRQ, counters)
// so sim/FPGA/ASIC numbers stay comparable, minus ENABLE_TRACE (sim-only).
// The native memory interface is exposed verbatim — memory system (BRAM
// wrapper for FPGA, SRAM macro for a future tapeout) lives outside the core.
`default_nettype none
module picorv32_top (
    input  wire        clk,
    input  wire        resetn,
    output wire        trap,
    input  wire [31:0] irq,
    output wire [31:0] eoi,
    // native memory interface (picorv32)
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
    picorv32 #(
        .COMPRESSED_ISA(1),
        .ENABLE_MUL(1),
        .ENABLE_DIV(1),
        .ENABLE_IRQ(1),
        .ENABLE_COUNTERS(1),
        .ENABLE_COUNTERS64(1)
    ) core (
        .clk       (clk),
        .resetn    (resetn),
        .trap      (trap),
        .irq       (irq),
        .eoi       (eoi),
        .mem_valid (mem_valid),
        .mem_instr (mem_instr),
        .mem_la_read (mem_la_read),
        .mem_la_write (mem_la_write),
        .mem_la_addr (mem_la_addr),
        .mem_la_wdata (mem_la_wdata),
        .mem_la_wstrb (mem_la_wstrb),
        .mem_ready (mem_ready),
        .mem_addr  (mem_addr),
        .mem_wdata (mem_wdata),
        .mem_wstrb (mem_wstrb),
        .mem_rdata (mem_rdata),
        // PCPI coprocessor interface tied off (internal mul/div used)
        .pcpi_valid (),
        .pcpi_insn  (),
        .pcpi_rs1   (),
        .pcpi_rs2   (),
        .pcpi_wr    (1'b0),
        .pcpi_rd    (32'b0),
        .pcpi_wait  (1'b0),
        .pcpi_ready (1'b0),
        // trace outputs tied off (ENABLE_TRACE=0)
        .trace_valid (),
        .trace_data  ()
    );
endmodule
`default_nettype wire
