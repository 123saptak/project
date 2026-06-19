//=============================================================================
// File: butterfly_radix4.v
// Description: Radix-4 DIT Butterfly Unit
//              Computes 4-point DFT with twiddle factor multiplication
//
// Radix-4 DIT Butterfly:
//   Step 1: X1' = X1*W1, X2' = X2*W2, X3' = X3*W3
//   Step 2: A = X0 + X2', B = X0 - X2', C = X1' + X3', D = X1' - X3'
//   Step 3: Y0 = A + C, Y1 = B - j*D, Y2 = A - C, Y3 = B + j*D
//=============================================================================
`timescale 1ns / 1ps

module butterfly_radix4 #(
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16,
    parameter OUTPUT_WIDTH  = 18
)(
    input  wire                              clk,
    input  wire                              rst_n,
    input  wire                              clk_en,
    input  wire signed [DATA_WIDTH-1:0]      x0_real,
    input  wire signed [DATA_WIDTH-1:0]      x0_imag,
    input  wire signed [DATA_WIDTH-1:0]      x1_real,
    input  wire signed [DATA_WIDTH-1:0]      x1_imag,
    input  wire signed [DATA_WIDTH-1:0]      x2_real,
    input  wire signed [DATA_WIDTH-1:0]      x2_imag,
    input  wire signed [DATA_WIDTH-1:0]      x3_real,
    input  wire signed [DATA_WIDTH-1:0]      x3_imag,
    input  wire                              in_valid,
    input  wire signed [TWIDDLE_WIDTH-1:0]   w1_real,
    input  wire signed [TWIDDLE_WIDTH-1:0]   w1_imag,
    input  wire signed [TWIDDLE_WIDTH-1:0]   w2_real,
    input  wire signed [TWIDDLE_WIDTH-1:0]   w2_imag,
    input  wire signed [TWIDDLE_WIDTH-1:0]   w3_real,
    input  wire signed [TWIDDLE_WIDTH-1:0]   w3_imag,
    output wire signed [OUTPUT_WIDTH-1:0]    y0_real,
    output wire signed [OUTPUT_WIDTH-1:0]    y0_imag,
    output wire signed [OUTPUT_WIDTH-1:0]    y1_real,
    output wire signed [OUTPUT_WIDTH-1:0]    y1_imag,
    output wire signed [OUTPUT_WIDTH-1:0]    y2_real,
    output wire signed [OUTPUT_WIDTH-1:0]    y2_imag,
    output wire signed [OUTPUT_WIDTH-1:0]    y3_real,
    output wire signed [OUTPUT_WIDTH-1:0]    y3_imag,
    output wire                              out_valid
);

    localparam MULT_LATENCY = 4;

    wire signed [DATA_WIDTH-1:0] x1p_real, x1p_imag;
    wire mult1_valid;
    complex_multiplier #(.DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH),
        .OUTPUT_WIDTH(DATA_WIDTH), .PIPELINE_DEPTH(3), .ROUNDING_MODE(2'b01), .OVERFLOW_MODE(1'b1)
    ) u_mult_w1 (.clk(clk), .rst_n(rst_n), .clk_en(clk_en), .data_real(x1_real), .data_imag(x1_imag),
        .data_valid(in_valid), .twiddle_real(w1_real), .twiddle_imag(w1_imag),
        .result_real(x1p_real), .result_imag(x1p_imag), .result_valid(mult1_valid), .overflow());

    wire signed [DATA_WIDTH-1:0] x2p_real, x2p_imag;
    complex_multiplier #(.DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH),
        .OUTPUT_WIDTH(DATA_WIDTH), .PIPELINE_DEPTH(3), .ROUNDING_MODE(2'b01), .OVERFLOW_MODE(1'b1)
    ) u_mult_w2 (.clk(clk), .rst_n(rst_n), .clk_en(clk_en), .data_real(x2_real), .data_imag(x2_imag),
        .data_valid(in_valid), .twiddle_real(w2_real), .twiddle_imag(w2_imag),
        .result_real(x2p_real), .result_imag(x2p_imag), .result_valid(), .overflow());

    wire signed [DATA_WIDTH-1:0] x3p_real, x3p_imag;
    complex_multiplier #(.DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH),
        .OUTPUT_WIDTH(DATA_WIDTH), .PIPELINE_DEPTH(3), .ROUNDING_MODE(2'b01), .OVERFLOW_MODE(1'b1)
    ) u_mult_w3 (.clk(clk), .rst_n(rst_n), .clk_en(clk_en), .data_real(x3_real), .data_imag(x3_imag),
        .data_valid(in_valid), .twiddle_real(w3_real), .twiddle_imag(w3_imag),
        .result_real(x3p_real), .result_imag(x3p_imag), .result_valid(), .overflow());

    reg signed [DATA_WIDTH-1:0] x0_real_d [0:MULT_LATENCY-1];
    reg signed [DATA_WIDTH-1:0] x0_imag_d [0:MULT_LATENCY-1];
    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < MULT_LATENCY; i = i + 1) begin
                x0_real_d[i] <= {DATA_WIDTH{1'b0}};
                x0_imag_d[i] <= {DATA_WIDTH{1'b0}};
            end
        end else if (clk_en) begin
            x0_real_d[0] <= x0_real;
            x0_imag_d[0] <= x0_imag;
            for (i = 1; i < MULT_LATENCY; i = i + 1) begin
                x0_real_d[i] <= x0_real_d[i-1];
                x0_imag_d[i] <= x0_imag_d[i-1];
            end
        end
    end
    wire signed [DATA_WIDTH-1:0] x0_delayed_real = x0_real_d[MULT_LATENCY-1];
    wire signed [DATA_WIDTH-1:0] x0_delayed_imag = x0_imag_d[MULT_LATENCY-1];

    reg signed [DATA_WIDTH:0] a_real, a_imag, b_real, b_imag, c_real, c_imag, d_real, d_imag;
    reg stage2_valid;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            a_real <= 0; a_imag <= 0; b_real <= 0; b_imag <= 0;
            c_real <= 0; c_imag <= 0; d_real <= 0; d_imag <= 0;
            stage2_valid <= 1'b0;
        end else if (clk_en) begin
            a_real <= {x0_delayed_real[DATA_WIDTH-1], x0_delayed_real} + {x2p_real[DATA_WIDTH-1], x2p_real};
            a_imag <= {x0_delayed_imag[DATA_WIDTH-1], x0_delayed_imag} + {x2p_imag[DATA_WIDTH-1], x2p_imag};
            b_real <= {x0_delayed_real[DATA_WIDTH-1], x0_delayed_real} - {x2p_real[DATA_WIDTH-1], x2p_real};
            b_imag <= {x0_delayed_imag[DATA_WIDTH-1], x0_delayed_imag} - {x2p_imag[DATA_WIDTH-1], x2p_imag};
            c_real <= {x1p_real[DATA_WIDTH-1], x1p_real} + {x3p_real[DATA_WIDTH-1], x3p_real};
            c_imag <= {x1p_imag[DATA_WIDTH-1], x1p_imag} + {x3p_imag[DATA_WIDTH-1], x3p_imag};
            d_real <= {x1p_real[DATA_WIDTH-1], x1p_real} - {x3p_real[DATA_WIDTH-1], x3p_real};
            d_imag <= {x1p_imag[DATA_WIDTH-1], x1p_imag} - {x3p_imag[DATA_WIDTH-1], x3p_imag};
            stage2_valid <= mult1_valid;
        end
    end

    reg signed [OUTPUT_WIDTH-1:0] y0_real_reg, y0_imag_reg, y1_real_reg, y1_imag_reg;
    reg signed [OUTPUT_WIDTH-1:0] y2_real_reg, y2_imag_reg, y3_real_reg, y3_imag_reg;
    reg out_valid_reg;
    wire signed [OUTPUT_WIDTH-1:0] a_ext_real = {{(OUTPUT_WIDTH-DATA_WIDTH-1){a_real[DATA_WIDTH]}}, a_real};
    wire signed [OUTPUT_WIDTH-1:0] a_ext_imag = {{(OUTPUT_WIDTH-DATA_WIDTH-1){a_imag[DATA_WIDTH]}}, a_imag};
    wire signed [OUTPUT_WIDTH-1:0] b_ext_real = {{(OUTPUT_WIDTH-DATA_WIDTH-1){b_real[DATA_WIDTH]}}, b_real};
    wire signed [OUTPUT_WIDTH-1:0] b_ext_imag = {{(OUTPUT_WIDTH-DATA_WIDTH-1){b_imag[DATA_WIDTH]}}, b_imag};
    wire signed [OUTPUT_WIDTH-1:0] c_ext_real = {{(OUTPUT_WIDTH-DATA_WIDTH-1){c_real[DATA_WIDTH]}}, c_real};
    wire signed [OUTPUT_WIDTH-1:0] c_ext_imag = {{(OUTPUT_WIDTH-DATA_WIDTH-1){c_imag[DATA_WIDTH]}}, c_imag};
    wire signed [OUTPUT_WIDTH-1:0] d_ext_real = {{(OUTPUT_WIDTH-DATA_WIDTH-1){d_real[DATA_WIDTH]}}, d_real};
    wire signed [OUTPUT_WIDTH-1:0] d_ext_imag = {{(OUTPUT_WIDTH-DATA_WIDTH-1){d_imag[DATA_WIDTH]}}, d_imag};
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            y0_real_reg <= 0; y0_imag_reg <= 0; y1_real_reg <= 0; y1_imag_reg <= 0;
            y2_real_reg <= 0; y2_imag_reg <= 0; y3_real_reg <= 0; y3_imag_reg <= 0;
            out_valid_reg <= 1'b0;
        end else if (clk_en) begin
            y0_real_reg <= a_ext_real + c_ext_real;
            y0_imag_reg <= a_ext_imag + c_ext_imag;
            y1_real_reg <= b_ext_real + d_ext_imag;
            y1_imag_reg <= b_ext_imag - d_ext_real;
            y2_real_reg <= a_ext_real - c_ext_real;
            y2_imag_reg <= a_ext_imag - c_ext_imag;
            y3_real_reg <= b_ext_real - d_ext_imag;
            y3_imag_reg <= b_ext_imag + d_ext_real;
            out_valid_reg <= stage2_valid;
        end
    end

    assign y0_real = y0_real_reg; assign y0_imag = y0_imag_reg;
    assign y1_real = y1_real_reg; assign y1_imag = y1_imag_reg;
    assign y2_real = y2_real_reg; assign y2_imag = y2_imag_reg;
    assign y3_real = y3_real_reg; assign y3_imag = y3_imag_reg;
    assign out_valid = out_valid_reg;

endmodule
