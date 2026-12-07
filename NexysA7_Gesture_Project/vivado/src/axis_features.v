// Per-axis window features, all INTEGER arithmetic so Python (features.py) matches bit-exactly.
//   mean  = floor(sum / N)                       (arithmetic shift right by LOG2N)
//   min, max
//   act   = sum |s[i]-s[i-1]| over the N-1 differences inside the window  (activity)
//   trend = floor((sum(first half) - sum(second half)) / (N/2))   (tells LEFT from RIGHT:
//           it captures the ORDER of the accelerate/decelerate lobes, which min/max cannot)
// Results are registered on the last sample of each window.
module axis_features #(parameter integer LOG2N = 5)(
    input  wire clk,
    input  wire en,        // new sample
    input  wire first,     // sample index == 0
    input  wire mid,       // sample index == N/2-1 (last of first half)
    input  wire last,      // sample index == N-1
    input  wire signed [11:0] s,
    output reg  signed [11:0] mean  = 0,
    output reg  signed [11:0] vmin  = 0,
    output reg  signed [11:0] vmax  = 0,
    output reg  [16:0]        act   = 0,
    output reg  signed [12:0] trend = 0
);
    localparam integer SW = 12 + LOG2N;
    reg signed [SW-1:0] sum = 0, sum_half = 0;
    reg signed [11:0] prev = 0, cmin = 0, cmax = 0;
    reg        [16:0] cact = 0;

    wire signed [SW-1:0] s_ext = {{(SW-12){s[11]}}, s};
    wire signed [SW-1:0] sum_n = first ? s_ext : sum + s_ext;
    wire signed [11:0]   min_n = first ? s : (s < cmin ? s : cmin);
    wire signed [11:0]   max_n = first ? s : (s > cmax ? s : cmax);
    wire signed [12:0]   d     = {s[11], s} - {prev[11], prev};
    wire        [12:0]   ad    = d[12] ? -d : d;
    wire        [16:0]   act_n = first ? 17'd0 : cact + {4'b0, ad};
    wire signed [SW-1:0] mean_full = sum_n >>> LOG2N;
    wire signed [SW:0]   diff_full = ({sum_half[SW-1], sum_half} <<< 1) - {sum_n[SW-1], sum_n};
    wire signed [SW:0]   trend_full = diff_full >>> (LOG2N-1);

    always @(posedge clk) if (en) begin
        sum <= sum_n; cmin <= min_n; cmax <= max_n; cact <= act_n; prev <= s;
        if (mid) sum_half <= sum_n;
        if (last) begin
            mean <= mean_full[11:0]; vmin <= min_n; vmax <= max_n; act <= act_n;
            trend <= trend_full[12:0];
        end
    end
endmodule
