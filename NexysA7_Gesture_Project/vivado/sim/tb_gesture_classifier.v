`timescale 1ns/1ps
// Golden-vector test: raw x,y,z samples -> window_features -> generated gesture_tree.
// rtl_samples.mem / rtl_expected.mem are written by python/export_tree.py (--dataset/--sim-dir),
// so a PASS proves RTL feature extraction + tree == Python/scikit-learn on the same data.
// Run with the simulator's working directory = vivado/sim (or give full paths below).
module tb_gesture_classifier;
    parameter SAMPLES_FILE  = "rtl_samples.mem";
    parameter EXPECTED_FILE = "rtl_expected.mem";
    reg clk = 0; always #5 clk = ~clk;
    reg sample_valid = 0;
    reg signed [11:0] x = 0, y = 0, z = 0;
    wire [2:0] gesture; wire gesture_valid;
    gesture_classifier #(.LOG2N(5)) dut (.clk(clk), .sample_valid(sample_valid),
        .x(x), .y(y), .z(z), .gesture(gesture), .gesture_valid(gesture_valid));

    reg [35:0] samples [0:65535];
    reg [3:0]  expv    [0:2047];
    integer nwin = 0, i, w = 0, errors = 0, k;
    always @(posedge clk) if (gesture_valid) begin
        if (gesture !== expv[w][2:0]) begin
            errors = errors + 1;
            if (errors < 10) $display("MISMATCH window %0d: rtl=%0d python=%0d", w, gesture, expv[w][2:0]);
        end
        w = w + 1;
    end
    initial begin
        for (i = 0; i < 2048; i = i + 1) expv[i] = 4'hx;
        $readmemh(SAMPLES_FILE, samples); $readmemh(EXPECTED_FILE, expv);
        while (expv[nwin] !== 4'hx) nwin = nwin + 1;
        if (nwin == 0) begin $display("FAIL: no golden vectors loaded"); $finish; end
        #100;
        for (i = 0; i < nwin * 32; i = i + 1) begin
            @(posedge clk); {x, y, z} <= samples[i]; sample_valid <= 1;
            @(posedge clk); sample_valid <= 0;
            repeat (6) @(posedge clk);
        end
        #200;
        if (w != nwin) begin $display("FAIL: got %0d predictions, expected %0d", w, nwin); errors = errors + 1; end
        if (errors == 0) $display("PASS tb_gesture_classifier: %0d windows, RTL == Python", nwin);
        else $display("FAILED: %0d mismatches", errors);
        $finish;
    end
endmodule
