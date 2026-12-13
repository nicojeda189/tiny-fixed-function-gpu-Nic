`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Devon Andrade
// 
// Create Date: 05/26/2014 04:38:00 PM
// Design Name: Sync Generator
// Module Name: SyncGen
// Project Name: VGA IP
// Target Devices: xc7z010clg400-1
// Tool Versions: Vivado 2014.1
// Description: 
// 
//  640x480 Resolution
//    HSYNC_ON = 655,
//    HSYNC_OFF = 751,
//    HBLANK_ON = 639,
//    HBLANK_OFF = 799,
//    
//    // Vertical timing parameters
//    VSYNC_ON = 489,
//    VSYNC_OFF = 491,
//    VBLANK_ON = 479,
//    VBLANK_OFF = 520
//
//////////////////////////////////////////////////////////////////////////////////
 
module SyncGen #(
    // Width of counters
    parameter WIDTH = 10,
 
    // Horizontal timing parameters
    parameter HSYNC_ON = 656,
    parameter HSYNC_OFF = 752,
    parameter HBLANK_ON = 639,
    parameter HBLANK_OFF = 799,
 
    // Vertical timing parameters
    parameter VSYNC_ON = 490,
    parameter VSYNC_OFF = 492,
    parameter VBLANK_ON = 479,
    parameter VBLANK_OFF = 524
)
(
    input wire clk, rst,
    output reg [WIDTH-1:0] hcount, vcount,
    output reg hsync, vsync, hblank, vblank,
    output reg active_video,
    output reg frame_start
 
);
    // adding explicit declarations for the timing event wires.
wire hblank_on, hblank_off;
wire vblank_on, vblank_off;
 
 
    assign hblank_on = (hcount == HBLANK_ON);
    assign hblank_off = (hcount == HBLANK_OFF);
    assign vblank_on = (vcount == VBLANK_ON);
    assign vblank_off = (vcount == VBLANK_OFF);
 
    initial begin
        hcount = {WIDTH{1'b0}};
        vcount = {WIDTH{1'b0}};
        hblank = 1'b0;
        vblank = 1'b0;
        frame_start  = 1'b0;
    end
 
    // Horizontal and vertical counters.
    // vcount advances when hcount wraps to zero, so the next row starts at the first pixel of the line.
    always @(posedge clk or negedge rst) begin
        if (!rst) begin
            hcount <= {WIDTH{1'b0}};
            vcount <= {WIDTH{1'b0}};
        end else if (hcount == HBLANK_OFF) begin
            hcount <= {WIDTH{1'b0}};
 
            if (vcount == VBLANK_OFF)
                vcount <= {WIDTH{1'b0}};
            else
                vcount <= vcount + 1'b1;
        end else begin
            hcount <= hcount + 1'b1;
            // vcount holds
        end
    end
 
    // Horizontal Blank
    always @(posedge clk or negedge rst) begin
        if(!rst)
            hblank <= 1'b0;
        else if (hblank_on)
            hblank <= 1'b1;
        else if (hblank_off)
            hblank <= 1'b0;
        else
            hblank <= hblank;
    end
 
    // Vertical Blank
    always @(posedge clk or negedge rst) begin
        if(!rst)
            vblank <= 1'b0;
        else if (vblank_on)
            vblank <= 1'b1;
        else if (vblank_off)
            vblank <= 1'b0;
        else
            vblank <= vblank;
    end
 
    // Combinational outputs.
    // active_video drops in the same pixel slot that hcount reaches 640 (or vcount reaches 480),
    // so it can be used to decide whether to request a framebuffer pixel. rst is active low.
    // hsync and vsync are active low during their sync pulse.
    always @(*) begin
        active_video = rst &&
                       (hcount <= HBLANK_ON) &&
                       (vcount <= VBLANK_ON);
 
        hsync = (hcount >= HSYNC_ON && hcount < HSYNC_OFF) ? 1'b0 : 1'b1;
        vsync = (vcount >= VSYNC_ON && vcount < VSYNC_OFF) ? 1'b0 : 1'b1;
    end
 
    // frame_start
    always @(posedge clk or negedge rst) begin
        if (!rst)
            frame_start  <= 1'b0; // guarantees frame_start to be 0 on reset
        else
            frame_start  <= (hcount == 0) && (vcount == VBLANK_ON + 1);      // one-clock pulse right after last visible row: visible frame just finished,
            // safe to update picture
    end
endmodule
 
