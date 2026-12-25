// rv32_core: a small in-order RV32IM core (custom core v1, rv-6).
//
// Design notes (deliberately simple, no compressed instructions, no IRQs,
// no CSRs — illegal/unimplemented encodings trap):
//   * Independent fetch unit keeps a 1-entry instruction buffer tagged
//     with its PC. It prefetches sequentially whenever the buffer is
//     empty and the memory port is free, so fetch latency overlaps
//     execute/divide cycles. Branch redirects retarget the fetch unit;
//     stale buffer entries are rejected by PC tag, never consumed.
//   * Main FSM consumes the buffer, executes ALU/branch/jump in one
//     cycle, loads/stores via a single memory transaction, and does
//     mul/div with 32-cycle radix-2 iterative units. (v1 used a
//     single-cycle combinational multiplier: faster in sim cycles, but
//     it missed 25 ns setup in sky130 SS corners by 11.5 ns and capped
//     ECP5 Fmax at 37 MHz — see docs/custom-core.md.)
//   * Memory protocol matches picorv32's native interface
//     (valid/ready, word-granular rdata, byte strobes on writes) so this
//     core drops into picorv32_soc-style wrappers unchanged.
//   * Misaligned loads/stores and ecall/ebreak/illegal raise sticky trap.
`default_nettype none
module rv32_core (
    input  wire        clk,
    input  wire        resetn,
    output reg         trap,
    output wire        mem_valid,
    output wire        mem_instr,
    input  wire        mem_ready,
    output wire [31:0] mem_addr,
    output wire [31:0] mem_wdata,
    output wire [3:0]  mem_wstrb,
    input  wire [31:0] mem_rdata
);
    // ---------------- register file ----------------
    reg [31:0] regs [0:31];

    // resetn is registered into the clock domain: the raw input pin
    // through reset decode was the worst STA path in sky130 SS corners
    reg resetn_q;
    always @(posedge clk) resetn_q <= resetn;

    // ---------------- fetch unit ----------------
    reg [31:0] fetch_addr;
    reg [31:0] fetch_issue_addr;
    reg        fetch_active;
    reg [31:0] insn_buf;
    reg [31:0] buf_pc;
    reg        buf_valid;

    // ---------------- main FSM ----------------
    localparam S_FETCH = 3'd0, S_EXEC = 3'd1, S_MEM = 3'd2, S_DIV = 3'd3, S_TRAP = 3'd4, S_MUL = 3'd5, S_RD = 3'd6, S_WB = 3'd7;
    reg [2:0]  state;
    reg [31:0] pc;
    reg [31:0] insn_reg;

    reg        mem_req;
    reg [31:0] mem_req_addr;
    reg [31:0] mem_req_wdata;
    reg [3:0]  mem_req_wstrb;
    reg        mem_req_is_load;
    reg [4:0]  mem_req_rd;
    reg [2:0]  mem_req_funct3;

    wire [31:0] load_shifted = mem_rdata >> (mem_req_addr[1:0] * 8);

    wire main_mem_valid = mem_req && !fetch_active;
    wire xfer_fetch = fetch_active && mem_ready;
    wire xfer_main  = main_mem_valid && mem_ready;

    assign mem_valid = fetch_active || main_mem_valid;
    assign mem_instr = !main_mem_valid;
    assign mem_addr  = main_mem_valid ? mem_req_addr : fetch_issue_addr;
    assign mem_wdata = mem_req_wdata;
    assign mem_wstrb = main_mem_valid ? mem_req_wstrb : 4'b0000;

    // ---------------- decode (combinational from insn_reg) ----------------
    // Captured into the plain-named regs below during S_RD; EXEC logic
    // only ever sees the registered versions (insn_reg is never on the
    // EXEC critical path).
    wire [6:0]  opcode_c = insn_reg[6:0];
    wire [4:0]  rd_c     = insn_reg[11:7];
    wire [2:0]  funct3_c = insn_reg[14:12];
    wire [4:0]  rs1_c    = insn_reg[19:15];
    wire [4:0]  rs2_c    = insn_reg[24:20];
    wire [6:0]  funct7_c = insn_reg[31:25];
    reg  [6:0]  opcode;
    reg  [4:0]  rd;
    reg  [2:0]  funct3;
    reg  [6:0]  funct7;
    reg  [31:0] imm_i, imm_s, imm_b, imm_u, imm_j;

    // Operand values are REGISTERED in S_RD (like picorv32's ld_rs1/ld_rs2
    // states): regfile-read mux alone on its own cycle keeps the
    // EXEC cycle (ALU + writeback mux) short enough for sky130 SS closure.
    reg [31:0] rs1_val;
    reg [31:0] rs2_val;

    wire [31:0] imm_i_c = {{20{insn_reg[31]}}, insn_reg[31:20]};
    wire [31:0] imm_s_c = {{20{insn_reg[31]}}, insn_reg[31:25], insn_reg[11:7]};
    wire [31:0] imm_b_c = {{19{insn_reg[31]}}, insn_reg[31], insn_reg[7], insn_reg[30:25], insn_reg[11:8], 1'b0};
    wire [31:0] imm_u_c = {insn_reg[31:12], 12'b0};
    wire [31:0] imm_j_c = {{11{insn_reg[31]}}, insn_reg[31], insn_reg[19:12], insn_reg[20], insn_reg[30:21], 1'b0};

    wire is_load  = (opcode == 7'b0000011);
    wire is_store = (opcode == 7'b0100011);
    wire is_mdiv  = (opcode == 7'b0110011) && (funct7 == 7'b0000001);
    wire is_div   = is_mdiv && (funct3[2] == 1'b1);
    wire is_mul   = is_mdiv && (funct3[2] == 1'b0);

    wire [31:0] addr_calc = rs1_val + (is_store ? imm_s : imm_i);
    wire misalign = (is_load || is_store) &&
        ((addr_calc[0] && funct3 != 3'b000 && funct3 != 3'b100) ||
         (addr_calc[1] && funct3 == 3'b010));

    wire illegal = !(opcode == 7'b0110111 || opcode == 7'b0010111 || opcode == 7'b1101111 ||
                     opcode == 7'b1100111 || opcode == 7'b1100011 || opcode == 7'b0000011 ||
                     opcode == 7'b0100011 || opcode == 7'b0010011 || opcode == 7'b0110011 ||
                     opcode == 7'b0001111 || opcode == 7'b1110011) ||
                     (opcode == 7'b1100111 && funct3 != 3'b000) ||
                     (opcode == 7'b0001111 && funct3 != 3'b000 && funct3 != 3'b001) ||
                     (opcode == 7'b1110011 && insn_reg != 32'h00000073 && insn_reg != 32'h00100073) ||
                     (opcode == 7'b0010011 && (funct3 == 3'b001 || funct3 == 3'b101) &&
                      funct7 != 7'b0000000 && funct7 != 7'b0100000) ||
                     (opcode == 7'b0110011 && !is_mdiv && (funct3 == 3'b001 || funct3 == 3'b101) &&
                      funct7 != 7'b0000000 && funct7 != 7'b0100000);

    // ALU + multiply (single-cycle)
    // NOTE: rs1_sign must be a declared-signed net — $signed() casts do not
    // make >>> arithmetic in Icarus/Verilator (verified experimentally).
    wire signed [31:0] rs1_sign = rs1_val;
    wire [31:0] alu_b = (opcode == 7'b0010011) ? imm_i : rs2_val;
    reg  [31:0] alu_out;
    always @* begin
        case (funct3)
            3'b000: alu_out = (opcode == 7'b0110011 && funct7 == 7'b0100000) ? rs1_val - rs2_val
                                     : rs1_val + alu_b;
            3'b001: alu_out = rs1_val << alu_b[4:0];
            3'b010: alu_out = ($signed(rs1_val) < $signed(alu_b)) ? 32'd1 : 32'd0;
            3'b011: alu_out = (rs1_val < alu_b) ? 32'd1 : 32'd0;
            3'b100: alu_out = rs1_val ^ alu_b;
            3'b101: begin
                // if/else, not ?: — a ternary arm that's unsigned makes the
                // whole expression unsigned and >>> degenerates to >>
                if (funct7[5] && (opcode == 7'b0110011 || opcode == 7'b0010011))
                    alu_out = rs1_sign >>> alu_b[4:0];
                else
                    alu_out = rs1_val >> alu_b[4:0];
            end
            3'b110: alu_out = rs1_val | alu_b;
            default: alu_out = rs1_val & alu_b;
        endcase
    end

    // iterative multiplier magnitudes (signed variants via abs + negate)
    wire [31:0] mul_a_mag = ((funct3 == 3'b001 || funct3 == 3'b010) && rs1_val[31]) ? (0 - rs1_val) : rs1_val;
    wire [31:0] mul_b_mag = (funct3 == 3'b001 && rs2_val[31]) ? (0 - rs2_val) : rs2_val;
    wire        mul_neg_init = (funct3 == 3'b001) ? (rs1_val[31] ^ rs2_val[31]) :
                               (funct3 == 3'b010) ? rs1_val[31] : 1'b0;

    // branches
    reg branch_taken;
    always @* begin
        case (funct3)
            3'b000: branch_taken = (rs1_val == rs2_val);
            3'b001: branch_taken = (rs1_val != rs2_val);
            3'b100: branch_taken = ($signed(rs1_val) < $signed(rs2_val));
            3'b101: branch_taken = ($signed(rs1_val) >= $signed(rs2_val));
            3'b110: branch_taken = (rs1_val < rs2_val);
            3'b111: branch_taken = (rs1_val >= rs2_val);
            default: branch_taken = 1'b0;
        endcase
    end

    wire exec_redirect = (state == S_EXEC) &&
        ((opcode == 7'b1100011 && branch_taken) || opcode == 7'b1101111 || opcode == 7'b1100111);
    wire [31:0] redirect_target = (opcode == 7'b1100011) ? pc + imm_b :
                                  (opcode == 7'b1101111) ? pc + imm_j :
                                  (rs1_val + imm_i) & 32'hffff_fffe;

    // buffer consume / discard (combinational, for fetch unit)
    wire buf_consume = (state == S_FETCH) && buf_valid && (buf_pc == pc);
    wire buf_discard = (state == S_FETCH) && buf_valid && (buf_pc != pc);

    // ---------------- fetch unit control ----------------
    always @(posedge clk) begin
        if (!resetn_q) begin
            fetch_addr       <= 32'b0;
            fetch_issue_addr <= 32'b0;
            fetch_active     <= 1'b0;
            insn_buf         <= 32'b0;
            buf_pc           <= 32'b0;
            buf_valid        <= 1'b0;
        end else if (!trap) begin
            if (xfer_fetch) begin
                insn_buf     <= mem_rdata;
                buf_pc       <= fetch_issue_addr;
                buf_valid    <= 1'b1;
                fetch_active <= 1'b0;
                fetch_addr   <= fetch_issue_addr + 4;
            end else if (buf_consume) begin
                buf_valid <= 1'b0;
            end else if (buf_discard) begin
                buf_valid  <= 1'b0;
                fetch_addr <= pc;
            end

            if (exec_redirect)
                fetch_addr <= redirect_target;

            if (!fetch_active && !xfer_fetch && !mem_req && !trap &&
                (!buf_valid || buf_consume)) begin
                fetch_active     <= 1'b1;
                fetch_issue_addr <= fetch_addr;
            end
        end
    end

    // ---------------- multiplier state ----------------
    reg [63:0] mul_acc;
    reg [63:0] mul_mcand;
    reg [31:0] mul_mplr;
    reg [5:0]  mul_cnt;
    reg        mul_neg;
    wire [63:0] mul_final = mul_neg ? (0 - mul_acc) : mul_acc;

    // ---------------- divider state ----------------
    reg [31:0] div_a;
    reg [31:0] div_b;
    reg [31:0] div_quo;
    reg [31:0] div_rem;
    reg        div_neg_q;
    reg        div_neg_r;
    reg        div_is_rem;
    reg [5:0]  div_cnt;

    // ---------------- writeback stage registers ----------------
    reg [31:0] alu_q;
    reg [31:0] pcimm_q;
    reg [31:0] pc4_q;
    reg [1:0]  wb_sel;
    reg [4:0]  wb_rd;
    reg        wb_en;
    reg [31:0] next_pc_q;
    wire [31:0] wb_final = (wb_sel == 2'd0) ? alu_q :
                           (wb_sel == 2'd1) ? imm_u :
                           (wb_sel == 2'd2) ? pcimm_q : pc4_q;

    // ---------------- main control ----------------
    always @(posedge clk) begin
        if (!resetn_q) begin
            state            <= S_FETCH;
            pc               <= 32'b0;
            insn_reg         <= 32'b0;
            trap             <= 1'b0;
            mem_req          <= 1'b0;
            mem_req_addr     <= 32'b0;
            mem_req_wdata    <= 32'b0;
            mem_req_wstrb    <= 4'b0;
            mem_req_is_load  <= 1'b0;
            mem_req_rd       <= 5'b0;
            mem_req_funct3   <= 3'b0;
            rs1_val          <= 32'b0;
            rs2_val          <= 32'b0;
            opcode           <= 7'b0;
            rd               <= 5'b0;
            funct3           <= 3'b0;
            funct7           <= 7'b0;
            imm_i            <= 32'b0;
            imm_s            <= 32'b0;
            imm_b            <= 32'b0;
            imm_u            <= 32'b0;
            imm_j            <= 32'b0;
            alu_q            <= 32'b0;
            pcimm_q          <= 32'b0;
            pc4_q            <= 32'b0;
            wb_sel           <= 2'b0;
            wb_rd            <= 5'b0;
            wb_en            <= 1'b0;
            next_pc_q        <= 32'b0;
            mul_acc          <= 64'b0;
            mul_mcand        <= 64'b0;
            mul_mplr         <= 32'b0;
            mul_cnt          <= 6'b0;
            mul_neg          <= 1'b0;
        end else if (!trap) begin
            case (state)
            S_FETCH: begin
                if (buf_consume) begin
                    insn_reg <= insn_buf;
                    state    <= S_RD;
                end
            end
            S_RD: begin
                rs1_val <= (rs1_c == 5'd0) ? 32'b0 : regs[rs1_c];
                rs2_val <= (rs2_c == 5'd0) ? 32'b0 : regs[rs2_c];
                opcode  <= opcode_c;
                rd      <= rd_c;
                funct3  <= funct3_c;
                funct7  <= funct7_c;
                imm_i   <= imm_i_c;
                imm_s   <= imm_s_c;
                imm_b   <= imm_b_c;
                imm_u   <= imm_u_c;
                imm_j   <= imm_j_c;
                state   <= S_EXEC;
            end
            S_EXEC: begin
                if (illegal || misalign || opcode == 7'b1110011) begin
                    trap  <= 1'b1;
                    state <= S_TRAP;
                end else if (is_load || is_store) begin
                    mem_req          <= 1'b1;
                    mem_req_addr     <= addr_calc;
                    mem_req_rd       <= rd;
                    mem_req_funct3   <= funct3;
                    mem_req_is_load  <= is_load;
                    mem_req_wdata    <= is_store ? rs2_val << (addr_calc[1:0] * 8) : 32'b0;
                    mem_req_wstrb    <= is_store ?
                        ((funct3 == 3'b000) ? (4'b0001 << addr_calc[1:0]) :
                         (funct3 == 3'b001) ? (4'b0011 << addr_calc[1:0]) : 4'b1111) : 4'b0000;
                    state <= S_MEM;
                end else if (is_mul) begin
                    mul_acc    <= 64'b0;
                    mul_mcand  <= {32'b0, mul_b_mag};
                    mul_mplr   <= mul_a_mag;
                    mul_cnt    <= 6'd32;
                    mul_neg    <= mul_neg_init;
                    state      <= S_MUL;
                end else if (is_div) begin
                    if (rs2_val == 0) begin
                        // RISC-V div-by-zero: quotient all-ones, remainder dividend
                        if (rd != 0) regs[rd] <= (funct3[1]) ? rs1_val : 32'hffff_ffff;
                        pc    <= pc + 4;
                        state <= S_FETCH;
                    end else begin
                        div_is_rem <= funct3[1];
                        if (!funct3[0]) begin // signed div/rem (100/110): abs values
                            div_a <= rs1_val[31] ? (0 - rs1_val) : rs1_val;
                            div_b <= rs2_val[31] ? (0 - rs2_val) : rs2_val;
                            div_neg_q <= rs1_val[31] ^ rs2_val[31];
                            div_neg_r <= rs1_val[31];
                        end else begin
                            div_a <= rs1_val;
                            div_b <= rs2_val;
                            div_neg_q <= 1'b0;
                            div_neg_r <= 1'b0;
                        end
                        div_quo <= 32'b0;
                        div_rem <= 32'b0;
                        div_cnt <= 6'd32;
                        state   <= S_DIV;
                    end
                end else begin
                    // ALU/branch/jump/lui/auipc/fence: register ALL writeback
                    // candidates here; S_WB does the source mux + regfile
                    // write (cuts ALU->wb-mux->regs path in half)
                    wb_en   <= (rd != 0) && (opcode == 7'b0110111 || opcode == 7'b0010111 ||
                                              opcode == 7'b1101111 || opcode == 7'b1100111 ||
                                              opcode == 7'b0010011 || opcode == 7'b0110011);
                    wb_rd   <= rd;
                    alu_q   <= alu_out;
                    pcimm_q <= pc + imm_u;
                    pc4_q   <= pc + 4;
                    wb_sel  <= (opcode == 7'b0110111) ? 2'd1 :
                               (opcode == 7'b0010111) ? 2'd2 :
                               (opcode == 7'b1101111 || opcode == 7'b1100111) ? 2'd3 : 2'd0;
                    next_pc_q <= exec_redirect ? redirect_target : pc + 4;
                    state     <= S_WB;
                end
            end
            S_WB: begin
                if (wb_en) regs[wb_rd] <= wb_final;
                pc    <= next_pc_q;
                state <= S_FETCH;
            end
            S_MEM: begin
                if (xfer_main) begin
                    mem_req <= 1'b0;
                    if (mem_req_is_load && mem_req_rd != 0) begin
                        case (mem_req_funct3)
                            3'b000: regs[mem_req_rd] <= {{24{load_shifted[7]}}, load_shifted[7:0]};
                            3'b001: regs[mem_req_rd] <= {{16{load_shifted[15]}}, load_shifted[15:0]};
                            3'b010: regs[mem_req_rd] <= load_shifted;
                            3'b100: regs[mem_req_rd] <= {24'b0, load_shifted[7:0]};
                            3'b101: regs[mem_req_rd] <= {16'b0, load_shifted[15:0]};
                            default: regs[mem_req_rd] <= 32'b0;
                        endcase
                    end
                    pc    <= pc + 4;
                    state <= S_FETCH;
                end
            end
            S_MUL: begin
                if (mul_cnt == 0) begin
                    if (rd != 0) regs[rd] <= (funct3 == 3'b000) ? mul_final[31:0] : mul_final[63:32];
                    pc    <= pc + 4;
                    state <= S_FETCH;
                end else begin
                    if (mul_mplr[0]) mul_acc <= mul_acc + mul_mcand;
                    mul_mcand <= {mul_mcand[62:0], 1'b0};
                    mul_mplr  <= {1'b0, mul_mplr[31:1]};
                    mul_cnt   <= mul_cnt - 1;
                end
            end
            S_DIV: begin
                if (div_cnt == 0) begin
                    if (rd != 0) regs[rd] <= div_is_rem ? (div_neg_r ? (0 - div_rem) : div_rem)
                                                        : (div_neg_q ? (0 - div_quo) : div_quo);
                    pc    <= pc + 4;
                    state <= S_FETCH;
                end else begin
                    div_a <= {div_a[30:0], 1'b0};
                    if ({div_rem[30:0], div_a[31]} >= div_b) begin
                        div_rem <= {div_rem[30:0], div_a[31]} - div_b;
                        div_quo <= {div_quo[30:0], 1'b1};
                    end else begin
                        div_rem <= {div_rem[30:0], div_a[31]};
                        div_quo <= {div_quo[30:0], 1'b0};
                    end
                    div_cnt <= div_cnt - 1;
                end
            end
            default: state <= S_TRAP;
            endcase
        end
    end
endmodule
`default_nettype wire
