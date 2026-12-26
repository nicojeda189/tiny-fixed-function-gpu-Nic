`timescale 1ns / 1ps
`default_nettype none

// @title pixel_commit
//! Checks depth, then writes depth and color if the pixel is closer.
//!
//! Handles one fragment at a time:
//!   1. Accept a fragment and compute its pixel address (y * RENDER_WIDTH + x).
//!   2. Read the stored depth at that address.
//!   3. Depth test: the new fragment passes only if z < stored (smaller is closer).
//!      DEPTH_CLEAR (all ones) therefore can never be drawn, and ties keep the
//!      pixel that was drawn first.
//!   4. On pass, write depth and color, then wait until both writes are done.
//! Because every write finishes before the next fragment is accepted, a later
//! fragment always reads the newest depth (no read-after-write hazard), and the
//! end-of-frame fence can be raised as soon as it arrives.
//! Fragments outside the render area are dropped as a safety net.
module pixel_commit (
    // Clock and reset
    input logic clk,   //! Clock
    input logic rst_n, //! Active-low synchronous reset. Does not clear RAM.

    // End-of-frame marker
    output logic fence_valid,  //! End-of-frame marker reached the end. All earlier writes are done. Hold until fence_ready.
    input logic fence_ready,  //! Ready to take the end-of-frame marker.

    // Status
    output logic busy,  //! Still has work pending.

    // Input stream
    stream_if.consumer input_stream,  //! rasterizer_pkg::fragment_t fragments

    // Depth reads
    memory_read_if.requester depth_read,  //! Read stored depth

    // Depth writes
    memory_write_if.requester depth_write,  //! Pixel address, depth, and write completion

    // Color writes
    memory_write_if.requester color_write  //! Pixel address, RGB444 color, and write completion
);
    import gpu_pkg::*;
    import rasterizer_pkg::*;

    localparam pixel_addr_t ROW_STRIDE = pixel_addr_t'(RENDER_WIDTH);

    // States:
    //   S_IDLE      - waiting for a fragment
    //   S_READ_REQ  - sending the depth read request
    //   S_READ_RESP - waiting for the stored depth, then testing
    //   S_WRITE     - writing depth and color, waiting for both to finish
    //   S_FENCE     - holding the end-of-frame fence
    typedef enum logic [2:0] {
        S_IDLE,
        S_READ_REQ,
        S_READ_RESP,
        S_WRITE,
        S_FENCE
    } state_t;

    state_t state;

    // Saved fragment fields
    depth_t saved_z;
    rgb444_t saved_color;
    pixel_addr_t address;

    // Per-pixel write progress
    // Write request was taken
    logic depth_accepted, color_accepted;
    // Write is finished
    logic depth_done, color_done;

    fragment_t incoming;
    logic      in_bounds;
    logic      take_fragment;
    logic      depth_pass;
    logic depth_accept_now, color_accept_now, depth_done_now, color_done_now;
    logic writes_finished;

    assign incoming = fragment_t'(input_stream.data);
    assign in_bounds = (int'(incoming.x) < RENDER_WIDTH) && (int'(incoming.y) < RENDER_HEIGHT);
    assign take_fragment = input_stream.valid && input_stream.ready;
    // Depth test: smaller is closer
    assign depth_pass = saved_z < depth_read.data;

    // Handshakes
    assign input_stream.ready = rst_n && (state == S_IDLE);

    assign depth_read.request_valid = rst_n && (state == S_READ_REQ);
    assign depth_read.address = address;
    assign depth_read.response_ready = rst_n && (state == S_READ_RESP);

    assign depth_write.request_valid = rst_n && (state == S_WRITE) && !depth_accepted;
    assign depth_write.data = depth_write_t'{address: address, depth: saved_z};
    assign depth_write.done_ready = rst_n && (state == S_WRITE) && !depth_done;

    assign color_write.request_valid = rst_n && (state == S_WRITE) && !color_accepted;
    assign color_write.data = color_write_t'{address: address, color: saved_color};
    assign color_write.done_ready = rst_n && (state == S_WRITE) && !color_done;

    assign depth_accept_now = depth_write.request_valid && depth_write.request_ready;
    assign color_accept_now = color_write.request_valid && color_write.request_ready;
    assign depth_done_now = depth_write.done_valid && depth_write.done_ready;
    assign color_done_now = color_write.done_valid && color_write.done_ready;
    assign writes_finished = (depth_done || depth_done_now) && (color_done || color_done_now);

    assign fence_valid = rst_n && (state == S_FENCE);
    assign busy = (state != S_IDLE);

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state <= S_IDLE;
            saved_z <= '0;
            saved_color <= '0;
            address <= '0;
            depth_accepted <= 1'b0;
            color_accepted <= 1'b0;
            depth_done <= 1'b0;
            color_done <= 1'b0;
        end else begin
            unique case (state)
                S_IDLE: begin
                    if (take_fragment) begin
                        saved_z <= incoming.z;
                        saved_color <= incoming.color;
                        address <= pixel_addr_t'(incoming.y) * ROW_STRIDE +
                            pixel_addr_t'(incoming.x);
                        if (incoming.end_frame) state <= S_FENCE;
                        else if (in_bounds) state <= S_READ_REQ;
                    end
                end

                S_READ_REQ: begin
                    if (depth_read.request_ready) state <= S_READ_RESP;
                end

                S_READ_RESP: begin
                    if (depth_read.response_valid && depth_read.response_ready) begin
                        if (depth_pass) begin
                            depth_accepted <= 1'b0;
                            color_accepted <= 1'b0;
                            depth_done <= 1'b0;
                            color_done <= 1'b0;
                            state <= S_WRITE;
                        end else begin
                            // Something closer is already there
                            state <= S_IDLE;
                        end
                    end
                end

                S_WRITE: begin
                    if (depth_accept_now) depth_accepted <= 1'b1;
                    if (color_accept_now) color_accepted <= 1'b1;
                    if (depth_done_now) depth_done <= 1'b1;
                    if (color_done_now) color_done <= 1'b1;
                    if (writes_finished) state <= S_IDLE;
                end

                S_FENCE: begin
                    if (fence_ready) state <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
