`timescale 1ns / 1ps
`default_nettype none

module clipping_controller
    import geometry_pkg::*;
    import gpu_pkg::*;
(
    input logic clock,
    input logic reset,

    stream_if.consumer triangle_in,
    stream_if.producer triangle_out,

    output logic busy
);

    localparam int VIEW_WIDTH  = gpu_pkg::RENDER_WIDTH;
    localparam int VIEW_HEIGHT = gpu_pkg::RENDER_HEIGHT;

    typedef enum logic [2:0] {
        STATE_IDLE,
        STATE_CLASSIFY,
        STATE_WAIT_CUT,
        STATE_START_NORM,
        STATE_WAIT_NORM,
        STATE_SEND_TRI1,
        STATE_SEND_TRI2
    } state_t;

    state_t state;
    logic cut_busy, cut_valid, norm_busy, norm_valid, near_cross;
    logic second_pending;
    logic start_cut;
    assign start_cut = state == STATE_CLASSIFY && core_tri1_valid && near_cross;

    geometry_triangle_t input_triangle;

    raster_triangle_t triangle_1_reg;
    raster_triangle_t triangle_2_reg;

    raster_triangle_t triangle_1_next;
    raster_triangle_t triangle_2_next;

    logic core_tri1_valid;
    logic core_tri2_valid;

    logic signed [31:0] core_tri1_x_norm [0:2];
    logic signed [31:0] core_tri1_y_norm [0:2];
    logic signed [31:0] core_tri1_z_norm [0:2];
    logic [31:0] core_tri1_inv_w  [0:2];
    logic [11:0] core_tri1_color  [0:2];

    logic signed [31:0] core_tri2_x_norm [0:2];
    logic signed [31:0] core_tri2_y_norm [0:2];
    logic signed [31:0] core_tri2_z_norm [0:2];
    logic [31:0] core_tri2_inv_w  [0:2];
    logic [11:0] core_tri2_color  [0:2];

    assign busy = (state != STATE_IDLE);

    assign triangle_in.ready = !reset && (state == STATE_IDLE);

    assign triangle_out.valid = !reset && ( (state == STATE_SEND_TRI1) || (state == STATE_SEND_TRI2) );

    assign triangle_out.data = (state == STATE_SEND_TRI2) ? triangle_2_reg : triangle_1_reg;

  function automatic gpu_pkg::screen_coord_t normalize_to_screen_x( input logic signed [31:0] value );

    logic signed [63:0] result;

        begin
            result = 64'($signed(value));
            result = result + 64'($signed(GEOMETRY_ONE));

            result = result * (64'(VIEW_WIDTH) - 1) * (1 << gpu_pkg::COORD_FRAC_BITS);

            result = result >>> 17;

            normalize_to_screen_x = gpu_pkg::screen_coord_t'(result);
        end
    endfunction

    function automatic gpu_pkg::screen_coord_t
        normalize_to_screen_y(
            input logic signed [31:0] value
        );

        logic signed [63:0] result;

        begin
            result = 64'($signed(GEOMETRY_ONE));
            result = result - 64'($signed(value));

            result = result * (64'(VIEW_HEIGHT) - 1) * (1 << gpu_pkg::COORD_FRAC_BITS);

            result = result >>> 17;

            normalize_to_screen_y = gpu_pkg::screen_coord_t'(result);
        end
    endfunction

    function automatic gpu_pkg::depth_t
        normalize_to_depth(
            input logic signed [31:0] value
        );

        logic signed [63:0] result;
        logic signed [63:0] maximum_depth;

        begin
            maximum_depth =
                (64'sd1 << gpu_pkg::DEPTH_WIDTH) - 64'sd2;

            result = 64'($signed(value)) * maximum_depth;

            result = result >>> GEOMETRY_FRAC_BITS;

            if (result < 0) begin
                normalize_to_depth = '0;
            end
            else if (result > maximum_depth) begin
                normalize_to_depth = gpu_pkg::depth_t'(maximum_depth);
            end
            else begin
                normalize_to_depth = gpu_pkg::depth_t'(result);
            end
        end
    endfunction

    always_comb begin
        triangle_1_next = '0;

        triangle_1_next.v0.x = normalize_to_screen_x(core_tri1_x_norm[0]);

        triangle_1_next.v0.y = normalize_to_screen_y(core_tri1_y_norm[0]);

        triangle_1_next.v0.z = normalize_to_depth(core_tri1_z_norm[0]);

        triangle_1_next.v0.inv_w = core_tri1_inv_w[0];
        triangle_1_next.v0.color = core_tri1_color[0];

        triangle_1_next.v1.x = normalize_to_screen_x(core_tri1_x_norm[1]);

        triangle_1_next.v1.y = normalize_to_screen_y(core_tri1_y_norm[1]);

        triangle_1_next.v1.z = normalize_to_depth(core_tri1_z_norm[1]);

        triangle_1_next.v1.inv_w = core_tri1_inv_w[1];
        triangle_1_next.v1.color = core_tri1_color[1];

        triangle_1_next.v2.x = normalize_to_screen_x(core_tri1_x_norm[2]);

        triangle_1_next.v2.y = normalize_to_screen_y(core_tri1_y_norm[2]);

        triangle_1_next.v2.z =  normalize_to_depth(core_tri1_z_norm[2]);

        triangle_1_next.v2.inv_w = core_tri1_inv_w[2];
        triangle_1_next.v2.color = core_tri1_color[2];
    end

    always_comb begin
        triangle_2_next = '0;

        triangle_2_next.v0.x = normalize_to_screen_x(core_tri2_x_norm[0]);

        triangle_2_next.v0.y = normalize_to_screen_y(core_tri2_y_norm[0]);

        triangle_2_next.v0.z = normalize_to_depth(core_tri2_z_norm[0]);

        triangle_2_next.v0.inv_w = core_tri2_inv_w[0];
        triangle_2_next.v0.color = core_tri2_color[0];

        triangle_2_next.v1.x = normalize_to_screen_x(core_tri2_x_norm[1]);

        triangle_2_next.v1.y = normalize_to_screen_y(core_tri2_y_norm[1]);

        triangle_2_next.v1.z = normalize_to_depth(core_tri2_z_norm[1]);

        triangle_2_next.v1.inv_w = core_tri2_inv_w[1];
        triangle_2_next.v1.color = core_tri2_color[1];

        triangle_2_next.v2.x = normalize_to_screen_x(core_tri2_x_norm[2]);

        triangle_2_next.v2.y = normalize_to_screen_y(core_tri2_y_norm[2]);

        triangle_2_next.v2.z = normalize_to_depth(core_tri2_z_norm[2]);

        triangle_2_next.v2.inv_w = core_tri2_inv_w[2];
        triangle_2_next.v2.color = core_tri2_color[2];
    end

    clipping_core u_clipping_core (
        .clock(clock), .reset(reset), .start_cut(start_cut),
        .start_norm(state == STATE_START_NORM),
        .cut_busy(cut_busy), .cut_valid(cut_valid),
        .norm_busy(norm_busy), .norm_valid(norm_valid),
        .near_cross(near_cross), .reject(), .guard_fail(), .send(),
        .v0_x(input_triangle.vector_1.x),
        .v0_y(input_triangle.vector_1.y),
        .v0_z(input_triangle.vector_1.z),
        .v0_w(input_triangle.vector_1.w),
        .v0_color(input_triangle.vector_1.color),

        .v1_x(input_triangle.vector_2.x),
        .v1_y(input_triangle.vector_2.y),
        .v1_z(input_triangle.vector_2.z),
        .v1_w(input_triangle.vector_2.w),
        .v1_color(input_triangle.vector_2.color),

        .v2_x(input_triangle.vector_3.x),
        .v2_y(input_triangle.vector_3.y),
        .v2_z(input_triangle.vector_3.z),
        .v2_w(input_triangle.vector_3.w),
        .v2_color(input_triangle.vector_3.color),

        .tri1_valid(core_tri1_valid),

        .tri1_v0_x_norm(core_tri1_x_norm[0]),
        .tri1_v0_y_norm(core_tri1_y_norm[0]),
        .tri1_v0_z_norm(core_tri1_z_norm[0]),
        .tri1_v0_inv_w(core_tri1_inv_w[0]),
        .tri1_v0_color(core_tri1_color[0]),

        .tri1_v1_x_norm(core_tri1_x_norm[1]),
        .tri1_v1_y_norm(core_tri1_y_norm[1]),
        .tri1_v1_z_norm(core_tri1_z_norm[1]),
        .tri1_v1_inv_w(core_tri1_inv_w[1]),
        .tri1_v1_color(core_tri1_color[1]),

        .tri1_v2_x_norm(core_tri1_x_norm[2]),
        .tri1_v2_y_norm(core_tri1_y_norm[2]),
        .tri1_v2_z_norm(core_tri1_z_norm[2]),
        .tri1_v2_inv_w(core_tri1_inv_w[2]),
        .tri1_v2_color(core_tri1_color[2]),

        .tri2_valid(core_tri2_valid),

        .tri2_v0_x_norm(core_tri2_x_norm[0]),
        .tri2_v0_y_norm(core_tri2_y_norm[0]),
        .tri2_v0_z_norm(core_tri2_z_norm[0]),
        .tri2_v0_inv_w(core_tri2_inv_w[0]),
        .tri2_v0_color(core_tri2_color[0]),

        .tri2_v1_x_norm(core_tri2_x_norm[1]),
        .tri2_v1_y_norm(core_tri2_y_norm[1]),
        .tri2_v1_z_norm(core_tri2_z_norm[1]),
        .tri2_v1_inv_w(core_tri2_inv_w[1]),
        .tri2_v1_color(core_tri2_color[1]),

        .tri2_v2_x_norm(core_tri2_x_norm[2]),
        .tri2_v2_y_norm(core_tri2_y_norm[2]),
        .tri2_v2_z_norm(core_tri2_z_norm[2]),
        .tri2_v2_inv_w(core_tri2_inv_w[2]),
        .tri2_v2_color(core_tri2_color[2])
    );

    always_ff @(posedge clock) begin
        if (reset) begin
            state <= STATE_IDLE;

            second_pending <= 1'b0;
            input_triangle <= '0;
            triangle_1_reg <= '0;
            triangle_2_reg <= '0;
        end
        else begin
            case (state)

                STATE_IDLE: begin
                    if (triangle_in.valid && triangle_in.ready) begin
                        input_triangle <= triangle_in.data;
                        state <= STATE_CLASSIFY;
                    end
                end

                STATE_CLASSIFY: begin
                    if (!core_tri1_valid) state <= STATE_IDLE;
                    else if (near_cross) state <= STATE_WAIT_CUT;
                    else state <= STATE_START_NORM;
                end

                STATE_WAIT_CUT: begin
                    if (!cut_busy) state <= cut_valid ? STATE_START_NORM : STATE_IDLE;
                end

                STATE_START_NORM: state <= STATE_WAIT_NORM;

                STATE_WAIT_NORM: begin
                    if (!norm_busy) begin
                        if (norm_valid) begin
                            triangle_1_reg <= triangle_1_next;
                            triangle_2_reg <= triangle_2_next;
                            second_pending <= core_tri2_valid;
                            state <= STATE_SEND_TRI1;
                        end else state <= STATE_IDLE;
                    end
                end

                STATE_SEND_TRI1: begin
                    if (triangle_out.valid &&
                        triangle_out.ready) begin

                        if (second_pending) begin
                            state <= STATE_SEND_TRI2;
                        end
                        else begin
                            state <= STATE_IDLE;
                        end
                    end
                end

                STATE_SEND_TRI2: begin
                    if (triangle_out.valid &&
                        triangle_out.ready) begin

                        state <= STATE_IDLE;
                    end
                end

                default: begin
                    state <= STATE_IDLE;
                end

            endcase
        end
    end

endmodule

`default_nettype wire
