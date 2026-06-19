//=============================================================================
// File: tb_fft_arch5.v
// Description: Self-checking testbench for Architecture 5 - Radix-4 FFT
//=============================================================================
`timescale 1ns / 1ps

module tb_fft_arch5;
    parameter FFT_SIZE = 1024;
    parameter DATA_WIDTH = 16;
    parameter CLK_PERIOD = 5.0;
    parameter NUM_FRAMES = 10;
    parameter SNR_THRESHOLD = 55.0;

    reg clk, rst_n;
    reg [2*DATA_WIDTH-1:0] s_axis_tdata;
    reg s_axis_tvalid, s_axis_tlast;
    wire s_axis_tready;
    wire [2*DATA_WIDTH-1:0] m_axis_tdata;
    wire m_axis_tvalid, m_axis_tlast;
    reg m_axis_tready;
    wire frame_done, overflow;
    wire [3:0] error_flags, num_stages;

    reg signed [DATA_WIDTH-1:0] input_real_mem [0:FFT_SIZE*NUM_FRAMES-1];
    reg signed [DATA_WIDTH-1:0] input_imag_mem [0:FFT_SIZE*NUM_FRAMES-1];
    reg signed [DATA_WIDTH-1:0] golden_real_mem [0:FFT_SIZE*NUM_FRAMES-1];
    reg signed [DATA_WIDTH-1:0] golden_imag_mem [0:FFT_SIZE*NUM_FRAMES-1];
    reg signed [DATA_WIDTH-1:0] output_real_mem [0:FFT_SIZE*NUM_FRAMES-1];
    reg signed [DATA_WIDTH-1:0] output_imag_mem [0:FFT_SIZE*NUM_FRAMES-1];

    fft_arch5_wrapper #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(DATA_WIDTH), .TARGET("FPGA")) u_dut (
        .clk(clk), .rst_n(rst_n), .clk_gate_en(1'b1), .sleep_mode(1'b0),
        .scan_en(1'b0), .scan_in(1'b0), .scan_out(),
        .data_in(s_axis_tdata), .data_in_valid(s_axis_tvalid), .data_in_ready(s_axis_tready), .data_in_last(s_axis_tlast),
        .data_out(m_axis_tdata), .data_out_valid(m_axis_tvalid), .data_out_ready(m_axis_tready), .data_out_last(m_axis_tlast),
        .frame_done(frame_done), .overflow(overflow), .error_flags(error_flags), .num_stages(num_stages));

    initial begin clk = 1'b0; forever #(CLK_PERIOD/2) clk = ~clk; end

    initial begin
        $readmemh("golden_vectors/input_real.hex", input_real_mem);
        $readmemh("golden_vectors/input_imag.hex", input_imag_mem);
        $readmemh("golden_vectors/output_real.hex", golden_real_mem);
        $readmemh("golden_vectors/output_imag.hex", golden_imag_mem);
    end

    integer input_idx, input_frame;
    initial begin
        s_axis_tdata = 0; s_axis_tvalid = 1'b0; s_axis_tlast = 1'b0;
        input_idx = 0; input_frame = 0;
        @(posedge rst_n); repeat(10) @(posedge clk);
        while (input_frame < NUM_FRAMES) begin
            @(posedge clk);
            if (s_axis_tready) begin
                s_axis_tdata <= {input_imag_mem[input_frame*FFT_SIZE + input_idx], input_real_mem[input_frame*FFT_SIZE + input_idx]};
                s_axis_tvalid <= 1'b1;
                s_axis_tlast <= (input_idx == FFT_SIZE - 1);
                if (input_idx == FFT_SIZE - 1) begin input_idx <= 0; input_frame <= input_frame + 1; end
                else input_idx <= input_idx + 1;
            end
        end
        s_axis_tvalid <= 1'b0;
    end

    integer output_idx, output_frame; reg output_done;
    initial begin
        m_axis_tready = 1'b1; output_idx = 0; output_frame = 0; output_done = 1'b0;
        @(posedge rst_n);
        while (output_frame < NUM_FRAMES) begin
            @(posedge clk);
            if (m_axis_tvalid && m_axis_tready) begin
                output_real_mem[output_frame*FFT_SIZE + output_idx] <= m_axis_tdata[DATA_WIDTH-1:0];
                output_imag_mem[output_frame*FFT_SIZE + output_idx] <= m_axis_tdata[2*DATA_WIDTH-1:DATA_WIDTH];
                if (output_idx == FFT_SIZE - 1) begin output_idx <= 0; output_frame <= output_frame + 1; end
                else output_idx <= output_idx + 1;
            end
        end
        output_done <= 1'b1;
    end

    initial begin rst_n = 1'b0; repeat(20) @(posedge clk); rst_n = 1'b1; end

    real signal_power, error_power, snr_db, max_error, err_real, err_imag;
    integer pass_count, fail_count, i, f;
    initial begin
        pass_count = 0; fail_count = 0;
        wait(output_done); repeat(100) @(posedge clk);
        $display("\n=== FFT Architecture 5 (Radix-4) Results ===");
        $display("Number of Stages: %0d (vs 10 for radix-2)", num_stages);
        for (f = 0; f < NUM_FRAMES; f = f + 1) begin
            signal_power = 0.0; error_power = 0.0; max_error = 0.0;
            for (i = 0; i < FFT_SIZE; i = i + 1) begin
                signal_power = signal_power + $itor(golden_real_mem[f*FFT_SIZE+i])*$itor(golden_real_mem[f*FFT_SIZE+i]) + $itor(golden_imag_mem[f*FFT_SIZE+i])*$itor(golden_imag_mem[f*FFT_SIZE+i]);
                err_real = $itor(output_real_mem[f*FFT_SIZE+i]) - $itor(golden_real_mem[f*FFT_SIZE+i]);
                err_imag = $itor(output_imag_mem[f*FFT_SIZE+i]) - $itor(golden_imag_mem[f*FFT_SIZE+i]);
                error_power = error_power + err_real*err_real + err_imag*err_imag;
                if ((err_real > 0 ? err_real : -err_real) > max_error) max_error = err_real > 0 ? err_real : -err_real;
                if ((err_imag > 0 ? err_imag : -err_imag) > max_error) max_error = err_imag > 0 ? err_imag : -err_imag;
            end
            if (error_power > 0) snr_db = 10.0 * $log10(signal_power / error_power); else snr_db = 100.0;
            $display("Frame %0d: SNR = %0.2f dB, Max Error = %0.0f LSB", f, snr_db, max_error);
            if (snr_db >= SNR_THRESHOLD) pass_count = pass_count + 1; else fail_count = fail_count + 1;
        end
        $display("\nPassed: %0d  Failed: %0d", pass_count, fail_count);
        if (fail_count == 0) $display("*** ALL TESTS PASSED ***"); else $display("*** SOME TESTS FAILED ***");
        $finish;
    end

    initial begin #(CLK_PERIOD * FFT_SIZE * NUM_FRAMES * 20); $display("ERROR: timeout!"); $finish; end
    initial begin $dumpfile("tb_fft_arch5.vcd"); $dumpvars(0, tb_fft_arch5); end
endmodule
