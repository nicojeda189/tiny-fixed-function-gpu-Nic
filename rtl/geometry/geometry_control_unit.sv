`timescale 1ns / 1ps
`default_nettype none

module geometry_control_unit
    import geometry_pkg::*;
(
    input logic clock,
    input logic reset,
    input logic accept_enable,
    output logic busy,  // added, will help with handshaking
    // One object-space vertex enters at a time.
    stream_if.consumer objvector_in,

    // One complete transformed triangle leaves at a time.
    stream_if.producer triangle_out,

    // 00 = projection
    // 01 = projection * rotation
    // 10 = projection * translation
    // 11 = projection * rotation * translation = composite
    input logic [1:0] ctrl,

    input transformation_matrix_t identity_matrix,
    input transformation_matrix_t rot_matrix,
    input transformation_matrix_t trans_matrix,
    input transformation_matrix_t comp_matrix
);


    typedef enum logic [1:0] {
        STATE_IDLE,
        STATE_LAUNCH_DOT,
        STATE_WAIT_DOT,
        STATE_HOLD_TRIANGLE
    } controller_state_t;

    controller_state_t state;


    // 0 = vertex 1, 1 = vertex 2, 2 = vertex 3.
    logic [1:0] counter;


    logic input_vertex_fire;
    logic dot_valid_in;
    logic dot_valid_out;
    logic triangle_out_fire;


    xyzw_vector_t objvector_reg;

    transformation_matrix_t active_matrix;
    transformation_matrix_t selected_matrix;

    geometry_triangle_t transformed_triangle;


    xyzw_vector_t matrix_row_x;
    xyzw_vector_t matrix_row_y;
    xyzw_vector_t matrix_row_z;
    xyzw_vector_t matrix_row_w;


    logic signed [65:0] out_x;
    logic signed [65:0] out_y;
    logic signed [65:0] out_z;
    logic signed [65:0] out_w;


    logic valid_out_x;
    logic valid_out_y;
    logic valid_out_z;
    logic valid_out_w;


    // Converts the dot-product Q32.32 result to Q16.16.
    /* verilator lint_off UNUSEDSIGNAL */
    function automatic geometry_scalar_t q32_to_q16(input logic signed [65:0] value);
        q32_to_q16 = value[47:16];
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */


    assign objvector_in.ready = !reset && accept_enable && (state == STATE_IDLE);
    // added busy to help with ready and idle to make it more precise, 
    assign busy = (state != STATE_IDLE) || (counter != 2'd0);

    assign input_vertex_fire = objvector_in.valid && objvector_in.ready;


    assign dot_valid_in = (state == STATE_LAUNCH_DOT);

    assign dot_valid_out = valid_out_x && valid_out_y && valid_out_z && valid_out_w;


    assign triangle_out.valid = (state == STATE_HOLD_TRIANGLE);

    assign triangle_out.data = transformed_triangle;

    assign triangle_out_fire = triangle_out.valid && triangle_out.ready;


    always_comb begin
        case (ctrl)

            2'b00: selected_matrix = identity_matrix;
            2'b01: selected_matrix = rot_matrix;
            2'b10: selected_matrix = trans_matrix;
            2'b11: selected_matrix = comp_matrix;

            default: selected_matrix = identity_matrix;

        endcase
    end


    always_comb begin

        matrix_row_x = '{
            x: active_matrix[0][0],
            y: active_matrix[0][1],
            z: active_matrix[0][2],
            w: active_matrix[0][3],
            color: '0
        };

        matrix_row_y = '{
            x: active_matrix[1][0],
            y: active_matrix[1][1],
            z: active_matrix[1][2],
            w: active_matrix[1][3],
            color: '0
        };

        matrix_row_z = '{
            x: active_matrix[2][0],
            y: active_matrix[2][1],
            z: active_matrix[2][2],
            w: active_matrix[2][3],
            color: '0
        };

        matrix_row_w = '{
            x: active_matrix[3][0],
            y: active_matrix[3][1],
            z: active_matrix[3][2],
            w: active_matrix[3][3],
            color: '0
        };

    end


    dot_product dot_product_x (
        .valid_in (dot_valid_in),
        .clock    (clock),
        .reset    (reset),
        .vector1  (objvector_reg),
        .vector2  (matrix_row_x),
        .dot      (out_x),
        .valid_out(valid_out_x)
    );

    dot_product dot_product_y (
        .valid_in (dot_valid_in),
        .clock    (clock),
        .reset    (reset),
        .vector1  (objvector_reg),
        .vector2  (matrix_row_y),
        .dot      (out_y),
        .valid_out(valid_out_y)
    );

    dot_product dot_product_z (
        .valid_in (dot_valid_in),
        .clock    (clock),
        .reset    (reset),
        .vector1  (objvector_reg),
        .vector2  (matrix_row_z),
        .dot      (out_z),
        .valid_out(valid_out_z)
    );

    dot_product dot_product_w (
        .valid_in (dot_valid_in),
        .clock    (clock),
        .reset    (reset),
        .vector1  (objvector_reg),
        .vector2  (matrix_row_w),
        .dot      (out_w),
        .valid_out(valid_out_w)
    );


    always_ff @(posedge clock) begin

        if (reset) begin
            // Reset the controller back to the beginning so it can
            // start collecting a new triangle from vertex 1.

            state <= STATE_IDLE;
            counter <= 2'd0;

            objvector_reg <= '0;
            active_matrix <= '0;
            transformed_triangle <= '0;
        end else begin

            case (state)

                STATE_IDLE: begin
                    // This is where the controller waits for the next
                    // object-space vertex to be accepted.

                    if (input_vertex_fire) begin
                        // Save the vertex and the matrix before sending
                        // the saved values into the dot products.

                        objvector_reg <= objvector_in.data;
                        active_matrix <= selected_matrix;

                        state <= STATE_LAUNCH_DOT;
                    end
                end


                STATE_LAUNCH_DOT: begin
                    // This state gives the dot products their valid signal.
                    // It only launches the calculation for the vertex saved above.

                    state <= STATE_WAIT_DOT;
                end


                STATE_WAIT_DOT: begin
                    // Wait here until the dot products finish.
                    // Once valid_out arrives, save the transformed result
                    // into whichever triangle vector the counter selects.

                    if (dot_valid_out) begin

                        case (counter)

                            2'd0: begin
                                // Save the first transformed vertex.
                                // q32_to_q16 still needs to be defined as the
                                // Q32.32-to-Q16.16 truncation/conversion step.

                                transformed_triangle.vector_1.x <= q32_to_q16(out_x);
                                transformed_triangle.vector_1.y <= q32_to_q16(out_y);
                                transformed_triangle.vector_1.z <= q32_to_q16(out_z);
                                transformed_triangle.vector_1.w <= q32_to_q16(out_w);
                                transformed_triangle.vector_1.color <= objvector_reg.color;

                                counter <= 2'd1;
                                state <= STATE_IDLE;
                            end


                            2'd1: begin
                                // Save the second transformed vertex.
                                // The first vector stays saved because only
                                // vector_2 is being changed in this branch.

                                transformed_triangle.vector_2.x <= q32_to_q16(out_x);
                                transformed_triangle.vector_2.y <= q32_to_q16(out_y);
                                transformed_triangle.vector_2.z <= q32_to_q16(out_z);
                                transformed_triangle.vector_2.w <= q32_to_q16(out_w);
                                transformed_triangle.vector_2.color <= objvector_reg.color;

                                counter <= 2'd2;
                                state <= STATE_IDLE;
                            end


                            2'd2: begin
                                // Save the third transformed vertex.
                                // After this, all three vectors are stored inside
                                // transformed_triangle and the triangle is complete.

                                transformed_triangle.vector_3.x <= q32_to_q16(out_x);
                                transformed_triangle.vector_3.y <= q32_to_q16(out_y);
                                transformed_triangle.vector_3.z <= q32_to_q16(out_z);
                                transformed_triangle.vector_3.w <= q32_to_q16(out_w);
                                transformed_triangle.vector_3.color <= objvector_reg.color;

                                counter <= 2'd0;

                                // Hold the finished triangle here so it cannot
                                // be overwritten before clipping accepts it.

                                state <= STATE_HOLD_TRIANGLE;
                            end

                            default: begin
                                counter <= 2'd0;
                                state   <= STATE_IDLE;
                            end

                        endcase
                    end

                end


                STATE_HOLD_TRIANGLE: begin
                    // The complete triangle stays stored in
                    // transformed_triangle while clipping is not ready.
                    // triangle_out_fire still needs to be connected to the
                    // valid/ready handshake between this unit and clipping.

                    if (triangle_out_fire) begin
                        // Clipping accepted the triangle, so the controller
                        // can begin collecting the next one.

                        state <= STATE_IDLE;
                    end
                end


                default: begin
                    // Safety fallback if state ever becomes invalid.
                    // This can later be expanded with additional recovery logic.

                    state <= STATE_IDLE;
                end

            endcase
        end

    end

endmodule

`default_nettype wire
