`timescale 1ns / 1ps
`default_nettype none

// @title z_buffer
//! Stores the closest depth at each pixel.
module z_buffer #(
    parameter int unsigned PIXEL_COUNT = gpu_pkg::PIXEL_COUNT
) (
    input logic clk,
    input logic rst_n,

    memory_read_if.storage  depth_read,
    memory_write_if.storage depth_write
);

    (* ram_style = "block" *)
    gpu_pkg::depth_t mem[0:PIXEL_COUNT-1];

    // Flags indicating a result is waiting for acceptance.
    logic read_valid;
    logic write_valid;

    // Request handshake conditions.
    logic read_fire;
    logic write_fire;

    // READ INTERFACE

    assign depth_read.response_valid = read_valid;
    assign depth_read.request_ready = rst_n && (!read_valid || depth_read.response_ready);

    assign read_fire = depth_read.request_valid && depth_read.request_ready;

    // Read memory only when a request is accepted.
    always_ff @(posedge clk) begin
        if (read_fire) begin
            depth_read.data <= mem[depth_read.address];
        end
    end

    // Hold the response flag during a stall.
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            read_valid <= 1'b0;
        end else if (depth_read.request_ready) begin
            read_valid <= depth_read.request_valid;
        end
    end

    // WRITE INTERFACE

    assign depth_write.done_valid = write_valid;
    assign depth_write.request_ready = rst_n && (!write_valid || depth_write.done_ready);

    assign write_fire = depth_write.request_valid && depth_write.request_ready;

    // Commit the write at the accepting rising edge.
    always_ff @(posedge clk) begin
        if (write_fire) begin
            mem[depth_write.data.address] <= depth_write.data.depth;
        end
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            write_valid <= 1'b0;
        end else if (depth_write.request_ready) begin
            write_valid <= depth_write.request_valid;
        end
    end

endmodule

`default_nettype wire
