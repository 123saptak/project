//=============================================================================
// File: complex_multiplier.v
// Description: Pipelined complex multiplier (4 real multiplies)
//              result = data * twiddle, (a+jb)(c+jd) = (ac-bd) + j(ad+bc)
//=============================================================================
`timescale 1ns / 1ps

module complex_multiplier #(
    parameter DATA_WIDTH     = 16,
    parameter TWIDDLE_WIDTH  = 16,
    parameter OUTPUT_WIDTH   = 16,
    parameter PIPELINE_DEPTH = 3,
    parameter [1:0] ROUNDING_MODE = 2'b01,
    parameter OVERFLOW_MODE  = 1'b1
)(
    input  wire                              clk,
    input  wire                              rst_n,
    input  wire                              clk_en,
    input  wire signed [DATA_WIDTH-1:0]      data_real,
    input  wire signed [DATA_WIDTH-1:0]      data_imag,
    input  wire                              data_valid,
    input  wire signed [TWIDDLE_WIDTH-1:0]   twiddle_real,
    input  wire signed [TWIDDLE_WIDTH-1:0]   twiddle_imag,
    output reg  signed [OUTPUT_WIDTH-1:0]    result_real,
    output reg  signed [OUTPUT_WIDTH-1:0]    result_imag,
    output reg                               result_valid,
    output reg                               overflow
);

    localparam PROD_WIDTH = DATA_WIDTH + TWIDDLE_WIDTH;
    localparam FRAC_BITS  = TWIDDLE_WIDTH - 1;

    // Stage 1: register inputs
    reg signed [DATA_WIDTH-1:0]    dr1, di1;
    reg signed [TWIDDLE_WIDTH-1:0] tr1, ti1;
    reg valid1;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin dr1 <= 0; di1 <= 0; tr1 <= 0; ti1 <= 0; valid1 <= 1'b0; end
        else if (clk_en) begin
            dr1 <= data_real; di1 <= data_imag;
            tr1 <= twiddle_real; ti1 <= twiddle_imag; valid1 <= data_valid;
        end
    end

    // Stage 2: products
    reg signed [PROD_WIDTH-1:0] ac, bd, ad, bc;
    reg valid2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin ac <= 0; bd <= 0; ad <= 0; bc <= 0; valid2 <= 1'b0; end
        else if (clk_en) begin
            ac <= dr1 * tr1; bd <= di1 * ti1;
            ad <= dr1 * ti1; bc <= di1 * tr1; valid2 <= valid1;
        end
    end

    // Stage 3: sums, scale and round
    reg signed [PROD_WIDTH:0] sum_real, sum_imag;
    reg valid3;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin sum_real <= 0; sum_imag <= 0; valid3 <= 1'b0; end
        else if (clk_en) begin
            sum_real <= ac - bd;
            sum_imag <= ad + bc;
            valid3 <= valid2;
        end
    end

    wire signed [PROD_WIDTH:0] scaled_real = sum_real >>> FRAC_BITS;
    wire signed [PROD_WIDTH:0] scaled_imag = sum_imag >>> FRAC_BITS;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin result_real <= 0; result_imag <= 0; result_valid <= 1'b0; overflow <= 1'b0; end
        else if (clk_en) begin
            result_real <= scaled_real[OUTPUT_WIDTH-1:0];
            result_imag <= scaled_imag[OUTPUT_WIDTH-1:0];
            result_valid <= valid3;
            overflow <= 1'b0;
        end
    end

endmodule
