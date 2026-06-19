//=============================================================================
// File: radix4_output_reorder.v
// Description: Reorders radix-4 FFT output to natural order (digit reversal)
//=============================================================================
`timescale 1ns / 1ps

module radix4_output_reorder #(
    parameter FFT_SIZE   = 1024,
    parameter DATA_WIDTH = 18
)(
    input  wire                          clk,
    input  wire                          rst_n,
    input  wire                          clk_en,
    input  wire signed [DATA_WIDTH-1:0]  y0_in_real,
    input  wire signed [DATA_WIDTH-1:0]  y0_in_imag,
    input  wire signed [DATA_WIDTH-1:0]  y1_in_real,
    input  wire signed [DATA_WIDTH-1:0]  y1_in_imag,
    input  wire signed [DATA_WIDTH-1:0]  y2_in_real,
    input  wire signed [DATA_WIDTH-1:0]  y2_in_imag,
    input  wire signed [DATA_WIDTH-1:0]  y3_in_real,
    input  wire signed [DATA_WIDTH-1:0]  y3_in_imag,
    input  wire                          in_valid,
    input  wire                          in_sof,
    input  wire                          in_eof,
    output wire signed [DATA_WIDTH-1:0]  data_out_real,
    output wire signed [DATA_WIDTH-1:0]  data_out_imag,
    output wire                          out_valid,
    output wire                          out_sof,
    output wire                          out_eof,
    input  wire                          out_ready
);

    localparam ADDR_WIDTH = $clog2(FFT_SIZE);
    localparam BUTTERFLIES = FFT_SIZE / 4;

    (* ram_style = "block" *) reg [2*DATA_WIDTH-1:0] output_buffer [0:FFT_SIZE-1];
    reg [$clog2(BUTTERFLIES)-1:0] wr_bf_idx;
    reg writing;
    wire [ADDR_WIDTH-1:0] wr_addr_0 = {wr_bf_idx, 2'b00};
    wire [ADDR_WIDTH-1:0] wr_addr_1 = {wr_bf_idx, 2'b01};
    wire [ADDR_WIDTH-1:0] wr_addr_2 = {wr_bf_idx, 2'b10};
    wire [ADDR_WIDTH-1:0] wr_addr_3 = {wr_bf_idx, 2'b11};
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin wr_bf_idx <= 0; writing <= 1'b0; end
        else if (clk_en) begin
            if (in_sof && in_valid) begin
                wr_bf_idx <= 1; writing <= 1'b1;
                output_buffer[wr_addr_0] <= {y0_in_imag, y0_in_real};
                output_buffer[wr_addr_1] <= {y1_in_imag, y1_in_real};
                output_buffer[wr_addr_2] <= {y2_in_imag, y2_in_real};
                output_buffer[wr_addr_3] <= {y3_in_imag, y3_in_real};
            end else if (in_valid && writing) begin
                output_buffer[wr_addr_0] <= {y0_in_imag, y0_in_real};
                output_buffer[wr_addr_1] <= {y1_in_imag, y1_in_real};
                output_buffer[wr_addr_2] <= {y2_in_imag, y2_in_real};
                output_buffer[wr_addr_3] <= {y3_in_imag, y3_in_real};
                if (wr_bf_idx == BUTTERFLIES - 1) begin wr_bf_idx <= 0; writing <= 1'b0; end
                else wr_bf_idx <= wr_bf_idx + 1'b1;
            end
        end
    end

    reg [ADDR_WIDTH-1:0] rd_addr;
    reg reading, frame_ready;
    reg [2*DATA_WIDTH-1:0] data_out_reg;
    reg out_valid_reg, out_sof_reg, out_eof_reg;

    function [ADDR_WIDTH-1:0] digit_reverse;
        input [ADDR_WIDTH-1:0] addr;
        integer j; reg [1:0] digit;
        begin
            digit_reverse = 0;
            for (j = 0; j < ADDR_WIDTH/2; j = j + 1) begin
                digit = addr[2*j +: 2];
                digit_reverse[(ADDR_WIDTH-2-2*j) +: 2] = digit;
            end
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) frame_ready <= 1'b0;
        else if (clk_en) begin
            if (in_eof && in_valid) frame_ready <= 1'b1;
            else if (reading && rd_addr == FFT_SIZE - 1 && out_ready) frame_ready <= 1'b0;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_addr <= 0; reading <= 1'b0; data_out_reg <= 0;
            out_valid_reg <= 1'b0; out_sof_reg <= 1'b0; out_eof_reg <= 1'b0;
        end else if (clk_en) begin
            if (!reading && frame_ready) begin reading <= 1'b1; rd_addr <= 0; end
            else if (reading && out_ready) begin
                data_out_reg <= output_buffer[digit_reverse(rd_addr)];
                out_valid_reg <= 1'b1;
                out_sof_reg <= (rd_addr == 0);
                out_eof_reg <= (rd_addr == FFT_SIZE - 1);
                if (rd_addr == FFT_SIZE - 1) begin rd_addr <= 0; reading <= 1'b0; end
                else rd_addr <= rd_addr + 1'b1;
            end else if (out_ready) out_valid_reg <= 1'b0;
        end
    end

    assign data_out_real = data_out_reg[DATA_WIDTH-1:0];
    assign data_out_imag = data_out_reg[2*DATA_WIDTH-1:DATA_WIDTH];
    assign out_valid = out_valid_reg; assign out_sof = out_sof_reg; assign out_eof = out_eof_reg;

endmodule
