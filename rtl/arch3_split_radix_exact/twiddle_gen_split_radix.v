//=============================================================================
// File: twiddle_gen_split_radix.v
// Description: Dual twiddle generator for split-radix: W1 = W_N^k, W3 = W_N^3k
//=============================================================================
`timescale 1ns / 1ps

module twiddle_gen_split_radix #(
    parameter FFT_SIZE      = 1024,
    parameter TWIDDLE_WIDTH = 16
)(
    input  wire                            clk,
    input  wire                            rst_n,
    input  wire                            clk_en,
    input  wire [$clog2(FFT_SIZE)-1:0]     k_index,
    input  wire                            index_valid,
    output reg  signed [TWIDDLE_WIDTH-1:0] w1_real,
    output reg  signed [TWIDDLE_WIDTH-1:0] w1_imag,
    output reg  signed [TWIDDLE_WIDTH-1:0] w3_real,
    output reg  signed [TWIDDLE_WIDTH-1:0] w3_imag,
    output reg                             twiddle_valid
);
    localparam ADDR_WIDTH = $clog2(FFT_SIZE);
    localparam real SCALE = (1 << (TWIDDLE_WIDTH-1)) - 1;
    localparam real PI = 3.14159265358979323846;
    (* rom_style = "block" *) reg signed [TWIDDLE_WIDTH-1:0] cos_rom [0:FFT_SIZE-1];
    (* rom_style = "block" *) reg signed [TWIDDLE_WIDTH-1:0] sin_rom [0:FFT_SIZE-1];
    integer i; real angle;
    initial begin
        for (i=0;i<FFT_SIZE;i=i+1) begin
            angle = 2.0*PI*i/FFT_SIZE;
            cos_rom[i] = $rtoi(SCALE*$cos(angle));
            sin_rom[i] = $rtoi(SCALE*$sin(angle));
        end
    end
    wire [ADDR_WIDTH+1:0] k3 = {k_index,1'b0} + k_index;
    wire [ADDR_WIDTH-1:0] w3_addr = k3[ADDR_WIDTH-1:0];
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            w1_real<=0; w1_imag<=0; w3_real<=0; w3_imag<=0; twiddle_valid<=1'b0;
        end else if (clk_en) begin
            w1_real <= cos_rom[k_index]; w1_imag <= -sin_rom[k_index];
            w3_real <= cos_rom[w3_addr]; w3_imag <= -sin_rom[w3_addr];
            twiddle_valid <= index_valid;
        end
    end
endmodule
