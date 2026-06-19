//=============================================================================
// File: approximate_adder.v
// Description: Lower-part OR Adder (LOA) for low-power approximate addition.
//              Upper APPROX_BITS use a precise adder; lower bits use OR.
//=============================================================================
`timescale 1ns / 1ps

module approximate_adder #(
    parameter WIDTH       = 18,
    parameter APPROX_BITS = 6
)(
    input  wire signed [WIDTH-1:0] a,
    input  wire signed [WIDTH-1:0] b,
    output wire signed [WIDTH-1:0] sum
);
    localparam EXACT_BITS = WIDTH - APPROX_BITS;
    // Lower part: bitwise OR (approximate)
    wire [APPROX_BITS-1:0] lower = a[APPROX_BITS-1:0] | b[APPROX_BITS-1:0];
    // Carry-in to exact part approximated as AND of MSB lower bits
    wire approx_carry = a[APPROX_BITS-1] & b[APPROX_BITS-1];
    wire signed [EXACT_BITS:0] upper = $signed(a[WIDTH-1:APPROX_BITS]) + $signed(b[WIDTH-1:APPROX_BITS]) + approx_carry;
    assign sum = {upper[EXACT_BITS-1:0], lower};
endmodule
