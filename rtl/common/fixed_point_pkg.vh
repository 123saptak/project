//=============================================================================
// File: fixed_point_pkg.vh
// Description: Fixed-point arithmetic parameters (Q1.15) - include header
//=============================================================================
`ifndef FIXED_POINT_PKG_VH
`define FIXED_POINT_PKG_VH

`define FP_DATA_WIDTH     16
`define FP_FRAC_BITS      15
`define FP_TWIDDLE_WIDTH  16

// Rounding modes
`define RND_TRUNCATE   2'b00
`define RND_CONVERGENT 2'b01
`define RND_NEAREST    2'b10

// Overflow modes
`define OVF_WRAP    1'b0
`define OVF_SATURATE 1'b1

`endif
