// Window feature extraction -> decision tree -> registered gesture code.
// Codes: 0=IDLE 1=LEFT 2=RIGHT 3=UP 4=DOWN 5=SHAKE 6=CIRCLE (7 = error, set in top)
module gesture_classifier #(parameter integer LOG2N = 5)(
    input  wire clk,
    input  wire sample_valid,
    input  wire signed [11:0] x, y, z,
    output reg  [2:0] gesture = 3'd0,
    output reg        gesture_valid = 1'b0      // 1-clk pulse: new prediction
);
    wire window_valid;
    wire signed [17:0] f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14;
    wire [2:0] tree_out;

    window_features #(LOG2N) feat (
        .clk(clk), .sample_valid(sample_valid), .x(x), .y(y), .z(z),
        .window_valid(window_valid),
        .f0(f0), .f1(f1), .f2(f2), .f3(f3), .f4(f4), .f5(f5), .f6(f6), .f7(f7), .f8(f8), .f9(f9), .f10(f10), .f11(f11), .f12(f12), .f13(f13), .f14(f14)
    );

    gesture_tree tree (
        .f0(f0), .f1(f1), .f2(f2), .f3(f3), .f4(f4), .f5(f5), .f6(f6), .f7(f7), .f8(f8), .f9(f9), .f10(f10), .f11(f11), .f12(f12), .f13(f13), .f14(f14),
        .gesture(tree_out)
    );

    always @(posedge clk) begin
        gesture_valid <= window_valid;
        if (window_valid) gesture <= tree_out;
    end
endmodule
