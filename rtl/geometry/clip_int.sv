`timescale 1ns / 1ps

module clip_int (
    input logic signed [31:0] ax,
    ay,
    az,
    aw,
    input logic signed [31:0] ox,
    oy,
    oz,
    ow,
    input logic [11:0] acin,
    ocin,
    input logic clk,
    input logic rst,
    input logic start,

    output logic signed [31:0] px,
    py,
    pz,
    pw,
    output logic [11:0] pcout,
    output logic busy,
    valid,
    done
);
    logic signed [31:0] t;

    /* verilator lint_off PINCONNECTEMPTY */
    div #(
        .WIDTH(32),
        .FBITS(16)
    ) u_div (
        .clk  (clk),
        .rst  (rst),
        .start(start),
        .busy (busy),
        .done (done),
        .valid(valid),
        .dbz  (),         // unused
        .ovf  (),         // unused
        .a    (az),
        .b    (az - oz),
        .val  (t)
    );
    /* verilator lint_on PINCONNECTEMPTY */
    //traw in 32 bits


    //px calcs
    logic signed [31:0] diffx;
    assign diffx = ox - ax;

    logic signed [31:0] multx;

    q16_mult u_x (
        .a(t),
        .b(diffx),
        .prod(multx)
    );

    assign px = ax + multx;

    //py calcs
    logic signed [31:0] diffy;
    assign diffy = oy - ay;

    logic signed [31:0] multy;

    q16_mult u_y (
        .a(t),
        .b(diffy),
        .prod(multy)
    );

    assign py = ay + multy;

    //pz calcs
    logic signed [31:0] diffz;
    assign diffz = oz - az;

    logic signed [31:0] multz;

    q16_mult u_z (
        .a(t),
        .b(diffz),
        .prod(multz)
    );

    assign pz = az + multz;

    //pw calcs
    logic signed [31:0] diffw;
    assign diffw = ow - aw;

    logic signed [31:0] multw;

    q16_mult u_w (
        .a(t),
        .b(diffw),
        .prod(multw)
    );

    assign pw = aw + multw;

    function automatic logic [3:0] mix_channel(input logic [3:0] a, b,
                                               input logic signed [31:0] fraction);
        logic signed [ 4:0] delta;
        logic signed [36:0] product;
        delta   = $signed({1'b0, b}) - $signed({1'b0, a});
        product = fraction * delta;
        return a + 4'((product + 32768) >>> 16);
    endfunction

    assign pcout[11:8] = mix_channel(acin[11:8], ocin[11:8], t);
    assign pcout[7:4]  = mix_channel(acin[7:4], ocin[7:4], t);
    assign pcout[3:0]  = mix_channel(acin[3:0], ocin[3:0], t);
endmodule
