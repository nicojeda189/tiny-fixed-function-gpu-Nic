module clip_int #(parameter int CHANNEL_BITS = 4) (
  input logic signed [31:0] ax, ay, az, aw,
  input logic signed [31:0] ox, oy, oz, ow,
  input logic [3*CHANNEL_BITS-1:0] acin, ocin,
  input logic clk,
  input logic rst,
  input logic start,
  
  output logic signed [31:0] px, py, pz, pw,
  output logic [3*CHANNEL_BITS-1:0] pcout,
  output logic busy, valid, done
);
  logic signed [31:0] t;

  div #(.WIDTH(32), .FBITS(16)) u_div (
    .clk   (clk),
    .rst   (rst),
    .start (start),
    .busy  (busy),
    .done  (done),
    .valid (valid),
    .dbz   (),      // unused
    .ovf   (),      // unused
    .a     (az),	
    .b     (az-oz), 
    .val   (t)
  );
  //traw in 32 bits


  //px calcs
  logic signed [31:0] diffx;
  assign diffx = ox - ax;
  
  logic signed [31:0] multx;
  
  q16_mult u_x (.a(t), .b(diffx), .prod(multx));
  
  assign px = ax + multx;
  
  //py calcs
  logic signed [31:0] diffy;
  assign diffy = oy - ay;
  
  logic signed [31:0] multy;
  
  q16_mult u_y (.a(t), .b(diffy), .prod(multy));
  
  assign py = ay + multy;
  
  //pz calcs
  logic signed [31:0] diffz;
  assign diffz = oz - az;
  
  logic signed [31:0] multz;
  
  q16_mult u_z (.a(t), .b(diffz), .prod(multz));
  
  assign pz = az + multz;
  
  //pw calcs
  logic signed [31:0] diffw;
  assign diffw = ow - aw;
  
  logic signed [31:0] multw;
  
  q16_mult u_w (.a(t), .b(diffw), .prod(multw));
  
  assign pw = aw + multw;
  
  function automatic logic [CHANNEL_BITS-1:0] mix_channel(
      input logic [CHANNEL_BITS-1:0] a, b,
      input logic signed [31:0] fraction
  );
    logic signed [CHANNEL_BITS:0] delta;
    logic signed [32+CHANNEL_BITS:0] product;
    delta = $signed({1'b0, b}) - $signed({1'b0, a});
    product = fraction * delta;
    return a + CHANNEL_BITS'((product + 32768) >>> 16);
  endfunction

  for (genvar ch = 0; ch < 3; ch++) begin : mix_rgb
    assign pcout[ch*CHANNEL_BITS +: CHANNEL_BITS] = mix_channel(
        acin[ch*CHANNEL_BITS +: CHANNEL_BITS], ocin[ch*CHANNEL_BITS +: CHANNEL_BITS], t);
  end
endmodule
