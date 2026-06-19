//=============================================================================
// File: butterfly_split_radix.v
// Description: Split-radix L-shaped butterfly: 4 inputs -> 4 outputs,
//              using 2 complex multiplications (W1 and W3).
//   U = a + c
//   t1 = (b*W1 + d*W3)
//   t2 = -j*(b*W1 - d*W3)
//   Y0 = U; Y1 = (a - c) ... outputs combined with odd terms.
//=============================================================================
`timescale 1ns / 1ps

module butterfly_split_radix #(
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16,
    parameter OUTPUT_WIDTH  = 18
)(
    input  wire                            clk,
    input  wire                            rst_n,
    input  wire                            clk_en,
    input  wire signed [DATA_WIDTH-1:0]    a_real, a_imag,
    input  wire signed [DATA_WIDTH-1:0]    b_real, b_imag,
    input  wire signed [DATA_WIDTH-1:0]    c_real, c_imag,
    input  wire signed [DATA_WIDTH-1:0]    d_real, d_imag,
    input  wire                            in_valid,
    input  wire signed [TWIDDLE_WIDTH-1:0] w1_real, w1_imag,
    input  wire signed [TWIDDLE_WIDTH-1:0] w3_real, w3_imag,
    output reg  signed [OUTPUT_WIDTH-1:0]  y0_real, y0_imag,
    output reg  signed [OUTPUT_WIDTH-1:0]  y1_real, y1_imag,
    output reg  signed [OUTPUT_WIDTH-1:0]  y2_real, y2_imag,
    output reg  signed [OUTPUT_WIDTH-1:0]  y3_real, y3_imag,
    output reg                             out_valid
);
    wire signed [DATA_WIDTH-1:0] bw_real, bw_imag, dw_real, dw_imag;
    wire bw_valid;
    complex_multiplier #(.DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH), .OUTPUT_WIDTH(DATA_WIDTH),
        .PIPELINE_DEPTH(3), .ROUNDING_MODE(2'b01), .OVERFLOW_MODE(1'b1)) u_bw (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en), .data_real(b_real), .data_imag(b_imag), .data_valid(in_valid),
        .twiddle_real(w1_real), .twiddle_imag(w1_imag), .result_real(bw_real), .result_imag(bw_imag),
        .result_valid(bw_valid), .overflow());
    complex_multiplier #(.DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH), .OUTPUT_WIDTH(DATA_WIDTH),
        .PIPELINE_DEPTH(3), .ROUNDING_MODE(2'b01), .OVERFLOW_MODE(1'b1)) u_dw (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en), .data_real(d_real), .data_imag(d_imag), .data_valid(in_valid),
        .twiddle_real(w3_real), .twiddle_imag(w3_imag), .result_real(dw_real), .result_imag(dw_imag),
        .result_valid(), .overflow());

    localparam MULT_LATENCY = 4;
    reg signed [DATA_WIDTH-1:0] a_rd[0:MULT_LATENCY-1], a_id[0:MULT_LATENCY-1];
    reg signed [DATA_WIDTH-1:0] c_rd[0:MULT_LATENCY-1], c_id[0:MULT_LATENCY-1];
    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) for (i=0;i<MULT_LATENCY;i=i+1) begin a_rd[i]<=0;a_id[i]<=0;c_rd[i]<=0;c_id[i]<=0; end
        else if (clk_en) begin
            a_rd[0]<=a_real; a_id[0]<=a_imag; c_rd[0]<=c_real; c_id[0]<=c_imag;
            for (i=1;i<MULT_LATENCY;i=i+1) begin a_rd[i]<=a_rd[i-1];a_id[i]<=a_id[i-1];c_rd[i]<=c_rd[i-1];c_id[i]<=c_id[i-1]; end
        end
    end

    // t1 = bW1 + dW3 ; t2 = bW1 - dW3 ; -j*t2 = (t2_imag, -t2_real)
    wire signed [DATA_WIDTH:0] t1_real = {bw_real[DATA_WIDTH-1],bw_real} + {dw_real[DATA_WIDTH-1],dw_real};
    wire signed [DATA_WIDTH:0] t1_imag = {bw_imag[DATA_WIDTH-1],bw_imag} + {dw_imag[DATA_WIDTH-1],dw_imag};
    wire signed [DATA_WIDTH:0] t2_real = {bw_real[DATA_WIDTH-1],bw_real} - {dw_real[DATA_WIDTH-1],dw_real};
    wire signed [DATA_WIDTH:0] t2_imag = {bw_imag[DATA_WIDTH-1],bw_imag} - {dw_imag[DATA_WIDTH-1],dw_imag};

    wire signed [DATA_WIDTH-1:0] al=a_rd[MULT_LATENCY-1], ai=a_id[MULT_LATENCY-1];
    wire signed [DATA_WIDTH-1:0] cl=c_rd[MULT_LATENCY-1], ci=c_id[MULT_LATENCY-1];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            y0_real<=0;y0_imag<=0;y1_real<=0;y1_imag<=0;y2_real<=0;y2_imag<=0;y3_real<=0;y3_imag<=0;out_valid<=1'b0;
        end else if (clk_en) begin
            // Y0 = a + t1 ; Y2 = a - t1
            y0_real <= al + t1_real; y0_imag <= ai + t1_imag;
            y2_real <= al - t1_real; y2_imag <= ai - t1_imag;
            // Y1 = c - j*t2 ; Y3 = c + j*t2
            y1_real <= cl + t2_imag; y1_imag <= ci - t2_real;
            y3_real <= cl - t2_imag; y3_imag <= ci + t2_real;
            out_valid <= bw_valid;
        end
    end
endmodule
