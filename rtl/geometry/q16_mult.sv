`timescale 1ns / 1ps

module q16_mult (
    // first input for coord, second for 1/w
    input  logic signed [31:0] a,
    input  logic signed [31:0] b,
    output logic signed [31:0] prod
);

    /* verilator lint_off UNUSEDSIGNAL */
    logic signed [63:0] longprod;
    /* verilator lint_on UNUSEDSIGNAL */

    assign longprod = a * b;

    // output is middle 32 bits of product
    assign prod = longprod[47:16];

endmodule
