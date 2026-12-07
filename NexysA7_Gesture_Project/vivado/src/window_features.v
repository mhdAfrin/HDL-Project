// Tumbling window (N = 2^LOG2N samples, default 32 = 0.64 s @ 50 Hz) -> 15 integer features.
// Feature order MUST match python/features.py FEATURES:
//   x_mean x_min x_max x_act x_trend
//   y_mean y_min y_max y_act y_trend
//   z_mean z_min z_max z_act z_trend
module window_features #(parameter integer LOG2N = 5)(
    input  wire clk,
    input  wire sample_valid,
    input  wire signed [11:0] x, y, z,
    output reg  window_valid = 1'b0,          // 1-clk pulse, features are valid
    output wire signed [17:0] f0,
    output wire signed [17:0] f1,
    output wire signed [17:0] f2,
    output wire signed [17:0] f3,
    output wire signed [17:0] f4,
    output wire signed [17:0] f5,
    output wire signed [17:0] f6,
    output wire signed [17:0] f7,
    output wire signed [17:0] f8,
    output wire signed [17:0] f9,
    output wire signed [17:0] f10,
    output wire signed [17:0] f11,
    output wire signed [17:0] f12,
    output wire signed [17:0] f13,
    output wire signed [17:0] f14
);
    localparam integer N = 1 << LOG2N;
    reg [LOG2N-1:0] cnt = 0;
    wire first = (cnt == 0);
    wire mid   = (cnt == N/2 - 1);
    wire last  = (cnt == N-1);

    always @(posedge clk) begin
        window_valid <= 1'b0;
        if (sample_valid) begin
            cnt <= last ? {LOG2N{1'b0}} : cnt + 1'b1;
            if (last) window_valid <= 1'b1;
        end
    end

    wire signed [11:0] xm, xn, xx, ym, yn, yx, zm, zn, zx;
    wire [16:0] xa, ya, za;
    wire signed [12:0] xt, yt, zt;
    axis_features #(LOG2N) ax (clk, sample_valid, first, mid, last, x, xm, xn, xx, xa, xt);
    axis_features #(LOG2N) ay (clk, sample_valid, first, mid, last, y, ym, yn, yx, ya, yt);
    axis_features #(LOG2N) az (clk, sample_valid, first, mid, last, z, zm, zn, zx, za, zt);

    // sign-extend / zero-extend every feature to 18 bits
    assign f0  = {{6{xm[11]}}, xm};  assign f1  = {{6{xn[11]}}, xn};  assign f2  = {{6{xx[11]}}, xx};
    assign f3  = {1'b0, xa};          assign f4  = {{5{xt[12]}}, xt};
    assign f5  = {{6{ym[11]}}, ym};  assign f6  = {{6{yn[11]}}, yn};  assign f7  = {{6{yx[11]}}, yx};
    assign f8  = {1'b0, ya};          assign f9  = {{5{yt[12]}}, yt};
    assign f10 = {{6{zm[11]}}, zm};  assign f11 = {{6{zn[11]}}, zn};  assign f12 = {{6{zx[11]}}, zx};
    assign f13 = {1'b0, za};          assign f14 = {{5{zt[12]}}, zt};
endmodule
