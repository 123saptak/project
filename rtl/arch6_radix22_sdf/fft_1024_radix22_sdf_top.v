//=============================================================================
// File: fft_1024_radix22_sdf_top.v
// Description: 1024-point radix-2^2 Single-path Delay-Feedback (SDF) DIT FFT.
//
//   Architecture: a continuous-streaming single-path pipeline. The 10 radix-2
//   columns of a 1024-point FFT are grouped into 5 radix-2^2 units. Each unit
//   contains two SDF butterflies (Type-I + Type-II with trivial -j) and ONE
//   nontrivial complex multiplier. Net result: radix-4 multiplier count with
//   radix-2 butterfly/control simplicity, 1 sample/cycle throughput.
//
//   Throughput : 1 complex sample per cycle (after pipeline fill).
//   Latency    : ~N cycles (sum of feedback depths) + per-unit pipe latency.
//   Output     : bit-reversed order (typical for SDF); a reorder buffer can be
//                appended if natural order is required.
//=============================================================================
`timescale 1ns / 1ps

module fft_1024_radix22_sdf_top #(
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
    localparam NUM_UNITS = $clog2(FFT_SIZE) / 2;  // 5 for N=1024
    localparam IW = $clog2(FFT_SIZE);

    // Free-running sample index within the frame (drives all stage controls).
    reg [IW-1:0] sample_idx;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) sample_idx <= 0;
        else if (clk_en && s_axis_tvalid) begin
            if (sample_idx == FFT_SIZE-1) sample_idx <= 0;
            else sample_idx <= sample_idx + 1'b1;
        end
    end

    // Inter-unit streaming buses
    wire signed [DATA_WIDTH-1:0] r [0:NUM_UNITS];
    wire signed [DATA_WIDTH-1:0] i [0:NUM_UNITS];
    wire                         v [0:NUM_UNITS];

    assign r[0] = s_axis_tdata[DATA_WIDTH-1:0];
    assign i[0] = s_axis_tdata[2*DATA_WIDTH-1:DATA_WIDTH];
    assign v[0] = s_axis_tvalid;

    genvar u;
    generate
        for (u = 0; u < NUM_UNITS; u = u + 1) begin : gen_units
            sdf_stage_radix22 #(
                .N(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH), .UNIT_IDX(u)
            ) u_unit (
                .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
                .in_real(r[u]), .in_imag(i[u]), .in_valid(v[u]),
                .sample_idx(sample_idx),
                .out_real(r[u+1]), .out_imag(i[u+1]), .out_valid(v[u+1]));
        end
    endgenerate

    // Output stream
    assign m_axis_tdata  = {i[NUM_UNITS], r[NUM_UNITS]};
    assign m_axis_tvalid = v[NUM_UNITS];
    assign s_axis_tready = m_axis_tready;     // single-path: backpressure passes through
    assign m_axis_tlast  = s_axis_tlast;      // tlast propagates with the stream framing
    assign frame_done    = v[NUM_UNITS] & m_axis_tlast;
    assign overflow      = 1'b0;
endmodule
