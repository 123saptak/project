//=============================================================================
// File: fft_arch1_wrapper.v
// Description: Architecture 1 wrapper - Radix-2 fully pipelined FFT
//              (Skeleton wrapper exposing the common interface used by the
//               master wrapper; instantiate fft_1024_pipelined_top as core.)
//=============================================================================
`timescale 1ns / 1ps

module fft_arch1_wrapper #(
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
    wire clk_gated;
    wire core_clk_en;
    generate
        if (TARGET == "ASIC") begin : gen_asic
            reg clk_en_latched;
            always @(clk or clk_gate_en or sleep_mode)
                if (!clk) clk_en_latched <= clk_gate_en & ~sleep_mode;
            assign clk_gated = clk & clk_en_latched;
            assign core_clk_en = 1'b1;
        end else begin : gen_fpga
            assign clk_gated = clk;
            assign core_clk_en = ~sleep_mode;
        end
    endgenerate

    fft_1024_pipelined_top #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH)) u_fft_core (
        .clk(clk_gated), .rst_n(rst_n), .clk_en(core_clk_en),
        .s_axis_tdata(data_in), .s_axis_tvalid(data_in_valid), .s_axis_tready(data_in_ready), .s_axis_tlast(data_in_last),
        .m_axis_tdata(data_out), .m_axis_tvalid(data_out_valid), .m_axis_tready(data_out_ready), .m_axis_tlast(data_out_last),
        .frame_done(frame_done), .overflow(overflow));

    assign scan_out = scan_in;
    assign error_flags = {3'b000, overflow};
    assign num_stages = 4'd10;
endmodule
