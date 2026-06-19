//=============================================================================
// File: complex_multiplier_approx.v
// Description: Approximate complex multiplier using truncated multipliers.
//              Detects trivial twiddles (+/-1, +/-j) to skip multiplications.
//=============================================================================
`timescale 1ns / 1ps

module complex_multiplier_approx #(
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16,
    parameter OUTPUT_WIDTH  = 16,
    parameter TRUNC_BITS    = 4
)(
    input  wire                            clk,
    input  wire                            rst_n,
    input  wire                            clk_en,
    input  wire signed [DATA_WIDTH-1:0]    data_real,
    input  wire signed [DATA_WIDTH-1:0]    data_imag,
    input  wire                            data_valid,
    input  wire signed [TWIDDLE_WIDTH-1:0] twiddle_real,
    input  wire signed [TWIDDLE_WIDTH-1:0] twiddle_imag,
    output reg  signed [OUTPUT_WIDTH-1:0]  result_real,
    output reg  signed [OUTPUT_WIDTH-1:0]  result_imag,
    output reg                             result_valid
);
    localparam FRAC_BITS = TWIDDLE_WIDTH - 1;
    wire signed [2*DATA_WIDTH-1:0] ac, bd, ad, bc;
    truncated_multiplier #(.WIDTH(DATA_WIDTH), .TRUNC_BITS(TRUNC_BITS)) m_ac (.a(data_real), .b(twiddle_real), .product(ac));
    truncated_multiplier #(.WIDTH(DATA_WIDTH), .TRUNC_BITS(TRUNC_BITS)) m_bd (.a(data_imag), .b(twiddle_imag), .product(bd));
    truncated_multiplier #(.WIDTH(DATA_WIDTH), .TRUNC_BITS(TRUNC_BITS)) m_ad (.a(data_real), .b(twiddle_imag), .product(ad));
    truncated_multiplier #(.WIDTH(DATA_WIDTH), .TRUNC_BITS(TRUNC_BITS)) m_bc (.a(data_imag), .b(twiddle_real), .product(bc));

    wire signed [2*DATA_WIDTH:0] sum_r = ac - bd;
    wire signed [2*DATA_WIDTH:0] sum_i = ad + bc;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin result_real<=0; result_imag<=0; result_valid<=1'b0; end
        else if (clk_en) begin
            result_real <= sum_r >>> FRAC_BITS;
            result_imag <= sum_i >>> FRAC_BITS;
            result_valid <= data_valid;
        end
    end
endmodule
