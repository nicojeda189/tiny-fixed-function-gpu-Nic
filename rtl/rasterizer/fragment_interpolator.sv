`timescale 1ns / 1ps
`default_nettype none

// @title fragment_interpolator
//! Rounds interpolated depth and color to the buffer formats.
module fragment_interpolator (
    input logic clk,
    input logic rst_n,

    output logic busy,

    stream_if.consumer input_stream,
    stream_if.producer output_stream
);
    import gpu_pkg::*;
    import rasterizer_pkg::*;

    localparam attribute_t HALF_LSB = attribute_t'(1 <<< (ATTR_FRAC_BITS - 1));

    localparam attribute_t DEPTH_MAX_VALUE = attribute_t'({DEPTH_WIDTH{1'b1}}) <<< ATTR_FRAC_BITS;

    localparam attribute_t COLOR_MAX_VALUE = attribute_t'(15) <<< ATTR_FRAC_BITS;

    fragment_t saved_fragment;
    logic output_valid;

    function automatic depth_t convert_depth(input attribute_t value);
        attribute_t rounded;

        begin
            if (value <= 0) begin
                convert_depth = '0;
            end else if (value >= DEPTH_MAX_VALUE) begin
                convert_depth = '1;
            end else begin
                rounded = (value + HALF_LSB) >>> ATTR_FRAC_BITS;
                convert_depth = depth_t'(rounded);
            end
        end
    endfunction

    function automatic logic [3:0] convert_channel(input attribute_t value);
        attribute_t rounded;

        begin
            if (value <= 0) begin
                convert_channel = '0;
            end else if (value >= COLOR_MAX_VALUE) begin
                convert_channel = 4'hF;
            end else begin
                rounded = (value + HALF_LSB) >>> ATTR_FRAC_BITS;
                convert_channel = rounded[3:0];
            end
        end
    endfunction

    function automatic fragment_t make_fragment(input raster_sample_t sample);
        fragment_t result;

        begin
            result = '0;
            result.end_frame = sample.end_frame;

            if (!sample.end_frame) begin
                result.x = sample.x;
                result.y = sample.y;
                result.z = convert_depth(sample.z);

                result.color = {
                    convert_channel(sample.color.r),
                    convert_channel(sample.color.g),
                    convert_channel(sample.color.b)
                };
            end

            make_fragment = result;
        end
    endfunction

    // One-entry output buffer.
    // It holds the fragment if the next module is not ready.
    assign input_stream.ready = rst_n && (!output_valid || output_stream.ready);

    assign output_stream.valid = output_valid;
    assign output_stream.data = saved_fragment;
    assign busy = output_valid;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            output_valid   <= 1'b0;
            saved_fragment <= '0;
        end else begin
            if (output_valid && output_stream.ready) begin
                output_valid <= 1'b0;
            end

            if (input_stream.valid && input_stream.ready) begin
                saved_fragment <= make_fragment(raster_sample_t'(input_stream.data));
                output_valid   <= 1'b1;
            end
        end
    end

endmodule

`default_nettype wire
