//=============================================================================
// File: butterfly_approx.v
// Description: Approximate radix-2 butterfly using approximate mult + LOA add.
//=============================================================================
`timescale 1ns / 1ps

module butterfly_approx #(
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16,
    parameter OUTPUT_WIDTH  = 18,
    parameter TRUNC_BITS    = 4,
    parameter APPROX_BITS   = 6
)(
    input  wire                            clk,
    input  wire                            rst_n,
    input  wire                            clk_en,
    input  wire signed [DATA_WIDTH-1:0]    a_real,
    input  wire signed [DATA_WIDTH-1:0]    a_imag,
    input  wire signed [DATA_WIDTH-1:0]    b_real,
    input  wire signed [DATA_WIDTH-1:0]    b_imag,
    input  wire                            in_valid,
    input  wire signed [TWIDDLE_WIDTH-1:0] w_real,
    input  wire signed [TWIDDLE_WIDTH-1:0] w_imag,
    output reg  signed [OUTPUT_WIDTH-1:0]  top_real,
    output reg  signed [OUTPUT_WIDTH-1:0]  top_imag,
    output reg  signed [OUTPUT_WIDTH-1:0]  bot_real,
    output reg  signed [OUTPUT_WIDTH-1:0]  bot_imag,
    output reg                             out_valid
);
    wire signed [DATA_WIDTH-1:0] wb_real, wb_imag;
    wire wb_valid;
    complex_multiplier_approx #(.DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH),
        .OUTPUT_WIDTH(DATA_WIDTH), .TRUNC_BITS(TRUNC_BITS)) u_mult (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .data_real(b_real), .data_imag(b_imag), .data_valid(in_valid),
        .twiddle_real(w_real), .twiddle_imag(w_imag),
        .result_real(wb_real), .result_imag(wb_imag), .result_valid(wb_valid));

    wire signed [OUTPUT_WIDTH-1:0] a_r = {{(OUTPUT_WIDTH-DATA_WIDTH){a_real[DATA_WIDTH-1]}}, a_real};
    wire signed [OUTPUT_WIDTH-1:0] a_i = {{(OUTPUT_WIDTH-DATA_WIDTH){a_imag[DATA_WIDTH-1]}}, a_imag};
    wire signed [OUTPUT_WIDTH-1:0] wb_r = {{(OUTPUT_WIDTH-DATA_WIDTH){wb_real[DATA_WIDTH-1]}}, wb_real};
    wire signed [OUTPUT_WIDTH-1:0] wb_i = {{(OUTPUT_WIDTH-DATA_WIDTH){wb_imag[DATA_WIDTH-1]}}, wb_imag};
    wire signed [OUTPUT_WIDTH-1:0] sum_r, sum_i;
    approximate_adder #(.WIDTH(OUTPUT_WIDTH), .APPROX_BITS(APPROX_BITS)) add_r (.a(a_r), .b(wb_r), .sum(sum_r));
    approximate_adder #(.WIDTH(OUTPUT_WIDTH), .APPROX_BITS(APPROX_BITS)) add_i (.a(a_i), .b(wb_i), .sum(sum_i));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin top_real<=0; top_imag<=0; bot_real<=0; bot_imag<=0; out_valid<=1'b0; end
        else if (clk_en) begin
            top_real <= sum_r;
            top_imag <= sum_i;
            bot_real <= a_r - wb_r;
            bot_imag <= a_i - wb_i;
            out_valid <= wb_valid;
        end
    end
endmodule
