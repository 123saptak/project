//=============================================================================
// File: karatsuba_multiplier.v
// Description: Karatsuba real multiplier. Splits operands into high/low halves
//              and computes the product with 3 sub-multiplications.
//   a = ah*B + al, b = bh*B + bl  (B = 2^HALF)
//   z2 = ah*bh ; z0 = al*bl ; z1 = (ah+al)(bh+bl) - z2 - z0
//   product = z2*B^2 + z1*B + z0
//=============================================================================
`timescale 1ns / 1ps

module karatsuba_multiplier #(
    parameter WIDTH = 16
)(
    input  wire signed [WIDTH-1:0]   a,
    input  wire signed [WIDTH-1:0]   b,
    output wire signed [2*WIDTH-1:0] product
);
    localparam HALF = WIDTH/2;
    wire signed [HALF:0]   ah = a[WIDTH-1:HALF];
    wire        [HALF-1:0] al = a[HALF-1:0];
    wire signed [HALF:0]   bh = b[WIDTH-1:HALF];
    wire        [HALF-1:0] bl = b[HALF-1:0];

    wire signed [2*HALF+1:0] z2 = ah * bh;
    wire signed [2*HALF-1:0] z0 = $signed({1'b0, al}) * $signed({1'b0, bl});
    wire signed [2*HALF+3:0] z1 = ($signed(ah) + $signed({1'b0, al})) * ($signed(bh) + $signed({1'b0, bl})) - z2 - z0;

    assign product = (z2 <<< (2*HALF)) + (z1 <<< HALF) + z0;
endmodule
