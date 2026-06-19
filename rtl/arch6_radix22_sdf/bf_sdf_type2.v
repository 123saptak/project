//=============================================================================
// File: bf_sdf_type2.v
// Description: Type-II butterfly for a radix-2^2 SDF pipeline sub-stage.
//
//   Identical to the Type-I SDF butterfly but with the radix-2^2 "trivial
//   twiddle" applied to the recirculated (difference) path on the appropriate
//   quarter of the block. The radix-2^2 decomposition replaces what would be a
//   W_N^{N/4} = -j multiplication with a real/imaginary swap and negate:
//
//       -j * (a + jb) = b - ja
//
//   The 'apply_mj' control selects when the -j rotation is applied (the second
//   quarter of each block, per the radix-2^2 schedule). This is the key idea:
//   one of the two radix-4 twiddle multiplies degenerates to wiring, so a
//   nontrivial multiplier is only needed once per radix-2^2 unit.
//=============================================================================
`timescale 1ns / 1ps

module bf_sdf_type2 #(
    parameter DATA_WIDTH = 16,
    parameter FB_DEPTH   = 256
)(
    input  wire                          clk,
    input  wire                          rst_n,
    input  wire                          clk_en,
    input  wire                          sel,        // 0: fill, 1: butterfly
    input  wire                          apply_mj,   // apply -j to recirculated diff
    input  wire signed [DATA_WIDTH-1:0]  in_real,
    input  wire signed [DATA_WIDTH-1:0]  in_imag,
    input  wire                          in_valid,
    output wire signed [DATA_WIDTH-1:0]  out_real,
    output wire signed [DATA_WIDTH-1:0]  out_imag,
    output wire                          out_valid
);
    localparam AW = (FB_DEPTH <= 1) ? 1 : $clog2(FB_DEPTH);

    (* ram_style = "distributed" *) reg signed [2*DATA_WIDTH-1:0] fb [0:FB_DEPTH-1];
    reg [AW-1:0] ptr;

    wire signed [DATA_WIDTH-1:0] fb_real = fb[ptr][DATA_WIDTH-1:0];
    wire signed [DATA_WIDTH-1:0] fb_imag = fb[ptr][2*DATA_WIDTH-1:DATA_WIDTH];

    wire signed [DATA_WIDTH:0] sum_r = $signed({fb_real[DATA_WIDTH-1],fb_real}) + $signed({in_real[DATA_WIDTH-1],in_real});
    wire signed [DATA_WIDTH:0] sum_i = $signed({fb_imag[DATA_WIDTH-1],fb_imag}) + $signed({in_imag[DATA_WIDTH-1],in_imag});
    wire signed [DATA_WIDTH:0] dif_r = $signed({fb_real[DATA_WIDTH-1],fb_real}) - $signed({in_real[DATA_WIDTH-1],in_real});
    wire signed [DATA_WIDTH:0] dif_i = $signed({fb_imag[DATA_WIDTH-1],fb_imag}) - $signed({in_imag[DATA_WIDTH-1],in_imag});

    // -j * (dif_r + j*dif_i) = dif_i - j*dif_r  => real=dif_i, imag=-dif_r
    wire signed [DATA_WIDTH:0] mj_r =  dif_i;
    wire signed [DATA_WIDTH:0] mj_i = -dif_r;

    wire signed [DATA_WIDTH:0] fb_wr_r = apply_mj ? mj_r : dif_r;
    wire signed [DATA_WIDTH:0] fb_wr_i = apply_mj ? mj_i : dif_i;

    reg signed [DATA_WIDTH-1:0] o_r, o_i;
    reg ov;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ptr <= 0; o_r <= 0; o_i <= 0; ov <= 1'b0;
        end else if (clk_en) begin
            ov <= in_valid;
            if (!sel) begin
                o_r <= fb_real;
                o_i <= fb_imag;
                if (in_valid) fb[ptr] <= {in_imag, in_real};
            end else begin
                o_r <= sum_r >>> 1;
                o_i <= sum_i >>> 1;
                if (in_valid) fb[ptr] <= {fb_wr_i[DATA_WIDTH-1 -: DATA_WIDTH], fb_wr_r[DATA_WIDTH-1 -: DATA_WIDTH]};
            end
            if (in_valid) begin
                if (ptr == FB_DEPTH-1) ptr <= 0; else ptr <= ptr + 1'b1;
            end
        end
    end

    assign out_real  = o_r;
    assign out_imag  = o_i;
    assign out_valid = ov;
endmodule
