//=============================================================================
// File: fft_stage_radix4.v
// Description: Single stage of radix-4 FFT (N/4 butterflies per stage)
//=============================================================================
`timescale 1ns / 1ps

module fft_stage_radix4 #(
    parameter STAGE_NUM     = 0,
    parameter FFT_SIZE      = 1024,
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16
)(
    input  wire                          clk,
    input  wire                          rst_n,
    input  wire                          clk_en,
    input  wire signed [DATA_WIDTH-1:0]  x0_in_real,
    input  wire signed [DATA_WIDTH-1:0]  x0_in_imag,
    input  wire signed [DATA_WIDTH-1:0]  x1_in_real,
    input  wire signed [DATA_WIDTH-1:0]  x1_in_imag,
    input  wire signed [DATA_WIDTH-1:0]  x2_in_real,
    input  wire signed [DATA_WIDTH-1:0]  x2_in_imag,
    input  wire signed [DATA_WIDTH-1:0]  x3_in_real,
    input  wire signed [DATA_WIDTH-1:0]  x3_in_imag,
    input  wire                          in_valid,
    input  wire                          in_sof,
    input  wire                          in_eof,
    output wire signed [DATA_WIDTH+1:0]  y0_out_real,
    output wire signed [DATA_WIDTH+1:0]  y0_out_imag,
    output wire signed [DATA_WIDTH+1:0]  y1_out_real,
    output wire signed [DATA_WIDTH+1:0]  y1_out_imag,
    output wire signed [DATA_WIDTH+1:0]  y2_out_real,
    output wire signed [DATA_WIDTH+1:0]  y2_out_imag,
    output wire signed [DATA_WIDTH+1:0]  y3_out_real,
    output wire signed [DATA_WIDTH+1:0]  y3_out_imag,
    output wire                          out_valid,
    output wire                          out_sof,
    output wire                          out_eof
);

    localparam BUTTERFLIES = FFT_SIZE / 4;
    localparam OUTPUT_WIDTH = DATA_WIDTH + 2;

    reg [$clog2(BUTTERFLIES)-1:0] bf_count;
    reg frame_active;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin bf_count <= 0; frame_active <= 1'b0; end
        else if (clk_en) begin
            if (in_sof && in_valid) begin bf_count <= 1; frame_active <= 1'b1; end
            else if (in_valid && frame_active) begin
                if (bf_count == BUTTERFLIES - 1) bf_count <= 0; else bf_count <= bf_count + 1'b1;
            end
            if (in_eof && in_valid) frame_active <= 1'b0;
        end
    end

    wire [$clog2(FFT_SIZE)-1:0] twiddle_k;
    generate
        if (STAGE_NUM == 0) begin : gen_stage0_twiddle
            assign twiddle_k = bf_count;
        end else begin : gen_other_twiddle
            wire [$clog2(BUTTERFLIES)-1:0] group_size = BUTTERFLIES >> (2 * STAGE_NUM);
            wire [$clog2(BUTTERFLIES)-1:0] bf_in_group = bf_count & (group_size - 1);
            assign twiddle_k = bf_in_group << (2 * STAGE_NUM);
        end
    endgenerate

    wire signed [TWIDDLE_WIDTH-1:0] w1_real, w1_imag, w2_real, w2_imag, w3_real, w3_imag;
    wire twiddle_valid;
    twiddle_gen_radix4 #(.FFT_SIZE(FFT_SIZE), .TWIDDLE_WIDTH(TWIDDLE_WIDTH)) u_twiddle_gen (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en), .k_index(twiddle_k), .index_valid(in_valid),
        .w1_real(w1_real), .w1_imag(w1_imag), .w2_real(w2_real), .w2_imag(w2_imag),
        .w3_real(w3_real), .w3_imag(w3_imag), .twiddle_valid(twiddle_valid));

    localparam TWIDDLE_LATENCY = 3;
    reg signed [DATA_WIDTH-1:0] x0_real_d[0:TWIDDLE_LATENCY-1], x0_imag_d[0:TWIDDLE_LATENCY-1];
    reg signed [DATA_WIDTH-1:0] x1_real_d[0:TWIDDLE_LATENCY-1], x1_imag_d[0:TWIDDLE_LATENCY-1];
    reg signed [DATA_WIDTH-1:0] x2_real_d[0:TWIDDLE_LATENCY-1], x2_imag_d[0:TWIDDLE_LATENCY-1];
    reg signed [DATA_WIDTH-1:0] x3_real_d[0:TWIDDLE_LATENCY-1], x3_imag_d[0:TWIDDLE_LATENCY-1];
    reg [TWIDDLE_LATENCY-1:0] valid_d;
    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < TWIDDLE_LATENCY; i = i + 1) begin
                x0_real_d[i] <= 0; x0_imag_d[i] <= 0; x1_real_d[i] <= 0; x1_imag_d[i] <= 0;
                x2_real_d[i] <= 0; x2_imag_d[i] <= 0; x3_real_d[i] <= 0; x3_imag_d[i] <= 0;
            end
            valid_d <= 0;
        end else if (clk_en) begin
            x0_real_d[0] <= x0_in_real; x0_imag_d[0] <= x0_in_imag;
            x1_real_d[0] <= x1_in_real; x1_imag_d[0] <= x1_in_imag;
            x2_real_d[0] <= x2_in_real; x2_imag_d[0] <= x2_in_imag;
            x3_real_d[0] <= x3_in_real; x3_imag_d[0] <= x3_in_imag;
            valid_d[0] <= in_valid;
            for (i = 1; i < TWIDDLE_LATENCY; i = i + 1) begin
                x0_real_d[i] <= x0_real_d[i-1]; x0_imag_d[i] <= x0_imag_d[i-1];
                x1_real_d[i] <= x1_real_d[i-1]; x1_imag_d[i] <= x1_imag_d[i-1];
                x2_real_d[i] <= x2_real_d[i-1]; x2_imag_d[i] <= x2_imag_d[i-1];
                x3_real_d[i] <= x3_real_d[i-1]; x3_imag_d[i] <= x3_imag_d[i-1];
                valid_d[i] <= valid_d[i-1];
            end
        end
    end

    butterfly_radix4 #(.DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH), .OUTPUT_WIDTH(OUTPUT_WIDTH)) u_butterfly (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .x0_real(x0_real_d[TWIDDLE_LATENCY-1]), .x0_imag(x0_imag_d[TWIDDLE_LATENCY-1]),
        .x1_real(x1_real_d[TWIDDLE_LATENCY-1]), .x1_imag(x1_imag_d[TWIDDLE_LATENCY-1]),
        .x2_real(x2_real_d[TWIDDLE_LATENCY-1]), .x2_imag(x2_imag_d[TWIDDLE_LATENCY-1]),
        .x3_real(x3_real_d[TWIDDLE_LATENCY-1]), .x3_imag(x3_imag_d[TWIDDLE_LATENCY-1]),
        .in_valid(valid_d[TWIDDLE_LATENCY-1]),
        .w1_real(w1_real), .w1_imag(w1_imag), .w2_real(w2_real), .w2_imag(w2_imag),
        .w3_real(w3_real), .w3_imag(w3_imag),
        .y0_real(y0_out_real), .y0_imag(y0_out_imag), .y1_real(y1_out_real), .y1_imag(y1_out_imag),
        .y2_real(y2_out_real), .y2_imag(y2_out_imag), .y3_real(y3_out_real), .y3_imag(y3_out_imag),
        .out_valid(out_valid));

    localparam TOTAL_LATENCY = TWIDDLE_LATENCY + 6;
    reg [TOTAL_LATENCY-1:0] sof_pipe, eof_pipe;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin sof_pipe <= 0; eof_pipe <= 0; end
        else if (clk_en) begin
            sof_pipe <= {sof_pipe[TOTAL_LATENCY-2:0], in_sof & in_valid};
            eof_pipe <= {eof_pipe[TOTAL_LATENCY-2:0], in_eof & in_valid};
        end
    end
    assign out_sof = sof_pipe[TOTAL_LATENCY-1];
    assign out_eof = eof_pipe[TOTAL_LATENCY-1];

endmodule
