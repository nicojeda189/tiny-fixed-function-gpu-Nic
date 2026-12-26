`timescale 1ns / 1ps

module clip_decide (
    input  logic [9:0] oc0,
    input  logic [9:0] oc1,
    input  logic [9:0] oc2,
    output logic       reject,
    output logic       near_cross,
    output logic       guard_fail,
    output logic       send
);

    // reject: all outside same main plane
    assign reject = |(oc0[5:0] & oc1[5:0] & oc2[5:0]);

    // near_cross: any vertex behind the near plane
    assign near_cross = (oc0[4] | oc1[4] | oc2[4]);

    // guard_fail: any vertex outside the guard band
    assign guard_fail = |(oc0[9:6] | oc1[9:6] | oc2[9:6]);

    // send: none of the above
    assign send = ~reject & ~near_cross & ~guard_fail;


endmodule
