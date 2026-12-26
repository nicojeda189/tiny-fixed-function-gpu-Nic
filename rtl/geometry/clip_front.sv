`timescale 1ns / 1ps

module clip_front (

    input logic signed [31:0] x0,
    y0,
    z0,
    w0,  // vertex 0
    input logic signed [31:0] x1,
    y1,
    z1,
    w1,  // vertex 1
    input logic signed [31:0] x2,
    y2,
    z2,
    w2,  // vertex 2

    output logic reject,
    near_cross,
    guard_fail,
    send
);

    logic [9:0] oc0, oc1, oc2;

    // one outcode per vertex
    clip_outcode u_oc0 (
        .x(x0),
        .y(y0),
        .z(z0),
        .w(w0),
        .outcode(oc0)
    );
    clip_outcode u_oc1 (
        .x(x1),
        .y(y1),
        .z(z1),
        .w(w1),
        .outcode(oc1)
    );
    clip_outcode u_oc2 (
        .x(x2),
        .y(y2),
        .z(z2),
        .w(w2),
        .outcode(oc2)
    );

    // triangle decision
    clip_decide u_dec (
        .oc0(oc0),
        .oc1(oc1),
        .oc2(oc2),
        .reject(reject),
        .near_cross(near_cross),
        .guard_fail(guard_fail),
        .send(send)
    );

endmodule
