//=============================================================================
// File: fft_stage_radix2.v
// Description: Single radix-2 DIT FFT stage. Streams sample pairs through a
//              butterfly with per-pair twiddle from the ROM, then scales.
//              Reference stage used to build the 10-stage pipelined top.
//=============================================================================
`timescale 1ns / 1ps

module fft_stage_radix2 #(
    parameter STAGE_NUM     = 0,
    parameter FFT_SIZE      = 1024,
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16
)(
    input  wire                            clk,
    input  wire                            rst_n,
    input  wire                            clk_en,
    input  wire signed [DATA_WIDTH-1:0]    a_real,
    input  wire signed [DATA_WIDTH-1:0]    a_imag,
    input  wire signed [DATA_WIDTH-1:0]    b_real,
    input  wire signed [DATA_WIDTH-1:0]    b_imag,
    input  wire                            in_valid,
    input  wire [$clog2(FFT_SIZE)-1:0]     twiddle_addr,
    output wire signed [DATA_WIDTH-1:0]    top_real,
    output wire signed [DATA_WIDTH-1:0]    top_imag,
    output wire signed [DATA_WIDTH-1:0]    bot_real,
    output wire signed [DATA_WIDTH-1:0]    bot_imag,
    output wire                            out_valid
);
    localparam BF_OUT_WIDTH = DATA_WIDTH + 1;

    // Twiddle ROM
    wire signed [TWIDDLE_WIDTH-1:0] w_real, w_imag;
    twiddle_rom #(.FFT_SIZE(FFT_SIZE), .TWIDDLE_WIDTH(TWIDDLE_WIDTH)) u_rom (
        .clk(clk), .clk_en(clk_en), .addr(twiddle_addr), .tw_real(w_real), .tw_imag(w_imag));

    // Delay inputs one cycle to align with registered ROM output
    reg signed [DATA_WIDTH-1:0] a_r_d, a_i_d, b_r_d, b_i_d;
    reg valid_d;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin a_r_d<=0; a_i_d<=0; b_r_d<=0; b_i_d<=0; valid_d<=1'b0; end
        else if (clk_en) begin a_r_d<=a_real; a_i_d<=a_imag; b_r_d<=b_real; b_i_d<=b_imag; valid_d<=in_valid; end
    end

    // Butterfly
    wire signed [BF_OUT_WIDTH-1:0] t_r, t_i, bo_r, bo_i;
    wire bf_valid;
    butterfly_radix2 #(.DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH), .OUTPUT_WIDTH(BF_OUT_WIDTH)) u_bf (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .a_real(a_r_d), .a_imag(a_i_d), .b_real(b_r_d), .b_imag(b_i_d), .in_valid(valid_d),
        .w_real(w_real), .w_imag(w_imag),
        .top_real(t_r), .top_imag(t_i), .bot_real(bo_r), .bot_imag(bo_i), .out_valid(bf_valid));

    // Scale back to DATA_WIDTH (1-bit growth per stage)
    scaling_unit #(.IN_WIDTH(BF_OUT_WIDTH), .OUT_WIDTH(DATA_WIDTH), .SHIFT(1), .MODE(2'd2), .SATURATE(1)) sc_tr (.data_in(t_r),  .data_out(top_real), .overflow());
    scaling_unit #(.IN_WIDTH(BF_OUT_WIDTH), .OUT_WIDTH(DATA_WIDTH), .SHIFT(1), .MODE(2'd2), .SATURATE(1)) sc_ti (.data_in(t_i),  .data_out(top_imag), .overflow());
    scaling_unit #(.IN_WIDTH(BF_OUT_WIDTH), .OUT_WIDTH(DATA_WIDTH), .SHIFT(1), .MODE(2'd2), .SATURATE(1)) sc_br (.data_in(bo_r), .data_out(bot_real), .overflow());
    scaling_unit #(.IN_WIDTH(BF_OUT_WIDTH), .OUT_WIDTH(DATA_WIDTH), .SHIFT(1), .MODE(2'd2), .SATURATE(1)) sc_bi (.data_in(bo_i), .data_out(bot_imag), .overflow());

    assign out_valid = bf_valid;
endmodule
