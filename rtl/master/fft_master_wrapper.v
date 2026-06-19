//=============================================================================
// File: fft_master_wrapper.v
// Description: Master top-level wrapper for all five FFT architectures.
//              Enables runtime selection for comparative PPA analysis.
//
// Architectures:
//   0 - Fully Pipelined Radix-2 (Baseline)   -> fft_arch1_wrapper
//   1 - Approximate Computing FFT            -> fft_arch2_wrapper
//   2 - Split-Radix with Exact Multipliers   -> fft_arch3_wrapper
//   3 - Split-Radix with Karatsuba Mults     -> fft_arch4_wrapper
//   4 - Radix-4 FFT                          -> fft_arch5_wrapper
//=============================================================================
`timescale 1ns / 1ps

module fft_master_wrapper #(
    parameter FFT_SIZE             = 1024,
    parameter DATA_WIDTH          = 16,
    parameter TWIDDLE_WIDTH       = 16,
    parameter TARGET              = "FPGA",
    parameter INCLUDE_ARCH0       = 1,
    parameter INCLUDE_ARCH1       = 1,
    parameter INCLUDE_ARCH2       = 1,
    parameter INCLUDE_ARCH3       = 1,
    parameter INCLUDE_ARCH4       = 1,
    parameter ENABLE_PERF_COUNTERS = 1
)(
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire [2:0]              arch_sel,
    input  wire                    arch_sel_valid,
    input  wire                    clk_gate_en,
    input  wire                    sleep_mode,
    input  wire                    scan_en,
    input  wire                    scan_in,
    output wire                    scan_out,
    input  wire [2*DATA_WIDTH-1:0] s_axis_tdata,
    input  wire                    s_axis_tvalid,
    output wire                    s_axis_tready,
    input  wire                    s_axis_tlast,
    output wire [2*DATA_WIDTH-1:0] m_axis_tdata,
    output wire                    m_axis_tvalid,
    input  wire                    m_axis_tready,
    output wire                    m_axis_tlast,
    output wire                    frame_done,
    output wire                    overflow,
    output wire [4:0]              error_flags,
    output wire [2:0]              active_arch,
    output wire [3:0]              num_stages,
    output wire [31:0]             perf_cycle_count,
    output wire [31:0]             perf_frame_count,
    output wire [31:0]             perf_latency,
    input  wire                    perf_counter_rst
);

    //-------------------------------------------------------------------------
    // Architecture selection register (safe switch only when idle)
    //-------------------------------------------------------------------------
    reg [2:0] arch_sel_reg;
    wire arch_busy;
    reg frame_in_progress;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) arch_sel_reg <= 3'd0;
        else if (arch_sel_valid && !arch_busy && (arch_sel <= 3'd4)) arch_sel_reg <= arch_sel;
    end
    assign active_arch = arch_sel_reg;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) frame_in_progress <= 1'b0;
        else begin
            if (s_axis_tvalid && s_axis_tready && !frame_in_progress) frame_in_progress <= 1'b1;
            else if (frame_done) frame_in_progress <= 1'b0;
        end
    end
    assign arch_busy = frame_in_progress;

    //-------------------------------------------------------------------------
    // Common clock gating
    //-------------------------------------------------------------------------
    wire clk_gated;
    generate
        if (TARGET == "ASIC") begin : gen_asic_clkgate
            reg clk_en_latched;
            always @(clk or clk_gate_en or sleep_mode)
                if (!clk) clk_en_latched <= clk_gate_en & ~sleep_mode;
            assign clk_gated = clk & clk_en_latched;
        end else begin : gen_fpga_clkgate
            assign clk_gated = clk;
        end
    endgenerate

    //-------------------------------------------------------------------------
    // Per-architecture instances (inactive ones held in sleep_mode)
    //-------------------------------------------------------------------------
    wire [2*DATA_WIDTH-1:0] a0_td,a1_td,a2_td,a3_td,a4_td;
    wire a0_tv,a1_tv,a2_tv,a3_tv,a4_tv;
    wire a0_tl,a1_tl,a2_tl,a3_tl,a4_tl;
    wire a0_rdy,a1_rdy,a2_rdy,a3_rdy,a4_rdy;
    wire a0_fd,a1_fd,a2_fd,a3_fd,a4_fd;
    wire a0_ov,a1_ov,a2_ov,a3_ov,a4_ov;
    wire [3:0] a0_ef,a1_ef,a2_ef,a3_ef,a4_ef;
    wire [3:0] a0_ns,a1_ns,a2_ns,a3_ns,a4_ns;

    generate
        if (INCLUDE_ARCH0) begin : gen_a0
            fft_arch1_wrapper #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH), .TARGET(TARGET)) u_a0 (
                .clk(clk_gated), .rst_n(rst_n), .clk_gate_en(1'b1), .sleep_mode(arch_sel_reg != 3'd0),
                .scan_en(scan_en), .scan_in(scan_in), .scan_out(),
                .data_in(s_axis_tdata), .data_in_valid(s_axis_tvalid & (arch_sel_reg==3'd0)), .data_in_ready(a0_rdy), .data_in_last(s_axis_tlast),
                .data_out(a0_td), .data_out_valid(a0_tv), .data_out_ready(m_axis_tready), .data_out_last(a0_tl),
                .frame_done(a0_fd), .overflow(a0_ov), .error_flags(a0_ef), .num_stages(a0_ns));
        end else begin : gen_no_a0
            assign a0_td=0; assign a0_tv=0; assign a0_tl=0; assign a0_rdy=0; assign a0_fd=0; assign a0_ov=0; assign a0_ef=0; assign a0_ns=0;
        end
    endgenerate

    generate
        if (INCLUDE_ARCH1) begin : gen_a1
            fft_arch2_wrapper #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH), .TARGET(TARGET)) u_a1 (
                .clk(clk_gated), .rst_n(rst_n), .clk_gate_en(1'b1), .sleep_mode(arch_sel_reg != 3'd1),
                .scan_en(scan_en), .scan_in(scan_in), .scan_out(),
                .data_in(s_axis_tdata), .data_in_valid(s_axis_tvalid & (arch_sel_reg==3'd1)), .data_in_ready(a1_rdy), .data_in_last(s_axis_tlast),
                .data_out(a1_td), .data_out_valid(a1_tv), .data_out_ready(m_axis_tready), .data_out_last(a1_tl),
                .frame_done(a1_fd), .overflow(a1_ov), .error_flags(a1_ef), .num_stages(a1_ns));
        end else begin : gen_no_a1
            assign a1_td=0; assign a1_tv=0; assign a1_tl=0; assign a1_rdy=0; assign a1_fd=0; assign a1_ov=0; assign a1_ef=0; assign a1_ns=0;
        end
    endgenerate

    generate
        if (INCLUDE_ARCH2) begin : gen_a2
            fft_arch3_wrapper #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH), .TARGET(TARGET)) u_a2 (
                .clk(clk_gated), .rst_n(rst_n), .clk_gate_en(1'b1), .sleep_mode(arch_sel_reg != 3'd2),
                .scan_en(scan_en), .scan_in(scan_in), .scan_out(),
                .data_in(s_axis_tdata), .data_in_valid(s_axis_tvalid & (arch_sel_reg==3'd2)), .data_in_ready(a2_rdy), .data_in_last(s_axis_tlast),
                .data_out(a2_td), .data_out_valid(a2_tv), .data_out_ready(m_axis_tready), .data_out_last(a2_tl),
                .frame_done(a2_fd), .overflow(a2_ov), .error_flags(a2_ef), .num_stages(a2_ns));
        end else begin : gen_no_a2
            assign a2_td=0; assign a2_tv=0; assign a2_tl=0; assign a2_rdy=0; assign a2_fd=0; assign a2_ov=0; assign a2_ef=0; assign a2_ns=0;
        end
    endgenerate

    generate
        if (INCLUDE_ARCH3) begin : gen_a3
            fft_arch4_wrapper #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH), .TARGET(TARGET)) u_a3 (
                .clk(clk_gated), .rst_n(rst_n), .clk_gate_en(1'b1), .sleep_mode(arch_sel_reg != 3'd3),
                .scan_en(scan_en), .scan_in(scan_in), .scan_out(),
                .data_in(s_axis_tdata), .data_in_valid(s_axis_tvalid & (arch_sel_reg==3'd3)), .data_in_ready(a3_rdy), .data_in_last(s_axis_tlast),
                .data_out(a3_td), .data_out_valid(a3_tv), .data_out_ready(m_axis_tready), .data_out_last(a3_tl),
                .frame_done(a3_fd), .overflow(a3_ov), .error_flags(a3_ef), .num_stages(a3_ns));
        end else begin : gen_no_a3
            assign a3_td=0; assign a3_tv=0; assign a3_tl=0; assign a3_rdy=0; assign a3_fd=0; assign a3_ov=0; assign a3_ef=0; assign a3_ns=0;
        end
    endgenerate

    generate
        if (INCLUDE_ARCH4) begin : gen_a4
            fft_arch5_wrapper #(.FFT_SIZE(FFT_SIZE), .DATA_WIDTH(DATA_WIDTH), .TWIDDLE_WIDTH(TWIDDLE_WIDTH), .TARGET(TARGET)) u_a4 (
                .clk(clk_gated), .rst_n(rst_n), .clk_gate_en(1'b1), .sleep_mode(arch_sel_reg != 3'd4),
                .scan_en(scan_en), .scan_in(scan_in), .scan_out(),
                .data_in(s_axis_tdata), .data_in_valid(s_axis_tvalid & (arch_sel_reg==3'd4)), .data_in_ready(a4_rdy), .data_in_last(s_axis_tlast),
                .data_out(a4_td), .data_out_valid(a4_tv), .data_out_ready(m_axis_tready), .data_out_last(a4_tl),
                .frame_done(a4_fd), .overflow(a4_ov), .error_flags(a4_ef), .num_stages(a4_ns));
        end else begin : gen_no_a4
            assign a4_td=0; assign a4_tv=0; assign a4_tl=0; assign a4_rdy=0; assign a4_fd=0; assign a4_ov=0; assign a4_ef=0; assign a4_ns=0;
        end
    endgenerate

    //-------------------------------------------------------------------------
    // Output multiplexing
    //-------------------------------------------------------------------------
    reg [2*DATA_WIDTH-1:0] td_mux;
    reg tv_mux, tl_mux, rdy_mux, fd_mux, ov_mux;
    reg [3:0] ef_mux, ns_mux;
    always @(*) begin
        case (arch_sel_reg)
            3'd0: begin td_mux=a0_td; tv_mux=a0_tv; tl_mux=a0_tl; rdy_mux=a0_rdy; fd_mux=a0_fd; ov_mux=a0_ov; ef_mux=a0_ef; ns_mux=a0_ns; end
            3'd1: begin td_mux=a1_td; tv_mux=a1_tv; tl_mux=a1_tl; rdy_mux=a1_rdy; fd_mux=a1_fd; ov_mux=a1_ov; ef_mux=a1_ef; ns_mux=a1_ns; end
            3'd2: begin td_mux=a2_td; tv_mux=a2_tv; tl_mux=a2_tl; rdy_mux=a2_rdy; fd_mux=a2_fd; ov_mux=a2_ov; ef_mux=a2_ef; ns_mux=a2_ns; end
            3'd3: begin td_mux=a3_td; tv_mux=a3_tv; tl_mux=a3_tl; rdy_mux=a3_rdy; fd_mux=a3_fd; ov_mux=a3_ov; ef_mux=a3_ef; ns_mux=a3_ns; end
            3'd4: begin td_mux=a4_td; tv_mux=a4_tv; tl_mux=a4_tl; rdy_mux=a4_rdy; fd_mux=a4_fd; ov_mux=a4_ov; ef_mux=a4_ef; ns_mux=a4_ns; end
            default: begin td_mux=0; tv_mux=0; tl_mux=0; rdy_mux=0; fd_mux=0; ov_mux=0; ef_mux=0; ns_mux=0; end
        endcase
    end

    assign m_axis_tdata  = td_mux;
    assign m_axis_tvalid = tv_mux;
    assign m_axis_tlast  = tl_mux;
    assign s_axis_tready = rdy_mux;
    assign frame_done    = fd_mux;
    assign overflow      = ov_mux;
    assign error_flags   = {arch_busy, ef_mux};
    assign num_stages    = ns_mux;
    assign scan_out      = scan_in;

    //-------------------------------------------------------------------------
    // Performance counters
    //-------------------------------------------------------------------------
    generate
        if (ENABLE_PERF_COUNTERS) begin : gen_perf
            reg [31:0] cycle_counter, frame_counter, latency_counter, latency_start;
            reg latency_measuring;
            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) cycle_counter <= 0;
                else if (perf_counter_rst) cycle_counter <= 0;
                else cycle_counter <= cycle_counter + 1'b1;
            end
            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) frame_counter <= 0;
                else if (perf_counter_rst) frame_counter <= 0;
                else if (frame_done) frame_counter <= frame_counter + 1'b1;
            end
            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin latency_counter <= 0; latency_start <= 0; latency_measuring <= 1'b0; end
                else if (perf_counter_rst) begin latency_counter <= 0; latency_start <= 0; latency_measuring <= 1'b0; end
                else begin
                    if (s_axis_tvalid && s_axis_tready && !frame_in_progress) begin latency_start <= cycle_counter; latency_measuring <= 1'b1; end
                    if (m_axis_tvalid && m_axis_tready && latency_measuring) begin latency_counter <= cycle_counter - latency_start; latency_measuring <= 1'b0; end
                end
            end
            assign perf_cycle_count = cycle_counter;
            assign perf_frame_count = frame_counter;
            assign perf_latency     = latency_counter;
        end else begin : gen_no_perf
            assign perf_cycle_count = 0;
            assign perf_frame_count = 0;
            assign perf_latency     = 0;
        end
    endgenerate

endmodule
