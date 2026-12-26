`timescale 1ns / 1ps
`default_nettype none

//! @title Triangle clipping and normalization module
//! @brief Clips one homogeneous triangle and produces up to two normalized triangles.
//! Coordinates use signed Q16.16.
//! Colors use packed RGB444: {red[3:0], green[3:0], blue[3:0]}.

module clipping_core (
    input logic clock,
    reset,
    start_cut,
    start_norm,
    output logic cut_busy,
    cut_valid,
    norm_busy,
    norm_valid,
    //! Vertex 0 clip-space X coordinate.
    input logic signed [31:0] v0_x,

    //! Vertex 0 clip-space Y coordinate.
    input logic signed [31:0] v0_y,

    //! Vertex 0 clip-space Z coordinate.
    input logic signed [31:0] v0_z,

    //! Vertex 0 homogeneous W coordinate.
    input logic signed [31:0] v0_w,

    //! Vertex 0 RGB444 color.
    input logic [11:0] v0_color,

    //! Vertex 1 clip-space X coordinate.
    input logic signed [31:0] v1_x,

    //! Vertex 1 clip-space Y coordinate.
    input logic signed [31:0] v1_y,

    //! Vertex 1 clip-space Z coordinate.
    input logic signed [31:0] v1_z,

    //! Vertex 1 homogeneous W coordinate.
    input logic signed [31:0] v1_w,

    //! Vertex 1 RGB444 color.
    input logic [11:0] v1_color,

    //! Vertex 2 clip-space X coordinate.
    input logic signed [31:0] v2_x,

    //! Vertex 2 clip-space Y coordinate.
    input logic signed [31:0] v2_y,

    //! Vertex 2 clip-space Z coordinate.
    input logic signed [31:0] v2_z,

    //! Vertex 2 homogeneous W coordinate.
    input logic signed [31:0] v2_w,

    //! Vertex 2 RGB444 color.
    input logic [11:0] v2_color,

    //! Indicates that the first output triangle is valid.
    output logic tri1_valid,

    //! First output triangle, vertex 0 normalized X coordinate.
    output logic signed [31:0] tri1_v0_x_norm,

    //! First output triangle, vertex 0 normalized Y coordinate.
    output logic signed [31:0] tri1_v0_y_norm,

    //! First output triangle, vertex 0 normalized Z coordinate.
    output logic signed [31:0] tri1_v0_z_norm,

    //! First output triangle, vertex 0 reciprocal W.
    output logic [31:0] tri1_v0_inv_w,

    //! First output triangle, vertex 0 RGB444 color.
    output logic [11:0] tri1_v0_color,

    //! First output triangle, vertex 1 normalized X coordinate.
    output logic signed [31:0] tri1_v1_x_norm,

    //! First output triangle, vertex 1 normalized Y coordinate.
    output logic signed [31:0] tri1_v1_y_norm,

    //! First output triangle, vertex 1 normalized Z coordinate.
    output logic signed [31:0] tri1_v1_z_norm,

    //! First output triangle, vertex 1 reciprocal W.
    output logic [31:0] tri1_v1_inv_w,

    //! First output triangle, vertex 1 RGB444 color.
    output logic [11:0] tri1_v1_color,

    //! First output triangle, vertex 2 normalized X coordinate.
    output logic signed [31:0] tri1_v2_x_norm,

    //! First output triangle, vertex 2 normalized Y coordinate.
    output logic signed [31:0] tri1_v2_y_norm,

    //! First output triangle, vertex 2 normalized Z coordinate.
    output logic signed [31:0] tri1_v2_z_norm,

    //! First output triangle, vertex 2 reciprocal W.
    output logic [31:0] tri1_v2_inv_w,

    //! First output triangle, vertex 2 RGB444 color.
    output logic [11:0] tri1_v2_color,

    //! Indicates that the second output triangle is valid.
    output logic tri2_valid,

    //! Second output triangle, vertex 0 normalized X coordinate.
    output logic signed [31:0] tri2_v0_x_norm,

    //! Second output triangle, vertex 0 normalized Y coordinate.
    output logic signed [31:0] tri2_v0_y_norm,

    //! Second output triangle, vertex 0 normalized Z coordinate.
    output logic signed [31:0] tri2_v0_z_norm,

    //! Second output triangle, vertex 0 reciprocal W.
    output logic [31:0] tri2_v0_inv_w,

    //! Second output triangle, vertex 0 RGB444 color.
    output logic [11:0] tri2_v0_color,

    //! Second output triangle, vertex 1 normalized X coordinate.
    output logic signed [31:0] tri2_v1_x_norm,

    //! Second output triangle, vertex 1 normalized Y coordinate.
    output logic signed [31:0] tri2_v1_y_norm,

    //! Second output triangle, vertex 1 normalized Z coordinate.
    output logic signed [31:0] tri2_v1_z_norm,

    //! Second output triangle, vertex 1 reciprocal W.
    output logic [31:0] tri2_v1_inv_w,

    //! Second output triangle, vertex 1 RGB444 color.
    output logic [11:0] tri2_v1_color,

    //! Second output triangle, vertex 2 normalized X coordinate.
    output logic signed [31:0] tri2_v2_x_norm,

    //! Second output triangle, vertex 2 normalized Y coordinate.
    output logic signed [31:0] tri2_v2_y_norm,

    //! Second output triangle, vertex 2 normalized Z coordinate.
    output logic signed [31:0] tri2_v2_z_norm,

    //! Second output triangle, vertex 2 reciprocal W.
    output logic [31:0] tri2_v2_inv_w,

    //! Second output triangle, vertex 2 RGB444 color.
    output logic [11:0] tri2_v2_color,

    //! Triangle is completely outside one clipping plane.
    output logic reject,

    //! At least one vertex crosses the near plane.
    output logic near_cross,

    //! At least one vertex is outside the guard band.
    output logic guard_fail,

    //! Triangle can pass directly to normalization.
    output logic send
);

    //! Q16.16 representation of 1.0.
    localparam logic signed [31:0] SAFE_W = 32'sh0001_0000;

    logic use_near_clipper;

    assign use_near_clipper = near_cross && !reject && !guard_fail;

    //! Clipping decision portion.
    //! clip_front internally uses clip_outcode and clip_decide.
    clip_front u_clip_front (
        .x0(v0_x),
        .y0(v0_y),
        .z0(v0_z),
        .w0(v0_w),

        .x1(v1_x),
        .y1(v1_y),
        .z1(v1_z),
        .w1(v1_w),

        .x2(v2_x),
        .y2(v2_y),
        .z2(v2_z),
        .w2(v2_w),

        .reject(reject),
        .near_cross(near_cross),
        .guard_fail(guard_fail),
        .send(send)
    );

    //! Raw first triangle outputs from clip_near.
    logic signed [31:0] clipped_tri1_v0_x;
    logic signed [31:0] clipped_tri1_v0_y;
    logic signed [31:0] clipped_tri1_v0_z;
    logic signed [31:0] clipped_tri1_v0_w;

    logic signed [31:0] clipped_tri1_v1_x;
    logic signed [31:0] clipped_tri1_v1_y;
    logic signed [31:0] clipped_tri1_v1_z;
    logic signed [31:0] clipped_tri1_v1_w;

    logic signed [31:0] clipped_tri1_v2_x;
    logic signed [31:0] clipped_tri1_v2_y;
    logic signed [31:0] clipped_tri1_v2_z;
    logic signed [31:0] clipped_tri1_v2_w;

    logic [11:0] clipped_tri1_v0_color;
    logic [11:0] clipped_tri1_v1_color;
    logic [11:0] clipped_tri1_v2_color;

    //! Raw second triangle outputs from clip_near.
    logic signed [31:0] clipped_tri2_v0_x;
    logic signed [31:0] clipped_tri2_v0_y;
    logic signed [31:0] clipped_tri2_v0_z;
    logic signed [31:0] clipped_tri2_v0_w;

    logic signed [31:0] clipped_tri2_v1_x;
    logic signed [31:0] clipped_tri2_v1_y;
    logic signed [31:0] clipped_tri2_v1_z;
    logic signed [31:0] clipped_tri2_v1_w;

    logic signed [31:0] clipped_tri2_v2_x;
    logic signed [31:0] clipped_tri2_v2_y;
    logic signed [31:0] clipped_tri2_v2_z;
    logic signed [31:0] clipped_tri2_v2_w;

    logic [11:0] clipped_tri2_v0_color;
    logic [11:0] clipped_tri2_v1_color;
    logic [11:0] clipped_tri2_v2_color;

    logic clipped_tri2_needed;

    //! Near-plane clipping portion.
    //! clip_near internally uses clip_int twice.
    /* verilator lint_off PINCONNECTEMPTY */
    clip_near u_clip_near (
        .clk  (clock),
        .rst  (reset),
        .start(start_cut),
        .busy (cut_busy),
        .valid(cut_valid),
        .done (),
        .v1x  (v0_x),
        .v1y  (v0_y),
        .v1z  (v0_z),
        .v1w  (v0_w),

        .v2x(v1_x),
        .v2y(v1_y),
        .v2z(v1_z),
        .v2w(v1_w),

        .v3x(v2_x),
        .v3y(v2_y),
        .v3z(v2_z),
        .v3w(v2_w),

        .v1cin(v0_color),
        .v2cin(v1_color),
        .v3cin(v2_color),

        .tri1_v1x(clipped_tri1_v0_x),
        .tri1_v1y(clipped_tri1_v0_y),
        .tri1_v1z(clipped_tri1_v0_z),
        .tri1_v1w(clipped_tri1_v0_w),

        .tri1_v2x(clipped_tri1_v1_x),
        .tri1_v2y(clipped_tri1_v1_y),
        .tri1_v2z(clipped_tri1_v1_z),
        .tri1_v2w(clipped_tri1_v1_w),

        .tri1_v3x(clipped_tri1_v2_x),
        .tri1_v3y(clipped_tri1_v2_y),
        .tri1_v3z(clipped_tri1_v2_z),
        .tri1_v3w(clipped_tri1_v2_w),

        .tri2_v1x(clipped_tri2_v0_x),
        .tri2_v1y(clipped_tri2_v0_y),
        .tri2_v1z(clipped_tri2_v0_z),
        .tri2_v1w(clipped_tri2_v0_w),

        .tri2_v2x(clipped_tri2_v1_x),
        .tri2_v2y(clipped_tri2_v1_y),
        .tri2_v2z(clipped_tri2_v1_z),
        .tri2_v2w(clipped_tri2_v1_w),

        .tri2_v3x(clipped_tri2_v2_x),
        .tri2_v3y(clipped_tri2_v2_y),
        .tri2_v3z(clipped_tri2_v2_z),
        .tri2_v3w(clipped_tri2_v2_w),

        .tri1_v1cout(clipped_tri1_v0_color),
        .tri1_v2cout(clipped_tri1_v1_color),
        .tri1_v3cout(clipped_tri1_v2_color),

        .tri2_v1cout(clipped_tri2_v0_color),
        .tri2_v2cout(clipped_tri2_v1_color),
        .tri2_v3cout(clipped_tri2_v2_color),

        .tri2_need(clipped_tri2_needed)
    );
    /* verilator lint_on PINCONNECTEMPTY */

    //! Source data for the first output triangle.
    logic signed [31:0] tri1_src_v0_x;
    logic signed [31:0] tri1_src_v0_y;
    logic signed [31:0] tri1_src_v0_z;
    logic signed [31:0] tri1_src_v0_w;
    logic [11:0] tri1_src_v0_color;

    logic signed [31:0] tri1_src_v1_x;
    logic signed [31:0] tri1_src_v1_y;
    logic signed [31:0] tri1_src_v1_z;
    logic signed [31:0] tri1_src_v1_w;
    logic [11:0] tri1_src_v1_color;

    logic signed [31:0] tri1_src_v2_x;
    logic signed [31:0] tri1_src_v2_y;
    logic signed [31:0] tri1_src_v2_z;
    logic signed [31:0] tri1_src_v2_w;
    logic [11:0] tri1_src_v2_color;

    assign tri1_valid = !reject && !guard_fail && (send || near_cross);

    assign tri1_src_v0_x = tri1_valid && use_near_clipper ? clipped_tri1_v0_x : tri1_valid ? v0_x : 32'sd0;

    assign tri1_src_v0_y = tri1_valid && use_near_clipper ? clipped_tri1_v0_y : tri1_valid ? v0_y : 32'sd0;

    assign tri1_src_v0_z = tri1_valid && use_near_clipper ? clipped_tri1_v0_z : tri1_valid ? v0_z : 32'sd0;

    assign tri1_src_v0_w = tri1_valid && use_near_clipper ? clipped_tri1_v0_w : tri1_valid ? v0_w : SAFE_W;

    assign tri1_src_v0_color = tri1_valid && use_near_clipper ? clipped_tri1_v0_color : tri1_valid ? v0_color : 12'd0;

    assign tri1_src_v1_x = tri1_valid && use_near_clipper ? clipped_tri1_v1_x : tri1_valid ? v1_x : 32'sd0;
    assign tri1_src_v1_y = tri1_valid && use_near_clipper ? clipped_tri1_v1_y : tri1_valid ? v1_y : 32'sd0;

    assign tri1_src_v1_z = tri1_valid && use_near_clipper ? clipped_tri1_v1_z : tri1_valid ? v1_z : 32'sd0;

    assign tri1_src_v1_w = tri1_valid && use_near_clipper ? clipped_tri1_v1_w : tri1_valid ? v1_w : SAFE_W;

    assign tri1_src_v1_color = tri1_valid && use_near_clipper ? clipped_tri1_v1_color : tri1_valid ? v1_color : 12'd0;

    assign tri1_src_v2_x = tri1_valid && use_near_clipper ? clipped_tri1_v2_x : tri1_valid ? v2_x : 32'sd0;

    assign tri1_src_v2_y = tri1_valid && use_near_clipper ? clipped_tri1_v2_y : tri1_valid ? v2_y : 32'sd0;

    assign tri1_src_v2_z = tri1_valid && use_near_clipper ? clipped_tri1_v2_z : tri1_valid ? v2_z : 32'sd0;

    assign tri1_src_v2_w = tri1_valid && use_near_clipper ? clipped_tri1_v2_w : tri1_valid ? v2_w : SAFE_W;

    assign tri1_src_v2_color = tri1_valid && use_near_clipper ? clipped_tri1_v2_color : tri1_valid ? v2_color : 12'd0;

    //! Source data for the second output triangle.
    logic signed [31:0] tri2_src_v0_x;
    logic signed [31:0] tri2_src_v0_y;
    logic signed [31:0] tri2_src_v0_z;
    logic signed [31:0] tri2_src_v0_w;
    logic [11:0] tri2_src_v0_color;

    logic signed [31:0] tri2_src_v1_x;
    logic signed [31:0] tri2_src_v1_y;
    logic signed [31:0] tri2_src_v1_z;
    logic signed [31:0] tri2_src_v1_w;
    logic [11:0] tri2_src_v1_color;

    logic signed [31:0] tri2_src_v2_x;
    logic signed [31:0] tri2_src_v2_y;
    logic signed [31:0] tri2_src_v2_z;
    logic signed [31:0] tri2_src_v2_w;
    logic [11:0] tri2_src_v2_color;

    assign tri2_valid = use_near_clipper && clipped_tri2_needed;

    assign tri2_src_v0_x = tri2_valid ? clipped_tri2_v0_x : 32'sd0;

    assign tri2_src_v0_y = tri2_valid ? clipped_tri2_v0_y : 32'sd0;

    assign tri2_src_v0_z = tri2_valid ? clipped_tri2_v0_z : 32'sd0;

    assign tri2_src_v0_w = tri2_valid ? clipped_tri2_v0_w : SAFE_W;

    assign tri2_src_v0_color = tri2_valid ? clipped_tri2_v0_color : 12'd0;

    assign tri2_src_v1_x = tri2_valid ? clipped_tri2_v1_x : 32'sd0;

    assign tri2_src_v1_y = tri2_valid ? clipped_tri2_v1_y : 32'sd0;

    assign tri2_src_v1_z = tri2_valid ? clipped_tri2_v1_z : 32'sd0;

    assign tri2_src_v1_w = tri2_valid ? clipped_tri2_v1_w : SAFE_W;

    assign tri2_src_v1_color = tri2_valid ? clipped_tri2_v1_color : 12'd0;

    assign tri2_src_v2_x = tri2_valid ? clipped_tri2_v2_x : 32'sd0;

    assign tri2_src_v2_y = tri2_valid ? clipped_tri2_v2_y : 32'sd0;

    assign tri2_src_v2_z = tri2_valid ? clipped_tri2_v2_z : 32'sd0;

    assign tri2_src_v2_w = tri2_valid ? clipped_tri2_v2_w : SAFE_W;

    assign tri2_src_v2_color = tri2_valid ? clipped_tri2_v2_color : 12'd0;

    logic [5:0] vertex_busy, vertex_valid;
    assign norm_busy  = |vertex_busy;
    assign norm_valid = (&vertex_valid[2:0]) && (!tri2_valid || (&vertex_valid[5:3]));

    //! Perspective division for triangle 1.
    //! clip_normalize is instantiated once for each vertex.
    /* verilator lint_off PINCONNECTEMPTY */
    clip_normalize u_tri1_v0_normalize (
        .clk(clock),
        .rst(reset),
        .start(start_norm),
        .busy(vertex_busy[0]),
        .valid(vertex_valid[0]),
        .done(),
        .x(tri1_src_v0_x),
        .y(tri1_src_v0_y),
        .z(tri1_src_v0_z),
        .w(tri1_src_v0_w),
        .cin(tri1_src_v0_color),

        .x_norm(tri1_v0_x_norm),
        .y_norm(tri1_v0_y_norm),
        .z_norm(tri1_v0_z_norm),
        .inv_w (tri1_v0_inv_w),
        .cout  (tri1_v0_color)
    );

    clip_normalize u_tri1_v1_normalize (
        .clk(clock),
        .rst(reset),
        .start(start_norm),
        .busy(vertex_busy[1]),
        .valid(vertex_valid[1]),
        .done(),
        .x(tri1_src_v1_x),
        .y(tri1_src_v1_y),
        .z(tri1_src_v1_z),
        .w(tri1_src_v1_w),
        .cin(tri1_src_v1_color),

        .x_norm(tri1_v1_x_norm),
        .y_norm(tri1_v1_y_norm),
        .z_norm(tri1_v1_z_norm),
        .inv_w (tri1_v1_inv_w),
        .cout  (tri1_v1_color)
    );

    clip_normalize u_tri1_v2_normalize (
        .clk(clock),
        .rst(reset),
        .start(start_norm),
        .busy(vertex_busy[2]),
        .valid(vertex_valid[2]),
        .done(),
        .x(tri1_src_v2_x),
        .y(tri1_src_v2_y),
        .z(tri1_src_v2_z),
        .w(tri1_src_v2_w),
        .cin(tri1_src_v2_color),

        .x_norm(tri1_v2_x_norm),
        .y_norm(tri1_v2_y_norm),
        .z_norm(tri1_v2_z_norm),
        .inv_w (tri1_v2_inv_w),
        .cout  (tri1_v2_color)
    );

    //! Perspective division for triangle 2.
    //! clip_normalize is instantiated once for each vertex.
    clip_normalize u_tri2_v0_normalize (
        .clk(clock),
        .rst(reset),
        .start(start_norm && tri2_valid),
        .busy(vertex_busy[3]),
        .valid(vertex_valid[3]),
        .done(),
        .x(tri2_src_v0_x),
        .y(tri2_src_v0_y),
        .z(tri2_src_v0_z),
        .w(tri2_src_v0_w),
        .cin(tri2_src_v0_color),

        .x_norm(tri2_v0_x_norm),
        .y_norm(tri2_v0_y_norm),
        .z_norm(tri2_v0_z_norm),
        .inv_w (tri2_v0_inv_w),
        .cout  (tri2_v0_color)
    );

    clip_normalize u_tri2_v1_normalize (
        .clk(clock),
        .rst(reset),
        .start(start_norm && tri2_valid),
        .busy(vertex_busy[4]),
        .valid(vertex_valid[4]),
        .done(),
        .x(tri2_src_v1_x),
        .y(tri2_src_v1_y),
        .z(tri2_src_v1_z),
        .w(tri2_src_v1_w),
        .cin(tri2_src_v1_color),

        .x_norm(tri2_v1_x_norm),
        .y_norm(tri2_v1_y_norm),
        .z_norm(tri2_v1_z_norm),
        .inv_w (tri2_v1_inv_w),
        .cout  (tri2_v1_color)
    );

    clip_normalize u_tri2_v2_normalize (
        .clk(clock),
        .rst(reset),
        .start(start_norm && tri2_valid),
        .busy(vertex_busy[5]),
        .valid(vertex_valid[5]),
        .done(),
        .x(tri2_src_v2_x),
        .y(tri2_src_v2_y),
        .z(tri2_src_v2_z),
        .w(tri2_src_v2_w),
        .cin(tri2_src_v2_color),

        .x_norm(tri2_v2_x_norm),
        .y_norm(tri2_v2_y_norm),
        .z_norm(tri2_v2_z_norm),
        .inv_w (tri2_v2_inv_w),
        .cout  (tri2_v2_color)
    );
    /* verilator lint_on PINCONNECTEMPTY */

endmodule

`default_nettype wire
