`timescale 1ns / 1ps
`default_nettype none

// @title frame_controller
//! Handles clearing, drawing, and finishing a frame.
module frame_controller (
    // Clock and reset
    input logic clk,   //! Clock
    input logic rst_n, //! Active-low synchronous reset. Does not clear RAM.

    // Start request
    input logic start_valid,  //! Start request. Hold request and settings until start_ready.
    output logic start_ready,  //! Ready to start.
    input gpu_pkg::rgb444_t background_color,  //! RGB444 background color. Save on frame start.

    // Buffer clear request
    output logic clear_start_valid,  //! Start clearing the buffers. Hold until clear_start_ready.
    input logic clear_start_ready,  //! Clear module is ready to start.
    output gpu_pkg::rgb444_t clear_color,  //! RGB444 clear color. Save on clear start.

    // Buffer clear completion
    input  logic clear_done_valid,  //! All clear writes are finished. Hold until clear_done_ready.
    output logic clear_done_ready,  //! Ready for the clear-done signal.

    // Frame control
    output logic clear_active,  //! Clear module owns the buffer ports until its last write finishes.
    output logic draw_enable,  //! Allow triangle input after clearing. Stop at the end-of-frame marker.
    input  logic end_frame_accepted,  //! High for one cycle when the end-of-frame command is accepted.

    // End-of-frame marker
    input  logic fence_valid,  //! End-of-frame marker reached the end. All earlier writes are done. Hold until fence_ready.
    output logic fence_ready,  //! Ready to take the end-of-frame marker.

    // Frame completion
    output logic frame_done_valid,  //! Frame writes are finished. Hold until frame_done_ready.
    input  logic frame_done_ready,  //! Ready for the frame-done signal.

    // Status
    output logic busy  //! Still has work pending.
);
    typedef enum logic [2:0] {
        IDLE,
        CLEAR_START,
        CLEAR_WAIT,
        DRAW,
        DRAIN,
        DONE
    } frame_controller_state_t;

    frame_controller_state_t current_state, next_state;
    gpu_pkg::rgb444_t saved_bg_color;

    // STATE & COLOR REGISTER

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            current_state  <= IDLE;
            saved_bg_color <= '0;
        end else begin
            current_state <= next_state;

            if (current_state == IDLE && start_valid && start_ready) begin
                saved_bg_color <= background_color;
            end
        end
    end

    // OUTPUTS

    assign start_ready = rst_n && (current_state == IDLE);
    assign clear_start_valid = (current_state == CLEAR_START);
    assign clear_color = saved_bg_color;
    assign clear_done_ready = rst_n && (current_state == CLEAR_WAIT);
    assign clear_active = (current_state == CLEAR_START) || (current_state == CLEAR_WAIT);
    assign draw_enable = rst_n && (current_state == DRAW);
    assign fence_ready = rst_n && (current_state == DRAIN);
    assign frame_done_valid = (current_state == DONE);
    assign busy = (current_state != IDLE);

    // NEXT STATE

    always_comb begin
        next_state = current_state;

        unique case (current_state)
            IDLE: begin
                if (start_valid && start_ready) begin
                    next_state = CLEAR_START;
                end
            end
            CLEAR_START: begin
                if (clear_start_ready) begin
                    next_state = CLEAR_WAIT;
                end
            end
            CLEAR_WAIT: begin
                if (clear_done_valid && clear_done_ready) begin
                    next_state = DRAW;
                end
            end
            DRAW: begin
                if (end_frame_accepted) begin
                    next_state = DRAIN;
                end
            end
            DRAIN: begin
                if (fence_valid && fence_ready) begin
                    next_state = DONE;
                end
            end
            DONE: begin
                if (frame_done_ready) begin
                    next_state = IDLE;
                end
            end
            default: next_state = IDLE;
        endcase
    end

endmodule

`default_nettype wire
