//=============================================================================
// File: truncated_multiplier.v
// Description: Truncated array multiplier with bias compensation.
//              Drops TRUNC_BITS of partial products to save area/power.
//=============================================================================
`timescale 1ns / 1ps

module truncated_multiplier #(
    parameter WIDTH      = 16,
    parameter TRUNC_BITS = 4
)(
    input  wire signed [WIDTH-1:0]     a,
    input  wire signed [WIDTH-1:0]     b,
    output wire signed [2*WIDTH-1:0]   product
);
    wire signed [2*WIDTH-1:0] full = a * b;
    // Truncate low bits, add bias for rounding compensation
    localparam BIAS = (TRUNC_BITS > 0) ? (1 << (TRUNC_BITS-1)) : 0;
    wire signed [2*WIDTH-1:0] truncated = ((full >>> TRUNC_BITS) + BIAS) <<< TRUNC_BITS;
    assign product = truncated;
endmodule
