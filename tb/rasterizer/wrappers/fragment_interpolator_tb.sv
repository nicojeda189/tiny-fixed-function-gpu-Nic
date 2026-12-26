`timescale 1ns / 1ps
`default_nettype none

module fragment_interpolator_tb (
    input logic clk,
    input logic rst_n,

    // Input raster sample
    input  logic         in_valid,
    output logic         in_ready,
    input  logic [338:0] in_data,

    // Output fragment
    output logic        out_valid,
    input  logic        out_ready,
    output logic [45:0] out_data,

    output logic busy
);

    import rasterizer_pkg::*;

    stream_if #(.DATA_T(raster_sample_t)) input_stream ();

    stream_if #(.DATA_T(fragment_t)) output_stream ();

    assign input_stream.valid = in_valid;
    assign input_stream.data = raster_sample_t'(in_data);
    assign in_ready = input_stream.ready;

    assign output_stream.ready = out_ready;
    assign out_valid = output_stream.valid;
    assign out_data = output_stream.data;

    fragment_interpolator dut (
        .clk(clk),
        .rst_n(rst_n),
        .busy(busy),
        .input_stream(input_stream),
        .output_stream(output_stream)
    );

endmodule

`default_nettype wire
