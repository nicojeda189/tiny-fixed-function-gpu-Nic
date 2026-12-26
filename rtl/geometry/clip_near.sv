`timescale 1ns / 1ps

module clip_near (
    input logic signed [31:0] v1x,
    v1y,
    v1z,
    v1w,
    input logic signed [31:0] v2x,
    v2y,
    v2z,
    v2w,
    input logic signed [31:0] v3x,
    v3y,
    v3z,
    v3w,

    input logic [11:0] v1cin,
    v2cin,
    v3cin,

    input logic clk,
    input logic rst,
    input logic start,

    output logic signed [31:0] tri1_v1x,
    tri1_v1y,
    tri1_v1z,
    tri1_v1w,
    output logic signed [31:0] tri1_v2x,
    tri1_v2y,
    tri1_v2z,
    tri1_v2w,
    output logic signed [31:0] tri1_v3x,
    tri1_v3y,
    tri1_v3z,
    tri1_v3w,

    output logic signed [31:0] tri2_v1x,
    tri2_v1y,
    tri2_v1z,
    tri2_v1w,
    output logic signed [31:0] tri2_v2x,
    tri2_v2y,
    tri2_v2z,
    tri2_v2w,
    output logic signed [31:0] tri2_v3x,
    tri2_v3y,
    tri2_v3z,
    tri2_v3w,

    output logic [11:0] tri1_v1cout,
    tri1_v2cout,
    tri1_v3cout,
    output logic [11:0] tri2_v1cout,
    tri2_v2cout,
    tri2_v3cout,

    output logic tri2_need,
    output logic busy,
    valid,
    done
);
    logic n1, n2, n3;
    assign n1 = v1z[31];
    assign n2 = v2z[31];
    assign n3 = v3z[31];


    /* verilator lint_off UNUSEDSIGNAL */
    logic left1, left2, left3;
    /* verilator lint_on UNUSEDSIGNAL */

    assign left1 = (n2 == n3);
    assign left2 = (n1 == n3);
    assign left3 = (n1 == n2);

    logic signed [31:0] ax, ay, az, aw;
    logic signed [31:0] bx, by, bz, bw;
    logic signed [31:0] cx, cy, cz, cw;
    logic [11:0] acin, bcin, ccin;
    /* verilator lint_off UNUSEDSIGNAL */
    logic na, nb, nc;
    /* verilator lint_on UNUSEDSIGNAL */

    always_comb begin
        if (left1) begin
            ax   = v1x;
            bx   = v2x;
            cx   = v3x;
            ay   = v1y;
            by   = v2y;
            cy   = v3y;
            az   = v1z;
            bz   = v2z;
            cz   = v3z;
            aw   = v1w;
            bw   = v2w;
            cw   = v3w;
            acin = v1cin;
            bcin = v2cin;
            ccin = v3cin;
            na   = n1;
            nb   = n2;
            nc   = n3;
        end else if (left2) begin
            ax   = v2x;
            bx   = v3x;
            cx   = v1x;
            ay   = v2y;
            by   = v3y;
            cy   = v1y;
            az   = v2z;
            bz   = v3z;
            cz   = v1z;
            aw   = v2w;
            bw   = v3w;
            cw   = v1w;
            acin = v2cin;
            bcin = v3cin;
            ccin = v1cin;
            na   = n2;
            nb   = n3;
            nc   = n1;
        end else begin
            ax   = v3x;
            bx   = v1x;
            cx   = v2x;
            ay   = v3y;
            by   = v1y;
            cy   = v2y;
            az   = v3z;
            bz   = v1z;
            cz   = v2z;
            aw   = v3w;
            bw   = v1w;
            cw   = v2w;
            acin = v3cin;
            bcin = v1cin;
            ccin = v2cin;
            na   = n3;
            nb   = n1;
            nc   = n2;
        end
    end

    logic signed [31:0] px, py, pz, pw;
    logic [11:0] pcin;

    logic signed [31:0] qx, qy, qz, qw;
    logic [11:0] qcin;

    logic busy_p, busy_q, valid_p, valid_q;
    logic done_p;
    logic done_q;

    clip_int u_p (
        .ax(ax),
        .ay(ay),
        .az(az),
        .aw(aw),
        .acin(acin),
        .ox(bx),
        .oy(by),
        .oz(bz),
        .ow(bw),
        .ocin(bcin),
        .px(px),
        .py(py),
        .pz(pz),
        .pw(pw),
        .pcout(pcin),
        .clk(clk),
        .rst(rst),
        .start(start),
        .busy(busy_p),
        .valid(valid_p),
        .done(done_p)
    );
    clip_int u_q (
        .ax(ax),
        .ay(ay),
        .az(az),
        .aw(aw),
        .acin(acin),
        .ox(cx),
        .oy(cy),
        .oz(cz),
        .ow(cw),
        .ocin(ccin),
        .px(qx),
        .py(qy),
        .pz(qz),
        .pw(qw),
        .pcout(qcin),
        .clk(clk),
        .rst(rst),
        .start(start),
        .busy(busy_q),
        .valid(valid_q),
        .done(done_q)
    );

    assign busy  = busy_p || busy_q;
    assign valid = valid_p && valid_q;
    assign done  = (done_q && done_p);

    always_comb begin
        if (na) begin
            tri1_v1x = px;
            tri1_v2x = bx;
            tri1_v3x = cx;
            tri1_v1y = py;
            tri1_v2y = by;
            tri1_v3y = cy;
            tri1_v1z = pz;
            tri1_v2z = bz;
            tri1_v3z = cz;
            tri1_v1w = pw;
            tri1_v2w = bw;
            tri1_v3w = cw;
            tri1_v1cout = pcin;
            tri1_v2cout = bcin;
            tri1_v3cout = ccin;

            tri2_v1x = px;
            tri2_v2x = cx;
            tri2_v3x = qx;
            tri2_v1y = py;
            tri2_v2y = cy;
            tri2_v3y = qy;
            tri2_v1z = pz;
            tri2_v2z = cz;
            tri2_v3z = qz;
            tri2_v1w = pw;
            tri2_v2w = cw;
            tri2_v3w = qw;
            tri2_v1cout = pcin;
            tri2_v2cout = ccin;
            tri2_v3cout = qcin;

            tri2_need = 1;
        end else begin
            tri1_v1x = ax;
            tri1_v2x = px;
            tri1_v3x = qx;
            tri1_v1y = ay;
            tri1_v2y = py;
            tri1_v3y = qy;
            tri1_v1z = az;
            tri1_v2z = pz;
            tri1_v3z = qz;
            tri1_v1w = aw;
            tri1_v2w = pw;
            tri1_v3w = qw;
            tri1_v1cout = acin;
            tri1_v2cout = pcin;
            tri1_v3cout = qcin;

            tri2_v1x = 0;
            tri2_v2x = 0;
            tri2_v3x = 0;
            tri2_v1y = 0;
            tri2_v2y = 0;
            tri2_v3y = 0;
            tri2_v1z = 0;
            tri2_v2z = 0;
            tri2_v3z = 0;
            tri2_v1w = 0;
            tri2_v2w = 0;
            tri2_v3w = 0;
            tri2_v1cout = 0;
            tri2_v2cout = 0;
            tri2_v3cout = 0;

            tri2_need = 0;
        end
    end
endmodule
