`timescale 1ns / 1ps
`default_nettype none

///! @title VGA Reader & Timing Generator
///! Scans 640x480 @ 60Hz, upscales a 320x240 framebuffer 2x via nearest-neighbor,
///! requests pixels over memory_read_if, and drives VGA pins.
module vga_reader (
    input  logic                     clk,         ///! 25.175 MHz VGA pixel clock
    input  logic                     rst_n,       ///! Active-low synchronous reset

    // Framebuffer read interface
    memory_read_if.requester         pixel_read,  ///! ADDR_T = pixel_addr_t, DATA_T = rgb444_t

    // Frame completion pulse (for double-buffer swap in top/framebuffer)
    output logic                     frame_done,  ///! Pulses high for 1 cycle at end of active 640x480 frame

    // Physical VGA output pins
    output logic [3:0]               vga_r,       ///! 4-bit Red
    output logic [3:0]               vga_g,       ///! 4-bit Green
    output logic [3:0]               vga_b,       ///! 4-bit Blue
    output logic                     hsync,       ///! Horizontal sync (active low)
    output logic                     vsync        ///! Vertical sync (active low)
);
    import gpu_pkg::*;

    // Standard 640x480 @ 60Hz VESA timing constants
    localparam int H_ACTIVE = 640;
    localparam int H_FP     = 16;
    localparam int H_SYNC   = 96;
    localparam int H_BP     = 48;
    localparam int H_TOTAL  = 800;

    localparam int V_ACTIVE = 480;
    localparam int V_FP     = 10;
    localparam int V_SYNC   = 2;
    localparam int V_BP     = 33;
    localparam int V_TOTAL  = 525;

    logic [9:0] h_count;
    logic [9:0] v_count;

    // 1. Horizontal and vertical scan counters (full 640x480 @ 60Hz timing)
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            h_count <= '0;
            v_count <= '0;
        end else begin
            if (h_count == 10'(H_TOTAL - 1)) begin
                h_count <= '0;
                if (v_count == 10'(V_TOTAL - 1))
                    v_count <= '0;
                else
                    v_count <= v_count + 10'd1;
            end else begin
                h_count <= h_count + 10'd1;
            end
        end
    end

    // 2. Combinational sync and active-video flags across the full 640x480 display area
    logic hsync_raw, vsync_raw, video_active_raw;

    assign hsync_raw        = ~((h_count >= 10'(H_ACTIVE + H_FP)) && (h_count < 10'(H_ACTIVE + H_FP + H_SYNC)));
    assign vsync_raw        = ~((v_count >= 10'(V_ACTIVE + V_FP)) && (v_count < 10'(V_ACTIVE + V_FP + V_SYNC)));
    assign video_active_raw = (h_count < 10'(H_ACTIVE)) && (v_count < 10'(V_ACTIVE));

    // 3. Map (h_count, v_count) -> (h_count/2, v_count/2) and compute framebuffer_address
    logic [9:0]  framebuffer_x;
    logic [9:0]  framebuffer_y;
    pixel_addr_t framebuffer_address;

    assign framebuffer_x       = h_count / 10'd2;
    assign framebuffer_y       = v_count / 10'd2;
    assign framebuffer_address = (PIXEL_ADDR_WIDTH'(framebuffer_y) * PIXEL_ADDR_WIDTH'(320))
                               + PIXEL_ADDR_WIDTH'(framebuffer_x);

    // Drive memory_read_if.requester signals
    assign pixel_read.request_valid  = video_active_raw;
    assign pixel_read.address        = video_active_raw ? framebuffer_address : '0;
    assign pixel_read.response_ready = 1'b1; // VGA always accepts returning pixels immediately

    // 4. 1-cycle pipeline delay to align syncs with synchronous BRAM read latency
    logic video_active_d1;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            hsync           <= 1'b1;
            vsync           <= 1'b1;
            video_active_d1 <= 1'b0;
            frame_done      <= 1'b0;
        end else begin
            hsync           <= hsync_raw;
            vsync           <= vsync_raw;
            video_active_d1 <= video_active_raw;
            frame_done      <= (v_count == 10'(V_ACTIVE - 1)) && (h_count == 10'(H_ACTIVE - 1));
        end
    end

    // 5. Slice rgb444_t ({R[3:0], G[3:0], B[3:0]}) to physical VGA pins
    rgb444_t pixel_color;
    assign pixel_color = pixel_read.data;

    assign vga_r = (video_active_d1 && pixel_read.response_valid) ? pixel_color[11:8] : 4'b0000;
    assign vga_g = (video_active_d1 && pixel_read.response_valid) ? pixel_color[7:4]  : 4'b0000;
    assign vga_b = (video_active_d1 && pixel_read.response_valid) ? pixel_color[3:0]  : 4'b0000;

endmodule

`default_nettype wire
