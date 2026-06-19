//=============================================================================
// File: fft_radix4_engine.v
// Description: Full 1024-point radix-4 DIT FFT, memory-based (iterative) engine.
//
//   A single radix-4 butterfly and a ping-pong working RAM are reused across
//   all log4(N) = 5 stages. This is the classic area-efficient radix-4
//   architecture: each stage performs N/4 = 256 butterflies in place.
//
//   Dataflow:
//     LOAD   : stream N complex samples into RAM bank 0 (natural order).
//     COMPUTE: for stage s = 0..4, for bf = 0..255:
//                read 4 operands at base-4 stride, apply twiddles + butterfly,
//                write 4 results back. Banks ping-pong each stage.
//     UNLOAD : stream N results out with base-4 digit-reversed addressing
//              to restore natural frequency order.
//
//   Latency is dominated by 5 * 256 butterfly issues plus pipeline fill; this
//   trades throughput for a very small area (1 butterfly, 2 RAM banks).
//
//   Fixed-point: Q1.(DATA_WIDTH-1). One bit of growth per stage is removed by
//   an arithmetic right shift (round-to-nearest) to keep the word width.
//=============================================================================
`timescale 1ns / 1ps

module fft_radix4_engine #(
    parameter FFT_SIZE      = 1024,
    parameter DATA_WIDTH    = 16,
    parameter TWIDDLE_WIDTH = 16
)(
    input  wire                          clk,
    input  wire                          rst_n,
    input  wire                          clk_en,

    // Streaming input (natural order, 1 complex sample/cycle)
    input  wire signed [DATA_WIDTH-1:0]  in_real,
    input  wire signed [DATA_WIDTH-1:0]  in_imag,
    input  wire                          in_valid,
    output wire                          in_ready,
    input  wire                          in_last,

    // Streaming output (natural frequency order)
    output reg  signed [DATA_WIDTH-1:0]  out_real,
    output reg  signed [DATA_WIDTH-1:0]  out_imag,
    output reg                           out_valid,
    output reg                           out_last,
    input  wire                          out_ready,

    output reg                           busy,
    output reg                           frame_done
);

    localparam ADDR_WIDTH   = $clog2(FFT_SIZE);          // 10
    localparam NUM_STAGES   = ADDR_WIDTH / 2;            // 5
    localparam BF_PER_STAGE = FFT_SIZE / 4;              // 256
    localparam W            = 2*DATA_WIDTH;              // packed {imag,real}

    // Two RAM banks for ping-pong in-place computation
    (* ram_style = "block" *) reg [W-1:0] bank0 [0:FFT_SIZE-1];
    (* ram_style = "block" *) reg [W-1:0] bank1 [0:FFT_SIZE-1];

    // FSM
    localparam S_IDLE    = 3'd0,
               S_LOAD    = 3'd1,
               S_COMPUTE = 3'd2,
               S_UNLOAD  = 3'd3,
               S_DONE    = 3'd4;
    reg [2:0] state;

    reg [ADDR_WIDTH-1:0] load_cnt;
    reg [2:0]            stage;       // 0..4
    reg [ADDR_WIDTH-1:0] bf_idx;      // 0..255 within a stage
    reg                  bank_sel;    // which bank is the current source
    reg [ADDR_WIDTH-1:0] unload_cnt;

    //-------------------------------------------------------------------------
    // Per-stage geometry
    //   For stage s, the four operands of a butterfly are separated by
    //   span = N / 4^(s+1).  Butterflies are grouped: there are 4^s groups,
    //   each containing span butterflies.
    //-------------------------------------------------------------------------
    function [ADDR_WIDTH-1:0] span_of_stage;
        input [2:0] s;
        begin
            span_of_stage = FFT_SIZE >> (2*(s+1));
        end
    endfunction

    // Map a butterfly index within a stage to the base address of its operand 0
    // group_id   = bf_idx / span
    // group_off  = bf_idx % span
    // base = group_id * (4*span) + group_off
    wire [ADDR_WIDTH-1:0] span      = span_of_stage(stage);
    wire [ADDR_WIDTH-1:0] group_id  = bf_idx / span;
    wire [ADDR_WIDTH-1:0] group_off = bf_idx % span;
    wire [ADDR_WIDTH-1:0] base_addr = group_id*(span<<2) + group_off;
    wire [ADDR_WIDTH-1:0] a0 = base_addr;
    wire [ADDR_WIDTH-1:0] a1 = base_addr + span;
    wire [ADDR_WIDTH-1:0] a2 = base_addr + (span<<1);
    wire [ADDR_WIDTH-1:0] a3 = base_addr + 3*span;

    // Twiddle index for this butterfly: k = group_off * 4^s  (== group_off*(N/(4*span))/... )
    // Equivalently k = group_off * (FFT_SIZE / (4*span)).
    wire [ADDR_WIDTH-1:0] k_step = FFT_SIZE / (span<<2);
    wire [ADDR_WIDTH-1:0] tw_k   = group_off * k_step;

    //-------------------------------------------------------------------------
    // Twiddle generator (3 cycle latency): W^k, W^2k, W^3k
    //-------------------------------------------------------------------------
    wire signed [TWIDDLE_WIDTH-1:0] w1_r,w1_i,w2_r,w2_i,w3_r,w3_i;
    wire tw_valid;
    reg  tw_req;
    twiddle_gen_radix4 #(.FFT_SIZE(FFT_SIZE), .TWIDDLE_WIDTH(TWIDDLE_WIDTH)) u_tw (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .k_index(tw_k), .index_valid(tw_req),
        .w1_real(w1_r), .w1_imag(w1_i), .w2_real(w2_r), .w2_imag(w2_i),
        .w3_real(w3_r), .w3_imag(w3_i), .twiddle_valid(tw_valid));

    //-------------------------------------------------------------------------
    // Operand fetch pipeline. We register the 4 read operands and the issue
    // address set, aligned to the twiddle latency, then drive the butterfly.
    //-------------------------------------------------------------------------
    localparam TW_LAT = 3;
    localparam OUTPUT_WIDTH = DATA_WIDTH + 2;

    // Read operands combinationally from the source bank
    reg [W-1:0] rd0,rd1,rd2,rd3;
    always @(*) begin
        if (bank_sel) begin
            rd0 = bank1[a0]; rd1 = bank1[a1]; rd2 = bank1[a2]; rd3 = bank1[a3];
        end else begin
            rd0 = bank0[a0]; rd1 = bank0[a1]; rd2 = bank0[a2]; rd3 = bank0[a3];
        end
    end

    // Align operands and write addresses to twiddle latency
    reg signed [DATA_WIDTH-1:0] x0r_d[0:TW_LAT-1], x0i_d[0:TW_LAT-1];
    reg signed [DATA_WIDTH-1:0] x1r_d[0:TW_LAT-1], x1i_d[0:TW_LAT-1];
    reg signed [DATA_WIDTH-1:0] x2r_d[0:TW_LAT-1], x2i_d[0:TW_LAT-1];
    reg signed [DATA_WIDTH-1:0] x3r_d[0:TW_LAT-1], x3i_d[0:TW_LAT-1];
    reg [ADDR_WIDTH-1:0]        a0_d[0:TW_LAT-1], a1_d[0:TW_LAT-1], a2_d[0:TW_LAT-1], a3_d[0:TW_LAT-1];
    reg                         iss_d[0:TW_LAT-1];
    integer p;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (p=0;p<TW_LAT;p=p+1) begin
                x0r_d[p]<=0;x0i_d[p]<=0;x1r_d[p]<=0;x1i_d[p]<=0;
                x2r_d[p]<=0;x2i_d[p]<=0;x3r_d[p]<=0;x3i_d[p]<=0;
                a0_d[p]<=0;a1_d[p]<=0;a2_d[p]<=0;a3_d[p]<=0;iss_d[p]<=1'b0;
            end
        end else if (clk_en) begin
            x0r_d[0]<=rd0[DATA_WIDTH-1:0]; x0i_d[0]<=rd0[W-1:DATA_WIDTH];
            x1r_d[0]<=rd1[DATA_WIDTH-1:0]; x1i_d[0]<=rd1[W-1:DATA_WIDTH];
            x2r_d[0]<=rd2[DATA_WIDTH-1:0]; x2i_d[0]<=rd2[W-1:DATA_WIDTH];
            x3r_d[0]<=rd3[DATA_WIDTH-1:0]; x3i_d[0]<=rd3[W-1:DATA_WIDTH];
            a0_d[0]<=a0; a1_d[0]<=a1; a2_d[0]<=a2; a3_d[0]<=a3;
            iss_d[0]<=tw_req;
            for (p=1;p<TW_LAT;p=p+1) begin
                x0r_d[p]<=x0r_d[p-1]; x0i_d[p]<=x0i_d[p-1];
                x1r_d[p]<=x1r_d[p-1]; x1i_d[p]<=x1i_d[p-1];
                x2r_d[p]<=x2r_d[p-1]; x2i_d[p]<=x2i_d[p-1];
                x3r_d[p]<=x3r_d[p-1]; x3i_d[p]<=x3i_d[p-1];
                a0_d[p]<=a0_d[p-1]; a1_d[p]<=a1_d[p-1]; a2_d[p]<=a2_d[p-1]; a3_d[p]<=a3_d[p-1];
                iss_d[p]<=iss_d[p-1];
            end
        end
    end

    //-------------------------------------------------------------------------
    // Radix-4 butterfly (its own internal latency BF_LAT). Operands are the
    // twiddle-aligned registered values; twiddles arrive simultaneously.
    //-------------------------------------------------------------------------
    localparam BF_LAT = 6;  // matches butterfly_radix4 pipeline depth
    wire signed [OUTPUT_WIDTH-1:0] by0r,by0i,by1r,by1i,by2r,by2i,by3r,by3i;
    wire bf_out_valid;
    butterfly_radix4 #(.DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH), .OUTPUT_WIDTH(OUTPUT_WIDTH)) u_bf (
        .clk(clk), .rst_n(rst_n), .clk_en(clk_en),
        .x0_real(x0r_d[TW_LAT-1]), .x0_imag(x0i_d[TW_LAT-1]),
        .x1_real(x1r_d[TW_LAT-1]), .x1_imag(x1i_d[TW_LAT-1]),
        .x2_real(x2r_d[TW_LAT-1]), .x2_imag(x2i_d[TW_LAT-1]),
        .x3_real(x3r_d[TW_LAT-1]), .x3_imag(x3i_d[TW_LAT-1]),
        .in_valid(iss_d[TW_LAT-1]),
        .w1_real(w1_r), .w1_imag(w1_i), .w2_real(w2_r), .w2_imag(w2_i), .w3_real(w3_r), .w3_imag(w3_i),
        .y0_real(by0r), .y0_imag(by0i), .y1_real(by1r), .y1_imag(by1i),
        .y2_real(by2r), .y2_imag(by2i), .y3_real(by3r), .y3_imag(by3i),
        .out_valid(bf_out_valid));

    // Write-back addresses must follow the operands through the butterfly.
    reg [ADDR_WIDTH-1:0] wa0_d[0:BF_LAT-1], wa1_d[0:BF_LAT-1], wa2_d[0:BF_LAT-1], wa3_d[0:BF_LAT-1];
    integer q;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (q=0;q<BF_LAT;q=q+1) begin wa0_d[q]<=0;wa1_d[q]<=0;wa2_d[q]<=0;wa3_d[q]<=0; end
        end else if (clk_en) begin
            wa0_d[0]<=a0_d[TW_LAT-1]; wa1_d[0]<=a1_d[TW_LAT-1];
            wa2_d[0]<=a2_d[TW_LAT-1]; wa3_d[0]<=a3_d[TW_LAT-1];
            for (q=1;q<BF_LAT;q=q+1) begin
                wa0_d[q]<=wa0_d[q-1]; wa1_d[q]<=wa1_d[q-1]; wa2_d[q]<=wa2_d[q-1]; wa3_d[q]<=wa3_d[q-1];
            end
        end
    end

    // Scale OUTPUT_WIDTH -> DATA_WIDTH (remove 1 bit growth, round to nearest)
    function signed [DATA_WIDTH-1:0] scale_rnd;
        input signed [OUTPUT_WIDTH-1:0] v;
        reg signed [OUTPUT_WIDTH-1:0] t;
        begin
            t = v + (1 <<< (OUTPUT_WIDTH-DATA_WIDTH-1)); // round bias for the dropped bits
            scale_rnd = t[OUTPUT_WIDTH-1 -: DATA_WIDTH];
        end
    endfunction

    wire [W-1:0] wb0 = {scale_rnd(by0i), scale_rnd(by0r)};
    wire [W-1:0] wb1 = {scale_rnd(by1i), scale_rnd(by1r)};
    wire [W-1:0] wb2 = {scale_rnd(by2i), scale_rnd(by2r)};
    wire [W-1:0] wb3 = {scale_rnd(by3i), scale_rnd(by3r)};

    // Base-4 digit reversal for the unload address mapping
    function [ADDR_WIDTH-1:0] digit_reverse4;
        input [ADDR_WIDTH-1:0] addr;
        integer j; reg [1:0] dg;
        begin
            digit_reverse4 = 0;
            for (j=0;j<ADDR_WIDTH/2;j=j+1) begin
                dg = addr[2*j +: 2];
                digit_reverse4[(ADDR_WIDTH-2-2*j) +: 2] = dg;
            end
        end
    endfunction

    //-------------------------------------------------------------------------
    // Control FSM
    //-------------------------------------------------------------------------
    // Count of butterfly results still in flight, so we know when a stage drains
    reg [ADDR_WIDTH:0] issued, retired;
    reg                issuing;   // high while butterflies remain to be issued

    assign in_ready = (state == S_LOAD) || (state == S_IDLE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE; load_cnt<=0; stage<=0; bf_idx<=0; bank_sel<=1'b0;
            unload_cnt<=0; tw_req<=1'b0; busy<=1'b0; frame_done<=1'b0;
            out_real<=0; out_imag<=0; out_valid<=1'b0; out_last<=1'b0;
            issued<=0; retired<=0; issuing<=1'b0;
        end else if (clk_en) begin
            frame_done <= 1'b0;
            tw_req <= 1'b0;
            out_valid <= 1'b0;
            out_last  <= 1'b0;

            case (state)
                //-------------------------------------------------------------
                S_IDLE: begin
                    busy <= 1'b0;
                    if (in_valid) begin
                        busy <= 1'b1;
                        bank0[0] <= {in_imag, in_real};
                        load_cnt <= 1;
                        state <= S_LOAD;
                    end
                end
                //-------------------------------------------------------------
                S_LOAD: begin
                    busy <= 1'b1;
                    if (in_valid) begin
                        bank0[load_cnt] <= {in_imag, in_real};
                        if (load_cnt == FFT_SIZE-1 || in_last) begin
                            load_cnt <= 0;
                            stage    <= 0;
                            bf_idx   <= 0;
                            bank_sel <= 1'b0;     // source = bank0 for stage 0
                            issued   <= 0;
                            retired  <= 0;
                            issuing  <= 1'b1;     // arm issuing for stage 0
                            state    <= S_COMPUTE;
                        end else load_cnt <= load_cnt + 1'b1;
                    end
                end
                //-------------------------------------------------------------
                S_COMPUTE: begin
                    // Issue one butterfly per cycle while butterflies remain.
                    if (issuing) begin
                        tw_req <= 1'b1;
                        issued <= issued + 1'b1;
                        if (bf_idx == BF_PER_STAGE-1) begin
                            issuing <= 1'b0;          // last butterfly issued
                        end else begin
                            bf_idx <= bf_idx + 1'b1;
                        end
                    end

                    // Retire: when a butterfly result is valid, write 4 results
                    // into the destination bank (the bank NOT currently sourced).
                    if (bf_out_valid) begin
                        retired <= retired + 1'b1;
                        if (bank_sel) begin
                            bank0[wa0_d[BF_LAT-1]] <= wb0;
                            bank0[wa1_d[BF_LAT-1]] <= wb1;
                            bank0[wa2_d[BF_LAT-1]] <= wb2;
                            bank0[wa3_d[BF_LAT-1]] <= wb3;
                        end else begin
                            bank1[wa0_d[BF_LAT-1]] <= wb0;
                            bank1[wa1_d[BF_LAT-1]] <= wb1;
                            bank1[wa2_d[BF_LAT-1]] <= wb2;
                            bank1[wa3_d[BF_LAT-1]] <= wb3;
                        end
                    end

                    // End of stage: all butterflies issued and all retired.
                    if (!issuing && (issued == BF_PER_STAGE) && (retired == BF_PER_STAGE)) begin
                        issued  <= 0;
                        retired <= 0;
                        bf_idx  <= 0;
                        issuing <= 1'b1;              // arm next stage
                        bank_sel <= ~bank_sel;        // swap source/dest banks
                        if (stage == NUM_STAGES-1) begin
                            unload_cnt <= 0;
                            issuing <= 1'b0;          // no issuing during unload
                            state <= S_UNLOAD;
                        end else begin
                            stage <= stage + 1'b1;
                        end
                    end
                end
                //-------------------------------------------------------------
                S_UNLOAD: begin
                    // After the last stage, results live in the bank indicated
                    // by bank_sel (post-swap it points at the final dest).
                    if (out_ready) begin
                        if (bank_sel) begin
                            out_real <= bank1[digit_reverse4(unload_cnt)][DATA_WIDTH-1:0];
                            out_imag <= bank1[digit_reverse4(unload_cnt)][W-1:DATA_WIDTH];
                        end else begin
                            out_real <= bank0[digit_reverse4(unload_cnt)][DATA_WIDTH-1:0];
                            out_imag <= bank0[digit_reverse4(unload_cnt)][W-1:DATA_WIDTH];
                        end
                        out_valid <= 1'b1;
                        out_last  <= (unload_cnt == FFT_SIZE-1);
                        if (unload_cnt == FFT_SIZE-1) begin
                            unload_cnt <= 0;
                            state <= S_DONE;
                        end else unload_cnt <= unload_cnt + 1'b1;
                    end
                end
                //-------------------------------------------------------------
                S_DONE: begin
                    frame_done <= 1'b1;
                    busy <= 1'b0;
                    state <= S_IDLE;
                end
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
