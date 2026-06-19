//=============================================================================
// File: sdf_stage_radix22.v
// Description: One radix-2^2 SDF unit = two cascaded SDF sub-stages (Type-I
//              then Type-II) followed by a SINGLE nontrivial complex multiply.
//
//   A radix-2^2 unit consumes two FFT "columns" (stages s and s+1) but uses
//   only one general multiplier, because the radix-2^2 decomposition turns the
//   intermediate twiddle into the trivial -j handled inside bf_sdf_type2.
//
//   Parameters:
//     N        : transform size (for twiddle ROM addressing)
//     UNIT_IDX : which radix-2^2 unit this is (0..NUM_UNITS-1), determines the
//                feedback depths and the twiddle stride.
//
//   Feedback depths for unit u (0-based), N = 1024:
//     type1 depth = N >> (4*u + 1)
//     type2 depth = N >> (4*u + 2)
//=============================================================================
`timescale 1ns / 1ps

module sdf_stage_radix22 #(
    parameter N             = 1024,
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16,
    parameter UNIT_IDX      = 0
)(
    input  wire                          clk,
    input  wire                          rst_n,
    input  wire                          clk_en,
    input  wire signed [DATA_WIDTH-1:0]  in_real,
    input  wire signed [DATA_WIDTH-1:0]  in_imag,
    input  wire                          in_valid,
    input  wire [$clog2(N)-1:0]          sample_idx, // running index within frame
    output wire signed [DATA_WIDTH-1:0]  out_real,
    output wire signed [DATA_WIDTH-1:0]  out_imag,
    output wire                          out_valid
);
    localparam D1 = N >> (4*UNIT_IDX + 1);   // type-1 feedback depth
    localparam D2 = N >> (4*UNIT_IDX + 2);   // type-2 feedback depth

    // Control bits derived from the sample index.
    //  - type-1 butterflies on the second half of each 2*D1 block: bit log2(D1)
    //  - type-2 butterflies on the second half of each 2*D2 block: bit log2(D2)
    //  - apply -j on the second quarter of the type-2 block.
    localparam B1 = (D1 <= 1) ? 0 : $clog2(D1);
    localparam B2 = (D2 <= 1) ? 0 : $clog2(D2);

    wire sel1     = sample_idx[B1];
    wire sel2     = sample_idx[B2];
    wire apply_mj = sel2 & sample_idx[B2-1]; // second quarter within the block

    // ---- Sub-stage 1: Type-I SDF butterfly ----
    wire signed [DATA_WIDTH-1:0] s1_r, s1_i; wire s1_v;
    bf_sdf_type1 #(.DATA_WIDTH(DATA_WIDTH), .FB_DEPTH(D1)) u_bf1 (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en), .sel(sel1),
        .in_real(in_real), .in_imag(in_imag), .in_valid(in_valid),
        .out_real(s1_r), .out_imag(s1_i), .out_valid(s1_v));

    // ---- Sub-stage 2: Type-II SDF butterfly (with trivial -j) ----
    wire signed [DATA_WIDTH-1:0] s2_r, s2_i; wire s2_v;
    bf_sdf_type2 #(.DATA_WIDTH(DATA_WIDTH), .FB_DEPTH(D2)) u_bf2 (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en), .sel(sel2), .apply_mj(apply_mj),
        .in_real(s1_r), .in_imag(s1_i), .in_valid(s1_v),
        .out_real(s2_r), .out_imag(s2_i), .out_valid(s2_v));

    // ---- Single nontrivial complex multiply for this radix-2^2 unit ----
    // Twiddle address derived from the sample index and the unit's stride.
    // For unit u the multiplier applies W_N^(k) where k advances every sample
    // within the post-butterfly block; stride = 4^u groups.
    localparam STRIDE = (1 << (2*UNIT_IDX));
    wire [$clog2(N)-1:0] tw_addr = (sample_idx * STRIDE) & (N-1);

    wire signed [TWIDDLE_WIDTH-1:0] tw_r, tw_i;
    twiddle_rom #(.FFT_SIZE(N), .TWIDDLE_WIDTH(TWIDDLE_WIDTH)) u_rom (
        .clk(clk), .clk_en(clk_en), .addr(tw_addr), .tw_real(tw_r), .tw_imag(tw_i));

    // Align the data to the 1-cycle ROM read latency.
    reg signed [DATA_WIDTH-1:0] s2_r_d, s2_i_d; reg s2_v_d;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin s2_r_d<=0; s2_i_d<=0; s2_v_d<=1'b0; end
        else if (clk_en) begin s2_r_d<=s2_r; s2_i_d<=s2_i; s2_v_d<=s2_v; end
    end

    complex_multiplier #(.DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH),
        .OUTPUT_WIDTH(DATA_WIDTH), .PIPELINE_DEPTH(3), .ROUNDING_MODE(2'b01), .OVERFLOW_MODE(1'b1)) u_mult (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .data_real(s2_r_d), .data_imag(s2_i_d), .data_valid(s2_v_d),
        .twiddle_real(tw_r), .twiddle_imag(tw_i),
        .result_real(out_real), .result_imag(out_imag), .result_valid(out_valid), .overflow());
endmodule
