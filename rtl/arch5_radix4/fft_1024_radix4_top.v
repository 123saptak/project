//=============================================================================
// File: fft_1024_radix4_top.v
// Description: Top-level 1024-point radix-4 DIT FFT (5 stages)
// NOTE: This reference top instantiates stage 0 + reorder. Extend with
//       additional fft_stage_radix4 instances (stages 1-4) for full pipeline.
//=============================================================================
`timescale 1ns / 1ps

module fft_1024_radix4_top #(
    parameter FFT_SIZE      = 1024,
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16,
    parameter SCALE_MODE    = 1
)(
    input  wire                          clk,
    input  wire                          rst_n,
    input  wire                          clk_en,
    input  wire [2*DATA_WIDTH-1:0]       s_axis_tdata,
    input  wire                          s_axis_tvalid,
    output wire                          s_axis_tready,
    input  wire                          s_axis_tlast,
    output wire [2*DATA_WIDTH-1:0]       m_axis_tdata,
    output wire                          m_axis_tvalid,
    input  wire                          m_axis_tready,
    output wire                          m_axis_tlast,
    output wire                          frame_done,
    output wire                          overflow
);

    localparam INTERNAL_WIDTH = DATA_WIDTH + 2;

    wire [2*DATA_WIDTH-1:0] dr_data_out;
    wire dr_valid, dr_last, dr_ready;
    bit_reversal #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(2*DATA_WIDTH), .MODE("INPUT")) u_input_dr (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .data_in(s_axis_tdata), .in_valid(s_axis_tvalid), .in_last(s_axis_tlast), .in_ready(dr_ready),
        .data_out(dr_data_out), .out_valid(dr_valid), .out_last(dr_last), .out_ready(1'b1));
    assign s_axis_tready = dr_ready;

    wire [2*DATA_WIDTH-1:0] x0_reord, x1_reord, x2_reord, x3_reord;
    wire reord_valid, reord_sof, reord_eof;
    reg [$clog2(FFT_SIZE)-1:0] input_cnt;
    wire input_sof = (input_cnt == 0) && dr_valid;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) input_cnt <= 0;
        else if (clk_en && dr_valid) begin
            if (input_cnt == FFT_SIZE - 1) input_cnt <= 0; else input_cnt <= input_cnt + 1'b1;
        end
    end
    radix4_reorder #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(2*DATA_WIDTH), .STAGE_NUM(0)) u_input_reorder (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .data_in(dr_data_out), .in_valid(dr_valid), .in_sof(input_sof), .in_eof(dr_last), .in_ready(),
        .x0_out(x0_reord), .x1_out(x1_reord), .x2_out(x2_reord), .x3_out(x3_reord),
        .out_valid(reord_valid), .out_sof(reord_sof), .out_eof(reord_eof));

    wire signed [DATA_WIDTH-1:0] x0_real = x0_reord[DATA_WIDTH-1:0];
    wire signed [DATA_WIDTH-1:0] x0_imag = x0_reord[2*DATA_WIDTH-1:DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] x1_real = x1_reord[DATA_WIDTH-1:0];
    wire signed [DATA_WIDTH-1:0] x1_imag = x1_reord[2*DATA_WIDTH-1:DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] x2_real = x2_reord[DATA_WIDTH-1:0];
    wire signed [DATA_WIDTH-1:0] x2_imag = x2_reord[2*DATA_WIDTH-1:DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] x3_real = x3_reord[DATA_WIDTH-1:0];
    wire signed [DATA_WIDTH-1:0] x3_imag = x3_reord[2*DATA_WIDTH-1:DATA_WIDTH];

    wire signed [INTERNAL_WIDTH-1:0] s0_y0_real, s0_y0_imag, s0_y1_real, s0_y1_imag;
    wire signed [INTERNAL_WIDTH-1:0] s0_y2_real, s0_y2_imag, s0_y3_real, s0_y3_imag;
    wire s0_valid, s0_sof, s0_eof;
    fft_stage_radix4 #(.STAGE_NUM(0), .FFT_SIZE(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH)) u_stage0 (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .x0_in_real(x0_real), .x0_in_imag(x0_imag), .x1_in_real(x1_real), .x1_in_imag(x1_imag),
        .x2_in_real(x2_real), .x2_in_imag(x2_imag), .x3_in_real(x3_real), .x3_in_imag(x3_imag),
        .in_valid(reord_valid), .in_sof(reord_sof), .in_eof(reord_eof),
        .y0_out_real(s0_y0_real), .y0_out_imag(s0_y0_imag), .y1_out_real(s0_y1_real), .y1_out_imag(s0_y1_imag),
        .y2_out_real(s0_y2_real), .y2_out_imag(s0_y2_imag), .y3_out_real(s0_y3_real), .y3_out_imag(s0_y3_imag),
        .out_valid(s0_valid), .out_sof(s0_sof), .out_eof(s0_eof));

    wire signed [DATA_WIDTH-1:0] sc_y0_real = s0_y0_real[INTERNAL_WIDTH-1:INTERNAL_WIDTH-DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] sc_y0_imag = s0_y0_imag[INTERNAL_WIDTH-1:INTERNAL_WIDTH-DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] sc_y1_real = s0_y1_real[INTERNAL_WIDTH-1:INTERNAL_WIDTH-DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] sc_y1_imag = s0_y1_imag[INTERNAL_WIDTH-1:INTERNAL_WIDTH-DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] sc_y2_real = s0_y2_real[INTERNAL_WIDTH-1:INTERNAL_WIDTH-DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] sc_y2_imag = s0_y2_imag[INTERNAL_WIDTH-1:INTERNAL_WIDTH-DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] sc_y3_real = s0_y3_real[INTERNAL_WIDTH-1:INTERNAL_WIDTH-DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] sc_y3_imag = s0_y3_imag[INTERNAL_WIDTH-1:INTERNAL_WIDTH-DATA_WIDTH];

    wire signed [DATA_WIDTH-1:0] final_out_real, final_out_imag;
    wire final_valid, final_sof, final_eof;
    radix4_output_reorder #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH)) u_output_reorder (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .y0_in_real(sc_y0_real), .y0_in_imag(sc_y0_imag), .y1_in_real(sc_y1_real), .y1_in_imag(sc_y1_imag),
        .y2_in_real(sc_y2_real), .y2_in_imag(sc_y2_imag), .y3_in_real(sc_y3_real), .y3_in_imag(sc_y3_imag),
        .in_valid(s0_valid), .in_sof(s0_sof), .in_eof(s0_eof),
        .data_out_real(final_out_real), .data_out_imag(final_out_imag),
        .out_valid(final_valid), .out_sof(final_sof), .out_eof(final_eof), .out_ready(m_axis_tready));

    assign m_axis_tdata = {final_out_imag, final_out_real};
    assign m_axis_tvalid = final_valid;
    assign m_axis_tlast = final_eof;
    assign frame_done = final_eof && final_valid;
    assign overflow = 1'b0;

endmodule
