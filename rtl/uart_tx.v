// uart_tx: 8N1 UART transmitter with a small FIFO (rv-7).
//
// The SoC's dbg_char/dbg_valid pulses arrive in bursts (print_str writes
// back-to-back), far faster than any usable baud rate, so bytes are queued
// in a FIFO and drained by the transmitter at BAUD. data_valid is a
// 1-cycle pulse; if the FIFO is full the byte is dropped (fifo_full),
// which the demo firmware tolerates as lost console output only.
`default_nettype none
module uart_tx #(
    parameter CLK_FREQ  = 25000000,
    parameter BAUD      = 115200,
    parameter FIFO_DEPTH = 128
) (
    input  wire       clk,
    input  wire       resetn,
    input  wire [7:0] data_in,
    input  wire       data_valid,
    output reg        tx,
    output wire       fifo_full
);
    localparam DIV = CLK_FREQ / BAUD;
    localparam AW = $clog2(FIFO_DEPTH);

    reg [7:0] fifo [0:FIFO_DEPTH-1];
    reg [AW-1:0] wr_ptr, rd_ptr;
    reg [AW:0]   count;

    assign fifo_full = (count == FIFO_DEPTH);

    // transmitter FSM
    localparam T_IDLE = 3'd0, T_START = 3'd1, T_DATA = 3'd2, T_STOP = 3'd3;
    reg [2:0]  tstate;
    reg [31:0] baud_cnt;
    reg [7:0]  shift;
    reg [2:0]  bit_cnt;

    always @(posedge clk) begin
        if (!resetn) begin
            tx       <= 1'b1;
            tstate   <= T_IDLE;
            baud_cnt <= 32'b0;
            shift    <= 8'b0;
            bit_cnt  <= 3'b0;
            wr_ptr   <= {AW{1'b0}};
            rd_ptr   <= {AW{1'b0}};
            count    <= {AW+1{1'b0}};
        end else begin
            // FIFO write side
            if (data_valid && !fifo_full) begin
                fifo[wr_ptr] <= data_in;
                wr_ptr <= wr_ptr + 1;
            end

            case (tstate)
            T_IDLE: begin
                tx <= 1'b1;
                if (count != 0) begin
                    // pop byte and start frame (count handled below)
                    shift    <= fifo[rd_ptr];
                    rd_ptr   <= rd_ptr + 1;
                    tstate   <= T_START;
                    baud_cnt <= 32'b0;
                    tx       <= 1'b0;
                end
            end
            T_START: begin
                if (baud_cnt == DIV - 1) begin
                    baud_cnt <= 32'b0;
                    bit_cnt  <= 3'b0;
                    tstate   <= T_DATA;
                    tx       <= shift[0];
                end else baud_cnt <= baud_cnt + 1;
            end
            T_DATA: begin
                if (baud_cnt == DIV - 1) begin
                    baud_cnt <= 32'b0;
                    if (bit_cnt == 3'd7) begin
                        tstate <= T_STOP;
                        tx     <= 1'b1;
                    end else begin
                        bit_cnt <= bit_cnt + 1;
                        shift   <= {1'b0, shift[7:1]};
                        tx      <= shift[1];
                    end
                end else baud_cnt <= baud_cnt + 1;
            end
            default: begin // T_STOP
                if (baud_cnt == DIV - 1) begin
                    baud_cnt <= 32'b0;
                    tstate   <= T_IDLE;
                    tx       <= 1'b1;
                end else baud_cnt <= baud_cnt + 1;
            end
            endcase

            // FIFO count maintenance: +1 on accepted write, -1 on pop
            if (data_valid && !fifo_full && !(tstate == T_IDLE && count != 0))
                count <= count + 1;
            else if (!(data_valid && !fifo_full) && (tstate == T_IDLE && count != 0))
                count <= count - 1;
        end
    end
endmodule
`default_nettype wire
