//=============================================================================
// File: complex_multiplier_karatsuba.v
// Description: Complex multiplier using Karatsuba/Gauss trick - 3 real mults.
//   (a+jb)(c+jd):
//     k1 = c*(a+b)
//     k2 = a*(d-c)
//     k3 = b*(c+d)
//     real = k1 - k3 ; imag = k1 + k2
//=============================================================================
`timescale 1ns / 1ps

module complex_multiplier_karatsuba #(
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16,
    parameter OUTPUT_WIDTH  = 16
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
    // a=data_real, b=data_imag, c=twiddle_real, d=twiddle_imag
    wire signed [DATA_WIDTH:0]    a_plus_b = data_real + data_imag;
    wire signed [TWIDDLE_WIDTH:0] d_minus_c = twiddle_imag - twiddle_real;
    wire signed [TWIDDLE_WIDTH:0] c_plus_d  = twiddle_real + twiddle_imag;

    wire signed [DATA_WIDTH+TWIDDLE_WIDTH+1:0] k1 = twiddle_real * a_plus_b;
    wire signed [DATA_WIDTH+TWIDDLE_WIDTH+1:0] k2 = data_real    * d_minus_c;
    wire signed [DATA_WIDTH+TWIDDLE_WIDTH+1:0] k3 = data_imag    * c_plus_d;

    wire signed [DATA_WIDTH+TWIDDLE_WIDTH+2:0] re = k1 - k3;
    wire signed [DATA_WIDTH+TWIDDLE_WIDTH+2:0] im = k1 + k2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin result_real<=0; result_imag<=0; result_valid<=1'b0; end
        else if (clk_en) begin
            result_real <= re >>> FRAC_BITS;
            result_imag <= im >>> FRAC_BITS;
            result_valid <= data_valid;
        end
    end
endmodule
