//=============================================================================
// File: twiddle_rom.v
// Description: Twiddle factor ROM, W_N^k = cos - j*sin
//=============================================================================
`timescale 1ns / 1ps

module twiddle_rom #(
    parameter FFT_SIZE      = 1024,
    parameter TWIDDLE_WIDTH = 16
)(
    input  wire                            clk,
    input  wire                            clk_en,
    input  wire [$clog2(FFT_SIZE)-1:0]     addr,
    output reg  signed [TWIDDLE_WIDTH-1:0] tw_real,
    output reg  signed [TWIDDLE_WIDTH-1:0] tw_imag
);
    localparam real SCALE = (1 << (TWIDDLE_WIDTH-1)) - 1;
    localparam real PI = 3.14159265358979323846;
    (* rom_style = "block" *) reg signed [TWIDDLE_WIDTH-1:0] cos_rom [0:FFT_SIZE-1];
    (* rom_style = "block" *) reg signed [TWIDDLE_WIDTH-1:0] sin_rom [0:FFT_SIZE-1];
    integer i; real angle;
    initial begin
        for (i = 0; i < FFT_SIZE; i = i + 1) begin
            angle = 2.0 * PI * i / FFT_SIZE;
            cos_rom[i] = $rtoi(SCALE * $cos(angle));
            sin_rom[i] = $rtoi(SCALE * $sin(angle));
        end
    end
    always @(posedge clk) if (clk_en) begin
        tw_real <= cos_rom[addr];
        tw_imag <= -sin_rom[addr];
    end
endmodule
