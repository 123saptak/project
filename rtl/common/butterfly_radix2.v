//=============================================================================
// File: butterfly_radix2.v
// Description: Radix-2 DIT butterfly: A' = A + W*B, B' = A - W*B
//=============================================================================
`timescale 1ns / 1ps

module butterfly_radix2 #(
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16,
    parameter OUTPUT_WIDTH  = 17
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
    localparam MULT_LATENCY = 4;
    wire signed [DATA_WIDTH-1:0] wb_real, wb_imag;
    wire wb_valid;
    complex_multiplier #(.DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH),
        .OUTPUT_WIDTH(DATA_WIDTH), .PIPELINE_DEPTH(3), .ROUNDING_MODE(2'b01), .OVERFLOW_MODE(1'b1)
    ) u_mult (.clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .data_real(b_real), .data_imag(b_imag), .data_valid(in_valid),
        .twiddle_real(w_real), .twiddle_imag(w_imag),
        .result_real(wb_real), .result_imag(wb_imag), .result_valid(wb_valid), .overflow());

    reg signed [DATA_WIDTH-1:0] a_real_d [0:MULT_LATENCY-1];
    reg signed [DATA_WIDTH-1:0] a_imag_d [0:MULT_LATENCY-1];
    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) for (i=0;i<MULT_LATENCY;i=i+1) begin a_real_d[i]<=0; a_imag_d[i]<=0; end
        else if (clk_en) begin
            a_real_d[0] <= a_real; a_imag_d[0] <= a_imag;
            for (i=1;i<MULT_LATENCY;i=i+1) begin a_real_d[i]<=a_real_d[i-1]; a_imag_d[i]<=a_imag_d[i-1]; end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin top_real<=0; top_imag<=0; bot_real<=0; bot_imag<=0; out_valid<=1'b0; end
        else if (clk_en) begin
            top_real <= {a_real_d[MULT_LATENCY-1][DATA_WIDTH-1], a_real_d[MULT_LATENCY-1]} + {wb_real[DATA_WIDTH-1], wb_real};
            top_imag <= {a_imag_d[MULT_LATENCY-1][DATA_WIDTH-1], a_imag_d[MULT_LATENCY-1]} + {wb_imag[DATA_WIDTH-1], wb_imag};
            bot_real <= {a_real_d[MULT_LATENCY-1][DATA_WIDTH-1], a_real_d[MULT_LATENCY-1]} - {wb_real[DATA_WIDTH-1], wb_real};
            bot_imag <= {a_imag_d[MULT_LATENCY-1][DATA_WIDTH-1], a_imag_d[MULT_LATENCY-1]} - {wb_imag[DATA_WIDTH-1], wb_imag};
            out_valid <= wb_valid;
        end
    end
endmodule
