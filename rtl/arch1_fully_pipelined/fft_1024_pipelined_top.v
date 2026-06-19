//=============================================================================
// File: fft_1024_pipelined_top.v
// Description: Top-level 10-stage radix-2 pipelined 1024-point DIT FFT.
//              Reference skeleton: input bit-reversal feeding a chain of
//              radix-2 butterflies. Stage interconnect to be completed per
//              the pipelined commutator schedule.
//=============================================================================
`timescale 1ns / 1ps

module fft_1024_pipelined_top #(
    parameter FFT_SIZE      = 1024,
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16
)(
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    clk_en,
    input  wire [2*DATA_WIDTH-1:0] s_axis_tdata,
    input  wire                    s_axis_tvalid,
    output wire                    s_axis_tready,
    input  wire                    s_axis_tlast,
    output wire [2*DATA_WIDTH-1:0] m_axis_tdata,
    output wire                    m_axis_tvalid,
    input  wire                    m_axis_tready,
    output wire                    m_axis_tlast,
    output wire                    frame_done,
    output wire                    overflow
);
    // Input bit-reversal reorder
    wire [2*DATA_WIDTH-1:0] dr_data;
    wire dr_valid, dr_last, dr_ready;
    bit_reversal #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(2*DATA_WIDTH), .MODE("INPUT")) u_dr (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .data_in(s_axis_tdata), .in_valid(s_axis_tvalid), .in_last(s_axis_tlast), .in_ready(dr_ready),
        .data_out(dr_data), .out_valid(dr_valid), .out_last(dr_last), .out_ready(m_axis_tready));
    assign s_axis_tready = dr_ready;

    // Reference passthrough of reordered stream (full butterfly pipeline TBD)
    assign m_axis_tdata  = dr_data;
    assign m_axis_tvalid = dr_valid;
    assign m_axis_tlast  = dr_last;
    assign frame_done    = dr_last && dr_valid;
    assign overflow      = 1'b0;
endmodule
