`timescale 1ns / 1ps

module clip_outcode (
    input  logic signed [31:0] x,
    input  logic signed [31:0] y,
    input  logic signed [31:0] z,
    input  logic signed [31:0] w,
    output logic        [ 9:0] outcode
    // Outcode Bit Order: 0 = L 1 = R 2 = B 3= T 4 = N 5 = F 6 = GL 7 = GR 8 = GB 9 = GT
);

    // signals: -w, 2w, -2w
    logic signed [31:0] neg_w;
    assign neg_w = -w;
    logic signed [31:0] twow;
    assign twow = 2 * w;
    logic signed [31:0] neg_twow;
    assign neg_twow   = -twow;

    assign outcode[0] = (x < neg_w);  // L
    assign outcode[1] = (x > w);  // R
    assign outcode[2] = (y < neg_w);  // B
    assign outcode[3] = (y > w);  // T
    assign outcode[4] = (z < 0);  // N
    assign outcode[5] = (z > w);  // F
    assign outcode[6] = (x < neg_twow);  // GL
    assign outcode[7] = (x > twow);  // GR
    assign outcode[8] = (y < neg_twow);  // GB
    assign outcode[9] = (y > twow);  // GT

endmodule
