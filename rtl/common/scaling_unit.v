//=============================================================================
// File: scaling_unit.v
// Description: Bit-growth management. Right-shifts by SHIFT bits with selectable
//              rounding/saturation to keep word width constant between stages.
//   MODE: 0 = truncate, 1 = round-half-up, 2 = convergent (round-half-even)
//=============================================================================
`timescale 1ns / 1ps

module scaling_unit #(
    parameter IN_WIDTH  = 18,
    parameter OUT_WIDTH = 16,
    parameter SHIFT     = 1,
    parameter [1:0] MODE = 2'd2,
    parameter SATURATE  = 1
)(
    input  wire signed [IN_WIDTH-1:0]  data_in,
    output wire signed [OUT_WIDTH-1:0] data_out,
    output wire                        overflow
);
    // Rounding bias
    wire round_bit  = (SHIFT > 0) ? data_in[SHIFT-1] : 1'b0;
    wire sticky     = (SHIFT > 1) ? |data_in[SHIFT-2:0] : 1'b0;
    wire lsb        = data_in[SHIFT];

    reg add_one;
    always @(*) begin
        case (MODE)
            2'd0: add_one = 1'b0;                         // truncate
            2'd1: add_one = round_bit;                    // round half up
            2'd2: add_one = round_bit & (sticky | lsb);   // convergent
            default: add_one = 1'b0;
        endcase
    end

    wire signed [IN_WIDTH-1:0] shifted = (data_in >>> SHIFT) + add_one;

    localparam signed [OUT_WIDTH-1:0] MAXV = {1'b0, {(OUT_WIDTH-1){1'b1}}};
    localparam signed [OUT_WIDTH-1:0] MINV = {1'b1, {(OUT_WIDTH-1){1'b0}}};

    wire ovf_pos = (shifted > MAXV);
    wire ovf_neg = (shifted < MINV);
    assign overflow = ovf_pos | ovf_neg;

    assign data_out = (SATURATE && ovf_pos) ? MAXV :
                      (SATURATE && ovf_neg) ? MINV :
                      shifted[OUT_WIDTH-1:0];
endmodule
