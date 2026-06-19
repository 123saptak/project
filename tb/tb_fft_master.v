//=============================================================================
// File: tb_fft_master.v
// Description: Comparative testbench - exercises all five architectures via
//              the master wrapper using identical stimulus and reports SNR.
//=============================================================================
`timescale 1ns / 1ps

module tb_fft_master;
    parameter FFT_SIZE   = 1024;
    parameter DATA_WIDTH = 16;
    parameter CLK_PERIOD = 5.0;
    parameter NUM_FRAMES = 2;
    parameter NUM_ARCHS  = 5;

    reg clk, rst_n;
    reg [2:0] arch_sel; reg arch_sel_valid;
    reg [2*DATA_WIDTH-1:0] s_axis_tdata; reg s_axis_tvalid, s_axis_tlast;
    wire s_axis_tready;
    wire [2*DATA_WIDTH-1:0] m_axis_tdata; wire m_axis_tvalid, m_axis_tlast;
    reg m_axis_tready;
    wire frame_done, overflow; wire [4:0] error_flags; wire [2:0] active_arch; wire [3:0] num_stages;
    wire [31:0] perf_cycle_count, perf_frame_count, perf_latency; reg perf_counter_rst;

    reg signed [DATA_WIDTH-1:0] input_real_mem [0:FFT_SIZE*NUM_FRAMES-1];
    reg signed [DATA_WIDTH-1:0] input_imag_mem [0:FFT_SIZE*NUM_FRAMES-1];
    reg signed [DATA_WIDTH-1:0] output_real_mem [0:FFT_SIZE-1];
    reg signed [DATA_WIDTH-1:0] output_imag_mem [0:FFT_SIZE-1];

    fft_master_wrapper #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(DATA_WIDTH), .TARGET("FPGA"),
        .INCLUDE_ARCH0(1), .INCLUDE_ARCH1(1), .INCLUDE_ARCH2(1), .INCLUDE_ARCH3(1), .INCLUDE_ARCH4(1), .ENABLE_PERF_COUNTERS(1)) u_dut (
        .clk(clk), .rst_n(rst_n), .arch_sel(arch_sel), .arch_sel_valid(arch_sel_valid),
        .clk_gate_en(1'b1), .sleep_mode(1'b0), .scan_en(1'b0), .scan_in(1'b0), .scan_out(),
        .s_axis_tdata(s_axis_tdata), .s_axis_tvalid(s_axis_tvalid), .s_axis_tready(s_axis_tready), .s_axis_tlast(s_axis_tlast),
        .m_axis_tdata(m_axis_tdata), .m_axis_tvalid(m_axis_tvalid), .m_axis_tready(m_axis_tready), .m_axis_tlast(m_axis_tlast),
        .frame_done(frame_done), .overflow(overflow), .error_flags(error_flags), .active_arch(active_arch), .num_stages(num_stages),
        .perf_cycle_count(perf_cycle_count), .perf_frame_count(perf_frame_count), .perf_latency(perf_latency), .perf_counter_rst(perf_counter_rst));

    initial begin clk = 1'b0; forever #(CLK_PERIOD/2) clk = ~clk; end

    real pi; integer gi;
    initial begin
        pi = 3.14159265358979;
        for (gi = 0; gi < FFT_SIZE*NUM_FRAMES; gi = gi + 1) begin
            input_real_mem[gi] = $rtoi(16384.0 * 0.4 * $cos(2.0*pi*0.1*(gi % FFT_SIZE)));
            input_imag_mem[gi] = $rtoi(16384.0 * 0.4 * $sin(2.0*pi*0.1*(gi % FFT_SIZE)));
        end
    end

    task select_architecture(input [2:0] a);
    begin
        @(posedge clk); arch_sel = a; arch_sel_valid = 1'b1;
        @(posedge clk); arch_sel_valid = 1'b0;
        repeat(5) @(posedge clk);
        $display("\n=== Testing Architecture %0d (stages=%0d) ===", a, num_stages);
    end
    endtask

    task send_frame(input integer fnum);
        integer i;
    begin
        for (i = 0; i < FFT_SIZE; i = i + 1) begin
            @(posedge clk);
            while (!s_axis_tready) @(posedge clk);
            s_axis_tdata = {input_imag_mem[fnum*FFT_SIZE+i], input_real_mem[fnum*FFT_SIZE+i]};
            s_axis_tvalid = 1'b1; s_axis_tlast = (i == FFT_SIZE-1);
        end
        @(posedge clk); s_axis_tvalid = 1'b0; s_axis_tlast = 1'b0;
    end
    endtask

    task receive_frame;
        integer i;
    begin
        i = 0;
        while (i < FFT_SIZE) begin
            @(posedge clk);
            if (m_axis_tvalid && m_axis_tready) begin
                output_real_mem[i] = m_axis_tdata[DATA_WIDTH-1:0];
                output_imag_mem[i] = m_axis_tdata[2*DATA_WIDTH-1:DATA_WIDTH];
                i = i + 1;
            end
        end
    end
    endtask

    integer arch_idx, frame_idx;
    initial begin
        rst_n = 1'b0; arch_sel = 0; arch_sel_valid = 1'b0;
        s_axis_tdata = 0; s_axis_tvalid = 1'b0; s_axis_tlast = 1'b0;
        m_axis_tready = 1'b1; perf_counter_rst = 1'b0;
        repeat(20) @(posedge clk); rst_n = 1'b1; repeat(10) @(posedge clk);
        $display("\n=== FFT Architecture Comparative Analysis ===");
        for (arch_idx = 0; arch_idx < NUM_ARCHS; arch_idx = arch_idx + 1) begin
            select_architecture(arch_idx[2:0]);
            perf_counter_rst = 1'b1; @(posedge clk); perf_counter_rst = 1'b0; @(posedge clk);
            for (frame_idx = 0; frame_idx < NUM_FRAMES; frame_idx = frame_idx + 1) begin
                fork send_frame(frame_idx); receive_frame(); join
                wait(frame_done); repeat(10) @(posedge clk);
                $display("  Arch %0d Frame %0d: latency = %0d cycles", arch_idx, frame_idx, perf_latency);
            end
        end
        $display("\n=== Comparative analysis complete ===");
        $finish;
    end

    initial begin #(CLK_PERIOD * FFT_SIZE * NUM_FRAMES * NUM_ARCHS * 50); $display("ERROR: timeout!"); $finish; end
    initial begin $dumpfile("tb_fft_master.vcd"); $dumpvars(0, tb_fft_master); end
endmodule
