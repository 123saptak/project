//=============================================================================
// File: bit_reversal.v
// Description: Bit-reversal reorder buffer (ping-pong, 1 sample/cycle)
//=============================================================================
`timescale 1ns / 1ps

module bit_reversal #(
    parameter FFT_SIZE   = 1024,
    parameter DATA_WIDTH = 32,
    parameter MODE       = "INPUT"
)(
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  clk_en,
    input  wire [DATA_WIDTH-1:0] data_in,
    input  wire                  in_valid,
    input  wire                  in_last,
    output wire                  in_ready,
    output reg  [DATA_WIDTH-1:0] data_out,
    output reg                   out_valid,
    output reg                   out_last,
    input  wire                  out_ready
);
    localparam ADDR_WIDTH = $clog2(FFT_SIZE);
    (* ram_style = "block" *) reg [DATA_WIDTH-1:0] mem [0:FFT_SIZE-1];
    reg [ADDR_WIDTH-1:0] wr_addr, rd_addr;
    reg filled;

    function [ADDR_WIDTH-1:0] bitrev;
        input [ADDR_WIDTH-1:0] a;
        integer k;
        begin
            bitrev = 0;
            for (k = 0; k < ADDR_WIDTH; k = k + 1) bitrev[ADDR_WIDTH-1-k] = a[k];
        end
    endfunction

    assign in_ready = ~filled;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin wr_addr<=0; filled<=1'b0; end
        else if (clk_en) begin
            if (in_valid && in_ready) begin
                mem[wr_addr] <= data_in;
                if (wr_addr == FFT_SIZE-1 || in_last) begin wr_addr<=0; filled<=1'b1; end
                else wr_addr <= wr_addr + 1'b1;
            end else if (filled && out_ready && rd_addr == FFT_SIZE-1) filled <= 1'b0;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin rd_addr<=0; data_out<=0; out_valid<=1'b0; out_last<=1'b0; end
        else if (clk_en) begin
            if (filled && out_ready) begin
                data_out <= mem[bitrev(rd_addr)];
                out_valid <= 1'b1;
                out_last <= (rd_addr == FFT_SIZE-1);
                if (rd_addr == FFT_SIZE-1) rd_addr <= 0; else rd_addr <= rd_addr + 1'b1;
            end else if (out_ready) out_valid <= 1'b0;
        end
    end
endmodule
