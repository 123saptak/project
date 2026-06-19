//=============================================================================
// File: twiddle_gen_radix4.v
// Description: Twiddle factor generator for radix-4 FFT
//              Generates W1 = W_N^k, W2 = W_N^2k, W3 = W_N^3k
//=============================================================================
`timescale 1ns / 1ps

module twiddle_gen_radix4 #(
    parameter FFT_SIZE      = 1024,
    parameter TWIDDLE_WIDTH = 16
)(
    input  wire                              clk,
    input  wire                              rst_n,
    input  wire                              clk_en,
    input  wire [$clog2(FFT_SIZE)-1:0]       k_index,
    input  wire                              index_valid,
    output reg  signed [TWIDDLE_WIDTH-1:0]   w1_real,
    output reg  signed [TWIDDLE_WIDTH-1:0]   w1_imag,
    output reg  signed [TWIDDLE_WIDTH-1:0]   w2_real,
    output reg  signed [TWIDDLE_WIDTH-1:0]   w2_imag,
    output reg  signed [TWIDDLE_WIDTH-1:0]   w3_real,
    output reg  signed [TWIDDLE_WIDTH-1:0]   w3_imag,
    output reg                               twiddle_valid
);

    localparam ROM_DEPTH = FFT_SIZE;
    localparam ADDR_WIDTH = $clog2(FFT_SIZE);
    localparam real SCALE = (1 << (TWIDDLE_WIDTH-1)) - 1;
    localparam real PI = 3.14159265358979323846;

    (* rom_style = "block" *) reg signed [TWIDDLE_WIDTH-1:0] cos_rom [0:ROM_DEPTH-1];
    (* rom_style = "block" *) reg signed [TWIDDLE_WIDTH-1:0] sin_rom [0:ROM_DEPTH-1];
    integer idx; real angle;
    initial begin
        for (idx = 0; idx < ROM_DEPTH; idx = idx + 1) begin
            angle = 2.0 * PI * idx / FFT_SIZE;
            cos_rom[idx] = $rtoi(SCALE * $cos(angle));
            sin_rom[idx] = $rtoi(SCALE * $sin(angle));
        end
    end

    wire [ADDR_WIDTH-1:0] w1_addr = k_index;
    wire [ADDR_WIDTH:0]   k_times_2 = {k_index, 1'b0};
    wire [ADDR_WIDTH-1:0] w2_addr = k_times_2[ADDR_WIDTH-1:0];
    wire [ADDR_WIDTH+1:0] k_times_3 = {k_index, 1'b0} + k_index;
    wire [ADDR_WIDTH-1:0] w3_addr = k_times_3[ADDR_WIDTH-1:0];

    reg [ADDR_WIDTH-1:0] w1_addr_r, w2_addr_r, w3_addr_r;
    reg valid_p1;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            w1_addr_r <= 0; w2_addr_r <= 0; w3_addr_r <= 0; valid_p1 <= 1'b0;
        end else if (clk_en) begin
            w1_addr_r <= w1_addr; w2_addr_r <= w2_addr; w3_addr_r <= w3_addr;
            valid_p1 <= index_valid;
        end
    end

    reg signed [TWIDDLE_WIDTH-1:0] w1_cos_r, w1_sin_r, w2_cos_r, w2_sin_r, w3_cos_r, w3_sin_r;
    reg valid_p2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            w1_cos_r <= 0; w1_sin_r <= 0; w2_cos_r <= 0; w2_sin_r <= 0;
            w3_cos_r <= 0; w3_sin_r <= 0; valid_p2 <= 1'b0;
        end else if (clk_en) begin
            w1_cos_r <= cos_rom[w1_addr_r]; w1_sin_r <= sin_rom[w1_addr_r];
            w2_cos_r <= cos_rom[w2_addr_r]; w2_sin_r <= sin_rom[w2_addr_r];
            w3_cos_r <= cos_rom[w3_addr_r]; w3_sin_r <= sin_rom[w3_addr_r];
            valid_p2 <= valid_p1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            w1_real <= 0; w1_imag <= 0; w2_real <= 0; w2_imag <= 0;
            w3_real <= 0; w3_imag <= 0; twiddle_valid <= 1'b0;
        end else if (clk_en) begin
            w1_real <= w1_cos_r; w1_imag <= -w1_sin_r;
            w2_real <= w2_cos_r; w2_imag <= -w2_sin_r;
            w3_real <= w3_cos_r; w3_imag <= -w3_sin_r;
            twiddle_valid <= valid_p2;
        end
    end

endmodule
