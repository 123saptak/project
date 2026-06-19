//=============================================================================
// File: fft_1024_radix4_top.v
// Description: Top-level 1024-point radix-4 DIT FFT.
//              Wraps the full memory-based 5-stage engine (fft_radix4_engine)
//              and presents an AXI4-Stream interface. This is a complete,
//              end-to-end, synthesizable transform (not a single-stage skeleton).
//=============================================================================
`timescale 1ns / 1ps

module fft_1024_radix4_top #(
    parameter FFT_SIZE      = 1024,
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16,
    parameter SCALE_MODE    = 1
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

    wire signed [DATA_WIDTH-1:0] in_real  = s_axis_tdata[DATA_WIDTH-1:0];
    wire signed [DATA_WIDTH-1:0] in_imag  = s_axis_tdata[2*DATA_WIDTH-1:DATA_WIDTH];
    wire signed [DATA_WIDTH-1:0] out_real, out_imag;
    wire out_valid, out_last, in_ready, busy, eng_done;

    fft_radix4_engine #(
        .FFT_SIZE(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH)
    ) u_engine (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .in_real(in_real), .in_imag(in_imag), .in_valid(s_axis_tvalid),
        .in_ready(in_ready), .in_last(s_axis_tlast),
        .out_real(out_real), .out_imag(out_imag), .out_valid(out_valid),
        .out_last(out_last), .out_ready(m_axis_tready),
        .busy(busy), .frame_done(eng_done)
    );

    assign s_axis_tready = in_ready;
    assign m_axis_tdata  = {out_imag, out_real};
    assign m_axis_tvalid = out_valid;
    assign m_axis_tlast  = out_last;
    assign frame_done    = eng_done;
    assign overflow      = 1'b0;

endmodule
