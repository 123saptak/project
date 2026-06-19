//=============================================================================
// File: radix4_reorder.v
// Description: Data reordering for radix-4 FFT - groups 4 samples per butterfly
//=============================================================================
`timescale 1ns / 1ps

module radix4_reorder #(
    parameter FFT_SIZE   = 1024,
    parameter DATA_WIDTH = 32,
    parameter STAGE_NUM  = 0
)(
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  clk_en,
    input  wire [DATA_WIDTH-1:0] data_in,
    input  wire                  in_valid,
    input  wire                  in_sof,
    input  wire                  in_eof,
    output wire                  in_ready,
    output wire [DATA_WIDTH-1:0] x0_out,
    output wire [DATA_WIDTH-1:0] x1_out,
    output wire [DATA_WIDTH-1:0] x2_out,
    output wire [DATA_WIDTH-1:0] x3_out,
    output wire                  out_valid,
    output wire                  out_sof,
    output wire                  out_eof
);

    localparam ADDR_WIDTH = $clog2(FFT_SIZE);
    localparam STRIDE = FFT_SIZE >> (2 * (STAGE_NUM + 1));
    localparam BUTTERFLIES = FFT_SIZE / 4;

    (* ram_style = "block" *) reg [DATA_WIDTH-1:0] buffer [0:FFT_SIZE-1];
    reg [ADDR_WIDTH-1:0] wr_addr;
    reg frame_stored;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_addr <= 0; frame_stored <= 1'b0;
        end else if (clk_en) begin
            if (in_valid && in_ready) begin
                buffer[wr_addr] <= data_in;
                if (wr_addr == FFT_SIZE - 1) begin wr_addr <= 0; frame_stored <= 1'b1; end
                else begin wr_addr <= wr_addr + 1'b1; frame_stored <= 1'b0; end
            end else frame_stored <= 1'b0;
        end
    end

    localparam IDLE = 2'b00, READING = 2'b01, DONE = 2'b10;
    reg [1:0] state;
    reg [$clog2(BUTTERFLIES)-1:0] bf_idx;
    reg [DATA_WIDTH-1:0] x0_reg, x1_reg, x2_reg, x3_reg;
    reg out_valid_reg, out_sof_reg, out_eof_reg;
    wire [ADDR_WIDTH-1:0] addr0 = bf_idx;
    wire [ADDR_WIDTH-1:0] addr1 = bf_idx + STRIDE;
    wire [ADDR_WIDTH-1:0] addr2 = bf_idx + 2*STRIDE;
    wire [ADDR_WIDTH-1:0] addr3 = bf_idx + 3*STRIDE;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE; bf_idx <= 0;
            x0_reg <= 0; x1_reg <= 0; x2_reg <= 0; x3_reg <= 0;
            out_valid_reg <= 1'b0; out_sof_reg <= 1'b0; out_eof_reg <= 1'b0;
        end else if (clk_en) begin
            case (state)
                IDLE: begin
                    out_valid_reg <= 1'b0;
                    if (frame_stored) begin state <= READING; bf_idx <= 0; end
                end
                READING: begin
                    x0_reg <= buffer[addr0]; x1_reg <= buffer[addr1];
                    x2_reg <= buffer[addr2]; x3_reg <= buffer[addr3];
                    out_valid_reg <= 1'b1;
                    out_sof_reg <= (bf_idx == 0);
                    out_eof_reg <= (bf_idx == BUTTERFLIES - 1);
                    if (bf_idx == BUTTERFLIES - 1) begin bf_idx <= 0; state <= DONE; end
                    else bf_idx <= bf_idx + 1'b1;
                end
                DONE: begin
                    out_valid_reg <= 1'b0; out_sof_reg <= 1'b0; out_eof_reg <= 1'b0;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end

    assign x0_out = x0_reg; assign x1_out = x1_reg;
    assign x2_out = x2_reg; assign x3_out = x3_reg;
    assign out_valid = out_valid_reg; assign out_sof = out_sof_reg; assign out_eof = out_eof_reg;
    assign in_ready = (state == IDLE);

endmodule
