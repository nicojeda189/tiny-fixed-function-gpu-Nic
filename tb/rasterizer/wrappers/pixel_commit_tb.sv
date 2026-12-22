`timescale 1ns / 1ps
`default_nettype none

module pixel_commit_tb (
    input logic clk,
    input logic rst_n,
    // Fragment input
    input logic in_valid,
    output logic in_ready,
    input logic [$bits(rasterizer_pkg::fragment_t)-1:0] in_data,
    // End-of-frame
    output logic fence_valid,
    input logic fence_ready,
    // Status
    output logic busy,
    // Depth read
    output logic depth_request_valid,
    input logic depth_request_ready,
    output gpu_pkg::pixel_addr_t depth_address,
    output logic depth_response_ready,
    input logic depth_response_valid,
    input gpu_pkg::depth_t depth_data,
    // Depth write
    output logic depth_write_request_valid,
    input logic depth_write_request_ready,
    output logic [$bits(rasterizer_pkg::depth_write_t)-1:0] depth_write_data,
    output logic depth_write_done_ready,
    input logic depth_write_done_valid,
    // Color write
    output logic color_write_request_valid,
    input logic color_write_request_ready,
    output logic [$bits(gpu_pkg::color_write_t)-1:0] color_write_data,
    output logic color_write_done_ready,
    input logic color_write_done_valid
);

    stream_if #(.DATA_T(rasterizer_pkg::fragment_t)) input_stream ();

    memory_read_if #(
        .ADDR_T(gpu_pkg::pixel_addr_t),
        .DATA_T(gpu_pkg::depth_t)
    ) depth_read ();

    memory_write_if #(.DATA_T(rasterizer_pkg::depth_write_t)) depth_write ();

    memory_write_if #(.DATA_T(gpu_pkg::color_write_t)) color_write ();

    // FRAGMENT INPUT

    assign input_stream.valid        = in_valid;
    assign input_stream.data         = rasterizer_pkg::fragment_t'(in_data);
    assign in_ready                  = input_stream.ready;

    // DEPTH READ

    assign depth_request_valid       = depth_read.request_valid;
    assign depth_read.request_ready  = depth_request_ready;
    assign depth_address             = depth_read.address;
    assign depth_response_ready      = depth_read.response_ready;
    assign depth_read.response_valid = depth_response_valid;
    assign depth_read.data           = depth_data;

    // DEPTH WRITE

    assign depth_write_request_valid = depth_write.request_valid;
    assign depth_write.request_ready = depth_write_request_ready;
    assign depth_write_data          = depth_write.data;
    assign depth_write_done_ready    = depth_write.done_ready;
    assign depth_write.done_valid    = depth_write_done_valid;

    // COLOR WRITE

    assign color_write_request_valid = color_write.request_valid;
    assign color_write.request_ready = color_write_request_ready;
    assign color_write_data          = color_write.data;
    assign color_write_done_ready    = color_write.done_ready;
    assign color_write.done_valid    = color_write_done_valid;

    pixel_commit dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .fence_valid (fence_valid),
        .fence_ready (fence_ready),
        .busy        (busy),
        .input_stream(input_stream),
        .depth_read  (depth_read),
        .depth_write (depth_write),
        .color_write (color_write)
    );

endmodule

`default_nettype wire
