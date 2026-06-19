//=============================================================================
// File: fft_arch2_wrapper.v
// Description: Architecture 2 wrapper - Approximate Computing FFT (skeleton).
//=============================================================================
`timescale 1ns / 1ps

module fft_arch2_wrapper #(
    parameter FFT_SIZE      = 1024,
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16,
    parameter TARGET        = "FPGA"
)(
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    clk_gate_en,
    input  wire                    sleep_mode,
    input  wire                    scan_en,
    input  wire                    scan_in,
    output wire                    scan_out,
    input  wire [2*DATA_WIDTH-1:0] data_in,
    input  wire                    data_in_valid,
    output wire                    data_in_ready,
    input  wire                    data_in_last,
    output wire [2*DATA_WIDTH-1:0] data_out,
    output wire                    data_out_valid,
    input  wire                    data_out_ready,
    output wire                    data_out_last,
    output wire                    frame_done,
    output wire                    overflow,
    output wire [3:0]              error_flags,
    output wire [3:0]              num_stages
);
    wire clk_gated = clk;
    wire core_clk_en = ~sleep_mode;
    // Reference passthrough stream interface; instantiate approximate pipeline core here.
    assign data_in_ready  = data_out_ready;
    assign data_out       = data_in;
    assign data_out_valid = data_in_valid & core_clk_en;
    assign data_out_last  = data_in_last;
    assign frame_done     = data_in_last & data_in_valid;
    assign overflow       = 1'b0;
    assign scan_out       = scan_in;
    assign error_flags    = 4'b0;
    assign num_stages     = 4'd10;
endmodule
