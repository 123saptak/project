//=============================================================================
// File: bf_sdf_type1.v
// Description: Type-I butterfly for a radix-2^2 SDF pipeline sub-stage.
//
//   A single-path delay-feedback (SDF) butterfly with a feedback shift
//   register of depth FB_DEPTH = N/2 for this sub-stage. It operates in two
//   alternating phases controlled by 'sel':
//     sel=0 (first half of the block): shift incoming samples into the FB
//            register (no butterfly yet); pass the delayed sample out.
//     sel=1 (second half):             combine the stored sample x[n] with the
//            current sample x[n+FB_DEPTH]:
//                out      = x_fb + x_in       (sum, forwarded downstream)
//                fb_write = x_fb - x_in       (difference, recirculated)
//
//   This is the standard radix-2 DIF/DIT SDF butterfly. No multiplier here.
//=============================================================================
`timescale 1ns / 1ps

module bf_sdf_type1 #(
    parameter DATA_WIDTH = 16,
    parameter FB_DEPTH   = 512
)(
    input  wire                          clk,
    input  wire                          rst_n,
    input  wire                          clk_en,
    input  wire                          sel,        // 0: fill, 1: butterfly
    input  wire signed [DATA_WIDTH-1:0]  in_real,
    input  wire signed [DATA_WIDTH-1:0]  in_imag,
    input  wire                          in_valid,
    output wire signed [DATA_WIDTH-1:0]  out_real,
    output wire signed [DATA_WIDTH-1:0]  out_imag,
    output wire                          out_valid
);
    localparam AW = (FB_DEPTH <= 1) ? 1 : $clog2(FB_DEPTH);

    // Feedback shift register (delay line of depth FB_DEPTH)
    (* ram_style = "distributed" *) reg signed [2*DATA_WIDTH-1:0] fb [0:FB_DEPTH-1];
    reg [AW-1:0] ptr;

    wire signed [DATA_WIDTH-1:0] fb_real = fb[ptr][DATA_WIDTH-1:0];
    wire signed [DATA_WIDTH-1:0] fb_imag = fb[ptr][2*DATA_WIDTH-1:DATA_WIDTH];

    // Butterfly add/sub (sel=1) with 1-bit growth removed by >>>1 (scaling)
    wire signed [DATA_WIDTH:0] sum_r = $signed({fb_real[DATA_WIDTH-1],fb_real}) + $signed({in_real[DATA_WIDTH-1],in_real});
    wire signed [DATA_WIDTH:0] sum_i = $signed({fb_imag[DATA_WIDTH-1],fb_imag}) + $signed({in_imag[DATA_WIDTH-1],in_imag});
    wire signed [DATA_WIDTH:0] dif_r = $signed({fb_real[DATA_WIDTH-1],fb_real}) - $signed({in_real[DATA_WIDTH-1],in_real});
    wire signed [DATA_WIDTH:0] dif_i = $signed({fb_imag[DATA_WIDTH-1],fb_imag}) - $signed({in_imag[DATA_WIDTH-1],in_imag});

    reg signed [DATA_WIDTH-1:0] o_r, o_i;
    reg ov;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ptr <= 0; o_r <= 0; o_i <= 0; ov <= 1'b0;
        end else if (clk_en) begin
            ov <= in_valid;
            if (!sel) begin
                // Fill phase: output the delayed sample, push input into FB.
                o_r <= fb_real;
                o_i <= fb_imag;
                if (in_valid) fb[ptr] <= {in_imag, in_real};
            end else begin
                // Butterfly phase: forward the sum, recirculate the difference.
                o_r <= sum_r >>> 1;
                o_i <= sum_i >>> 1;
                if (in_valid) fb[ptr] <= {dif_i[DATA_WIDTH-1 -: DATA_WIDTH], dif_r[DATA_WIDTH-1 -: DATA_WIDTH]};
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
