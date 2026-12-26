`timescale 1ns / 1ps

module clip_normalize (
    input logic signed [31:0] x,
    input logic signed [31:0] y,
    input logic signed [31:0] z,
    input logic signed [31:0] w,
    input logic [11:0] cin,
    input logic clk,
    input logic rst,
    input logic start,

    output logic signed [31:0] x_norm,
    output logic signed [31:0] y_norm,
    output logic signed [31:0] z_norm,
    output logic [31:0] inv_w,
    output logic [11:0] cout,
    output logic busy,
    valid,
    done
);

    q16_inv u_inv (
        .clk(clk),
        .rst(rst),
        .start(start),
        .w(w),
        .inv_w(inv_w),
        .busy(busy),
        .valid(valid),
        .done(done)
    );

    assign cout = cin;

    q16_mult u_x (
        .a(x),
        .b(inv_w),
        .prod(x_norm)
    );
    q16_mult u_y (
        .a(y),
        .b(inv_w),
        .prod(y_norm)
    );
    q16_mult u_z (
        .a(z),
        .b(inv_w),
        .prod(z_norm)
    );

endmodule
