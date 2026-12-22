`timescale 1ns / 1ps
`default_nettype none

//! @title GPU Top
//! @author GPU Team
//!
//! Top-level GPU pipeline wrapper.
module top (
    // Board clock
    input logic clk_100mhz,

    // Global reset
    input logic reset,

    // VGA outputs
    output logic       vga_hsync,
    output logic       vga_vsync,
    output logic [11:0] vga_rgb       // Correct RGB444 target
);

    import geometry_pkg::*;
    import gpu_pkg::*;

    function automatic transformation_matrix_t do_proj();
        transformation_matrix_t p = '0; //0 4 by 4 matrix

        p[0][0] = 32'sh0000_C000; // s over a
        p[1][1] = 32'sh0001_0000; // s
        p[2][2] = 32'shFFFE_FD6A; // A
        p[2][3] = 32'shFFFE_FD6A; // B
        p[3][2] = 32'shFFFF_0000; // copies -z_e into w
        return p;
    endfunction

    localparam transformation_matrix_t PROJ_MATRIX = do_proj();

    logic render_clk;
    logic vga_clk;

    // Geometry, rasterization, and framebuffer writing
    // currently share the 100 MHz clock.
    assign render_clk = clk_100mhz;

    // I need to replace this with the actual clock gen to properly like you know, place it all about .. .
    // VGA requires approximately 25 MHz.
    clock_generator clock_gen (
        .clk_100mhz(clk_100mhz),
        .reset      (reset),
        .vga_clk    (vga_clk)
    );

   
// geoemtry to rasterization connection... .
    stream_if #(
        .DATA_T(raster_command_t)
    ) geometry_to_rasterizer ();

    // Temporary matrix signals.
    // Matrix controls can be completed later.
    transformation_matrix_t identity_matrix;
    transformation_matrix_t rotation_matrix;
    transformation_matrix_t translation_matrix;
    transformation_matrix_t composite_matrix;

    logic [1:0] geometry_ctrl;

    assign geometry_ctrl = 2'b00;

    // Temporary identity values until matrix logic is completed.
    always_comb begin
        identity_matrix    = '0;
        rotation_matrix    = '0;
        translation_matrix = '0;
        composite_matrix   = '0;

        for (int i = 0; i < 4; i++) begin
            identity_matrix[i][i]    = GEOMETRY_ONE;
            rotation_matrix[i][i]    = GEOMETRY_ONE;
            translation_matrix[i][i] = GEOMETRY_ONE;
            composite_matrix[i][i]   = GEOMETRY_ONE;
        end
    end

    logic frame_end_valid;
    logic frame_end_ready;

   geometry_top geometry (
    .clock(render_clk),
    .reset(reset),
    .geometry_out(geometry_to_rasterizer),
    .ctrl(geometry_ctrl),
    .identity_matrix(PROJ_MATRIX),
    .rot_matrix(rotation_matrix),
    .trans_matrix(translation_matrix),
    .comp_matrix(composite_matrix)
);

// this is soooo wrong but i used chatgpt to help alot here hopefully this is as correct as it can be.  
    // rasterization to framebuffer 
memory_write_if #(
    .DATA_T(color_write_t)
) rasterizer_to_framebuffer ();

logic frame_start_valid;
logic frame_start_ready;
logic frame_done_valid;
logic frame_done_ready;
logic rasterizer_busy;

rgb444_t background_color;

assign frame_start_valid = 1'b0;
assign frame_done_ready = 1'b1;
assign background_color = '0;

rasterizer_top rasterizer (
    .clk(render_clk),
    .rst_n(~reset),
    .frame_start_valid(frame_start_valid),
    .frame_start_ready(frame_start_ready),
    .background_color(background_color),
    .frame_done_valid(frame_done_valid),
    .frame_done_ready(frame_done_ready),
    .busy(rasterizer_busy),
    .commands(geometry_to_rasterizer),
    .color_write(rasterizer_to_framebuffer)
);


// Stores rasterizer output into the 640x480 framebuffer.
framebuffer_write framebuffer_writer (
    .clk(render_clk),
    .reset(reset),
    .write_if(rasterizer_to_framebuffer)
);


    // this is the framebbuffer read protion that will probably be like 2 outputs, 
logic [18:0] framebuffer_read_address;
logic [5:0] framebuffer_read_pixel;

// VGA generates the current scanout coordinate.
// Framebuffer read returns the RGB222 pixel.
framebuffer_read framebuffer_reader (
    .clk(vga_clk),
    .reset(reset),
    .address(framebuffer_read_address),
    .pixel(framebuffer_read_pixel)
    // this may change depending on what Jonathan changes
);

    // VGA top module super light it just instatiates everything and the values are goign to change and be adapted to it all
vga_top vga (
    .clk(vga_clk),
    .reset(reset),
    .framebuffer_address(framebuffer_read_address),
    .framebuffer_pixel(framebuffer_read_pixel),
    .vga_hsync(vga_hsync),
    .vga_vsync(vga_vsync),
    .vga_rgb(vga_rgb)
);

endmodule

`default_nettype wire
