// ===========================================================================
// PLACEHOLDER - NOT A TRAINED MODEL.
// This file is OVERWRITTEN by:  python python/export_tree.py ...
// Until you train + export, it only separates IDLE (0) from SHAKE (5) using
// crude activity thresholds so the project compiles and the display works.
// Features f0..f14 = {x,y,z} x {mean,min,max,act,trend}  (see python/features.py)
// ===========================================================================
module gesture_tree (
    input  wire signed [17:0] f0,
    input  wire signed [17:0] f1,
    input  wire signed [17:0] f2,
    input  wire signed [17:0] f3,
    input  wire signed [17:0] f4,
    input  wire signed [17:0] f5,
    input  wire signed [17:0] f6,
    input  wire signed [17:0] f7,
    input  wire signed [17:0] f8,
    input  wire signed [17:0] f9,
    input  wire signed [17:0] f10,
    input  wire signed [17:0] f11,
    input  wire signed [17:0] f12,
    input  wire signed [17:0] f13,
    input  wire signed [17:0] f14,
    output reg  [2:0] gesture
);
    // f3 = x_act, f8 = y_act, f13 = z_act
    always @* begin
        if (f3 > 18'sd8000 && f8 > 18'sd8000 && f13 > 18'sd8000) gesture = 3'd5; // SHAKE
        else                                                      gesture = 3'd0; // IDLE
    end
endmodule
