// Minimal SoC around picorv32_top for FPGA bring-up (rv-3) and later
// custom-core comparisons. Same memory map conventions as the rv-2
// sim testbench so the same firmware runs everywhere:
//
//   0x0000_0000  RAM (MEM_WORDS x 32-bit, firmware image loaded at reset)
//   0x1000_0000  IO write: capture byte -> char register (LEDs + dbg_char)
//   0x2000_0000  IO write: FINISH_VAL -> sets done (sticky)
//
// Memory is a synchronous-read BRAM behind a 3-phase request FSM
// (capture, read, respond with mem_ready). Writes read-modify-write the
// old word to support byte strobes on the same single port.
`default_nettype none
module picorv32_soc #(
    parameter MEM_WORDS = 32768,
    parameter [31:0] FINISH_VAL = 32'd123456789
) (
    input  wire       clk,
    input  wire       resetn,
    output wire       trap,
    output wire [7:0] led,
    output wire       done,
    output wire       dbg_valid,
    output wire [7:0] dbg_char
);
    localparam AW = $clog2(MEM_WORDS);

    // --- core -------------------------------------------------------------
    wire        mem_valid, mem_instr, mem_la_read, mem_la_write;
    wire [31:0] mem_la_addr, mem_la_wdata;
    wire [3:0]  mem_la_wstrb;
    wire [31:0] mem_addr, mem_wdata;
    wire [3:0]  mem_wstrb;
    reg         mem_ready_r;
    wire [31:0] resp_rdata;
    wire [31:0] unused_eoi;

    // periodic external IRQs, same taps as the upstream testbench
    // (firmware's reset_vec starts with waitirq — no IRQ, no boot)
    reg [15:0] count_cycle;
    always @(posedge clk)
        count_cycle <= resetn ? count_cycle + 1 : 16'b0;
    wire [31:0] core_irq = {26'b0, &count_cycle[15:0], &count_cycle[12:0], 4'b0};

    picorv32_top core (
        .clk        (clk),
        .resetn     (resetn),
        .trap       (trap),
        .irq        (core_irq),
        .eoi        (unused_eoi),
        .mem_valid  (mem_valid),
        .mem_instr  (mem_instr),
        .mem_la_read  (mem_la_read),
        .mem_la_write (mem_la_write),
        .mem_la_addr  (mem_la_addr),
        .mem_la_wdata (mem_la_wdata),
        .mem_la_wstrb (mem_la_wstrb),
        .mem_ready  (mem_ready_r),
        .mem_addr   (mem_addr),
        .mem_wdata  (mem_wdata),
        .mem_wstrb  (mem_wstrb),
        .mem_rdata  (resp_rdata)
    );

    // --- RAM --------------------------------------------------------------
    reg [31:0] ram [0:MEM_WORDS-1];
    reg [31:0] ram_q;
`ifdef VERILATOR
    reg [1023:0] firmware_file;
    initial begin
        if (!$value$plusargs("firmware=%s", firmware_file))
            firmware_file = "firmware.hex";
        $readmemh(firmware_file, ram);
    end
`else
    initial $readmemh("firmware.hex", ram);
`endif

    // --- request FSM --------------------------------------------------------
    // IDLE(0) -> READ(1): BRAM address presented, ram_q updates at end of
    // cycle -> RESPOND(2): mem_ready=1, rdata = ram_q (settled) presented
    // combinationally; RAM writes land at the end of this cycle.
    reg        busy;
    reg [1:0]  phase;
    reg [31:0] req_addr, req_wdata;
    reg [3:0]  req_wstrb;
    reg [7:0]  char_r;
    reg        done_r;
    reg        dbg_valid_r;

    wire [31:0] eff_addr  = busy ? req_addr  : mem_addr;
    wire [31:0] eff_wdata = busy ? req_wdata : mem_wdata;
    wire [3:0]  eff_wstrb = busy ? req_wstrb : mem_wstrb;

    wire is_ram      = (eff_addr >> (AW + 2)) == 0;
    wire is_io_char  = (eff_addr == 32'h1000_0000);
    wire is_io_done  = (eff_addr == 32'h2000_0000);
    wire is_write    = (eff_wstrb != 4'b0000);

    wire [AW-1:0] ram_addr = eff_addr[AW+1:2];
    wire ram_we = busy && (phase == 2) && is_ram && is_write;
    wire [31:0] ram_din = {
        req_wstrb[3] ? req_wdata[31:24] : ram_q[31:24],
        req_wstrb[2] ? req_wdata[23:16] : ram_q[23:16],
        req_wstrb[1] ? req_wdata[15:8]  : ram_q[15:8],
        req_wstrb[0] ? req_wdata[7:0]   : ram_q[7:0]
    };

    always @(posedge clk) begin
        if (ram_we)
            ram[ram_addr] <= ram_din;
        ram_q <= ram[ram_addr];
    end

    assign resp_rdata = is_ram      ? ram_q :
                        is_io_char  ? {24'b0, char_r} :
                        is_io_done  ? {31'b0, done_r} : 32'b0;

    always @(posedge clk) begin
        if (!resetn) begin
            busy        <= 1'b0;
            phase       <= 2'd0;
            mem_ready_r <= 1'b0;
            req_addr    <= 32'b0;
            req_wdata   <= 32'b0;
            req_wstrb   <= 4'b0;
            char_r      <= 8'b0;
            done_r      <= 1'b0;
            dbg_valid_r <= 1'b0;
        end else begin
            dbg_valid_r <= 1'b0;
            if (!busy) begin
                if (mem_valid) begin
                    busy      <= 1'b1;
                    phase     <= 2'd1;
                    req_addr  <= mem_addr;
                    req_wdata <= mem_wdata;
                    req_wstrb <= mem_wstrb;
                end
            end else if (phase == 1) begin
                // ram_q updates at this edge; IO side effects land here
                phase       <= 2'd2;
                mem_ready_r <= 1'b1;
                if (is_io_char && is_write) begin
                    char_r      <= eff_wdata[7:0];
                    dbg_valid_r <= 1'b1;
                end
                if (is_io_done && is_write && eff_wdata == FINISH_VAL)
                    done_r <= 1'b1;
            end else begin
                busy        <= 1'b0;
                phase       <= 2'd0;
                mem_ready_r <= 1'b0;
            end
        end
    end

    assign led       = char_r;
    assign done      = done_r;
    assign dbg_valid = dbg_valid_r;
    assign dbg_char  = char_r;
endmodule
`default_nettype wire
