`timescale 1ns / 1ps

//merged with ai from Sachins tb with division module includewd
module tb_clipping_merged;
    import geometry_pkg::*;
    import gpu_pkg::*;
    logic clk = 0, rst = 1, busy;
    always #5 clk = ~clk;
    stream_if #(.DATA_T(geometry_triangle_t)) src ();
    stream_if #(.DATA_T(raster_triangle_t)) dst ();
    clipping_controller dut (
        clk,
        rst,
        src,
        dst,
        busy
    );
    logic start, done, valid;
    logic signed [31:0] a, b, result;
    div #(
        .WIDTH(32),
        .FBITS(16)
    ) d (
        .clk(clk),
        .rst(rst),
        .start(start),
        .a(a),
        .b(b),
        .done(done),
        .valid(valid),
        .val(result),
        .dbz(),
        .ovf(),
        .busy()
    );

    task automatic divide(input int x, y, expected);
        a = x;
        b = y;
        start = 1;
        @(negedge clk);
        start = 0;
        while (!done) @(negedge clk);
        if (!valid || result !== expected)
            $fatal(1, "divider result %h expected %h", result, expected);
    endtask
    task automatic submit(input geometry_triangle_t tri_data);
        while (!src.ready) @(negedge clk);
        src.data  = tri_data;
        src.valid = 1;
        @(negedge clk);
        src.valid = 0;
    endtask
    task automatic receive(output raster_triangle_t data);
        while (!dst.valid) @(negedge clk);
        data = dst.data;
        repeat (4) begin
            @(negedge clk);
            if (!dst.valid || dst.data !== data || src.ready)
                $fatal(1, "output changed during stall");
        end
        dst.ready = 1;
        @(negedge clk);
        dst.ready = 0;
    endtask
    task automatic expect_drop;
        do begin
            @(negedge clk);
            if (dst.valid) $fatal(1, "unexpected triangle");
        end while (busy);
    endtask
    geometry_triangle_t t;
    raster_triangle_t   r;
    localparam int ONE = 65536;
    initial begin
        repeat (2) @(negedge clk);
        rst = 0;
        divide(6 * ONE, 2 * ONE, 3 * ONE);
        divide(0, -5 * ONE, 0);
        divide(1, 4 * ONE, 0);
        divide(-ONE, 2 * ONE, -ONE / 2);
        t.vector_1 = '{x: -ONE, y: ONE, z: ONE / 2, w: ONE, color: 12'hf00};
        t.vector_2 = '{x: ONE, y: ONE, z: ONE / 2, w: ONE, color: 12'h0f0};
        t.vector_3 = '{x: 0, y: -ONE, z: ONE / 2, w: ONE, color: 12'h00f};
        submit(t);
        receive(r);
        if (r.v0.x!=0 || r.v0.y!=0 || r.v0.z!=32767 || r.v0.color!=12'hf00 ||
            r.v1.x!=319*16 || r.v1.color!=12'h0f0 || r.v2.y!=239*16 || r.v2.color!=12'h00f)
            $fatal(1, "pass-through triangle mismatch");
        t.vector_2.w = 2 * ONE;
        t.vector_3.w = 4 * ONE;
        submit(t);
        receive(r);
        if (r.v0.inv_w !== 65536 || r.v1.inv_w !== 32768 || r.v2.inv_w !== 16384)
            $fatal(1, "pass-through reciprocal W mismatch");
        t.vector_1.z = -ONE / 2;
        submit(t);
        receive(r);
        // Midpoints have W=1.5 and W=2.5. Round their reciprocals to Q16.16.
        if (r.v0.inv_w !== 43691 || r.v1.inv_w !== 32768 || r.v2.inv_w !== 16384)
            $fatal(1, "first clipped triangle reciprocal W mismatch");
        if (r.v0.color != 12'h880 || r.v0.z != 0) $fatal(1, "first intersection mismatch");
        receive(r);
        if (r.v0.inv_w !== 43691 || r.v1.inv_w !== 16384 || r.v2.inv_w !== 26214)
            $fatal(1, "second clipped triangle reciprocal W mismatch");
        if (r.v2.color != 12'h808 || r.v2.z != 0) $fatal(1, "second intersection mismatch");
        t.vector_1.z = 0;
        t.vector_2.z = -ONE / 2;
        t.vector_3.z = -ONE / 2;
        submit(t);
        receive(r);
        if (r.v0 !== r.v1 || r.v1 !== r.v2 || r.v0.color != 12'hf00)
            $fatal(1, "zero t retained old cut");
        t.vector_1.z = -ONE / 2;
        submit(t);
        expect_drop();
        t.vector_1   = '{default: 0};
        t.vector_2.z = 0;
        t.vector_3.z = 0;
        submit(t);
        expect_drop();  // w=0 ends earlier than the other reciprocal requests
        t.vector_1.w = ONE;
        submit(t);
        receive(r);
        if (!src.ready) $fatal(1, "unexpected extra output");
        $display("PASS divider, clipping, stalled outputs, invalid W and recovery");
        $finish;
    end
    initial #30000 $fatal(1, "timeout");
endmodule
