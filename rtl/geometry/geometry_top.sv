`timescale 1ns / 1ps
`default_nettype none

module geometry_top
    import geometry_pkg::*;
(
    input logic clock,
    input logic reset,

    // Input vertices, including RGB222 color metadata.
    stream_if.consumer preprocess_in,

    // Output payload: gpu_pkg::raster_command_t.
    stream_if.producer geometry_out,

    // Assert after the frame's final input vertex is accepted.
    input  logic frame_end_valid,
    output logic frame_end_ready,

    input logic [1:0] ctrl,

    input transformation_matrix_t identity_matrix,
    input transformation_matrix_t rot_matrix,
    input transformation_matrix_t trans_matrix,
    input transformation_matrix_t comp_matrix
);

    typedef enum logic [1:0] {
        STATE_ACCEPT,
        STATE_DRAIN,
        STATE_SEND_END
    } frame_state_t;

    frame_state_t state;

    logic accept_enable;
    logic transform_busy;
    logic clipping_busy;
    logic forward_triangles;

    gpu_pkg::raster_command_t output_command;

    // Transformed clip-space triangles, including colors.
    stream_if #(
        .DATA_T(geometry_triangle_t)
    ) transform_to_clip ();

    // Completed screen-space triangles ready for rasterization.
    stream_if #(
        .DATA_T(gpu_pkg::raster_triangle_t)
    ) prepared_triangles ();

    geometry_control_unit controller (
        .clock(clock),
        .reset(reset),

        // New ports:
        .accept_enable(accept_enable),
        .busy(transform_busy),

        .objvector_in(preprocess_in),
        .triangle_out(transform_to_clip),

        .ctrl(ctrl),
        .identity_matrix(identity_matrix),
        .rot_matrix(rot_matrix),
        .trans_matrix(trans_matrix),
        .comp_matrix(comp_matrix)
    );

    // Proposed controller: still needs implementation.
    // Includes clipping, normalization, viewport conversion,
    // depth encoding, and preservation of color and inv_w.
    clipping_control_unit clipper (
        .clock(clock),
        .reset(reset),
        .busy(clipping_busy),

        .triangle_in (transform_to_clip),
        .triangle_out(prepared_triangles)
    );

    // Stop accepting new vertices after a frame-end request.
    // Existing calculations must continue running.
    assign accept_enable =
        !reset && (state == STATE_ACCEPT);

    // Do not accept frame end while a vertex is still offered.
    assign frame_end_ready =
        accept_enable && !preprocess_in.valid;

    // Completed triangles may leave while accepting input
    // or while finishing the frame's outstanding work.
    assign forward_triangles =
        !reset &&
        ((state == STATE_ACCEPT) || (state == STATE_DRAIN));

    assign prepared_triangles.ready =
        forward_triangles && geometry_out.ready;

    // Construct the outgoing raster command.
    always_comb begin
        output_command = '0;

        if (state == STATE_SEND_END) begin
            output_command.end_frame = 1'b1;
        end
        else begin
            output_command.end_frame = 1'b0;
            output_command.triangle = prepared_triangles.data;
        end
    end

    assign geometry_out.data = output_command;

    assign geometry_out.valid =
        !reset &&
        (
            (state == STATE_SEND_END) ||
            (forward_triangles && prepared_triangles.valid)
        );

    always_ff @(posedge clock) begin
        if (reset) begin
            state <= STATE_ACCEPT;
        end
        else begin
            case (state)

                STATE_ACCEPT: begin
                    if (frame_end_valid && frame_end_ready) begin
                        state <= STATE_DRAIN;
                    end
                end

                STATE_DRAIN: begin
                    // Wait until all calculations and triangle
                    // transfers for this frame have finished.
                    if (!transform_busy &&
                        !clipping_busy &&
                        !transform_to_clip.valid &&
                        !prepared_triangles.valid) begin

                        state <= STATE_SEND_END;
                    end
                end

                STATE_SEND_END: begin
                    // Hold the end command until accepted.
                    if (geometry_out.valid && geometry_out.ready) begin
                        state <= STATE_ACCEPT;
                    end
                end

                default: begin
                    state <= STATE_ACCEPT;
                end

            endcase
        end
    end

endmodule

`default_nettype wire
