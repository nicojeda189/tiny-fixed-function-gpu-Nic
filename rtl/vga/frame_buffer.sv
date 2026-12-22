`timescale 1ns / 1ps
`default_nettype none

// @title frame_buffer
//! Double-buffered framebuffer storing RGB444 color for every pixel.
module frame_buffer #(
    parameter int unsigned PIXEL_COUNT = gpu_pkg::PIXEL_COUNT
) (
    input logic clk,   //! System clock (NOT VGA)
    input logic rst_n, //! Active-low synchronous reset. Does not clear RAM.

    memory_read_if.storage  frame_buffer_read,  //! VGA/display pixel reads
    memory_write_if.storage frame_buffer_write, //! Rasterizer pixel writes

    input  logic frame_done_valid,  //! Rasterizer finished a frame. Hold until frame_done_ready.
    output logic frame_done_ready   //! Ready to swap front and back buffers.
);

    localparam int ADDR_WIDTH = $clog2(PIXEL_COUNT);

    (* ram_style = "block" *)
    gpu_pkg::rgb444_t back[0:PIXEL_COUNT-1];
    (* ram_style = "block" *)
    gpu_pkg::rgb444_t front[0:PIXEL_COUNT-1];

    // Back = 0, front = 1
    logic front_sel;
    logic read_sel_q;
    gpu_pkg::rgb444_t back_rdata;
    gpu_pkg::rgb444_t front_rdata;

    // Flags indicating a result is waiting for acceptance.
    logic read_valid;
    logic write_valid;

    // Request handshake conditions.
    logic read_fire;
    logic write_fire;

    // BUFFER SWAP

    assign frame_done_ready = rst_n && !frame_buffer_write.request_valid && !write_valid;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            front_sel <= 1'b0;
        end else if (frame_done_valid && frame_done_ready) begin
            front_sel <= ~front_sel;
        end
    end

    // READ INTERFACE

    assign frame_buffer_read.response_valid = read_valid;
    assign frame_buffer_read.request_ready =
        rst_n && (!read_valid || frame_buffer_read.response_ready);
    assign frame_buffer_read.data = read_sel_q ? front_rdata : back_rdata;

    assign read_fire = frame_buffer_read.request_valid && frame_buffer_read.request_ready;

    // Read memory only when a request is accepted.
    always_ff @(posedge clk) begin
        if (read_fire) begin
            back_rdata  <= back[frame_buffer_read.address[ADDR_WIDTH-1:0]];
            front_rdata <= front[frame_buffer_read.address[ADDR_WIDTH-1:0]];
            read_sel_q  <= front_sel;
        end
    end

    // Hold the response flag during a stall.
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            read_valid <= 1'b0;
        end else if (frame_buffer_read.request_ready) begin
            read_valid <= frame_buffer_read.request_valid;
        end
    end

    // WRITE INTERFACE

    assign frame_buffer_write.done_valid = write_valid;
    assign frame_buffer_write.request_ready =
        rst_n && (!write_valid || frame_buffer_write.done_ready);

    assign write_fire = frame_buffer_write.request_valid && frame_buffer_write.request_ready;

    // Commit the write to whichever buffer is currently the back buffer.
    always_ff @(posedge clk) begin
        if (write_fire && front_sel) begin
            back[frame_buffer_write.data.address[ADDR_WIDTH-1:0]] <= frame_buffer_write.data.color;
        end
    end

    always_ff @(posedge clk) begin
        if (write_fire && !front_sel) begin
            front[frame_buffer_write.data.address[ADDR_WIDTH-1:0]] <= frame_buffer_write.data.color;
        end
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            write_valid <= 1'b0;
        end else if (frame_buffer_write.request_ready) begin
            write_valid <= frame_buffer_write.request_valid;
        end
    end

endmodule

`default_nettype wire
