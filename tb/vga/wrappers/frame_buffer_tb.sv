`timescale 1ns / 1ps
`default_nettype none

module frame_buffer_tb #(
    parameter int unsigned PIXEL_COUNT = gpu_pkg::PIXEL_COUNT
) (
    input  logic                 clk,
    input  logic                 rst_n,
    // Read port
    input  logic                 read_request_valid,
    output logic                 read_request_ready,
    input  gpu_pkg::pixel_addr_t read_address,
    output logic                 read_response_valid,
    input  logic                 read_response_ready,
    output gpu_pkg::rgb444_t     read_data,
    // Write port
    input  logic                 write_request_valid,
    output logic                 write_request_ready,
    input  gpu_pkg::pixel_addr_t write_address,
    input  gpu_pkg::rgb444_t     write_color,
    output logic                 write_done_valid,
    input  logic                 write_done_ready,
    // Swap handshake
    input  logic                 frame_done_valid,
    output logic                 frame_done_ready
);

    memory_read_if #(
        .ADDR_T(gpu_pkg::pixel_addr_t),
        .DATA_T(gpu_pkg::rgb444_t)
    ) frame_buffer_read ();

    memory_write_if #(.DATA_T(gpu_pkg::color_write_t)) frame_buffer_write ();

    // READ INTERFACE

    assign frame_buffer_read.request_valid  = read_request_valid;
    assign read_request_ready               = frame_buffer_read.request_ready;
    assign frame_buffer_read.address        = read_address;
    assign read_response_valid              = frame_buffer_read.response_valid;
    assign frame_buffer_read.response_ready = read_response_ready;
    assign read_data                        = frame_buffer_read.data;

    // WRITE INTERFACE

    assign frame_buffer_write.request_valid = write_request_valid;
    assign write_request_ready              = frame_buffer_write.request_ready;
    assign frame_buffer_write.data          = '{address: write_address, color: write_color};
    assign write_done_valid                 = frame_buffer_write.done_valid;
    assign frame_buffer_write.done_ready    = write_done_ready;

    frame_buffer #(
        .PIXEL_COUNT(PIXEL_COUNT)
    ) dut (
        .clk               (clk),
        .rst_n             (rst_n),
        .frame_buffer_read (frame_buffer_read),
        .frame_buffer_write(frame_buffer_write),
        .frame_done_valid  (frame_done_valid),
        .frame_done_ready  (frame_done_ready)
    );

endmodule

`default_nettype wire
