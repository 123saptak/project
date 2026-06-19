//=============================================================================
// File: fft_arch_config.v
// Description: Architecture configuration and information module
//=============================================================================
`timescale 1ns / 1ps

module fft_arch_config #(
    parameter FFT_SIZE = 1024
)(
    input  wire [2:0]   arch_sel,
    output reg  [127:0] arch_name,
    output reg  [3:0]   num_stages,
    output reg  [15:0]  complex_mults,
    output reg  [15:0]  complex_adds,
    output reg  [7:0]   expected_sqnr,
    output reg  [7:0]   latency_cycles,
    output reg  [7:0]   area_factor,
    output reg  [7:0]   power_factor,
    output reg  [31:0]  features
);
    localparam FEAT_EXACT_MULT    = 32'h0000_0001;
    localparam FEAT_APPROX_MULT   = 32'h0000_0002;
    localparam FEAT_KARATSUBA     = 32'h0000_0004;
    localparam FEAT_SPLIT_RADIX   = 32'h0000_0008;
    localparam FEAT_RADIX4        = 32'h0000_0010;
    localparam FEAT_LOW_LATENCY   = 32'h0000_0020;
    localparam FEAT_LOW_POWER     = 32'h0000_0040;
    localparam FEAT_HIGH_ACCURACY = 32'h0000_0080;

    always @(*) begin
        case (arch_sel)
            3'd0: begin
                arch_name = "Radix2-Pipeline "; num_stages = 4'd10;
                complex_mults = 16'd5120; complex_adds = 16'd10240;
                expected_sqnr = 8'd65; latency_cycles = 8'd107;
                area_factor = 8'd100; power_factor = 8'd100;
                features = FEAT_EXACT_MULT | FEAT_HIGH_ACCURACY;
            end
            3'd1: begin
                arch_name = "Approximate-FFT "; num_stages = 4'd10;
                complex_mults = 16'd5120; complex_adds = 16'd10240;
                expected_sqnr = 8'd50; latency_cycles = 8'd100;
                area_factor = 8'd60; power_factor = 8'd67;
                features = FEAT_APPROX_MULT | FEAT_LOW_POWER;
            end
            3'd2: begin
                arch_name = "SplitRadix-Exact"; num_stages = 4'd10;
                complex_mults = 16'd3480; complex_adds = 16'd10240;
                expected_sqnr = 8'd65; latency_cycles = 8'd110;
                area_factor = 8'd85; power_factor = 8'd80;
                features = FEAT_EXACT_MULT | FEAT_SPLIT_RADIX | FEAT_HIGH_ACCURACY;
            end
            3'd3: begin
                arch_name = "SplitRdx-Karatsu"; num_stages = 4'd10;
                complex_mults = 16'd2610; complex_adds = 16'd12800;
                expected_sqnr = 8'd60; latency_cycles = 8'd115;
                area_factor = 8'd75; power_factor = 8'd70;
                features = FEAT_KARATSUBA | FEAT_SPLIT_RADIX;
            end
            3'd4: begin
                arch_name = "Radix4-FFT      "; num_stages = 4'd5;
                complex_mults = 16'd3840; complex_adds = 16'd10240;
                expected_sqnr = 8'd65; latency_cycles = 8'd60;
                area_factor = 8'd95; power_factor = 8'd90;
                features = FEAT_EXACT_MULT | FEAT_RADIX4 | FEAT_LOW_LATENCY | FEAT_HIGH_ACCURACY;
            end
            default: begin
                arch_name = "Unknown         "; num_stages = 4'd0;
                complex_mults = 16'd0; complex_adds = 16'd0;
                expected_sqnr = 8'd0; latency_cycles = 8'd0;
                area_factor = 8'd0; power_factor = 8'd0; features = 32'd0;
            end
        endcase
    end
endmodule
